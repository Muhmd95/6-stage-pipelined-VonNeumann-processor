# Unit 10 — Top-Level Integration, Verification & Quartus Synthesis Guide

**Repo files covered:**
- `rtl/top/processor_top.vhd`
- `board/de1soc_top.vhd`
- `sim/tb/tb_processor_top.vhd` & `sim/wave/processor_top.do`
- `quartus/F26_Processor.qpf`, `F26_Processor.qsf`, `F26_Processor.sdc`, `pins.qsf`

**Role:** Complete top-level wiring contract for all 21 RTL sub-entities, DE1-SoC (`5CSEMA5F31C6`) board wrapper rules, ModelSim `.do` waveform specification, incremental verification plan, and Quartus Prime Lite 16.1 submission checklist.

---

## 1. `rtl/top/processor_top.vhd` — Top-Level Core Entity

### Generics

| Generic | Type | Default | Usage |
|---|---|---|---|
| `DYNAMIC_PREDICT` | `boolean` | `false` | `false` = mandatory static build (for Quartus ranking); `true` = 2-bit dynamic bonus build |
| `INIT_FILE` | `string` | `""` | Program image path (`.hex` for ModelSim, `.mif` for Quartus) |

### External Ports

| Port | Dir | Type / Width | Mapping to University Spec (`Architecture_Project_F26.pdf`) |
|---|---|---|---|
| `clk` | in | `std_logic` | `CLK` (single ungated clock) |
| `rst` | in | `std_logic` | `RESET.IN<0>` (active-high) |
| `hwint_in` | in | `std_logic` | `INTR.IN<0>` (non-maskable hardware interrupt) |
| `in_port` | in | `std_logic_vector(31 downto 0)` | `IN.PORT<31:0>` |
| `out_port` | out | `std_logic_vector(31 downto 0)` | `OUT.PORT<31:0>` |
| **Waveform / Debug Outputs** *(exposed for `tb_processor_top.vhd` & `.do`; left unconnected in `de1soc_top.vhd`)* | | | |
| `pc_dbg` | out | `std_logic_vector(31 downto 0)` | `x"00000" & pc_reg.pc_out` (`PC<31:0>`) |
| `sp_dbg` | out | `std_logic_vector(31 downto 0)` | `stack_pointer.sp_out` (`SP<31:0>`) |
| `ccr_dbg` | out | `std_logic_vector(3 downto 0)` | `'0' & ccr.c_out & ccr.n_out & ccr.z_out` (`CCR<3:0>`) |
| `r0_dbg` .. `r7_dbg` | out | `std_logic_vector(31 downto 0)` (×8) | `register_file` `R0`–`R7` |

### Complete Sub-Entity Instantiation & Interconnection Map (21 Entities + Glue Muxes)

| Stage | Sub-Entity | Key Connections |
|---|---|---|
| **IF** | `pc_reg` | `next_pc` (from `pc_mux`), `data_req` (from `memory_stage`) → `pc_out`, `fetch_granted`, `boot_st` |
| **IF** | `pc_mux` | `pc_out`, `pc_en` (HDU), `ram_q(11:0)`, `load_pc_mem_valid`, `ex2_mispredict`, `ex2_target`, `dyn_id_redirect` → `next_pc` |
| **IF** | `if_id_reg` | `ram_q`, `pc_out`, `if_id_en`, `flush_id`, `if_take_valid` → `if_id_instr`, `if_id_pc`, `if_id_v` |
| **IF** | `dynamic_predictor` | `if_id_v`, `if_id_instr(31:26)`, `fetch_granted`, `if_id_en`, `flush_id`, `hw_draining`, `ex2_update_en`, `ex2_branch_taken` → `pred_taken_id`, `dyn_id_redirect` |
| **ID** | `control_unit` | `if_id_v`, `opcode`, `funct`, `int_idx`, `swap_phase`, `int_inject_uop1/2`, `int_op_override` → all EX1/EX2/MEM/WB controls & HDU helpers |
| **ID** | `register_file` | `Ra`, `Rb`, `wb_we`, `mem_wb_rdst`, `wb_data` → `r1_data`, `r2_data`, `r0_dbg..r7_dbg` *(writes on `falling_edge(clk)`)* |
| **ID** | `id_ex1_reg` | Controls, `id_ex1_pc_in` (`pc_out` for HW µop1 else `if_id_pc`), `r1_data`, `r2_data`, `imm_in = ram_q`, `rsrc1/2/rdst`, `pred_taken_id`, `flush_e1`, `bubble_e1` |
| **ID** | `hazard_detection_unit` | `boot_st` (`BOOT_RUN="00"`), `fetch_granted`, ID fields, `pipe_valids`, load/swap/load_pc/hlt status, `ex2_mispredict`, `load_pc_mem_valid`, `hwint_in` → all stalls/flushes/FSM controls (`hw_state_dbg => open` if unused) |
| **ID** | `forwarding_unit` | `id_ex1_rsrc1/2`, `swap_fwd_inhibit`, `EX1/EX2`, `EX2/MEM`, `MEM/WB` valid/WE/MR/rdst → `fwd_a`, `fwd_b` |
| **EX1** | *EX1 glue muxes* | `r1_fwd`, `r2_fwd` (4:1 fwd muxes), `alu_in_b` (`ALUSrcB`), `ex1_result` (`IN_Port` mux), `rdst_eff` (`swap_phase & is_swap` mux) |
| **EX1** | `alu` | `r1_fwd`, `alu_in_b`, `shift_amount = id_ex1_imm(4 downto 0)`, `id_ex1_alu_op` → `alu_result`, `alu_z`, `alu_n`, `alu_c` |
| **EX1** | `ccr` | `ex1_valid = id_ex1_v & ~flush_e1`, `ccr_en`, `alu_z/n/c`, `ex2_clr_z/n/c`, `rti_valid`, `ram_q(31:29)` → `ccr_z`, `ccr_n`, `ccr_c` |
| **EX1** | `ex1_ex2_reg` | Explicit named `_in`/`_out` ports (`DYNAMIC_PREDICT` generic; consistent with all five pipeline registers): controls, `id_ex1_pc`, **`r1_fwd`**, **`r2_fwd`**, `ex1_result`, `int_op`, **`rdst_eff`**, `v`, optional `pred_taken` |
| **EX2** | `target_adder` | `ex1_ex2_r1_fwd`, `ex1_ex2_alu_out`, `ex1_ex2_br_c` → `e2_add_full`, `e2_add_addr` |
| **EX2** | `branch_unit` | `ex1_ex2_v`, `br_c`, `jump_sel`, `ccr_z/n/c`, `pred_taken`, `pc`, `int_op`, `e2_add_addr` → `branch_taken`, `update_en`, `mispredict`, `ex2_target`, `pc_add`, `ex2_clr_z/n/c` |
| **EX2** | `stack_pointer` | `ex1_ex2_v`, `st_op`, `push_call_int` → `sp_out`, `sp_mem_addr` |
| **EX2** | *EX2 glue muxes* | `int_vec_addr`, `ex2_m_address` (`MemAddress_sel`), `ex2_m_data` (`MemData_sel` with `{Z,N,C, 17'b0, pc_add}`) |
| **EX2** | `ex2_mem_reg` | WB (2), MEM response (4: `mem_read`, `out_en`, `load_pc_mem`, `is_rti`), `is_hlt`, `alu_out`, `rdst`, `v` (43 bits) |
| **MEM** | `memory_stage` *(wraps `m10k_wrapper`)* | `boot_st`, `next_pc`, EX2 request signals, `ex2_mem` response signals → `data_req`, `ram_q`, `load_pc_mem_valid`, `rti_valid`, `out_port` |
| **MEM** | `mem_wb_reg` | WB (2), `is_hlt`, `ram_q`, `ex2_mem_alu_out`, `ex2_mem_rdst`, `ex2_mem_v` (71 FFs) |
| **WB** | `writeback_mux` | `mem_wb_v`, `reg_write`, `mem_to_reg`, `is_hlt`, `read_data`, `alu_out` → `wb_data`, `wb_we`, `global_en` |

**Logical pipeline widths:** `45 (IF/ID) + 147 (ID/EX1) + 131 (EX1/EX2) + 43 (EX2/MEM) + 71 (MEM/WB) = 437 bits` static; 439 dynamic. Fitted totals include other state, pruning and duplication. **Architecture rule:** do **not** add RTL stage wrappers beyond `memory_stage.vhd` and `processor_top.vhd`.

---

## 2. `board/de1soc_top.vhd` — DE1-SoC (`5CSEMA5F31C6`) Wrapper

- For **Quartus ranking compilation**, use `de1soc_top` targeting **Cyclone V `5CSEMA5F31C6`**. Defaults are `DYNAMIC_PREDICT_DEFAULT` (`false`) and `INIT_FILE="program.mif"`. The board passes both generics to `processor_top`. In ModelSim override `INIT_FILE` with a plain word image, e.g. `-gINIT_FILE=work/boot.hex`.
- **Important:** Do **not** route all `r0_dbg..r7_dbg`, `pc_dbg`, `sp_dbg` (324 bits!) to physical FPGA pins in Quartus (that exceeds device I/O pins and blocks `.sof` generation!). Leave debug outputs `open` in `de1soc_top.vhd` or wrap them in a simulation-only top/wrapper; Quartus still keeps all architectural registers because `out_port` depends on them!

---

## 3. ModelSim Waveform (`sim/wave/processor_top.do`) & Test Plan

### Mandatory Clean Waveform Signal List (University PDF p.4)

Show **ONLY** the main signals cleanly in `processor_top.do`:
1. `clk`, `rst` (`RESET.IN`), `hwint_in` (`INTR.IN`)
2. `pc_dbg` (hex), `sp_dbg` (hex), `ccr_dbg` (binary: `[2]=C, [1]=N, [0]=Z`)
3. `r0_dbg`, `r1_dbg`, `r2_dbg`, `r3_dbg`, `r4_dbg`, `r5_dbg`, `r6_dbg`, `r7_dbg` (hex)
4. `in_port` (hex), `out_port` (hex)

### Incremental Boundary Integration Testbenches (Before Full `tb_processor_top.vhd`)

| Testbench | Owner (Reviewers) | Focused Boundary Checks |
|---|---|---|
| `sim/tb/tb_if_id.vhd` | Member 2 (1, 3) | `pc_reg` + `pc_mux` + `m10k_wrapper` + `if_id_reg` + `hdu`: `M[0]` boot (`BOOT_RUN="00"`), sequential fetch, Word-2 capture, EX2/IF port collision, `HW_DRAIN` preserving outstanding Word 2 |
| `sim/tb/tb_id_ex1_ex2.vhd` | Member 3 (1, 4) | `control_unit` + `register_file` + `forwarding_unit` + `alu` + `ccr` + named-port `ex1_ex2_reg`: actual forwarded data values (incl. `R0`), `SWAP` after `ADD`/`POP`, forwarded store data, flushed EX1 flag kill |
| `sim/tb/tb_ex2_mem_wb.vhd` | Member 4 (2) | `target_adder` + `branch_unit` + `stack_pointer` + `ex2_mem_reg` + `memory_stage` + `mem_wb_reg` + `writeback_mux`: SP pre/post, back-to-back RAM ops, `CALL` push+redirect, `RET`/`RTI`, `HLT` drain + reset wake |

### Whole-CPU Program Suite (`sim/tb/tb_processor_top.vhd`)

| Stage | Test Program (`sim/programs/asm/`) | What It Proves |
|---|---|---|
| **1** | `01_boot_and_one_op.asm` | Reset `PC ← M[0]`, `NOP`, `SETC`, `NOT`, `INC`, `IN`, `OUT`, `HLT` (verify `R0` writes & `HLT` drains older ops + reset wakes `HLT`) |
| **2** | `02_two_op_and_imm.asm` | `MOV`, `ADD`, `SUB`, `CMP`, `AND`, `LDM`, `IADD`, `SHL`, `SHR` (all 2-word captures & Z/N/C flags) |
| **3** | `03_forwarding_and_mem.asm` | All 3 forwarding taps (incl. `R0`), `LDD`/`STD` (signed offsets, store-data forwarding), `PUSH`/`POP`, load-use stalls, store→load same address, EX2/IF structural collisions |
| **4** | `04_branch_call_ret.asm` | `JZ`/`JN`/`JC` (taken clears tested flag; not-taken preserves flag), `JMP`, `CALL` (`PC+2`), `RET`, wrong-path side-effect suppression |
| **5** | `05_swap_hazards.asm` | `SWAP R1,R2`, `ADD R1; ADD R2; SWAP R1,R2`, `POP R1; SWAP R1,R2`, `SWAP R1,R1`, `SWAP R0,R7` |
| **6** | `06_interrupts_rti.asm` | `INT 0`, `INT 1`, `RTI` (restores PC & `{Z,N,C}`), `HWINT_IN` during 2-word op / taken branch / `RET` / `SW INT` boundary (no nested interrupts), speculative `INT` flushed by branch, `HWINT_IN` ignored during `HLT` |
| **7** | `07_dynamic_predictor.asm` | Dynamic build (`dynamic_predictor.vhd` implemented; run after static suite passes): run all tests + loop test with **`DYNAMIC_PREDICT = false`** and **`DYNAMIC_PREDICT = true`** |

---

## 4. Quartus Prime Lite 16.1 Submission Checklist

- [ ] Quartus version **16.1 (16.1.0.196)**, device **`5CSEMA5F31C6`**, **default compiler settings**.
- [ ] Full compilation succeeds and generates **`.sof` programming file**.
- [ ] **Flow Summary** (`DYNAMIC_PREDICT = false`):
  - `Total block memory bits` = **`131,072`** (non-zero M10K confirmed!).
  - Zero inferred latch warnings in Synthesis report.
  - Screenshot saved for static build (and dynamic build if different).
- [ ] Phase 2 Report includes: (1) design changes since Phase 1 with justifications (`rising-edge` M10K + `next_pc`/`EX2` bypass, 4-bit `Alu_Op`, 1-FF `SWAP` + `swap_fwd_inhibit`, `R0` GP, `HLT` in WB, `CALL` `PC+2`, 32-bit Word 2), and (2) pipeline hazards & measured penalties.

### Optimization checkpoint (2026-12-18; `optimization` from `2eba0d5`)

The default static fit is **542 ALMs, 515 registers**; dynamic is **562 ALMs, 526 registers**. Both use two DSP blocks and four RF MLABs. The shared 4096 × 32 RAM still uses 16 M10Ks (131,072 bits). Static and dynamic RTL regressions passed. See the [optimization report](../08_Implementation/optimization_report.md) for timing, per-change results and verification limits.

### Optimization checkpoint (2026-12-16; `optimization` from `1cb672b`)

The [optimization report](../08_Implementation/optimization_report.md) records the default static fit (642 ALMs, 742 registers), dynamic fit (658 ALMs, 742 registers), timing, regression and rejected experiments. The earlier integration checkpoint below is the comparison baseline.

### Member 4 integration checkpoint (2026-12-16; local `member4/ex2-integration`)

`rtl/top/processor_top.vhd` connects all 19 existing sub-entities plus the RAM wrapper inside `memory_stage` (one shared port). EX2 drives the RAM request before edge E; `EX2/MEM` carries controls for the response consumed at E+1. The HDU alone drives `pc_en`; Word-2 Cargo is not blocked by `hw_draining`. Debug outputs and `sim/wave/processor_top.do` expose the required architectural signals.

Reproduce the regression from the repository root with Python 3 and ModelSim (`vlib`, `vcom`, `vsim`) on PATH:

```text
python3 scripts/test_assemble.py
python3 -B scripts/run_modelsim.py
```

The runner prints a fresh scratch directory containing the library, images and transcripts. It uses the QSF source order, compiles all benches with `vcom -93`, then runs static before dynamic. From that directory, rerun a CPU bench with e.g. `vsim -c -gDYNAMIC_PREDICT=true work.tb_processor_control -do "run 4 us; quit -force"`. All CPU and boundary benches use the same override. Unit benches without a mode generic are mode-independent or exercise both configurations internally.

Observed on ModelSim Intel FPGA Edition 2020.1: **54 VHDL files, 0 compiler errors/warnings**, 85 assembler checks, eight assembled programs. Per mode, 18 focused, three boundary and eight CPU benches passed with zero errors/warnings. `tb_processor_hwint` checks normal service and the admitted-HLT priority from Master §6.2. `tb_processor_predictor` distinguishes cold and trained fetches and checks recovery to `0x016` on loop exit.

The board runs four valid HEX images per mode (including packed RTI and legal redirects at the RAM boundary), checking OUT and halt. Fifteen negative cases per mode require exactly one matching address assertion and zero warnings. The full-stack case forces SP to zero to avoid overwriting the executing program. These cases are directed, not exhaustive. The waveform script was previously loaded in batch mode; GUI inspection remains unverified.

**Static fit, Quartus Prime Lite 20.1.1 Build 720:** In a scratch copy of `quartus/` with sibling `board/` and `rtl/`, run `quartus_map`, `quartus_fit`, `quartus_sta`, then `quartus_asm`, each with `F26_Processor -c F26_Processor`. On `5CSEMA5F31C6` these completed with **0 errors, 10 warnings** and generated `F26_Processor.sof`. Flow Summary: **729 ALMs, 734 registers, 131,072 block memory bits** (16 M10Ks, one logically arbitrated CPU port). TimeQuest `get_register_info -is_latch` found zero latches. Worst analyzed setup/hold slack: **4.981/0.128 ns**. All 67 pins lack exact assignments; external timing, physical operation and the required Quartus Lite 16.1.0.196 gate remain unverified.

---

## 5. Approved 4-Member Team Split (WORKPLAN.md)

Assignment authority: `../../WORKPLAN.md`. This table summarizes its ownership boundaries; it does not change the architecture.

| Member | Assigned Units & Deliverables |
|---|---|
| **Member 1** | Units **01 + 03**: shared packages, ISA, `scripts/assemble.py`, decoder, register file and `id_ex1_reg`; corresponding unit briefs and focused tests. |
| **Member 2** | Units **02 + 08 + 09**: fetch, boot, dynamic predictor (`dynamic_predictor.vhd`, implemented behind `DYNAMIC_PREDICT_DEFAULT = false`), single-port RAM and arbitration, MEM, `mem_wb_reg`, write-back and HLT; corresponding unit briefs and focused tests. |
| **Member 3** | Units **04 + 05 + 06**: hazard/interrupt/SWAP control, forwarding, ALU, CCR and `ex1_ex2_reg`; corresponding unit briefs and focused tests. |
| **Member 4** | Units **07 + 10**: EX2 address/branch/stack units and `ex2_mem_reg`, `processor_top`, shared glue, `de1soc_top`, whole-CPU integration tests and waveforms; corresponding unit briefs and focused EX2 tests. |

Each member supplies focused tests for their units. Member 4 alone edits shared top-level wiring and whole-CPU integration tests, coordinates approved shared-interface/master updates, and runs integrated static regression after each merge. Quartus is a shared final gate for all four members. No two owners edit the same file concurrently.
