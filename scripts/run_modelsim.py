"""Run strict VHDL-93 regression in a fresh scratch directory, static first."""
from pathlib import Path
import re
import shutil
import subprocess
import tempfile

import assemble


ROOT = Path(__file__).resolve().parents[1]
PROGRAMS = {
    "01_boot_and_one_op": "boot", "02_two_op_and_imm": "alu",
    "03_forwarding_and_mem": "memory", "04_branch_call_ret": "branches",
    "05_swap_hazards": "swap", "06_hw_interrupt": "hwint",
    "06_interrupts_rti": "control", "07_dynamic_predictor": "predictor",
}
BOUNDARIES = ["tb_if_id", "tb_id_ex1_ex2", "tb_ex2_mem_wb"]

# Exercise the board generic and the CPU's simulation-only checks. Use raw
# words for corrupt images that the assembler would (correctly) reject.
BOARD_CASES = {
    # name: (assembly after .ORG 10, expected failure or None, expected OUT)
    "bad_boot": ("HLT", "RET or vector PC outside 0..4095", None),
    "full_push": ("PUSH R1", "Stack overflow on push", None),
    "empty_pop": ("POP R3", "Stack underflow on pop", None),
    "empty_ret": ("RET", "Stack underflow on pop", None),
    "empty_rti": ("RTI", "Stack underflow on pop", None),
    "bad_ret": ("LDM R1,12340030\nPUSH R1\nRET", "RET or vector PC outside 0..4095", None),
    "bad_vector": ("LDM R1,12340030\nSTD R1,2(R0)\nINT 0", "RET or vector PC outside 0..4095", None),
    "bad_rti": ("LDM R1,A0001030\nPUSH R1\nRTI", "RTI reserved PC bits are nonzero", None),
    "bad_data": ("LDD R1,1000(R0)", "EX2 computed address outside 0..4095", None),
    "bad_target": ("8C000000\n1000", "EX2 computed address outside 0..4095", None),
    "bad_pc": ("JMP FFF\n.ORG FFF\nNOP", "Sequential PC outside 0..4095", None),
    "bad_fallthrough": ("JMP FFE\n.ORG FFE\nJZ 10", "Sequential PC outside 0..4095", None),
    "bad_call": ("JMP FFE\n.ORG FFE\n9C000000\n10", "Sequential PC outside 0..4095", None),
    "bad_int": ("JMP FFF\n.ORG FFF\nINT 1", "Sequential PC outside 0..4095", None),
    "bad_payload": ("JMP FFF\n.ORG FFF\n8C000000", "Instruction payload outside 0..4095", None),
    "last_jump": ("JMP FFE\n.ORG FFE\nJMP 20\n.ORG 20\nINC R0\nOUT R0\nHLT", None, 1),
    "last_taken": ("SETC\nJMP FFE\n.ORG FFE\nJC 20\n.ORG 20\nINC R0\nOUT R0\nHLT", None, 1),
    "last_halt": ("INC R0\nOUT R0\nJMP FFF\n.ORG FFF\nHLT", None, 1),
    "packed_rti": ("LDM R1,E0000030\nPUSH R1\nRTI\n.ORG 30\nINC R0\nOUT R0\nHLT", None, 1),
}


def tool(name):
    path = shutil.which(name) or shutil.which(name + ".exe")
    if not path:
        raise SystemExit(f"Missing ModelSim tool on PATH: {name}")
    return path


def main():
    vlib, vcom, vsim = map(tool, ("vlib", "vcom", "vsim"))
    # Windows ModelSim under WSL needs a Windows-accessible working directory.
    temp = None
    if vsim.endswith(".exe") and shutil.which("wslpath"):
        win = subprocess.check_output(["cmd.exe", "/c", "echo %TEMP%"], text=True).strip()
        temp = subprocess.check_output(["wslpath", win], text=True).strip()
    build = Path(tempfile.mkdtemp(prefix="f26-sim-", dir=temp))
    print("Logs and scratch library:", build, flush=True)

    def run(name, args, marker=None, failure=None):
        result = subprocess.run(args, cwd=build, text=True, errors="replace",
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT, timeout=120)
        text = result.stdout
        (build / (name + ".log")).write_text(subprocess.list2cmdline(args) + "\n" + text,
                                            encoding="utf-8")
        if result.returncode or (marker and marker not in text):
            raise RuntimeError(f"{name}: missing completion or tool error\n{text[-1800:]}")
        if args[0] != vlib:
            counts = f"Errors: {int(bool(failure))}, Warnings: 0"
            if counts not in text or (failure and "** Failure: " + failure not in text):
                raise RuntimeError(f"{name}: unexpected diagnostics\n{text[-1800:]}")
        print(name, "expected failure: " + failure if failure else "PASS", flush=True)

    run("library", [vlib, "work"])
    for folder in ("rtl", "board", "sim"):
        shutil.copytree(ROOT / folder, build / folder, ignore=shutil.ignore_patterns(
            "logs", "work", "*.wlf", "__pycache__"))
    qsf = (ROOT / "quartus/F26_Processor.qsf").read_text()
    sources = re.findall(r"VHDL_FILE \.\./(\S+)", qsf)
    rtl = {p.relative_to(ROOT).as_posix() for p in (ROOT / "rtl").rglob("*.vhd")}
    if set(sources) != rtl | {"board/de1soc_top.vhd"}:
        raise RuntimeError("Quartus source manifest does not match RTL")
    tests = sorted((build / "sim").glob("tb*/**/*.vhd"), key=lambda p: (p.name != "tb_pkg.vhd", p))
    run("compile", [vcom, "-93", *sources, *(p.relative_to(build).as_posix() for p in tests)])
    for path in sorted((build / "sim/programs/asm").rglob("*.asm")):
        image, _ = assemble.assemble_source(path.read_text(encoding="utf-8"))
        key = PROGRAMS.get(path.stem, path.stem)
        (build / f"work/{key}.hex").write_text(assemble.format_hex(image))
        (build / f"work/{key}.mif").write_text(assemble.format_mif(image))
        print(path.name, "assembled")

    for name, (body, _, _) in BOARD_CASES.items():
        image, _ = assemble.assemble_source("10\n.ORG 10\n" + body)
        if name == "bad_boot":
            image[0] = 0x1000
        (build / f"work/{name}.hex").write_text(assemble.format_hex(image))

    benches = [p.stem for p in tests if p.stem != "tb_pkg"]
    cpu = [b for b in benches if b.startswith("tb_processor_")]
    units = [b for b in benches if b not in cpu + BOUNDARIES]
    for mode in ("false", "true"):
        generic = f"-gDYNAMIC_PREDICT={mode}"
        for bench in units + BOUNDARIES + cpu:
            args = [vsim, "-c"]
            if bench in BOUNDARIES + cpu or bench == "tb_ex1_ex2_reg":
                args.append(generic)
            duration = "500 us" if bench in units else ("8 us" if bench in cpu else "4 us")
            run(mode + "_" + bench, [*args, "work." + bench, "-do",
                                     f"run {duration}; quit -force"], marker="PASS")

        for name, (_, error, expected) in BOARD_CASES.items():
            cmd = ("force clk 0 0, 1 5ns -repeat 10ns; force rst 1 0, 0 12ns; "
                   "force hwint_in 0; force in_port 16#00000000; ")
            if name == "full_push":
                # Avoid overwriting the test program to reach the stack limit.
                cmd += "force -freeze /de1soc_top/cpu_inst/stack_inst/sp_q 16#00000000; "
            cmd += "run 1 us; "
            if not error:
                cmd += ('echo "OUT=[examine -radix unsigned out_port] '
                        'EN=[examine /de1soc_top/cpu_inst/global_en]"; ')
            script = name + ".do"
            (build / script).write_text(cmd + "quit -force\n")
            run(mode + "_board_" + name, [vsim, "-c", generic, f"-gINIT_FILE=work/{name}.hex",
                                          "work.de1soc_top", "-do", script],
                marker=None if error else f"# OUT={expected} EN=0\n", failure=error)
        print(f"DYNAMIC_PREDICT={mode}: {len(units)} unit, {len(BOUNDARIES)} boundary, "
              f"{len(cpu)} CPU, {len(BOARD_CASES)} board checks passed")


if __name__ == "__main__":
    main()
