# Delivery workplan — six-stage processor

The ten unit briefs live in `docs/units/`. The architectural authority and known conflicts are recorded in `AGENTS.md`; this assignment changes ownership, not the agreed processor behavior. Required static prediction (`DYNAMIC_PREDICT_DEFAULT = false`) is the ranking baseline and is verified end-to-end first; `rtl/fetch/dynamic_predictor.vhd` is already implemented and unit-verified behind `DYNAMIC_PREDICT = true`.

## Assignment board

| Person | Units | Responsibility | Exclusive implementation scope |
|---|---|---|---|
| 1 | 01 + 03 | ISA, assembler, decode, register file | `rtl/pkg/config_pkg.vhd`, `rtl/pkg/isa_pkg.vhd`; `scripts/assemble.py`; `rtl/decode/control_unit.vhd`, `register_file.vhd`, `id_ex1_reg.vhd` |
| 2 | 02 + 08 + 09 | Fetch, memory, write-back | `rtl/fetch/pc_reg.vhd`, `pc_mux.vhd`, `if_id_reg.vhd`, `dynamic_predictor.vhd`; `rtl/memory/m10k_wrapper.vhd`, `memory_stage.vhd`, `mem_wb_reg.vhd`; `rtl/writeback/writeback_mux.vhd` and WB halt control |
| 3 | 04 + 05 + 06 | Hazards, forwarding, EX1 | `rtl/decode/hazard_detection_unit.vhd`, `forwarding_unit.vhd`; `rtl/execute1/alu.vhd`, `ccr.vhd`, `ex1_ex2_reg.vhd` |
| 4 | 07 + 10 | EX2, top-level wiring, integration | `rtl/execute2/target_adder.vhd`, `branch_unit.vhd`, `stack_pointer.vhd`, `ex2_mem_reg.vhd`; `rtl/top/processor_top.vhd`, `board/de1soc_top.vhd`; whole-CPU tests/waveforms |

Each person owns the corresponding `docs/units/` briefs and focused tests. Person 4 alone edits shared top-level wiring and whole-CPU integration tests, coordinates approved changes to `docs/plans/Master_Processor_Architecture.md`, and runs the integrated static regression after each merge. Quartus is a shared final gate, not Person 4's exclusive task. No two owners edit the same file concurrently.

## Delivery order and interface handshake

1. Before implementation, read `AGENTS.md`, the course PDF, Master, relevant unit briefs, kit instructions/configuration and dated decisions; check working-tree status and upstream progress. Start separate `member<number>/<name>` branches/worktrees from a recorded `origin/master` commit. Use `alignment` only for coordinated repository fixes and alignment before reviewed integration into `master`. Person 1 shares package constants/encodings immediately; the others start independent, non-blocked unit work and cycle traces without waiting.
2. Freeze only the interfaces needed by a dependent connection: clock/reset, RAM request/response edges, pipeline valid/hold/flush, operand/producer IDs and redirect priority. Persons 2 and 4 agree on RAM and WB/top-level contracts; Persons 1 and 2 agree on register-file writeback and same-edge bypass/hold; Persons 1 and 3 agree on producer IDs and source-use controls; Persons 3 and 4 agree on EX2/HDU hold, flush and redirect fields. Producer and consumers review shared-field changes before implementation.
3. Integrate a small assembled static-prediction program booting at `PC=M[0]`; then complete all 29 instructions, two-word Cargo, stack, IO, branches, SWAP, returns and interrupts in verified increments.
4. Close forwarding, load-use, single-port collision, invalid/flush and simultaneous-event cases in focused tests and the whole-CPU regression. A unit is complete only after its focused self-checking test **and** an integrated static test pass.
5. Save commands and observed test output; produce the clean `.do` waveform, required reports, and actual Quartus Prime Lite 16.1.0.196 Flow Summary, block-memory bit count and timing result for DE1-SoC `5CSEMA5F31C6`. Mark unavailable or unrun checks **unverified**.
6. Run whole-CPU dynamic-prediction verification (`DYNAMIC_PREDICT = true`, using the already-implemented `rtl/fetch/dynamic_predictor.vhd`) once the required static build and evidence are stable.

Handoffs specify exact ports and widths, reset/edge behavior, valid/hold/flush behavior, changed files, focused test command and observed result, and unresolved risks. Do not implement unresolved architectural conflicts from a unit brief as if they were approved changes; follow `AGENTS.md` and discuss conflicts with the user.

## Repository layout and Git preparation

- Keep tracked project documentation in lowercase `docs/` (`Architecture_Project_F26.pdf`, `plans/`, `units/`); `WORKPLAN.md` and `AGENTS.md` stay at the repository root. Private working material (`Architecture_Spec.md`, `Final-Design.drawio.xml`, `Phase1_Arch_Project.pdf`, `Local/External/`) stays ignored and out of the published tree. Implement RTL in `rtl/`, assembler in `scripts/`, focused/integrated tests in their owner-specific test locations, and board sources in `board/` as they are created.
- `Local/` stays ignored for private/external material. Do not copy or publish files from there or another checkout without an explicit user-approved file list. The extra local drawings/PDFs under `docs/` are not automatically approved for publication.
- Preserve existing staged, unstaged and untracked work; do not bulk-stage the directory. Review `git status` and `git diff --cached` before selecting files for a future commit or push. Members use `member<number>/<name>` branches from current `origin/master`; `alignment` coordinates fixes and alignment before reviewed integration into `master`. Never force-push or replace history.

## Current evidence

No focused, integrated or Quartus result is claimed by this plan. Quartus Prime Lite 16.1.0.196 was previously not found on `PATH`; the mandatory compile, M10K inference and timing gates remain **unverified** until actual output is recorded.
