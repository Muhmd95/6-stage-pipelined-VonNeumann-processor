# Adopted decisions and unresolved dependencies

Recorded 2026-12-12 from explicit user instructions in this collaboration.

## Adopted

- Master: docs/plans/Master_Processor_Architecture.md; details: docs/units/. They supersede the older root AGENTS.md for RF falling-edge writes, active-high reset, four-bit ALU control, master SWAP order (Ra<-old Rb, then Rb<-old Ra), and R0 as a normal GP register. Forward/stall on R0 like any register.
- Assignment: WORKPLAN.md. Owner 1=01+03; Owner 2=02+08+09; Owner 3=04+05+06; Owner 4=07+10. Unit 10 section 5 has been updated to match this approved split. Five roles are methods/responsibilities, not five additional owners.
- VHDL-93; current Quartus Lite 20.1.1 Build 720; course 16.1 wording retained as provenance. Do not repeatedly request a switch.
- Discuss scope before editing/implementation and obtain explicit approval. Installing this folder is authorized; processor implementation, extra agents and unrelated edits are not.

## Reconcile before dependent implementation

1. HW drain/cargo: master 4.3 includes hw_draining in fetch_kill for Word 2, while Unit 04 section 8 requires the current instruction's cargo to complete. Unit 04 records a cross-owner change; this kit does not apply it.
2. pc_en: master 4.2 / Unit 02 give a shorter equation; Unit 04 section 9 adds HLT/return/HW-active protection and drain_consume_w2. Confirm one coherent contract across owners 1, 2, 3 and 4.
3. Reset active level is settled at 1. Assertion timing is not globally settled: the master/units allow sync or async in places. Do not silently propagate the older active-low template or invent a global reset timing choice. Reset must override halt as required.
4. Exact image serialization/numeric-literal policy remains ambiguous in Unit 01 (Intel HEX versus plain words, signed 16-bit versus full-width input interpretation). Agree assembler/loader/initialization compatibility before freezing outputs.
5. Unit 04's stated six-FF total does not match its listed 1+1+1+1+3 state bits. Resource totals and cycle penalties require actual evidence; do not freeze them as measured facts.
6. Unit 06's N=>signed-less-than statement is not generally valid under signed subtraction overflow. Preserve specified flags while correcting expected-result reasoning through an approved clarification.

This list records observed document discrepancies; it is not a new RTL defect verdict or an exhaustive verification report. Existing root instructions and architecture files were not rewritten by the installation.
