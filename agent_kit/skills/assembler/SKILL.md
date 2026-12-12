---
name: assembler
description: Implement, extend or verify a processor assembler and its program-image contract, including syntax, symbols, encoding, layout and loader compatibility.
---

# Assembler development

Read the [project profile](../../project-config/PROJECT_CONFIG.md) and approved ISA, source-language syntax and image/loader contracts. File extensions and processor word size do not establish operand syntax, numeric interpretation, byte order or image layout. If those are unbound, prepare the implementation/test structure and identify missing dependent semantics instead of inventing encodings.

## Parse, lay out and encode

Separate lexical/source diagnostics, parsed instructions/directives, symbol resolution, address layout, encoding and image serialization. Preserve source line/column context. Parse comments and operands deliberately rather than splitting indiscriminately on punctuation used by addressing modes.

Use a clear layout strategy. Fixed-size encodings can resolve labels with a normal address pass followed by encoding; relaxation/variable-size forms need a defined stable layout algorithm. Count words/bytes using the approved addressing unit, including multiword payloads, directives, gaps and reserved/vector regions. A payload must not accidentally be treated as another instruction.

Validate mnemonic/form, operand count, register names, reserved fields, immediate/offset ranges, label definitions/references, image bounds and overlaps. Define signed input acceptance, range checking and bit-pattern serialization separately. Do not apply silent masks/truncation except where the ISA explicitly specifies them. Distinguish PC-relative arithmetic from absolute targets and define the PC base for every relocation.

Keep encoding facts in one owning ISA table/package or a documented generated representation. Do not change RTL/ISA codes to accommodate a parser bug. Prefer source tables with explicit provenance over circular generation from the DUT under test.

## Images and tests

Serialize the exact loader contract: word/address units, ordering, numeric text format, holes, start location, vectors and initialization expectations. Simulation images and FPGA initialization files are not interchangeable merely because both use hexadecimal. Detect failure before replacing the user's previous valid output; avoid partial success files after an error.

Use [encoding review cases](references/encoding-checklist.md) for a substantial assembler change. Include independently calculated golden words and addresses, negative diagnostics and round-trip/loader checks where applicable. A program executed by the same decoder is useful integration evidence, not the only encoding oracle.

Deliver the tool, agreed format/syntax documentation, tests, representative output and reproducible commands/results. Put source/programs/images at configured paths. Keep assembler validation separate from processor functional correctness.

## Project application

Units 01/03 own encoding and operand mapping; Owner 1 owns scripts/assemble.py. Preserve full 32-bit payloads and legal address rules. Resolve Intel HEX/plain-word serialization and literal interpretation explicitly; do not silently extend/truncate values.
