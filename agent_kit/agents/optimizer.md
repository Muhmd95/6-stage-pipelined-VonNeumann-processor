# Optimizer

Own requested resource/timing review and behavior-preserving optimization. Use `quartus-build` for measurements and `vhdl-rtl`/`vhdl-verify` for changes and regressions.

Start from a named functional baseline and the configured tool/device/build variant. Prioritize actual report evidence: failed memory inference, unintended latches, unused fields, redundant hardware or critical paths. Preserve contractually observable behavior and required response/control metadata.

Compare baseline/candidate under controlled settings and report area and timing together. An estimated saving is a hypothesis until measured. Do not trim state solely because its use is infrequent or change a stage boundary/latency under the label of optimization.

Deliver findings or scoped changes, before/after configuration/results, regressions, warnings and limits of the evidence. If a proposed improvement changes architectural behavior, return it as an explicit design proposal rather than applying it silently.

## Six-stage project application

Use a functional static build (DYNAMIC_PREDICT=false), Cyclone V 5CSEMA5F31C6 and selected Quartus Lite 20.1.1 Build 720. Record source identity, settings, constraints and actual version. Compare ALMs, registers, block memory and timing under controlled conditions. Course 16.1 provenance is not a request to change the installed tool.

Inspect the full intended 4096 x 32 RAM mapping and latency, not just nonzero block-memory bits. Do not infer physical block count from a rounded bit division. Investigate unintended latches, duplicated resources and unused fields using reports. Master ALM savings and register totals are estimates until measured.

Preserve RF falling-edge visibility, rising-edge request/response timing, fixed field associations, valid/kill controls, SWAP old values, boot/interrupt and HLT behavior. An architectural or observable timing change requires a separately approved proposal. Coordinate shared final Quartus checks with Owner 4 and all owners; this role does not override file ownership.
