# Project agent workflow

Read repository `WORKPLAN.md`, `docs/plans/Master_Processor_Architecture.md`, the relevant `docs/units/` documents, then this kit's `project-config/PROJECT_CONFIG.md`, `project-config/project.json`, `project-config/DECISIONS.md`, `project-config/naming.md` and the task role in `agents/`. Route methods through `agents/SKILLS.md`.
Before implementing, also read root `AGENTS.md` and `docs/Architecture_Project_F26.pdf`; check current branch, working-tree status and remote progress. Each member works on a separate `member<number>/<name>` branch. The shared `alignment` branch is for coordinated fixes/alignment, followed by reviewed integration into `master`. Record approved decisions by date in `project-config/DECISIONS.md`; update the Master first for major architecture/interface changes. An unresolved conflict with an explicit prior user decision blocks dependent RTL even if this kit or the Master calls the choice adopted.

## Authority and scope

- Explicit user decisions take precedence. The user adopted the master and units for architecture, including the five resolved conflicts listed in DECISIONS.md. WORKPLAN.md alone controls the four-owner assignment. Unit 10 section 5 summarizes the same approved assignment.
- Roles and skills do not authorize new agents, unrelated implementation, publishing, commits, pushes or changes to other owners' files. Discuss the proposed scope and obtain explicit approval before edits or implementation. Approval to install this kit is not approval to implement RTL.
- Preserve existing staged, unstaged and untracked work. Do not replace existing instructions or source documents as part of using this kit. Never hand-edit generated artifacts.
- Unit documents refine shared behavior within scope. If the master and units disagree internally, identify both clauses and affected consumers; do not invent precedence from timestamps or silently implement a resolution. Continue independent work only.
- Define reviewed ports, types, widths, source aliases, data-valid timing, reset, enable, hold, flush, issue/commit conditions and dependencies before implementation. Coordinate shared interface changes with producer and consumers.

## Project contract

- IF -> ID -> EX1 -> EX2 -> MEM -> WB; exact ISA and field assignments come from Units 01/03 and master section 3. Eleven two-word forms carry a full 32-bit payload, never an opcode.
- One logical shared 4096 x 32 synchronous RAM; EX2 requests bypass EX2/MEM. Data wins arbitration. A request accepted at E supplies q after E; consumers capture it at E+1. EX2/MEM holds aligned response controls, not replayable write requests. CPU reset never clears RAM contents.
- Use VHDL-93, ieee.std_logic_1164 and ieee.numeric_std, explicit arithmetic sizes, complete combinational sensitivity/defaults, one intended driver and named port associations. Ordinary state/RAM updates rise; RF writes fall. Reset is **asynchronous active-high `rst`** across all clocked CPU state (immediately wakes HLT; M10K RAM array has no reset). All five pipeline registers use explicit named ports.
- R0-R7 are normal read/write registers, including hazard/forwarding matches on R0. ALU control is four bits. SWAP phase 0 writes old Rb to Ra; phase 1 writes old Ra to Rb. Selective nearest-tap inhibit follows the adopted master/units; do not restore the older reversed order or add an unsupported SwapTemp.
- Gate memory/RF/SP/CCR/OUT/redirect effects by valid, kill and correct issue/commit conditions. Reset must release HLT; HLT uses enables, never a gated clock, and HW interrupt does not wake it.
- Static prediction (`DYNAMIC_PREDICT_DEFAULT = false`) is the ranking baseline and passes full-CPU integration first. `rtl/fetch/dynamic_predictor.vhd` is implemented and unit-verified behind `DYNAMIC_PREDICT = true` (see `DECISIONS.md` 2026-12-15). Do not assume documented cycle/area savings are measured.
- Current tool choice is Quartus Lite 20.1.1 Build 720. Retain the course's 16.1 target as provenance; never claim a 20.1.1 run proves 16.1 compatibility. Use configured device 5CSEMA5F31C6, with board pins/conditioning separately verified.

## Owners and evidence

Owner 1: Units 01+03. Owner 2: 02+08+09. Owner 3: 04+05+06. Owner 4: 07+10, including processor_top, shared glue and whole-CPU tests. Each owner supplies focused tests; Quartus is a shared final gate coordinated with integration.

Deliver changed files/interfaces, source/build identity, commands, actual tool versions/results, failures and unresolved dependencies. Separate compile, elaboration, simulation, synthesis, fit, memory inference and timing. Historical PASS claims are recorded claims until independently inspected or rerun; no new HDL verification is supplied by this kit.
