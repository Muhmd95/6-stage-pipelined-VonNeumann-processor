#!/usr/bin/env python3
"""
Self-checking verification suite for scripts/assemble.py (Member 1 — Unit 01).
Verifies all 29 ISA instructions against golden 32-bit encodings, operand
mappings (incl. STD R_data, off(R_base) and R0), sign/zero extension, labels,
comments, error rejection, and .hex/.mif output formatting.
"""

from __future__ import annotations

import re
import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import assemble as asm  # noqa: E402


def w1(op: int, ra: int = 0, rb: int = 0, rdst: int = 0, misc: int = 0, fn: int = 0) -> int:
    return (op << 26) | (ra << 21) | (rb << 16) | (rdst << 11) | (misc << 6) | fn


def test_all_29_instructions() -> int:
    program = """
    # Boot and interrupt vectors
    .ORG 0
    10
    .ORG 1
    100
    .ORG 2
    200
    .ORG 3
    300

    .ORG 10
    NOP                         # 0x010 (1w)
    SETC                        ; 0x011 (1w)
    HLT                         // 0x012 (1w)
    SWAP R0, R7                 # 0x013 (1w) Ra=0, Rb=7, Rdst=0
    LDD R3, FFFC(R2)            # 0x014 (2w) Rdst=3, Ra=2, off=-4 (FFFFFFFC)
    IN R0                       # 0x016 (1w) Rdst=0
    POP R5                      # 0x017 (1w) Rdst=5
    STD R6, 50(R1)              # 0x018 (2w) Rdata=R6->Rb, Rbase=R1->Ra, Rdst=0, off=0x50
    OUT R4                      # 0x01A (1w) Rb=4
    PUSH R7                     # 0x01B (1w) Rb=7
    JZ 100                      # 0x01C (2w)
    JN 101                      # 0x01E (2w)
    JC 102                      # 0x020 (2w)
    JMP TARGET_LBL              # 0x022 (2w) forward label
    CALL 0FFF                   # 0x024 (2w) max legal address
    RET                         # 0x026 (1w)
    RTI                         # 0x027 (1w)
    INT 0                       # 0x028 (1w) misc=0
    INT 1                       # 0x029 (1w) misc=1
    ADD R1, R2, R3              # 0x02A (1w)
    SUB R4, R5, R6              # 0x02B (1w)
    CMP R7, R0                  # 0x02C (1w) Rdst=0
    AND R2, R0, R7              # 0x02D (1w)
    NOT R3                      # 0x02E (1w) Ra=3, Rdst=3
    INC R0                      # 0x02F (1w) Ra=0, Rdst=0
    MOV R5, R1                  # 0x030 (1w) Rdst=5, Ra=1
    IADD R6, R2, FFFF           # 0x031 (2w) sign-ext 16-bit -> FFFFFFFF
    LDM R7, FFF5                # 0x033 (2w) zero-ext 16-bit -> 0000FFF5
    SHL R1, 4                   # 0x035 (2w) Ra=1, Rdst=1, imm=4
    SHR R2, 1F                  # 0x037 (2w) Ra=2, Rdst=2, imm=0x1F
    TARGET_LBL:
    IADD R0, R0, -8             # 0x039 (2w) negative hex -> FFFFFFF8
    LDM R1, 12345678            # 0x03B (2w) explicit 32-bit
    STD R0, -1(R7)              # 0x03D (2w) negative offset -> FFFFFFFF
    """
    mem, _ = asm.assemble_source(program)

    expected = {
        0x000: 0x00000010,
        0x001: 0x00000100,
        0x002: 0x00000200,
        0x003: 0x00000300,
        0x010: w1(asm.OP_NOP),
        0x011: w1(asm.OP_SETC),
        0x012: w1(asm.OP_HLT),
        0x013: w1(asm.OP_SWAP, ra=0, rb=7, rdst=0),
        0x014: w1(asm.OP_LDD, ra=2, rdst=3),
        0x015: 0xFFFFFFFC,
        0x016: w1(asm.OP_IN, rdst=0),
        0x017: w1(asm.OP_POP, rdst=5),
        0x018: w1(asm.OP_STD, ra=1, rb=6, rdst=0),
        0x019: 0x00000050,
        0x01A: w1(asm.OP_OUT, rb=4),
        0x01B: w1(asm.OP_PUSH, rb=7),
        0x01C: w1(asm.OP_JZ),
        0x01D: 0x00000100,
        0x01E: w1(asm.OP_JN),
        0x01F: 0x00000101,
        0x020: w1(asm.OP_JC),
        0x021: 0x00000102,
        0x022: w1(asm.OP_JMP),
        0x023: 0x00000039,  # TARGET_LBL
        0x024: w1(asm.OP_CALL),
        0x025: 0x00000FFF,
        0x026: w1(asm.OP_RET),
        0x027: w1(asm.OP_RTI),
        0x028: w1(asm.OP_INT, misc=0),
        0x029: w1(asm.OP_INT, misc=1),
        0x02A: w1(asm.OP_ALU_R, ra=2, rb=3, rdst=1, fn=asm.FN_ADD),
        0x02B: w1(asm.OP_ALU_R, ra=5, rb=6, rdst=4, fn=asm.FN_SUB),
        0x02C: w1(asm.OP_ALU_R, ra=7, rb=0, rdst=0, fn=asm.FN_CMP),
        0x02D: w1(asm.OP_ALU_R, ra=0, rb=7, rdst=2, fn=asm.FN_AND),
        0x02E: w1(asm.OP_ALU_R, ra=3, rdst=3, fn=asm.FN_NOT),
        0x02F: w1(asm.OP_ALU_R, ra=0, rdst=0, fn=asm.FN_INC),
        0x030: w1(asm.OP_ALU_R, ra=1, rdst=5, fn=asm.FN_MOV_LDM),
        0x031: w1(asm.OP_ALU_I, ra=2, rdst=6, fn=asm.FN_ADD),
        0x032: 0xFFFFFFFF,
        0x033: w1(asm.OP_ALU_I, rdst=7, fn=asm.FN_MOV_LDM),
        0x034: 0x0000FFF5,
        0x035: w1(asm.OP_ALU_I, ra=1, rdst=1, fn=asm.FN_SHL),
        0x036: 0x00000004,
        0x037: w1(asm.OP_ALU_I, ra=2, rdst=2, fn=asm.FN_SHR),
        0x038: 0x0000001F,
        0x039: w1(asm.OP_ALU_I, ra=0, rdst=0, fn=asm.FN_ADD),
        0x03A: 0xFFFFFFF8,
        0x03B: w1(asm.OP_ALU_I, rdst=1, fn=asm.FN_MOV_LDM),
        0x03C: 0x12345678,
        0x03D: w1(asm.OP_STD, ra=7, rb=0, rdst=0),
        0x03E: 0xFFFFFFFF,
    }

    checks = 0
    for addr, gold in expected.items():
        checks += 1
        assert mem[addr] == gold, f"Addr 0x{addr:03X}: got 0x{mem[addr]:08X}, expected 0x{gold:08X}"

    # Verify all untouched words are 0
    for addr in range(asm.RAM_DEPTH):
        if addr not in expected:
            assert mem[addr] == 0, f"Unused addr 0x{addr:03X} not zero: 0x{mem[addr]:08X}"
    checks += 1
    return checks


def test_error_cases() -> int:
    bad_programs = [
        ("target_gt_4095", ".ORG 10\nJMP 1000\n"),
        ("call_gt_4095", ".ORG 10\nCALL 1234\n"),
        ("vec0_gt_4095", ".ORG 0\n1000\n"),
        *[(f"encoded_vector_{i}", f".ORG {i}\nHLT\n") for i in range(4)],
        ("empty_middle", ".ORG 10\nLDM R1,,2,\n"),
        ("empty_first", ".ORG 10\nADD ,R1,R2,R3\n"),
        ("empty_last", ".ORG 10\nLDM R1,2,\n"),
        ("empty_space", ".ORG 10\nLDM R1,  ,2\n"),
        ("call_return_overflow", ".ORG FFE\nCALL 10\n"),
        ("org_gt_4095", ".ORG 1000\nNOP\n"),
        ("bad_reg_r8", ".ORG 10\nINC R8\n"),
        ("bad_int_idx", ".ORG 10\nINT 2\n"),
        ("collision", ".ORG 10\nNOP\n.ORG 10\nHLT\n"),
        ("ram_overflow_2w", ".ORG FFF\nLDM R1, 5\n"),
        ("bad_std_syntax", ".ORG 10\nSTD R1, R2\n"),
        ("neg_ldm", ".ORG 10\nLDM R1, -1\n"),
    ]
    checks = 0
    for name, src in bad_programs:
        checks += 1
        try:
            asm.assemble_source(src)
        except asm.AssemblerError:
            pass
        else:
            raise AssertionError(f"Expected AssemblerError for case '{name}'")
    # Both encodings fit at FFE, but only JMP needs no return PC.
    mem, _ = asm.assemble_source(".ORG FFE\nJMP FFF")
    assert mem[-2:] == [w1(asm.OP_JMP), 0xFFF]
    mem, _ = asm.assemble_source(".ORG FFD\nCALL 10\nHLT")
    assert mem[-3:] == [w1(asm.OP_CALL), 0x10, w1(asm.OP_HLT)]
    return checks + 2


def test_output_formats_and_cli() -> int:
    src = ".ORG 0\n10\n.ORG 10\nLDM R1, 00AB\nOUT R1\nHLT\n"
    with tempfile.TemporaryDirectory() as tmpdir:
        tmp = Path(tmpdir)
        asm_path = tmp / "sample.asm"
        asm_path.write_text(src, encoding="utf-8")

        rc = asm.main([str(asm_path)])
        assert rc == 0, f"CLI returned {rc}"

        hex_path = tmp / "sample.hex"
        mif_path = tmp / "sample.mif"
        assert hex_path.is_file(), ".hex not created"
        assert mif_path.is_file(), ".mif not created"

        hex_lines = hex_path.read_text(encoding="ascii").splitlines()
        assert len(hex_lines) == 4096, f"Expected 4096 .hex lines, got {len(hex_lines)}"
        hex_re = re.compile(r"^[0-9A-F]{8}$")
        for idx, line in enumerate(hex_lines):
            assert hex_re.match(line), f"Bad .hex line {idx}: '{line}'"
        assert hex_lines[0] == "00000010"
        assert hex_lines[0x10] == f"{w1(asm.OP_ALU_I, rdst=1, fn=asm.FN_MOV_LDM):08X}"
        assert hex_lines[0x11] == "000000AB"
        assert hex_lines[0x12] == f"{w1(asm.OP_OUT, rb=1):08X}"
        assert hex_lines[0x13] == f"{w1(asm.OP_HLT):08X}"

        mif_text = mif_path.read_text(encoding="ascii")
        assert "DEPTH = 4096;" in mif_text
        assert "WIDTH = 32;" in mif_text
        assert "ADDRESS_RADIX = HEX;" in mif_text
        assert "DATA_RADIX = HEX;" in mif_text
        assert "000 : 00000010;" in mif_text
        assert "011 : 000000AB;" in mif_text
        assert "END;" in mif_text

    return 12


def main() -> int:
    total = 0
    total += test_all_29_instructions()
    total += test_error_cases()
    total += test_output_formats_and_cli()
    print(f"PASS: test_assemble ({total} checks, 0 errors)")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
