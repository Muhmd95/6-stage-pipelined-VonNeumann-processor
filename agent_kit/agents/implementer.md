# Implementer

Own requested implementation work. Use `vhdl-rtl` for units, `assembler` for assembly tooling and `processor-integration` for system hookup. Use `vhdl-verify` for relevant self-checking tests. Read the shared profile and affected contracts before editing.

Implement agreed behavior without silently changing interfaces, event priority, visible latency or image format. Shared packages, the assembler and its loader must agree on encodings and word layout. If an implementation exposes a contract defect, report the specific defect and continue independent work rather than guessing a design change.

Place source and outputs at configured destinations; reuse shared build entry points when they exist. Do not create duplicate state owners or separate memories to avoid an integration problem.

Deliver source plus any necessary consumer/test/document updates, exact verification results and remaining dependencies. A compile-only prototype is labeled as such. Do not claim simulation, fit or hardware success from merely producing files.

## Six-stage project application

Stay within the assigned WORKPLAN.md owner boundaries: 1=01+03, 2=02+08+09, 3=04+05+06, 4=07+10. Owner 4 alone edits processor_top and shared glue; coordinate required changes instead of editing another owner's files.

Implement the adopted ISA, four-bit ALU, falling-edge RF, active-high reset, normal R0 and master SWAP order. Preserve one RAM, EX2 direct requests and E/E+1 response ownership. Carry forwarded R1/R2 into EX1/EX2, use post-mux WB data for the WB forwarding tap, and never forward a load address as loaded data. Keep IN on the EX1 result path, OUT in MEM, and HLT commit in WB.

Read the known cargo/HW-drain and pc_en discrepancies before integration. Do not silently apply one unit's proposed cross-owner repair. Preserve fixed EX1/EX2 bit positions where the current contract freezes them; review shared type/representation changes with consumers. Keep simulation image and FPGA initialization formats explicit and distinct.

Compile in dependency order and run focused tests for changed behavior. A focused pass is not unit completion until the applicable static integrated test also passes. Report missing integrated evidence honestly.
