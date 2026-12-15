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
| **EX1** | `alu` | `r1_fwd`, `alu_in_b`, `id_ex1_alu_op` → `alu_result`, `alu_z`, `alu_n`, `alu_c` |
| **EX1** | `ccr` | `ex1_valid = id_ex1_v & ~flush_e1`, `ccr_en`, `alu_z/n/c`, `ex2_clr_z/n/c`, `rti_valid`, `ram_q(31:29)` → `ccr_z`, `ccr_n`, `ccr_c` |
| **EX1** | `ex1_ex2_reg` | Explicit named `_in`/`_out` ports (`DYNAMIC_PREDICT` generic; consistent with all five pipeline registers): controls, `id_ex1_pc`, **`r1_fwd`**, **`r2_fwd`**, `ex1_result`, `int_op`, **`rdst_eff`**, `v`, optional `pred_taken` |
| **EX2** | `target_adder` | `ex1_ex2_r1_fwd`, `ex1_ex2_alu_out`, `ex1_ex2_br_c` → `e2_add_full`, `e2_add_addr` |
| **EX2** | `branch_unit` | `ex1_ex2_v`, `br_c`, `jump_sel`, `ccr_z/n/c`, `pred_taken`, `pc`, `int_op`, `e2_add_addr` → `branch_taken`, `update_en`, `mispredict`, `ex2_target`, `pc_add`, `ex2_clr_z/n/c` |
| **EX2** | `stack_pointer` | `ex1_ex2_v`, `st_op`, `push_call_int` → `sp_out`, `sp_mem_addr` |
| **EX2** | *EX2 glue muxes* | `int_vec_addr`, `ex2_m_address` (`MemAddress_sel`), `ex2_m_data` (`MemData_sel` with `{Z,N,C, 17'b0, pc_add}`) |
| **EX2** | `ex2_mem_reg` | WB (2), MEM response (5: `mem_read`, `out_en`, `load_pc_mem`, `is_ret`, `is_rti`), `is_hlt`, `alu_out`, `rdst`, `v` (44 FFs) |
| **MEM** | `memory_stage` *(wraps `m10k_wrapper`)* | `boot_st`, `next_pc`, EX2 request signals, `ex2_mem` response signals → `data_req`, `ram_q`, `load_pc_mem_valid`, `rti_valid`, `out_port` |
| **MEM** | `mem_wb_reg` | WB (2), `is_hlt`, `ram_q`, `ex2_mem_alu_out`, `ex2_mem_rdst`, `ex2_mem_v` (71 FFs) |
| **WB** | `writeback_mux` | `mem_wb_v`, `reg_write`, `mem_to_reg`, `is_hlt`, `read_data`, `alu_out` → `wb_data`, `wb_we`, `global_en` |

**Estimated static pipeline register FFs (unmeasured until Quartus fit):** `45 (IF/ID) + 149 (ID/EX1) + 133 (EX1/EX2) + 44 (EX2/MEM) + 71 (MEM/WB) = 442 FFs` (+ RF/PC/SP/CCR/OUT/HDU; report actual fitted totals from Quartus Flow Summary). **Architecture rule:** do **not** add RTL stage wrappers beyond `memory_stage.vhd` and `processor_top.vhd`.

---

## 2. `board/de1soc_top.vhd` — DE1-SoC (`5CSEMA5F31C6`) Wrapper

- For **Quartus ranking compilation**, set `processor_top` (or a minimal `de1soc_top` binding `clk`, `rst`, `hwint_in`, `in_port`, `out_port` to DE1-SoC pins / virtual pins) as Top-Level Entity targeting **Cyclone V `5CSEMA5F31C6`**.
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

### Member 4 integration checkpoint (2026-12-15; local `member4/ex2-integration`)

`rtl/top/processor_top.vhd` connects all 19 existing sub-entities plus the RAM wrapper inside `memory_stage` (one shared port). EX2 drives the RAM request before edge E; `EX2/MEM` carries controls for the response consumed at E+1. The HDU alone drives `pc_en`; Word-2 Cargo is not blocked by `hw_draining`. Debug outputs and `sim/wave/processor_top.do` expose the required architectural signals.

Reproduce the focused whole-CPU programs from the repository root:

```text
python3 scripts/assemble.py sim/programs/asm/01_boot_and_one_op.asm --hex work/boot.hex --mif work/boot.mif
python3 scripts/assemble.py sim/programs/asm/02_two_op_and_imm.asm --hex work/alu.hex --mif work/alu.mif
python3 scripts/assemble.py sim/programs/asm/03_forwarding_and_mem.asm --hex work/memory.hex --mif work/memory.mif
python3 scripts/assemble.py sim/programs/asm/04_branch_call_ret.asm --hex work/branches.hex --mif work/branches.mif
python3 scripts/assemble.py sim/programs/asm/06_interrupts_rti.asm --hex work/control.hex --mif work/control.mif
python3 scripts/assemble.py sim/programs/asm/06_hw_interrupt.asm --hex work/hwint.hex --mif work/hwint.mif
python3 scripts/assemble.py sim/programs/asm/01_boot_and_one_op.asm --hex work/boot.hex --mif quartus/program.mif
python3 scripts/test_assemble.py
vlib work
vcom -93 rtl/pkg/config_pkg.vhd rtl/pkg/isa_pkg.vhd
Get-ChildItem rtl -Recurse -Filter *.vhd | Where-Object { $_.FullName -notmatch '\\pkg\\|\\top\\' } | Sort-Object FullName | ForEach-Object { vcom -93 $_.FullName }
vcom -93 rtl/top/processor_top.vhd
vcom -93 board/de1soc_top.vhd sim/tb/tb_ex2_units.vhd sim/tb/tb_processor_top.vhd sim/tb/tb_processor_alu.vhd sim/tb/tb_processor_memory.vhd sim/tb/tb_processor_branches.vhd sim/tb/tb_processor_control.vhd sim/tb/tb_processor_hwint.vhd
vsim -c -do "run 4000 ns; quit -f" work.tb_processor_top
vsim -c -do "run 4000 ns; quit -f" work.tb_processor_alu
vsim -c -do "run 4000 ns; quit -f" work.tb_processor_memory
vsim -c -do "run 4000 ns; quit -f" work.tb_processor_branches
vsim -c -do "run 4000 ns; quit -f" work.tb_processor_control
vsim -c -do "run 4000 ns; quit -f" work.tb_processor_hwint
vsim -c -gTEST_DYNAMIC=true -do "run 4000 ns; quit -f" work.tb_processor_control
```

Assemble with Python in WSL (or an equivalent installed Python), then run the `vlib`/`vcom`/`vsim` lines in Windows PowerShell with ModelSim on `PATH`; abort on a nonzero command exit. Generated `work/` files are ignored. A final `PASS` assertion is required for each test.

Observed on ModelSim Intel FPGA Edition 2020.1 (`vcom -93`): all source/testbench compilations had **0 errors / 0 compiler warnings**. Static `tb_ex2_units`, `tb_processor_top` (reset/HLT), `tb_processor_alu` (ALU and JC), `tb_processor_memory` (R0, forwarding, RAM, stack, SWAP, JN, IN/OUT), `tb_processor_branches` (NOP/JZ/JMP), `tb_processor_control` (CALL/RET, both SW INT vectors/RTI) and `tb_processor_hwint` (drain/RTI) all printed `PASS`; the dynamic-generic control run also printed `PASS`. The set exercises each of the 29 decoded forms in at least one directed program; it does **not** exhaust hazard permutations or adversarial interrupt timing. Assembler regression: 74 checks passed. Each whole-CPU run emitted five time-zero `NUMERIC_STD.TO_INTEGER` metavalue warnings before asynchronous reset settled; investigate these before signing off a warning-clean regression. The three prescribed boundary testbenches are not yet in place. The clean waveform script was loaded in batch mode without signal-path errors but has not yet been checked visually in the GUI. Physical board pins/reset conditioning are unassigned.

**20.1-only physical build evidence:** `cd quartus` then `C:\intelFPGA_lite\20.1\quartus\bin64\quartus_sh.exe --flow compile F26_Processor` completed on 2026-12-15 (Quartus Prime Lite 20.1.1 Build 720, device `5CSEMA5F31C6`, static top `de1soc_top`): **0 errors, 10 warnings**; `quartus/F26_Processor.flow.rpt` reports **729 ALMs, 734 registers, 131,072 block memory bits**. `quartus/F26_Processor.sof` was generated locally (ignored; regenerate from sources). The fitter reported **67/67 pins without exact locations**; STA reported the design **not fully constrained** for setup or hold, despite reported worst setup slack **4.981 ns** and hold slack **0.128 ns** over its analyzed corners. RAM was inferred as an M10K `altsyncram` in internal dual-port mode, with the RTL exposing **one logically arbitrated address/data port**; do not equate primitive mode with a second architectural CPU memory port. The logical board wrapper has no physical pin/conditioning contract; no hardware operation is claimed. **Required Quartus Lite 16.1.0.196 gate is still unverified** and these 20.1 figures cannot replace it.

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
