# Adopted Architectural Decisions (All 4 Owners)

**Single Source of Truth:** `docs/plans/Master_Processor_Architecture.md`. Any major architectural or shared-interface change must be recorded in the Master spec first and mirrored here and in root `AGENTS.md` so all four owners stay synchronized.

Recorded and reconciled on the `alignment` branch (2026-12-14) following full architecture audit.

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
