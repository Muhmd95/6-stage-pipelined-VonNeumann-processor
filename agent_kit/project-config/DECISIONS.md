# Adopted Architectural Decisions (All 4 Owners)

**Single Source of Truth:** `docs/plans/Master_Processor_Architecture.md`. Any major architectural or shared-interface change must be recorded in the Master spec first and mirrored here and in root `AGENTS.md` so all four owners stay synchronized.

## 2026-12-18 — EX1 follow-up (user approved)

- Retain the DSP shift windows, direct zero detection and ALU operand predecode. Against `optimization` at `19dadea`, the default static fit fell from 542 to 488 ALMs; fitted registers rose from 515 to 528. Both modes passed the full RTL regression. Static fit retained 16 M10Ks, zero latches, positive 50 MHz slack and `.sof` generation. Master §5, AGENTS and Unit 06 describe the implementation; ports, flag equations and pipeline timing are unchanged. See the [seven comparisons](../../docs/08_Implementation/optimization_report.md#2026-12-18--ex1-follow-up).

## 2026-12-18 — Area experiments (user approved)

- Test a DSP-based EX1 shifter and compact register file independently from `origin/master` `7a32c08`. Preserve Unit 06 shift and flag equations, Unit 03 asynchronous architectural reset (including debug), falling-edge writes, combinational dual reads, and all pipeline interfaces and cycles.
- Retain both: static 642 → 542 ALMs and 742 → 515 registers, 131,072 M10K bits, zero latches, +5.179/+0.157 ns analyzed setup/hold slack at 50 MHz and `.sof` generated. Both prediction modes passed the RTL regression. Master §§1/5, AGENTS and Units 03/06 describe the committed-write bypass, asynchronously cleared validity and combinational shift products. See [measurements and limitations](../../docs/08_Implementation/optimization_report.md).

## 2026-12-16 — Optimization branch

- Retain changes only after both prediction modes pass and default static ALMs improve (tie-break: fewer registers), with full M10K, zero latches, positive 50 MHz slack and `.sof`. Shared arithmetic/reversible shifter and direct `shift_amount` from ID/EX1.Imm[4:0] passed (690 then 687 ALMs). No ISA or cycle changes.
- Master §5 and Units 03/06/07/10: drop standalone `is_ret` and `is_call`; retain HDU `is_ret_rti` and RTI restore. CALL check uses `br_c` and `MDATA_PC2`. EX1/EX2 flush kills valid, controls and prediction while the payload advances. Static widths ID/EX1, EX1/EX2, EX2/MEM = 147, 131, 43 bits (684 ALMs).
- Share the SP ±1 adder, route logic/pass-through through the EX1 adder with a zero operand, and split off the 16-bit shift step (678 → 660 → 642 ALMs). Keep original MEM/WB, RF reads and PC mux after measurement. Final static/dynamic results: [optimization report](../../docs/08_Implementation/optimization_report.md). Quartus 16.1 remains unverified.

## 2026-12-16 — Integration review `18e1d41` (user decision)

- Master §§1, 6.2, 8: an admitted, unflushed HLT wins even if HW drain starts on its admission edge. No interrupt service before reset; retain the existing HDU/WB logic. Stores do not invalidate prefetched instructions; self-modifying code is unsupported.
- Validate vectors, operand separators and CALL return addresses in the assembler. Check full addresses, SP updates, RTI reserved bits and executed fall-through in simulation only. Keep the named EX1/EX2 interface (Master §5.2 supersedes Unit 06's old flat map).
- Board and CPU benches share `DYNAMIC_PREDICT` (static default); board `INIT_FILE` defaults to `program.mif`, with plain HEX for simulation. Propagate to the integration suite and Unit 10. Physical constraints and area work are deferred.

## 2026-12-15 — Workflow decision (user request)

- Before implementation read root/kit instructions, `WORKPLAN.md`, the course PDF, the Master, relevant unit briefs, project configuration, dated decisions, naming rules and role; inspect branch/status and actual teammate progress.
- Keep the Master as the architectural Single Source of Truth: record approved major changes there first, then mirror them in applicable unit briefs and instructions. Log every new decision under its date in this file.
- Each member uses a separate `member<number>/<name>` branch; `alignment` is reserved for coordinated repository repairs/alignment before reviewed integration into `master`. Member 4's local branch is `member4/ex2-integration` from `origin/master` at `b64f8a6`. No remote push or shared-branch update is implied.

### 2026-12-15 — Explicit user resolution of earlier conflicts

The user explicitly froze the **current Master behavior**, superseding earlier competing instructions: RF writes on `falling_edge(clk)` only (all other CPU state and RAM rise); all R0–R7 normal writable registers; 4-bit `Alu_Op` with `0101=PASS_B`, `1101=PASS_A`, `1001=SETC`; SWAP phase 0 `Ra ← old Rb`, phase 1 `Rb ← old Ra`, only the EX1/EX2 forwarding tap inhibited in phase 1, no `SwapTemp`. Also confirmed asynchronous active-high reset except RAM array/address register, named pipeline ports, boot constants/HDU-only `pc_en`, cargo protection during HW drain, and static-first integration. No separate architectural rewrite of the Master is needed because its existing clauses already say this; the Master governance note records this resolution. Producers/consumers must still review shared interfaces before cross-owner integration.

Member 4 can implement EX2 against the existing Master and Unit 07. Focused/integrated tests, M10K inference, timing and final Quartus compatibility remain unverified without actual run output.

The following entries were recorded on `alignment` (2026-12-14) as adopted at that time. The 2026-12-15 pending reconciliation above takes precedence over any claim here that the four contested topics are already settled.

## Adopted & Frozen Decisions

1. **Authority & Ownership:** `docs/plans/Master_Processor_Architecture.md` is architectural authority; `docs/units/` provides per-unit contracts; `docs/Architecture_Project_F26.pdf` is the mandatory course contract; `WORKPLAN.md` defines the 4-owner split (`Owner 1 = 01+03`, `Owner 2 = 02+08+09`, `Owner 3 = 04+05+06`, `Owner 4 = 07+10`). Root `AGENTS.md` is now aligned with these decisions.
2. **Clocking & Register File:** Single ungated `rising_edge(clk)` for all CPU state and M10K RAM. **Register File only** writes on `falling_edge(clk)` (first half) and reads combinationally (second half). `R0`–`R7` are all normal read/write GP registers (forward/stall on `R0` like any register).
3. **Reset Policy:** **Asynchronous active-high `rst`** (`process(clk, rst)` with `if rst = '1' then ... elsif rising_edge(clk) then if global_en = '1' then ...`, and `falling_edge(clk)` for RF) across all clocked CPU state so reset always releases `HLT` immediately. M10K RAM array has **no reset** (RAM contents never cleared).
4. **Boot Encoding & `pc_en`:** Shared constants in `rtl/pkg/config_pkg.vhd`: `BOOT_RUN = "00"`, `BOOT_ADDR = "01"`, `BOOT_WAIT_Q = "10"`. `hazard_detection_unit.vhd` is the **sole driver** of `pc_en` (including `drain_consume_w2`, `~hw_active`, `~load_pc_in_pipe`, `~hlt_in_pipe`).
5. **4-Bit `Alu_Op[3:0]` & Flags:** `0101 = PASS_B`, `1101 = PASS_A`, `1001 = SETC` (`PASS_B`/`PASS_A` differ only in bit 3). `SUB`/`CMP` carry is **borrow** (`C = '1'` iff `unsigned(A) < unsigned(B)`); `N = result(31)` (do not claim `N` alone means signed `<` under signed overflow); `SHR` preserves `C`.
6. **SWAP Order:** Master order (`Phase 0: Ra ← old Rb` via `PASS_B`, `SwapHold=1`; `Phase 1: Rb ← old Ra` via `PASS_A`, `SwapHold=0`, `swap_fwd_inhibit` disables only the `EX1/EX2` ALU-to-ALU tap). No `SwapTemp`.
7. **Interrupts (No Nested Interrupts) & Word-2 Cargo During Drain:**
   - **No nested interrupts** are required.
   - `hw_draining` blocks **only new Word-1 admission into `IF/ID`** (`if_take_valid`); it does **not** kill Word-2 Cargo capture (`ID/EX1.Imm ← q`) for an in-flight 2-word instruction in `IF/ID`.
   - An already-fetched or in-progress `SW INT` in `IF/ID` completes both micro-ops cleanly even if `HW_DRAIN` starts (never leaving µop 1's stack push orphaned).
8. **Uniform Named Ports on All 5 Pipeline Registers:** All five pipeline registers (`if_id_reg`, `id_ex1_reg`, `ex1_ex2_reg`, `ex2_mem_reg`, `mem_wb_reg`) use **explicit named `_in`/`_out` ports** (no flat `d_in`/`q` vectors; `ex1_ex2_reg.vhd` converted to named ports and verified in ModelSim).
9. **Assembler Formats & Literals:** `scripts/assemble.py` generates **both** plain 4096-line `.hex` (8 hex digits = one 32-bit word per line, for ModelSim/GHDL `textio`) and `.mif` (for Quartus M10K init). Empty locations default to `00000000` (`NOP`). `IADD`/`LDD`/`STD` sign-extend 16-bit offsets (or accept 32-bit); `LDM`/`SHL`/`SHR` zero-extend 16-bit immediates (or accept 32-bit); branch/jump targets and `.ORG` vectors must lie in `0..4095`.
10. **Folder Structure & Integration Files:** Keep `rtl/` flat per `Folder_Architecture.md` (**no** RTL stage wrappers beyond `memory_stage.vhd` and `processor_top.vhd`). Add 3 focused incremental integration testbenches (`sim/tb/tb_if_id.vhd`, `sim/tb/tb_id_ex1_ex2.vhd`, `sim/tb/tb_ex2_mem_wb.vhd`) before `sim/tb/tb_processor_top.vhd`.
11. **Toolchain & Evidence:** VHDL-93 (`ieee.std_logic_1164`, `ieee.numeric_std`). Local development may use GHDL / ModelSim / Quartus 20.1.1, but the course-required final acceptance gate is **Quartus Prime Lite 16.1.0.196** targeting DE1-SoC `5CSEMA5F31C6` (default settings, non-zero M10K block memory bits, `.sof` generated) unless a TA waiver is recorded. Resource counts and cycle penalties remain estimates until measured on the integrated static build.


## 2026-12-15 — Required dynamic predictor and counter initialization

- **Authority:** User explicitly requested implementation on `member2/youmna` and a decision record. Master section 6.5 governs the behavior; Unit 02 defines the ports. This supersedes earlier project instructions deferring optional predictor implementation. Historical course bonus/ranking provenance is preserved.
- **Scope:** Owner 2 delivers `rtl/fetch/dynamic_predictor.vhd` and `sim/tb_agent2/tb_dynamic_predictor.vhd`. Keep `DYNAMIC_PREDICT_DEFAULT = false`; dynamic behavior is selected by the existing generic. Do not change other owners' RTL or top-level wiring.
- **Initialization:** Choose `01` (Weak Not Taken) from the two previously permitted values, matching Unit 02's `01 -> 10 -> 11` training example. Reset is asynchronous active-high and overrides `global_en`.
- **Behavior:** One global saturating 2-bit counter, trained at rising edges only with `global_en AND ex2_update_en`. EX2 qualifies valid conditional branches; JMP/CALL do not train it. Predict JZ/JN/JC with the high counter bit and JMP/CALL as taken. No BTB, target cache or RAM latency change.
- **Accepted redirect:** Require `id_valid AND fetch_granted AND if_id_en AND NOT flush_id AND NOT hw_draining`. `pred_taken_id` equals the accepted `dyn_id_redirect`; use Word-2 `q[11:0]` through the existing PC mux. Older EX2 training remains independent of younger ID flush/stall/drain.
- **Verification boundary:** Focused tests exercise both generic values, all opcode/admission combinations, counter histories, disabled updates/reset and PC mux priority. Full CPU loop/mispredict recovery, cross-owner wiring and fitted timing remain separate integration gates. Static full-system acceptance precedes dynamic full-system acceptance.

- **Observed focused evidence (2026-12-15):** ModelSim Intel FPGA Edition 2020.1, VHDL-93: 35,369 checks passed, 0 errors/0 warnings, via `vsim -c -do "source {sim/tb_agent2/run_dynamic_predictor.do}"` (use the absolute script path when launching outside the repo). Log: `build/modelsim/dynamic_predictor/transcript.log`. Isolated Quartus Lite 20.1.1 Build 720 analysis/synthesis for 5CSEMA5F31C6: static 0 registers/0 combinational ALUTs, dynamic 2 registers/5 combinational ALUTs; dynamic 0 errors/0 warnings, static 0 errors/20 expected constant-output and unused-input warnings. These estimates are not fit/timing or full-CPU evidence.


## 2026-12-15 — Cross-unit package/naming alignment & dynamic predictor doc sync

- **Scope (`alignment` branch):**
  - Unified all 20 RTL entities across all four owners onto `work.config_pkg` and `work.isa_pkg` subtypes (`word_type`, `addr_type`, `reg_id_type`, `alu_op_type`, `ccr_type`, `ccr_en_type`, `boot_st_type`, `jump_sel_type`, `maddr_sel_type`, `mdata_sel_type`, `int_op_type`, `fwd_sel_type`), shared constants (`BOOT_RUN`, `INT_*`, `FWD_*`, `ALU_*`), and `DYNAMIC_PREDICT_DEFAULT` (`hazard_detection_unit`, `forwarding_unit`, `alu`, `ccr`, `ex1_ex2_reg`, `target_adder`, `branch_unit`, `stack_pointer`, `ex2_mem_reg`). Removed duplicated local encoding constants in Member 3's RTL and updated `sim/tb_agent3/run_agent3.do`.
  - Synchronized `docs/plans/Master_Processor_Architecture.md`, `AGENTS.md`, `WORKPLAN.md`, `Folder_Architecture.md`, `docs/units/02_Fetch_Stage_IF.md`, `docs/units/10_Top_Level_Verification_and_Quartus.md`, and `agent_kit/AGENTS.md` to reflect that `rtl/fetch/dynamic_predictor.vhd` (reset `"01"`) is implemented and unit-verified behind `DYNAMIC_PREDICT_DEFAULT = false`, while full-CPU static integration and Quartus ranking still run first.
