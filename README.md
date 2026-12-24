# 6-Stage Pipelined Von-Neumann Processor (VHDL)

![VHDL-93](https://img.shields.io/badge/HDL-VHDL--93-blue)
![Target FPGA](https://img.shields.io/badge/FPGA-Cyclone%20V%20DE1--SoC%20(5CSEMA5F31C6)-informational)
![Quartus](https://img.shields.io/badge/Quartus%20Prime%20Lite-16.1-lightgrey)
![Utilization](https://img.shields.io/badge/Fit-644%20ALMs%20%2F%2016%20M10K%20Blocks-success)

A 32-bit RISC processor targeting the Intel/Altera DE1-SoC (`5CSEMA5F31C6`) FPGA, featuring a unified single-port `4K x 32` M10K RAM with dual combinational bypass, a 29-instruction ISA, full hazard and forwarding control, hardware/software interrupts, and optional 2-bit dynamic branch prediction.

## Table of Contents

- [Key Highlights](#key-highlights)
- [Architecture Overview](#architecture-overview)
- [Finite State Machines (FSMs)](#finite-state-machines-fsms)
- [Instruction Set Architecture (ISA)](#instruction-set-architecture-isa)
- [Hazard Detection, Forwarding & Branch Prediction](#hazard-detection-forwarding--branch-prediction)
- [FPGA Synthesis & Optimization Results](#fpga-synthesis--optimization-results)
- [Verification & Test Results](#verification--test-results)
- [Getting Started](#getting-started)
- [Project Structure](#project-structure)
- [Documentation](#documentation)

---

## Key Highlights

- **6-Stage Pipeline:** `IF -> ID -> EX1 -> EX2 -> MEM -> WB` connected by 5 uniform named-port pipeline registers (`if_id_reg`, `id_ex1_reg`, `ex1_ex2_reg`, `ex2_mem_reg`, `mem_wb_reg`).
- **Unified Single-Port Von-Neumann RAM:** One synchronous `4096 x 32` (131,072-bit) M10K RAM with dual combinational bypass (`next_pc -> RAM` in IF, `ex2_m_address/data -> RAM` in EX2; data accesses take priority over instruction fetches).
- **Clocking & Reset:** Single ungated `rising_edge(clk)` for all pipeline registers, `PC`, `SP`, `CCR`, HDU/FSMs, and M10K RAM. The Register File alone uses a half-cycle split (writes on `falling_edge(clk)`, combinational reads). Asynchronous active-high `rst` wakes a halted (`HLT`) CPU immediately while leaving the M10K RAM array untouched.
- **Architectural State:** 8 writable 32-bit general-purpose registers (`R0`–`R7`; `R0` is **not** hardwired to zero), 12-bit internal `PC` (zero-extended to 32 bits externally), 32-bit `SP` (resets to `0x00000FFF`), and 3-bit active `CCR` `{Z, N, C}` (exposed on `ccr_dbg[2:0]` as `{C, N, Z}`).
- **29-Instruction ISA & Two-Pass Assembler:** 18 single-word and 11 two-word instructions (with full 32-bit immediate/offset/target payload), supported by [`scripts/assemble.py`](scripts/assemble.py) outputting both 4096-line `.hex` (simulation) and `.mif` (Quartus M10K initialization).
- **Static & Dynamic Branch Prediction:** Zero-overhead static not-taken prediction by default (`DYNAMIC_PREDICT = false`) with an optional 2-bit global saturating branch predictor (`DYNAMIC_PREDICT = true`).

---

## Architecture Overview

![6-Stage Processor Datapath & FSM Schematic](Schema/schema.drawio.svg)

> Editable draw.io source: [`Schema/schema.drawio.xml`](Schema/schema.drawio.xml) | Top-level Quartus RTL Viewer PDFs: [`de1soc_top`](Schema/rtl_viewer/de1soc_top_static_14bd6b92_quartus_rtl.pdf), [`processor_top`](Schema/rtl_viewer/processor_top_static_14bd6b92_quartus_rtl.pdf)

<details>
<summary>Expand all 23 Quartus Prime RTL Viewer schematic exports (<code>Schema/rtl_viewer/</code>)</summary>

| Group | Entity / Variant | Quartus RTL Viewer PDF |
|---|---|---|
| **Top-Level** | `de1soc_top` (static) | [`de1soc_top_static_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/de1soc_top_static_14bd6b92_quartus_rtl.pdf) |
| **Top-Level** | `processor_top` (static) | [`processor_top_static_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/processor_top_static_14bd6b92_quartus_rtl.pdf) |
| **IF** | `pc_reg` | [`pc_reg_static_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/pc_reg_static_14bd6b92_quartus_rtl.pdf) |
| **IF** | `pc_mux` | [`pc_mux_static_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/pc_mux_static_14bd6b92_quartus_rtl.pdf) |
| **IF** | `if_id_reg` | [`if_id_reg_static_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/if_id_reg_static_14bd6b92_quartus_rtl.pdf) |
| **IF** | `dynamic_predictor` (static / disabled) | [`dynamic_predictor_static_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/dynamic_predictor_static_14bd6b92_quartus_rtl.pdf) |
| **IF** | `dynamic_predictor` (enabled) | [`dynamic_predictor_enabled_dynamic_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/dynamic_predictor_enabled_dynamic_14bd6b92_quartus_rtl.pdf) |
| **ID** | `control_unit` | [`control_unit_static_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/control_unit_static_14bd6b92_quartus_rtl.pdf) |
| **ID** | `register_file` | [`register_file_static_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/register_file_static_14bd6b92_quartus_rtl.pdf) |
| **ID** | `hazard_detection_unit` | [`hazard_detection_unit_static_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/hazard_detection_unit_static_14bd6b92_quartus_rtl.pdf) |
| **ID** | `id_ex1_reg` | [`id_ex1_reg_static_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/id_ex1_reg_static_14bd6b92_quartus_rtl.pdf) |
| **EX1** | `forwarding_unit` | [`forwarding_unit_static_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/forwarding_unit_static_14bd6b92_quartus_rtl.pdf) |
| **EX1** | `alu` | [`alu_static_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/alu_static_14bd6b92_quartus_rtl.pdf) |
| **EX1** | `ccr` | [`ccr_static_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/ccr_static_14bd6b92_quartus_rtl.pdf) |
| **EX1** | `ex1_ex2_reg` | [`ex1_ex2_reg_static_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/ex1_ex2_reg_static_14bd6b92_quartus_rtl.pdf) |
| **EX2** | `target_adder` | [`target_adder_static_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/target_adder_static_14bd6b92_quartus_rtl.pdf) |
| **EX2** | `branch_unit` | [`branch_unit_static_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/branch_unit_static_14bd6b92_quartus_rtl.pdf) |
| **EX2** | `stack_pointer` | [`stack_pointer_static_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/stack_pointer_static_14bd6b92_quartus_rtl.pdf) |
| **EX2** | `ex2_mem_reg` | [`ex2_mem_reg_static_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/ex2_mem_reg_static_14bd6b92_quartus_rtl.pdf) |
| **MEM** | `m10k_wrapper` | [`m10k_wrapper_static_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/m10k_wrapper_static_14bd6b92_quartus_rtl.pdf) |
| **MEM** | `memory_stage` | [`memory_stage_static_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/memory_stage_static_14bd6b92_quartus_rtl.pdf) |
| **MEM** | `mem_wb_reg` | [`mem_wb_reg_static_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/mem_wb_reg_static_14bd6b92_quartus_rtl.pdf) |
| **WB** | `writeback_mux` | [`writeback_mux_static_14bd6b92_quartus_rtl.pdf`](Schema/rtl_viewer/writeback_mux_static_14bd6b92_quartus_rtl.pdf) |

</details>

### Pipeline Stages

| Stage | Responsibilities | Key RTL Entities |
|---|---|---|
| **IF** (Instruction Fetch) | Boot sequencing (`M[0]`), next-PC selection, M10K fetch request (`next_pc -> RAM`), optional 2-bit dynamic predictor lookup | [`pc_reg.vhd`](rtl/fetch/pc_reg.vhd), [`pc_mux.vhd`](rtl/fetch/pc_mux.vhd), [`dynamic_predictor.vhd`](rtl/fetch/dynamic_predictor.vhd), [`if_id_reg.vhd`](rtl/fetch/if_id_reg.vhd) |
| **ID** (Instruction Decode) | Control decode, 2-word payload capture (`ID/EX1.Imm <- q`), Register File read, hazard detection, `SWAP` & interrupt FSMs | [`control_unit.vhd`](rtl/decode/control_unit.vhd), [`register_file.vhd`](rtl/decode/register_file.vhd), [`hazard_detection_unit.vhd`](rtl/decode/hazard_detection_unit.vhd), [`id_ex1_reg.vhd`](rtl/decode/id_ex1_reg.vhd) |
| **EX1** (Execute 1) | 3-tap operand forwarding, 32-bit ALU operations, `IN` port muxing, `CCR` flag updates and `RTI` flag restoration | [`forwarding_unit.vhd`](rtl/decode/forwarding_unit.vhd), [`alu.vhd`](rtl/execute1/alu.vhd), [`ccr.vhd`](rtl/execute1/ccr.vhd), [`ex1_ex2_reg.vhd`](rtl/execute1/ex1_ex2_reg.vhd) |
| **EX2** (Execute 2 / Mem Req) | Effective address & branch target addition, branch evaluation & mispredict detection, `SP` +/-1 management, combinational M10K request (`data_req`) | [`target_adder.vhd`](rtl/execute2/target_adder.vhd), [`branch_unit.vhd`](rtl/execute2/branch_unit.vhd), [`stack_pointer.vhd`](rtl/execute2/stack_pointer.vhd), [`ex2_mem_reg.vhd`](rtl/execute2/ex2_mem_reg.vhd) |
| **MEM** (Memory Response) | Single-port M10K wrapper & combinational arbiter, `LOAD_PC_MEM` (`RET`/`RTI`/`INT`) response routing, `OUT_Reg` capture | [`m10k_wrapper.vhd`](rtl/memory/m10k_wrapper.vhd), [`memory_stage.vhd`](rtl/memory/memory_stage.vhd), [`mem_wb_reg.vhd`](rtl/memory/mem_wb_reg.vhd) |
| **WB** (Writeback & Halt) | Writeback mux (`Alu_out` vs. `Read_data`), Register File writeback (falling edge), `HLT` commit (`Global_EN` freeze) | [`writeback_mux.vhd`](rtl/writeback/writeback_mux.vhd), [`processor_top.vhd`](rtl/top/processor_top.vhd) |

### Pipeline Registers

| Register | Static Width | Field Breakdown |
|---|---:|---|
| `IF/ID` | **45 bits** | `Instruction` (32), `PC` (12), `V` (1) |
| `ID/EX1` | **147 bits** | `WB` (2), `MEM` (5), `EX2` (9), `EX1` (10), `is_HLT` (1), `PC` (12), `R1` (32), `R2` (32), `Imm` (32), `Rsrc1` (3), `Rsrc2` (3), `Rdst` (3), `INT_op` (2), `V` (1) *(+1 `pred_taken` when `DYNAMIC_PREDICT = true`)* |
| `EX1/EX2` | **131 bits** | `WB` (2), `MEM` (5), `EX2` (9), `is_HLT` (1), `PC` (12), `R1_fwd` (32), `R2_fwd` (32), `Alu_out` (32), `INT_op` (2), `Rdst` (3), `V` (1) *(+1 `pred_taken` when `DYNAMIC_PREDICT = true`)* |
| `EX2/MEM` | **43 bits** | `WB` (2), `MEM_resp` (4), `is_HLT` (1), `Alu_out` (32), `Rdst` (3), `V` (1) |
| `MEM/WB` | **71 bits** | `WB` (2), `is_HLT` (1), `Read_data` (32), `Alu_out` (32), `Rdst` (3), `V` (1) |

### Memory Map & Interrupt Stack Word

| Address | Vector / Purpose |
|---|---|
| `M[0]` (`0x000`) | Reset boot entry PC |
| `M[1]` (`0x001`) | Hardware interrupt (`HWINT`) handler vector |
| `M[2]` (`0x002`) | Software `INT 0` handler vector |
| `M[3]` (`0x003`) | Software `INT 1` handler vector |
| `0x000`–`0xFFF` | Unified `4096 x 32` instruction/data space (`SP` resets to `0x00000FFF`, growing downward) |

Interrupt stack word format pushed onto the stack on `HWINT` or `INT 0/1`:

```text
 31  30  29   28                 12   11                  0
+---+---+---+-----------------------+-----------------------+
| Z | N | C |       17'b0           |     PC_save[11:0]     |
+---+---+---+-----------------------+-----------------------+
```

> [!IMPORTANT]
> **M10K Timing & Writable `R0`:** The M10K RAM samples its combinational address, write data, and write enable on rising edge **E**, and presents `q = M[addr]` across **E .. E+1** for consumers to latch on rising edge **E+1**. Because `EX2/MEM` never replays `MemRead` to RAM, data accesses never stall. Additionally, `R0` is a fully writable general-purpose register with no zero-suppression in the Register File, forwarding unit, or HDU.

---

## Finite State Machines (FSMs)

### 1. Interrupt Control FSM (`hazard_detection_unit.vhd`)

Handles asynchronous external hardware interrupts (`HWINT`) via a 5-state drain-and-vector sequence, and synchronous software interrupts (`INT 0/1`) via a 1-FF two-micro-op sequence (`sw_int_step_q`).

```mermaid
stateDiagram-v2
    [*] --> HW_IDLE
    HW_IDLE: "HW_IDLE (000)"
    HW_DRAIN: "HW_DRAIN (001) - block new Word-1 fetch"
    HW_PUSH: "HW_PUSH (010) - push {Z,N,C,PC_save}"
    HW_LOAD: "HW_LOAD (011) - read M[1]"
    HW_WAIT_MEM: "HW_WAIT_MEM (100) - wait load_pc_mem_valid"

    HW_IDLE --> HW_DRAIN: "intr_pending & BOOT_RUN & !hlt_in_pipe"
    HW_DRAIN --> HW_PUSH: "all_pipe_empty"
    HW_PUSH --> HW_LOAD: "1 cycle"
    HW_LOAD --> HW_WAIT_MEM: "1 cycle"
    HW_WAIT_MEM --> HW_IDLE: "load_pc_mem_valid"
```

- `hw_draining` blocks **only** new Word-1 admission into `IF/ID`; it never cancels Word-2 payload capture (`ID/EX1.Imm <- q`) for an already-fetched 2-word instruction, nor aborts an already-started `SW INT`.
- For `SW INT 0/1`, `sw_int_step_q` skips draining: step `0` holds `IF/ID` and pushes `{Z, N, C, PC+1}` onto the stack, then step `1` reads `M[2 + idx]` into `PC` under `LOAD_PC_MEM` protection.

### 2. `SWAP` 2-Phase FSM (`hazard_detection_unit.vhd`)

Executes `SWAP Ra, Rb` without a temporary register using a 1-FF `swap_phase` FSM:

```mermaid
stateDiagram-v2
    [*] --> PHASE_0
    PHASE_0: "Phase 0 (swap_phase=0) - SwapHold=1, Alu_Op=0101 (PASS_B), Ra <- old Rb"
    PHASE_1: "Phase 1 (swap_phase=1) - SwapHold=0, Alu_Op=1101 (PASS_A), Rb <- old Ra"

    PHASE_0 --> PHASE_1: "valid SWAP in ID (not stalled)"
    PHASE_1 --> PHASE_0: "next cycle (or rst / FlushID / ex2_mispredict)"
```

- During Phase 1, `swap_fwd_inhibit` disables **only** the `EX1/EX2` (ALU-to-ALU) forwarding tap so Phase 1 reads `old Ra` from `ID/EX1` (or older `EX2/MEM` / `MEM/WB` taps) rather than the Phase 0 `Ra` result.

### 3. 2-Bit Global Dynamic Branch Predictor FSM (`dynamic_predictor.vhd`)

Active only when `DYNAMIC_PREDICT = true` (synthesizes to 0 ALMs / 0 FFs when `false`).

```mermaid
stateDiagram-v2
    [*] --> WEAK_NT
    STRONG_NT: "Strong NT (00) - pred = 0"
    WEAK_NT: "Weak NT (01) - pred = 0 [Reset]"
    WEAK_T: "Weak T (10) - pred = 1"
    STRONG_T: "Strong T (11) - pred = 1"

    STRONG_NT --> WEAK_NT: "Taken"
    WEAK_NT --> WEAK_T: "Taken"
    WEAK_NT --> STRONG_NT: "Not Taken"
    WEAK_T --> STRONG_T: "Taken"
    WEAK_T --> WEAK_NT: "Not Taken"
    STRONG_T --> WEAK_T: "Not Taken"
```

- Trained in EX2 **only** on valid conditional branches (`JZ`, `JN`, `JC`). Unconditional `JMP` and `CALL` always predict taken in ID directly from Word-2 `q[11:0]` without needing a BTB.

### 4. Reset & Boot Sequencer FSM (`pc_reg.vhd`)

```mermaid
stateDiagram-v2
    [*] --> BOOT_ADDR
    BOOT_ADDR: "BOOT_ADDR (01) - drive next_pc = 0 to read M[0]"
    BOOT_WAIT_Q: "BOOT_WAIT_Q (10) - load next_pc <- q[11:0]"
    BOOT_RUN: "BOOT_RUN (00) - normal execution"

    BOOT_ADDR --> BOOT_WAIT_Q: "rising_edge(clk)"
    BOOT_WAIT_Q --> BOOT_RUN: "rising_edge(clk)"
```

---

## Instruction Set Architecture (ISA)

### 32-Bit Word-1 Encoding

```text
 31      26 25    21 20    16 15    11 10     6 5       0
+----------+--------+--------+--------+--------+---------+
|  Opcode  |   Ra   |   Rb   |  Rdst  |  misc  |  funct  |
+----------+--------+--------+--------+--------+---------+
```

Register IDs occupy the low 3 bits of `Ra`, `Rb`, and `Rdst`. Two-word instructions follow Word-1 with a full 32-bit Word-2 payload (`Imm`, offset, or branch/jump target).

### 4-Bit `Alu_Op[3:0]` Encoding

| `Alu_Op` | Mnemonic | Operation / Flag Notes |
|---|---|---|
| `0000` | `ADD` | `A + B`; updates `Z, N, C` |
| `0001` | `SUB` | `A - B`; `C = '1'` iff `unsigned(A) < unsigned(B)` (borrow) |
| `0010` | `AND` | `A and B`; updates `Z, N` |
| `0011` | `NOT` | `not A`; updates `Z, N` |
| `0100` | `INC` | `A + 1`; updates `Z, N, C` |
| `0101` | `PASS_B` | `B` (differs from `PASS_A` only in bit 3) |
| `0110` | `SHL` | `A << Imm[4:0]`; updates `Z, N, C` |
| `0111` | `SHR` | `A >> Imm[4:0]`; updates `Z, N`, preserves `C` |
| `1001` | `SETC` | Sets `C <= '1'` |
| `1101` | `PASS_A` | `A` (differs from `PASS_B` only in bit 3) |

### Complete 29-Instruction Reference

<details>
<summary>Expand full 29-instruction encoding and control table</summary>

#### System & Control

| Inst | Opcode | Funct | Words | Operation / Notes |
|---|---|---|---:|---|
| `NOP` | `000000` | `000000` | 1 | No state change |
| `SETC` | `001000` | `000000` | 1 | `C <- '1'` (`Alu_Op = 1001`, `CCR_en = 01`) |
| `HLT` | `001001` | `000000` | 1 | `is_HLT = 1`; freezes CPU on WB commit |
| `SWAP` | `001010` | `000000` | 1 | P0 (`0101`): `Ra <- Rb`; P1 (`1101`): `Rb <- Ra` |

#### ALU & Data Movement

| Inst | Opcode | Funct | Words | Operation / Flags |
|---|---|---|---:|---|
| `ADD` | `110000` | `111000` | 1 | `R[d] <- R[a] + R[b]` (`Z, N, C`) |
| `SUB` | `110000` | `111001` | 1 | `R[d] <- R[a] - R[b]` (`Z, N, C` borrow) |
| `CMP` | `110000` | `110001` | 1 | Flags from `R[a] - R[b]` (`Z, N, C` borrow) |
| `AND` | `110000` | `101010` | 1 | `R[d] <- R[a] & R[b]` (`Z, N`) |
| `NOT` | `110000` | `101011` | 1 | `R[d] <- ~R[a]` (`Z, N`) |
| `INC` | `110000` | `111100` | 1 | `R[d] <- R[a] + 1` (`Z, N, C`) |
| `MOV` | `110000` | `001101` | 1 | `R[d] <- R[a]` (`PASS_A`) |
| `IADD` | `111000` | `111000` | 2 | `R[d] <- R[a] + Imm` (`Z, N, C`) |
| `LDM` | `111000` | `001101` | 2 | `R[d] <- Imm` (`PASS_B`) |
| `SHL` | `111000` | `111110` | 2 | `R[d] <- R[a] << Imm[4:0]` (`Z, N, C`) |
| `SHR` | `111000` | `101111` | 2 | `R[d] <- R[a] >> Imm[4:0]` (`Z, N`, `C` preserved) |

#### Memory & I/O

| Inst | Opcode | Funct | Words | Operation / Notes |
|---|---|---|---:|---|
| `LDD` | `010001` | `000000` | 2 | `R[d] <- M[R[a] + off]` |
| `STD` | `011001` | `000000` | 2 | `M[R[a] + off] <- R[b]` |
| `IN` | `010010` | `000000` | 1 | `R[d] <- IN_Port` via EX1 |
| `OUT` | `011010` | `000000` | 1 | `OUT_Port <- R[b]` |
| `PUSH` | `011101` | `000000` | 1 | `M[old SP] <- R[b]; SP <- SP - 1` |
| `POP` | `010101` | `000000` | 1 | `SP <- SP + 1; R[d] <- M[new SP]` |

#### Branches, Jumps & Interrupts

| Inst | Opcode | Funct | Words | Operation / Notes |
|---|---|---|---:|---|
| `JZ` | `100000` | `000000` | 2 | If `Z = 1`: jump to `Imm[11:0]` & clear `Z` |
| `JN` | `100001` | `000000` | 2 | If `N = 1`: jump to `Imm[11:0]` & clear `N` |
| `JC` | `100010` | `000000` | 2 | If `C = 1`: jump to `Imm[11:0]` & clear `C` |
| `JMP` | `100011` | `000000` | 2 | Unconditional jump to `Imm[11:0]`; flags unchanged |
| `CALL` | `100111` | `000000` | 2 | Push `PC + 2`, jump to `Imm[11:0]` |
| `RET` | `101000` | `000000` | 1 | Pop `PC` (`LOAD_PC_MEM = 1`) |
| `RTI` | `101001` | `000000` | 1 | Pop `{Z,N,C,PC}` (`LOAD_PC_MEM = 1`, restore `CCR`) |
| `INT` | `101010` | `000000` | 1 | µ1: push `{Z,N,C,PC+1}`; µ2: `PC <- M[2 + idx]` (`idx = bit 6`) |

</details>

---

## Hazard Detection, Forwarding & Branch Prediction

- **3-Tap EX1 Forwarding Priority:** `EX1/EX2.Alu_out` (youngest) -> `EX2/MEM.Alu_out` -> `MEM/WB.WB_data` -> Register File. No `R0` suppression; `swap_fwd_inhibit` masks only the `EX1/EX2` tap during `SWAP` Phase 1.
- **Hazard Detection Unit (`hazard_detection_unit.vhd`):**
  - **Load-use stall:** Detects a valid load (`MemtoReg = 1`) in `ID/EX1` or `EX1/EX2` matching `ID` source operands (checks both `Ra` and `Rb` before `SWAP` Phase 0).
  - **2-word payload wait:** Holds `ID/EX1` capture until Word-2 arrives on `q` (`IF_ID.V` + `fetch_granted`).
  - **EX2-over-IF arbitration:** Any valid EX2 memory operation (`data_req = 1`) wins the single M10K port and sets `fetch_granted = 0` for that cycle.
  - **`LOAD_PC_MEM` protection:** Stalls upstream fetch/decode while `RET`, `RTI`, or `INT` µop2 traverses EX1/EX2/MEM until `q[11:0]` loads `PC`.
  - **`HLT` commit:** An admitted, unflushed `HLT` reaching WB asserts `Global_EN = 0` and wins over concurrent or pending `HWINT`.

### Cycle Penalties

| Event | Extra Cycles | Notes |
|---|---:|---|
| ALU -> ALU / `IN` -> ALU | 0 | 3-tap EX1 forwarding |
| `LDD` -> use / `POP` -> use | 1 / 2 | `LDD` Word-2 slot absorbs 1 cycle |
| Any data memory access | 1 | Displaces 1 instruction fetch (`fetch_granted = 0`) |
| 2-word instruction | 1 | Word-2 payload fetch cycle |
| `SWAP` | 1 | 1-FF `swap_phase` held-word model |
| Static `JZ`/`JN`/`JC` NT / Taken | 1 / 3 | Includes Word-2 cycle |
| Static `JMP` / `CALL` | 3 / 4 | `CALL` stack push steals port on redirect edge |
| Dynamic correct Taken / Mispredict | 1 / 3 | `IF_BR_DST` taken directly from `q` in ID |
| `RET` / `RTI` | 4 | Protected through MEM `LOAD_PC_MEM` edge |
| `SW INT` / `HW INT` | ~5 / Drain + ~5 | 2 micro-ops + vector read |

---

## FPGA Synthesis & Optimization Results

### Quartus Prime Lite 16.1.0 Build 196 (`5CSEMA5F31C6`, `de1soc_top`)

From [`quartus/F26_Processor.fit.summary`](quartus/F26_Processor.fit.summary) and [`quartus/F26_Processor.sta.summary`](quartus/F26_Processor.sta.summary) (default static build, 50 MHz / 20 ns clock):

| Metric | Result |
|---|---|
| Logic utilization | **644 / 32,070 ALMs (2%)** |
| Total registers | **734** |
| Block memory bits | **131,072 / 4,065,280 (3%)** — **16 / 397 M10K blocks** |
| Slow 1100 mV 85°C (50 MHz) | Setup **+5.187 ns** (TNS `0.000 ns`), Hold **+0.322 ns** (TNS `0.000 ns`) |
| Slow 1100 mV 0°C | Setup **+5.306 ns**, Hold **+0.289 ns** |
| Fast 1100 mV 85°C | Setup **+7.179 ns**, Hold **+0.181 ns** |
| Fast 1100 mV 0°C | Setup **+7.497 ns**, Hold **+0.174 ns** |

> [!NOTE]
> All 67 top-level pins in `de1soc_top` currently have unassigned physical board locations (board-level I/O pinout mapping and programming are left to target-specific `.qsf` constraints).

### Cyclone V Area Optimization Summary

In the Cyclone V optimization campaign ([`docs/08_Implementation/optimization_report.md`](docs/08_Implementation/optimization_report.md), measured on Quartus Prime Lite 20.1.1 Build 720), static logic utilization was reduced from **729 -> 642 ALMs (−11.9%)** (658 ALMs with `DYNAMIC_PREDICT = true`), with **0 inferred latches**, **16 M10K blocks**, and **41,600 / 41,600** identical differential simulation samples against the baseline.

---

## Verification & Test Results

- **Automated Regression ([`docs/08_Implementation/optimization_report.md`](docs/08_Implementation/optimization_report.md)):**
  - **85 / 85** assembler unit checks (`scripts/test_assemble.py`).
  - **96 / 96** ModelSim checks across both static (`DYNAMIC_PREDICT = false`) and dynamic (`DYNAMIC_PREDICT = true`) configurations (`scripts/run_modelsim.py`), compiling 54 VHDL files under `vcom -93` with **0 errors and 0 warnings**.
- **Instructor Testcases ([`docs/08_Implementation/instructor_test_report.md`](docs/08_Implementation/instructor_test_report.md)):**

| Testcase | Mode | Result | Cycles to `HLT` | Observed `OUT` Transitions (hex) |
|---|---|---|---:|---|
| `OneOperand` | Static | PASS | 21 | `F`, `FFFFFFEA` |
| `TwoOperand` | Static | PASS | 34 | `001E0000` |
| `Memory` | Static | PASS | 42 | none *(verified RAM at `650`, `651`, `7F5`, `FFE`, `FFF`)* |
| `Branch` | Static | PASS | 75 | `FFFF`, `80` |
| `BranchPrediction` | Static | PASS | 203 | `4,8,10,20,40,80,100,200,400,800,6,C,18,30,60,C0,180,300,301` |
| `BranchPrediction` | Dynamic | PASS | 169 | Same sequence (**16.7% fewer cycles**) |

---

## Getting Started

### Prerequisites

- **Python 3** (for assembler and test runners)
- **ModelSim Intel FPGA** (`vcom` / `vsim` on `PATH`)
- **Quartus Prime Lite 16.1+** (for synthesis, fitting, timing analysis, and `.sof` generation)

### Commands

```sh
# 1. Assemble a program into 4096-line .hex and .mif images
python scripts/assemble.py <input.asm> --out-dir <dir> --listing

# 2. Run assembler unit tests (85 checks)
python scripts/test_assemble.py

# 3. Run full ModelSim static + dynamic regression (96 checks)
python scripts/run_modelsim.py

# 4. Run instructor testcases (optionally enable dynamic predictor or GUI)
python scripts/run_instructor_tests.py
python scripts/run_instructor_tests.py --case BranchPrediction --dynamic
python scripts/run_instructor_tests.py --gui

# 5. Compile in Quartus (from quartus/)
quartus_sh --flow compile F26_Processor
```

---

## Project Structure

```text
├── board/
│   └── de1soc_top.vhd                  # DE1-SoC top-level wrapper (DYNAMIC_PREDICT, INIT_FILE)
├── rtl/
│   ├── pkg/                            # config_pkg.vhd, isa_pkg.vhd
│   ├── fetch/                          # pc_reg.vhd, pc_mux.vhd, dynamic_predictor.vhd, if_id_reg.vhd
│   ├── decode/                         # control_unit.vhd, register_file.vhd, hazard_detection_unit.vhd,
│   │                                   # forwarding_unit.vhd, id_ex1_reg.vhd
│   ├── execute1/                       # alu.vhd, ccr.vhd, ex1_ex2_reg.vhd
│   ├── execute2/                       # target_adder.vhd, branch_unit.vhd, stack_pointer.vhd, ex2_mem_reg.vhd
│   ├── memory/                         # m10k_wrapper.vhd, memory_stage.vhd, mem_wb_reg.vhd
│   ├── writeback/                      # writeback_mux.vhd
│   └── top/                            # processor_top.vhd
├── Schema/
│   ├── schema.drawio.svg               # Datapath & FSM schematic
│   ├── schema.drawio.xml               # Editable draw.io schematic source
│   ├── schema.json                     # Schematic layout metadata
│   └── rtl_viewer/                     # 23 Quartus RTL Viewer PDF exports (per-unit & top-level)
├── scripts/
│   ├── assemble.py                     # Two-pass assembler (.hex + .mif)
│   ├── test_assemble.py                # Assembler test suite
│   ├── run_modelsim.py                 # Full ModelSim regression runner
│   ├── run_instructor_tests.py         # Instructor testcase runner
│   └── export_rtl_views.py             # Quartus RTL Viewer batch PDF exporter
├── sim/
│   ├── programs/                       # Assembly sources & generated images
│   ├── tb/                             # Boundary, unit, and whole-CPU testbenches
│   ├── tb_agent1/, tb_agent2/, tb_agent3/
│   └── wave/                           # ModelSim .do waveform scripts
├── quartus/                            # Quartus project (F26_Processor.qpf/.qsf/.sdc), fit/STA summaries
└── docs/
    ├── plans/Master_Processor_Architecture.md
    ├── units/                          # 10 per-unit interface & verification briefs
    └── 08_Implementation/              # Test & optimization reports
```

---

## Documentation

- **Master Specification:** [`docs/plans/Master_Processor_Architecture.md`](docs/plans/Master_Processor_Architecture.md)
- **Unit Interface Briefs:** [`docs/units/`](docs/units/) (`01_Packages_and_ISA.md` through `10_Top_Level_Verification_and_Quartus.md`)
- **Instructor Test Report:** [`docs/08_Implementation/instructor_test_report.md`](docs/08_Implementation/instructor_test_report.md)
- **Optimization Report:** [`docs/08_Implementation/optimization_report.md`](docs/08_Implementation/optimization_report.md)
- **Datapath Schematic:** [`Schema/schema.drawio.svg`](Schema/schema.drawio.svg) (source: [`Schema/schema.drawio.xml`](Schema/schema.drawio.xml))
- **Quartus RTL Viewer Schematics:** [`Schema/rtl_viewer/`](Schema/rtl_viewer/) (23 PDFs — top-level [`de1soc_top`](Schema/rtl_viewer/de1soc_top_static_14bd6b92_quartus_rtl.pdf), [`processor_top`](Schema/rtl_viewer/processor_top_static_14bd6b92_quartus_rtl.pdf), and every pipeline unit)
