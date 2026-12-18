"""Assemble and run the five supplied instructor programs on the current CPU."""

from __future__ import annotations

import argparse
import re
import shutil
import subprocess
import sys
from pathlib import Path

import assemble


ROOT = Path(__file__).resolve().parents[1]
BUILD = ROOT / "build" / "instructor"
SOURCE = ROOT / "sim" / "programs" / "asm" / "instructor"
MACROS = ROOT / "sim" / "wave" / "instructor"
CASES = ("OneOperand", "TwoOperand", "Memory", "Branch", "BranchPrediction")
DEFAULT_TOOL_DIRS = (
    Path(r"F:\Apps\intelFPGA\20.1\modelsim_ase\win32aloem"),
    Path(r"C:\intelFPGA_lite\20.1\modelsim_ase\win32aloem"),
    Path(r"C:\intelFPGA\20.1\modelsim_ase\win32aloem"),
    Path(r"C:\intelFPGA_lite\16.1\modelsim_ase\win32aloem"),
)


def tool(name: str) -> str:
    candidate = shutil.which(name) or shutil.which(name + ".exe")
    if candidate:
        return candidate
    for tool_dir in DEFAULT_TOOL_DIRS:
        fallback = tool_dir / (name + ".exe")
        if fallback.is_file():
            return str(fallback)
    raise RuntimeError(f"ModelSim tool {name} not found; add it to PATH")


def run(label: str, command: list[str], *, marker: str | None = None) -> None:
    result = subprocess.run(
        command, cwd=BUILD, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
        text=True, errors="replace", timeout=180,
    )
    (BUILD / (label + ".log")).write_text(result.stdout, encoding="utf-8")
    good = result.returncode == 0 and "Errors: 0, Warnings: 0" in result.stdout
    if marker:
        good = good and marker in result.stdout and "** Error:" not in result.stdout
    if not good:
        raise RuntimeError(f"{label} failed; see {BUILD / (label + '.log')}\n{result.stdout[-1800:]}")
    print(f"PASS {label}")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--case", choices=CASES, help="Run one case; default runs all five")
    parser.add_argument("--gui", action="store_true", help="Open selected case in ModelSim GUI")
    parser.add_argument("--dynamic", action="store_true", help="Use dynamic prediction for BranchPrediction")
    args = parser.parse_args()
    if args.gui and not args.case:
        parser.error("--gui requires --case")
    if args.dynamic and args.case not in (None, "BranchPrediction"):
        parser.error("--dynamic is only relevant to BranchPrediction")

    BUILD.mkdir(parents=True, exist_ok=True)
    vlib, vcom, vsim = (tool(name) for name in ("vlib", "vcom", "vsim"))
    if not (BUILD / "work").exists():
        subprocess.run([vlib, "work"], cwd=BUILD, check=True)
    qsf = (ROOT / "quartus" / "F26_Processor.qsf").read_text(encoding="utf-8")
    sources = [str(ROOT / match) for match in re.findall(r"VHDL_FILE \.\./(\S+)", qsf)]
    if not sources:
        raise RuntimeError("Quartus project has no VHDL source list")
    run("compile", [vcom, "-93", *sources])

    cases = (args.case,) if args.case else CASES
    for name in cases:
        image, _ = assemble.assemble_source((SOURCE / (name + ".asm")).read_text(encoding="utf-8"))
        (BUILD / (name + ".hex")).write_text(assemble.format_hex(image), encoding="ascii")
        (BUILD / (name + ".mif")).write_text(assemble.format_mif(image), encoding="ascii")
    for macro in MACROS.glob("*.do"):
        shutil.copy2(macro, BUILD / macro.name)
    for name in cases:
        macro = name + ("_dynamic" if args.dynamic and name == "BranchPrediction" else "") + ".do"
        run_name = name + ("_dynamic" if args.dynamic else "")
        if args.gui:
            print(f"Opening {name} in ModelSim; working directory: {BUILD}")
            subprocess.Popen([vsim, "-gui", "-wlf", run_name + ".wlf", "-do", macro], cwd=BUILD)
        else:
            run(run_name, [vsim, "-c", "-wlf", run_name + ".wlf", "-do", f"do {macro}; quit -force"],
                marker=f"PASS instructor {name} ")
    print(f"Images, macros and logs: {BUILD}")
    return 0


if __name__ == "__main__":
    try:
        raise SystemExit(main())
    except (RuntimeError, subprocess.CalledProcessError, subprocess.TimeoutExpired,
            assemble.AssemblerError) as exc:
        print(f"FAIL: {exc}", file=sys.stderr)
        raise SystemExit(1)
