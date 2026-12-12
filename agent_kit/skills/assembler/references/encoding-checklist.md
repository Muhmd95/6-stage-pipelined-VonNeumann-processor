# Assembler encoding and layout checks

Select applicable cases from the actual ISA; do not assume it contains a given instruction.

- One independently calculated golden encoding per instruction form, including fields that must remain zero and sub-opcode distinctions.
- Lowest/highest legal register IDs, numeric limits, signed offsets, shift counts and disallowed values.
- Single/multiword boundaries, labels before/after payloads, forward/backward labels and branch/call return-PC conventions.
- Directives and origins: overlaps, holes, duplicate definitions, undefined references, image bounds and reserved vector/header placement.
- Comment/whitespace/case behavior, malformed operands, illegal addressing syntax and diagnostic line context.
- Equivalent literal spellings only where syntax permits; distinguish negative source values from unsigned encoded patterns.
- Loader acceptance of known words at known addresses; memory initialization format and endianness independently checked.
- Deterministic output and no replacement of a previous successful image on failed assembly.

Track input source, approved ISA/format revision, expected words/addresses or diagnostic, actual result and test status. Disassembly round-trips alone cannot prove correctness when both directions share the same mistaken table.
