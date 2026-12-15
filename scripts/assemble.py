#!/usr/bin/env python3
"""
CMPS 301 (Fall 2026) — 6-Stage Pipelined Von-Neumann Processor Assembler
Owner   : Member 1 (Unit 01). Contract: docs/units/01_Packages_and_ISA.md

Two-pass assembler supporting all 29 ISA instructions, .ORG directives,
optional labels, raw hex data/vector words, and # / ; / // comments.
All numeric literals default to hexadecimal (per Cairo University CMPS 301
test-program convention), with optional 0x prefix and leading +/- sign.

Outputs:
  - Plain 4096-line .hex image (8 uppercase hex digits/line, for ModelSim/GHDL textio)
  - Quartus/Altera .mif image (DEPTH=4096, WIDTH=32, HEX/HEX, for M10K RAM init)
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path
from typing import Dict, List, Optional, Tuple

RAM_DEPTH = 4096
MAX_ADDR = RAM_DEPTH - 1  # 0xFFF (4095)

# Opcodes (Word 1[31:26]) — must match rtl/pkg/isa_pkg.vhd
OP_NOP   = 0b000000
OP_SETC  = 0b001000
OP_HLT   = 0b001001
OP_SWAP  = 0b001010
OP_LDD   = 0b010001
OP_IN    = 0b010010
OP_POP   = 0b010101
OP_STD   = 0b011001
OP_OUT   = 0b011010
OP_PUSH  = 0b011101
OP_JZ    = 0b100000
OP_JN    = 0b100001
OP_JC    = 0b100010
OP_JMP   = 0b100011
OP_CALL  = 0b100111
OP_RET   = 0b101000
OP_RTI   = 0b101001
OP_INT   = 0b101010
OP_ALU_R = 0b110000
OP_ALU_I = 0b111000

# Funct codes (Word 1[5:0]) — must match rtl/pkg/isa_pkg.vhd
FN_ADD     = 0b111000
FN_SUB     = 0b111001
FN_CMP     = 0b110001
FN_AND     = 0b101010
FN_NOT     = 0b101011
FN_INC     = 0b111100
FN_MOV_LDM = 0b001101
FN_SHL     = 0b111110
FN_SHR     = 0b101111

TWO_WORD_MNEMONICS = {
    "LDD", "STD", "JZ", "JN", "JC", "JMP", "CALL",
    "IADD", "LDM", "SHL", "SHR",
}

ONE_WORD_MNEMONICS = {
    "NOP", "SETC", "HLT", "SWAP", "IN", "POP", "OUT", "PUSH",
    "RET", "RTI", "INT",
    "ADD", "SUB", "CMP", "AND", "NOT", "INC", "MOV",
}

ALL_MNEMONICS = ONE_WORD_MNEMONICS | TWO_WORD_MNEMONICS

REG_RE = re.compile(r"^[Rr]([0-7])$")
MEM_OP_RE = re.compile(r"^(.+?)\(\s*([Rr][0-7])\s*\)$")
LABEL_DEF_RE = re.compile(r"^([A-Za-z_][A-Za-z0-9_]*)\s*:(.*)$")
HEX_LITERAL_RE = re.compile(r"^[+-]?(?:0[xX])?[0-9A-Fa-f]+$")


class AssemblerError(Exception):
    """Raised on any syntax, range, or address error during assembly."""


def strip_comment(line: str) -> str:
    """Remove #, ;, or // comments from a source line."""
    cut = len(line)
    for marker in ("#", ";", "//"):
        idx = line.find(marker)
        if idx != -1 and idx < cut:
            cut = idx
    return line[:cut].strip()


def encode_word1(
    opcode: int,
    ra: int = 0,
    rb: int = 0,
    rdst: int = 0,
    misc: int = 0,
    funct: int = 0,
) -> int:
    """Pack Word 1: Opcode[31:26]|Ra[25:21]|Rb[20:16]|Rdst[15:11]|misc[10:6]|funct[5:0]."""
    return (
        ((opcode & 0x3F) << 26)
        | ((ra & 0x1F) << 21)
        | ((rb & 0x1F) << 16)
        | ((rdst & 0x1F) << 11)
        | ((misc & 0x1F) << 6)
        | (funct & 0x3F)
    )


def parse_reg(token: str, line_no: int) -> int:
    """Parse register name R0..R7 (case-insensitive)."""
    m = REG_RE.match(token.strip())
    if not m:
        raise AssemblerError(f"Line {line_no}: Invalid register '{token}' (expected R0..R7)")
    return int(m.group(1))


def parse_hex_int(token: str, line_no: int) -> Tuple[int, int, bool]:
    """
    Parse a hexadecimal literal (default base 16, optional 0x prefix and +/- sign).
    Returns (value, hex_digit_count, is_negative).
    """
    s = token.strip()
    if not HEX_LITERAL_RE.match(s):
        raise AssemblerError(f"Line {line_no}: Invalid hexadecimal literal '{token}'")
    neg = s.startswith("-")
    body = s[1:] if s[0] in "+-" else s
    if body.lower().startswith("0x"):
        body = body[2:]
    val = int(body, 16)
    if neg:
        val = -val
    return val, len(body), neg


def parse_signed_imm32(token: str, line_no: int) -> int:
    """
    Parse signed 16-bit (sign-extended to 32-bit) or explicit 32-bit immediate/offset
    for IADD, LDD, and STD.
    """
    val, digits, neg = parse_hex_int(token, line_no)
    if neg:
        if val < -(1 << 31):
            raise AssemblerError(f"Line {line_no}: Signed immediate '{token}' out of 32-bit range")
        return val & 0xFFFFFFFF
    if val > 0xFFFFFFFF:
        raise AssemblerError(f"Line {line_no}: Immediate '{token}' exceeds 32 bits")
    # 16-bit hex constant (<= 4 hex digits) with bit 15 set -> sign-extend to 32 bits
    if digits <= 4 and (val & 0x8000):
        return (val | 0xFFFF0000) & 0xFFFFFFFF
    return val & 0xFFFFFFFF


def parse_unsigned_imm32(token: str, line_no: int) -> int:
    """Parse zero-extended 16-bit or 32-bit immediate for LDM, SHL, and SHR."""
    val, _, neg = parse_hex_int(token, line_no)
    if neg or val < 0 or val > 0xFFFFFFFF:
        raise AssemblerError(
            f"Line {line_no}: Unsigned immediate '{token}' must be in 0..FFFFFFFF"
        )
    return val & 0xFFFFFFFF


def parse_addr12(token: str, labels: Dict[str, int], line_no: int, context: str) -> int:
    """Parse a 12-bit word address (0..4095) from either a label or hex literal."""
    key = token.strip().upper()
    if key in labels:
        addr = labels[key]
    else:
        val, _, neg = parse_hex_int(token, line_no)
        if neg:
            raise AssemblerError(f"Line {line_no}: Negative {context} '{token}' is illegal")
        addr = val
    if addr < 0 or addr > MAX_ADDR:
        raise AssemblerError(
            f"Line {line_no}: {context} 0x{addr:X} ({addr}) exceeds legal range 0..{MAX_ADDR} (0xFFF)"
        )
    return addr


def parse_raw_word(token: str, labels: Dict[str, int], addr: int, line_no: int) -> int:
    """Parse a raw data/vector word. Addresses M[0]..M[3] must be valid 12-bit targets (0..4095)."""
    if addr <= 3:
        return parse_addr12(token, labels, line_no, f"vector M[{addr}] target")
    key = token.strip().upper()
    if key in labels:
        return labels[key] & 0xFFFFFFFF
    val, _, neg = parse_hex_int(token, line_no)
    if neg:
        if val < -(1 << 31):
            raise AssemblerError(f"Line {line_no}: Raw word '{token}' out of 32-bit signed range")
        return val & 0xFFFFFFFF
    if val > 0xFFFFFFFF:
        raise AssemblerError(f"Line {line_no}: Raw word '{token}' exceeds 32 bits")
    return val & 0xFFFFFFFF


def split_operands(operand_str: str, line_no: int) -> List[str]:
    """Split comma-separated operands cleanly."""
    if not operand_str.strip():
        return []
    operands = [tok.strip() for tok in operand_str.split(",")]
    if "" in operands:
        raise AssemblerError(f"Line {line_no}: Empty operand between or beside commas")
    return operands


def expect_op_count(ops: List[str], expected: int, mnemonic: str, line_no: int) -> None:
    if len(ops) != expected:
        raise AssemblerError(
            f"Line {line_no}: '{mnemonic}' expects {expected} operand(s), got {len(ops)} ({ops})"
        )


def parse_mem_operand(token: str, line_no: int) -> Tuple[int, int]:
    """Parse offset(Rbase) -> (sign_extended_offset_32, r_base)."""
    m = MEM_OP_RE.match(token.strip())
    if not m:
        raise AssemblerError(
            f"Line {line_no}: Expected 'offset(Rbase)' operand, got '{token}'"
        )
    offset_word = parse_signed_imm32(m.group(1), line_no)
    r_base = parse_reg(m.group(2), line_no)
    return offset_word, r_base


def assemble_instruction(
    mnemonic: str,
    operand_str: str,
    labels: Dict[str, int],
    line_no: int,
) -> List[int]:
    """Encode a single instruction into 1 or 2 32-bit machine words."""
    mn = mnemonic.upper()
    ops = split_operands(operand_str, line_no)

    # Zero-operand instructions
    if mn == "NOP":
        expect_op_count(ops, 0, mn, line_no)
        return [encode_word1(OP_NOP)]
    if mn == "SETC":
        expect_op_count(ops, 0, mn, line_no)
        return [encode_word1(OP_SETC)]
    if mn == "HLT":
        expect_op_count(ops, 0, mn, line_no)
        return [encode_word1(OP_HLT)]
    if mn == "RET":
        expect_op_count(ops, 0, mn, line_no)
        return [encode_word1(OP_RET)]
    if mn == "RTI":
        expect_op_count(ops, 0, mn, line_no)
        return [encode_word1(OP_RTI)]

    # Single-register instructions
    if mn == "IN":
        expect_op_count(ops, 1, mn, line_no)
        rdst = parse_reg(ops[0], line_no)
        return [encode_word1(OP_IN, rdst=rdst)]
    if mn == "POP":
        expect_op_count(ops, 1, mn, line_no)
        rdst = parse_reg(ops[0], line_no)
        return [encode_word1(OP_POP, rdst=rdst)]
    if mn == "OUT":
        expect_op_count(ops, 1, mn, line_no)
        rsrc = parse_reg(ops[0], line_no)
        return [encode_word1(OP_OUT, rb=rsrc)]
    if mn == "PUSH":
        expect_op_count(ops, 1, mn, line_no)
        rsrc = parse_reg(ops[0], line_no)
        return [encode_word1(OP_PUSH, rb=rsrc)]
    if mn == "NOT":
        expect_op_count(ops, 1, mn, line_no)
        rdst = parse_reg(ops[0], line_no)
        return [encode_word1(OP_ALU_R, ra=rdst, rdst=rdst, funct=FN_NOT)]
    if mn == "INC":
        expect_op_count(ops, 1, mn, line_no)
        rdst = parse_reg(ops[0], line_no)
        return [encode_word1(OP_ALU_R, ra=rdst, rdst=rdst, funct=FN_INC)]

    # Software interrupt: INT 0 | INT 1
    if mn == "INT":
        expect_op_count(ops, 1, mn, line_no)
        idx, _, neg = parse_hex_int(ops[0], line_no)
        if neg or idx not in (0, 1):
            raise AssemblerError(f"Line {line_no}: INT index must be 0 or 1, got '{ops[0]}'")
        return [encode_word1(OP_INT, misc=idx)]

    # Two-register instructions
    if mn == "MOV":
        expect_op_count(ops, 2, mn, line_no)
        rdst = parse_reg(ops[0], line_no)
        rsrc = parse_reg(ops[1], line_no)
        return [encode_word1(OP_ALU_R, ra=rsrc, rdst=rdst, funct=FN_MOV_LDM)]
    if mn == "SWAP":
        expect_op_count(ops, 2, mn, line_no)
        rdst = parse_reg(ops[0], line_no)
        rsrc = parse_reg(ops[1], line_no)
        return [encode_word1(OP_SWAP, ra=rdst, rb=rsrc, rdst=rdst)]
    if mn == "CMP":
        expect_op_count(ops, 2, mn, line_no)
        ra = parse_reg(ops[0], line_no)
        rb = parse_reg(ops[1], line_no)
        return [encode_word1(OP_ALU_R, ra=ra, rb=rb, rdst=0, funct=FN_CMP)]

    # Three-register ALU instructions
    if mn == "ADD":
        expect_op_count(ops, 3, mn, line_no)
        rdst = parse_reg(ops[0], line_no)
        ra = parse_reg(ops[1], line_no)
        rb = parse_reg(ops[2], line_no)
        return [encode_word1(OP_ALU_R, ra=ra, rb=rb, rdst=rdst, funct=FN_ADD)]
    if mn == "SUB":
        expect_op_count(ops, 3, mn, line_no)
        rdst = parse_reg(ops[0], line_no)
        ra = parse_reg(ops[1], line_no)
        rb = parse_reg(ops[2], line_no)
        return [encode_word1(OP_ALU_R, ra=ra, rb=rb, rdst=rdst, funct=FN_SUB)]
    if mn == "AND":
        expect_op_count(ops, 3, mn, line_no)
        rdst = parse_reg(ops[0], line_no)
        ra = parse_reg(ops[1], line_no)
        rb = parse_reg(ops[2], line_no)
        return [encode_word1(OP_ALU_R, ra=ra, rb=rb, rdst=rdst, funct=FN_AND)]

    # Two-word Immediate ALU instructions
    if mn == "IADD":
        expect_op_count(ops, 3, mn, line_no)
        rdst = parse_reg(ops[0], line_no)
        ra = parse_reg(ops[1], line_no)
        imm = parse_signed_imm32(ops[2], line_no)
        return [encode_word1(OP_ALU_I, ra=ra, rdst=rdst, funct=FN_ADD), imm]
    if mn == "LDM":
        expect_op_count(ops, 2, mn, line_no)
        rdst = parse_reg(ops[0], line_no)
        imm = parse_unsigned_imm32(ops[1], line_no)
        return [encode_word1(OP_ALU_I, rdst=rdst, funct=FN_MOV_LDM), imm]
    if mn == "SHL":
        expect_op_count(ops, 2, mn, line_no)
        rdst = parse_reg(ops[0], line_no)
        imm = parse_unsigned_imm32(ops[1], line_no)
        return [encode_word1(OP_ALU_I, ra=rdst, rdst=rdst, funct=FN_SHL), imm]
    if mn == "SHR":
        expect_op_count(ops, 2, mn, line_no)
        rdst = parse_reg(ops[0], line_no)
        imm = parse_unsigned_imm32(ops[1], line_no)
        return [encode_word1(OP_ALU_I, ra=rdst, rdst=rdst, funct=FN_SHR), imm]

    # Two-word Memory Load/Store instructions
    if mn == "LDD":
        expect_op_count(ops, 2, mn, line_no)
        rdst = parse_reg(ops[0], line_no)
        offset_word, r_base = parse_mem_operand(ops[1], line_no)
        return [encode_word1(OP_LDD, ra=r_base, rdst=rdst), offset_word]
    if mn == "STD":
        expect_op_count(ops, 2, mn, line_no)
        # Critical mapping: STD R_data, offset(R_base) -> R_data=Rb, R_base=Ra, Rdst=0
        r_data = parse_reg(ops[0], line_no)
        offset_word, r_base = parse_mem_operand(ops[1], line_no)
        return [encode_word1(OP_STD, ra=r_base, rb=r_data, rdst=0), offset_word]

    # Two-word Branch / Jump / Call instructions
    branch_ops = {
        "JZ": OP_JZ,
        "JN": OP_JN,
        "JC": OP_JC,
        "JMP": OP_JMP,
        "CALL": OP_CALL,
    }
    if mn in branch_ops:
        expect_op_count(ops, 1, mn, line_no)
        target = parse_addr12(ops[0], labels, line_no, f"{mn} target")
        return [encode_word1(branch_ops[mn]), target]

    raise AssemblerError(f"Line {line_no}: Unknown mnemonic '{mnemonic}'")


def assemble_source(source: str) -> Tuple[List[int], List[Tuple[int, int, str]]]:
    """
    Assemble source text into a 4096-word memory image.
    Returns (memory[0..4095], listing[(addr, word, src_line), ...]).
    """
    parsed_items: List[Tuple[int, int, str, str, str]] = []
    # item = (line_no, addr, kind, head, rest) where kind in {"INSTR", "RAW"}
    labels: Dict[str, int] = {}
    pc = 0

    # --- Pass 1: resolve .ORG, collect labels, assign addresses ---
    for line_no, raw_line in enumerate(source.splitlines(), start=1):
        line = strip_comment(raw_line)
        if not line:
            continue

        # Handle optional leading label(s): "LABEL: ..."
        while True:
            lm = LABEL_DEF_RE.match(line)
            if not lm:
                break
            label_name = lm.group(1).upper()
            if label_name in ALL_MNEMONICS:
                raise AssemblerError(f"Line {line_no}: Label '{label_name}' collides with mnemonic")
            if label_name in labels:
                raise AssemblerError(f"Line {line_no}: Duplicate label '{label_name}'")
            labels[label_name] = pc
            line = lm.group(2).strip()
            if not line:
                break

        if not line:
            continue

        parts = line.split(None, 1)
        head = parts[0]
        rest = parts[1].strip() if len(parts) > 1 else ""
        head_u = head.upper()

        if head_u == ".ORG":
            if not rest:
                raise AssemblerError(f"Line {line_no}: .ORG requires a hexadecimal address")
            val, _, neg = parse_hex_int(rest, line_no)
            if neg or val < 0 or val > MAX_ADDR:
                raise AssemblerError(
                    f"Line {line_no}: .ORG address '{rest}' out of legal range 0..0xFFF"
                )
            pc = val
            continue

        if head_u in ALL_MNEMONICS:
            word_count = 2 if head_u in TWO_WORD_MNEMONICS else 1
            if pc + word_count > RAM_DEPTH:
                raise AssemblerError(
                    f"Line {line_no}: Instruction '{head_u}' at 0x{pc:03X} overflows 4K RAM"
                )
            if head_u == "CALL" and pc + word_count > MAX_ADDR:
                raise AssemblerError(f"Line {line_no}: CALL return address exceeds 0xFFF")
            parsed_items.append((line_no, pc, "INSTR", head_u, rest))
            pc += word_count
            continue

        # Raw single-word data/vector line (hex literal or label reference)
        if rest:
            raise AssemblerError(
                f"Line {line_no}: Unknown mnemonic or unexpected tokens '{line}'"
            )
        if pc >= RAM_DEPTH:
            raise AssemblerError(f"Line {line_no}: Data word at 0x{pc:03X} overflows 4K RAM")
        parsed_items.append((line_no, pc, "RAW", head, ""))
        pc += 1

    # --- Pass 2: encode words and check address collisions ---
    memory: List[int] = [0] * RAM_DEPTH
    written: Dict[int, int] = {}  # addr -> line_no that first wrote it
    listing: List[Tuple[int, int, str]] = []

    for line_no, addr, kind, head, rest in parsed_items:
        if kind == "INSTR":
            words = assemble_instruction(head, rest, labels, line_no)
            src_desc = f"{head} {rest}".strip()
        else:
            words = [parse_raw_word(head, labels, addr, line_no)]
            src_desc = f".WORD {head}"

        for offset, word in enumerate(words):
            w_addr = addr + offset
            if w_addr <= 3 and word > MAX_ADDR:
                raise AssemblerError(f"Line {line_no}: Encoded vector M[{w_addr}] exceeds 0xFFF")
            if w_addr in written:
                raise AssemblerError(
                    f"Line {line_no}: Address collision at 0x{w_addr:03X} "
                    f"(already written by line {written[w_addr]})"
                )
            written[w_addr] = line_no
            memory[w_addr] = word & 0xFFFFFFFF
            tag = src_desc if offset == 0 else "  (Word 2 payload)"
            listing.append((w_addr, word & 0xFFFFFFFF, tag))

    return memory, listing


def format_hex(memory: List[int]) -> str:
    """Format plain 4096-line .hex image (8 uppercase hex digits per line)."""
    if len(memory) != RAM_DEPTH:
        raise ValueError(f"Expected {RAM_DEPTH} words, got {len(memory)}")
    return "\n".join(f"{w:08X}" for w in memory) + "\n"


def format_mif(memory: List[int]) -> str:
    """Format standard Quartus/Altera .mif file (DEPTH=4096, WIDTH=32, HEX/HEX)."""
    if len(memory) != RAM_DEPTH:
        raise ValueError(f"Expected {RAM_DEPTH} words, got {len(memory)}")
    lines = [
        "-- Generated by scripts/assemble.py (CMPS 301 Fall 2026)",
        f"DEPTH = {RAM_DEPTH};",
        "WIDTH = 32;",
        "ADDRESS_RADIX = HEX;",
        "DATA_RADIX = HEX;",
        "CONTENT",
        "BEGIN",
    ]
    # Compact contiguous zero runs with [start..end] : 00000000; for clean MIFs
    i = 0
    while i < RAM_DEPTH:
        if memory[i] == 0:
            j = i
            while j < RAM_DEPTH and memory[j] == 0:
                j += 1
            if j - i == 1:
                lines.append(f"    {i:03X} : 00000000;")
            else:
                lines.append(f"    [{i:03X}..{j - 1:03X}] : 00000000;")
            i = j
        else:
            lines.append(f"    {i:03X} : {memory[i]:08X};")
            i += 1
    lines.append("END;")
    return "\n".join(lines) + "\n"


def main(argv: Optional[List[str]] = None) -> int:
    parser = argparse.ArgumentParser(
        description="Assemble CMPS 301 6-stage Von-Neumann assembly into .hex and .mif images."
    )
    parser.add_argument("input", type=Path, help="Input .asm file path")
    parser.add_argument("--hex", dest="hex_out", type=Path, help="Output plain 4096-line .hex path")
    parser.add_argument("--mif", dest="mif_out", type=Path, help="Output Quartus .mif path")
    parser.add_argument("--out-dir", type=Path, help="Directory for default .hex and .mif outputs")
    parser.add_argument("--listing", action="store_true", help="Print assembled address/word listing")
    args = parser.parse_args(argv)

    if not args.input.is_file():
        print(f"Error: Input file not found: {args.input}", file=sys.stderr)
        return 1

    try:
        source = args.input.read_text(encoding="utf-8")
        memory, listing = assemble_source(source)
    except AssemblerError as exc:
        print(f"AssemblerError: {exc}", file=sys.stderr)
        return 1

    hex_path = args.hex_out
    mif_path = args.mif_out
    if hex_path is None and mif_path is None:
        base_dir = args.out_dir if args.out_dir is not None else args.input.parent
        base_dir.mkdir(parents=True, exist_ok=True)
        hex_path = base_dir / f"{args.input.stem}.hex"
        mif_path = base_dir / f"{args.input.stem}.mif"

    if hex_path is not None:
        hex_path.parent.mkdir(parents=True, exist_ok=True)
        hex_path.write_text(format_hex(memory), encoding="ascii")
    if mif_path is not None:
        mif_path.parent.mkdir(parents=True, exist_ok=True)
        mif_path.write_text(format_mif(memory), encoding="ascii")

    if args.listing:
        for addr, word, desc in listing:
            print(f"0x{addr:03X}: {word:08X}  ; {desc}")

    return 0


if __name__ == "__main__":
    raise SystemExit(main())
