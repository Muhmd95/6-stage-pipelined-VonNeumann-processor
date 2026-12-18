# Master Processor Architecture Specification — F26 6-Stage Von-Neumann Pipelined CPU

**Document role:** **Single Source of Truth** for processor architecture, Phase 2 RTL contracts, per-unit documentation breakdown, ModelSim verification, and Quartus synthesis. **Governance rule:** any major architectural or shared-interface update must be recorded in this document first and reflected in `AGENTS.md` and `agent_kit/project-config/DECISIONS.md` so all four owners stay synchronized.  
**Implementation gate (2026-12-15):** Before implementing, read repository and kit instructions, the course PDF, this Master, relevant unit briefs and dated decisions. Record conflicts against explicit prior user decisions and resolve them with the user here before dependent RTL changes. Record each approved decision by date in `agent_kit/project-config/DECISIONS.md`. Members develop on `member<number>/<name>` branches; use `alignment` for coordinated fixes and alignment before reviewed integration into `master`. This governance note does not itself approve any change to the architectural behaviors below.
**Explicit resolution (2026-12-15):** The user reaffirmed this document's existing RF falling-edge write, writable R0–R7, 4-bit ALU pass codes and phase-0 `Ra ← old Rb` / phase-1 `Rb ← old Ra` SWAP behavior, superseding earlier conflicting instructions. The dated decision and propagation are recorded in `agent_kit/project-config/DECISIONS.md`. No behavioral change to the sections below is implied.
**Sources merged:** `Phase1_Arch_Project.pdf` (pp. 2–14), `Final-Design.drawio.xml`, `Design_Description.md`, `Architecture_Spec.md`, `Architecture_Project_F26.pdf`, and all finalized user design decisions.  
**Target device:** Intel/Altera Cyclone V **`5CSEMA5F31C6`** (DE1-SoC), Quartus Prime Lite 16.1 (16.1.0.196), default compiler settings.  
**Ranking metric:** Logic utilization in ALMs (ties broken by total registers) on the **static-prediction** build (`DYNAMIC_PREDICT = false`), with non-zero M10K block memory bits (`131,072` bits) and all test programs passing.

---

## 1. Architectural Overview & Core Contract

- **Pipeline:** 6 stages — **IF → ID → EX1 → EX2 → MEM → WB** — separated by five pipeline registers (`IF/ID`, `ID/EX1`, `EX1/EX2`, `EX2/MEM`, `MEM/WB`).
- **Word size & memory:** 32-bit instructions and data; single shared synchronous **4K × 32-bit** Von-Neumann M10K RAM (`4096 × 32 = 131,072` bits, 12-bit physical word address `[11:0]`).
- **Address-range contract:** Every instruction fetch, vector (`M[0]`–`M[3]`), stack, or data access must resolve to word address `0..4095`. Out-of-range computed addresses are invalid program behavior (no architectural wraparound or trap hardware; assembler/testbench flags invalid constants and simulation asserts on invalid dynamic addresses).
  - Validate the encoded contents of `M[0]..M[3]` regardless of their source. Stack updates must keep SP in range. Boot, interrupt vectors and RET require zero upper bits; only RTI permits flags in bits 31:29. Validate instruction extent, fall-through and saved return PCs on valid execution, not speculative fetch. A taken JMP at `0xFFE` and HLT at `0xFFF` are legal; CALL at `0xFFE` cannot save `PC+2`.
- **Self-modifying code is unsupported.** A store updates RAM but does not invalidate or refetch instructions already prefetched or in flight.
- **Instruction format:** 29 instructions. 18 are 1-word (32 bits); 11 are 2-word (Word 1 = instruction, Word 2 = full 32-bit immediate / signed offset / absolute jump target). Word 2 is never decoded as an opcode.
- **Architectural state:**
  - **General-purpose registers:** `R0`–`R7` (eight 32-bit read/write registers; **`R0` is a normal general-purpose register, NOT hardwired zero**).
  - **Program Counter (`PC`):** 32-bit architectural / waveform view, carried internally as **12 bits `[11:0]`** across the pipeline (lossless for legal `0..4095` addresses; zero-extended externally).
  - **Stack Pointer (`SP`):** 32-bit counter initialized to `4095` (`2^12 − 1`), updated in **EX2** (`SP[11:0]` addresses RAM). Stack grows downward on `PUSH`/`CALL`/`INT` and upward on `POP`/`RET`/`RTI`.
  - **Condition Code Register (`CCR`):** Exactly **3 active architectural bits** — `Z = CCR[0]`, `N = CCR[1]`, `C = CCR[2]` (exposed externally as 4-bit `CCR[3:0] = '0' & C & N & Z` for waveform spec compliance, zero extra FFs). Updated in **EX1** by ALU ops, cleared selectively in **EX2** by taken conditional branches, and restored in **MEM** by `RTI`.
  - **Interrupt stack word layout (fixed):** `[31:29] = {Z, N, C}` (`bit 31 = Z`, `bit 30 = N`, `bit 29 = C`), `[28:12] = 0`, `[11:0] = PC_save[11:0]`. `RTI` restores `Z ← q[31]`, `N ← q[30]`, `C ← q[29]`, and `PC ← q[11:0]`.
  - **Reset & interrupt vectors:** `M[0]` holds the boot entry PC (not decoded as an instruction), `M[1]` = HW interrupt vector, `M[2]` = SW `INT 0` vector, `M[3]` = SW `INT 1` vector.
  - **I/O & control ports:** `IN_Port[31:0]`, `OUT_Port[31:0]` (via `OUT_Reg`), `HWINT_IN` (`INTR.IN`), `Rst` (`RESET.IN`), `clk`.
- **Clocking & reset contract:**
  - **All pipeline registers, PC, SP, CCR, OUT_Reg, HDU/FSM state, and the M10K RAM** use **`rising_edge(clk)`** (one ungated clock; `Global_EN` is a register/RAM enable controlled by `HLT`, never a clock gate).
  - **Register File only:** half-cycle split — writes on **`falling_edge(clk)`** (first half of cycle) and reads combinationally (second half before `ID/EX1` rising edge). Both ports bypass the last committed write, never a pending WB input. Asynchronous reset invalidates every word and clears the bypass and debug state, so all architectural reads are zero until rewritten. The unobservable backing MLAB bits need no reset.
  - **Reset policy (uniform across all RTL):** **asynchronous active-high `rst`** (`if rst = '1' then ... elsif rising_edge(clk) then if global_en = '1' then ...`, and `falling_edge(clk)` for RF) across all clocked CPU state so reset always wakes a halted (`HLT`) processor immediately. M10K RAM array and `addr_reg` have **no reset** (RAM contents never cleared).
  - **Interrupt scope:** **No nested interrupts** are required.
- **Memory & fetch timing (all-rising-edge bypass):**
  - **Data side:** EX2 combinational `ex2_m_address`, `ex2_m_data`, `MemRead`, and `MemWrite` bypass `EX2/MEM` directly into the RAM port; RAM read output `q` (`Read data`) feeds `MEM/WB` (and `Returned_PC`/`CCR`) directly with no output register.
  - **Fetch side:** combinational `next_pc` (the input to `PC_reg`, not its output) bypasses `PC_reg` directly into the RAM address mux, paired with `fetch_granted` (1 FF) and the reset sequencer `boot_st` (`BOOT_ADDR="01" → BOOT_WAIT_Q="10" → BOOT_RUN="00"`).

---

## 2. Summary of Finalized Changes vs. Phase 1

| # | Area | Phase 1 Baseline | Finalized Architecture |
|---|---|---|---|
| 1 | **M10K RAM clocking & bypass** | Falling-edge RAM; `m_address`/`m_data` registered in `EX2/MEM`. | All-rising-edge RAM; **EX2 requests bypass `EX2/MEM`** directly to RAM, **`next_pc` bypasses `PC_reg`** directly to RAM, and `q` feeds `MEM/WB`/`IF/ID` directly. `m_address` & `m_data` removed from `EX2/MEM` (−64 FFs); `EX2/MEM.MemRead` retained as response-side qualifier only. |
| 2 | **`ALU` opcodes (`Alu_Op[3:0]`)** | 3-bit `Alu_Op` with `101` overloaded (`PASS_A`/`PASS_B`), `SETC` unencoded, `OUT` blank. | Widened to **4-bit `Alu_Op[3:0]`** (+1 FF in `ID/EX1`): **`0101 = PASS_B`** and **`1101 = PASS_A`** differ by **only bit 3 (`Alu_Op[3]`)**, driven directly by `swap_phase & is_swap` for SWAP! `1001 = SETC` (`C_out = '1'`). `CCR_en` stays purely generic. |
| 3 | **`SWAP` control & forwarding** | 2-bit `swap_st` with `SwapHold=1` in both phases (off-by-one); underspecified forwarding block. | **1-FF `swap_phase`** (`SwapHold=1` in Phase 0, `SwapHold=0` in Phase 1). Phase 0 (`swap_phase & is_swap = 0`): `PASS_B (0101) → Ra`. Phase 1 (`swap_phase & is_swap = 1`): `PASS_A (1101) → Rb`. New 1-bit **`swap_fwd_inhibit`** disables **only the `EX1/EX2` (ALU-to-ALU)** forwarding tap in Phase 1; no `SwapTemp` or extra hold latch needed. |
| 4 | **`R0` & EX2 unified adder** | Design note assumed `R0 = 0` hardwired for branch targets. | **`R0` is a normal GP register.** EX2 adder explicitly muxes constant `0` vs `R1_fwd` (`E2_BaseSel = NOT Br_c`). |
| 5 | **`HLT` commit timing** | Decode immediately dropped `Global_EN`, freezing older in-flight ops. | `is_HLT` blocks younger fetches in ID and travels to **WB**; `Global_EN` drops only when a valid `HLT` commits in `MEM/WB`. |
| 6 | **`IN` write-back select** | Phase 1 p.9 listed `MemtoReg = 1` for `IN`. | Corrected to **`MemtoReg = 0`** (`IN_Port` is muxed into `Alu_out` in EX1). |
| 7 | **IF/ID validity & response routing** | `IF/ID` lacked a `V` bit; separate `W`/Cargo FSM. | Added **`IF/ID.V`** and **`fetch_granted`**. With `next_pc → RAM`, `PC_reg` acts as `fetch_pc_hold`, `IF_ID.V AND w` aligns Word-2 capture (`ID/EX1.Imm ← q`, bubbling `IF/ID`), and backpressure needs no skid buffer (`next_pc = PC_reg` re-reads cleanly). |
| 8 | **PC width, CCR & address contract** | 32-bit PC carried in 4 registers; CCR layout open. | Legal addresses fixed to `0..4095`; carry **12-bit `PC[11:0]`** internally (−80 FFs). Exact 3-bit CCR `{Z,N,C}` packed at `[31:29]`. EX2 computes `PC + {0, 1, 2}` from `INT_op[1:0]`. |
| 9 | **Reset / Boot & HW INT drain** | Underspecified reset sequence and drain PC capture. | 2-FF `boot_st` (`BOOT_ADDR → boot_wait_q → RUN`) loads `PC ← M[0]` safely for sync or async reset. HW INT drains all 5 stage valids (including `IF/ID`), leaving exact `PC_save = PC_reg + 0`. |
| 10 | **Target FPGA** | Design note listed DE1-CV `5CEBA4F23C7`. | Confirmed course target: **DE1-SoC `5CSEMA5F31C6`**. |

*Phase 2 report justifications:* Document the above refinements alongside ISA-statement deltas: 2-word `CALL` pushes `PC + 2` (statement assumes 1-word `PC + 1`), and Word-2 immediates/offsets are full 32-bit words (statement lists 16-bit).

---

## 3. Instruction Set & Effective Control Table

Word 1 format: `Opcode[31:26] | Ra[25:21] | Rb[20:16] | Rdst[15:11] | misc[10:6] | funct[5:0]`  
Register IDs occupy the low 3 bits of each 5-bit field (`Ra[2:0]`, `Rb[2:0]`, `Rdst[2:0]`). Unused bits are `0`. `W = 2` (decode bit `w = 1`) indicates a 32-bit Word-2 payload.

### 3.1 ALU Operation Encoding (`Alu_Op[3:0]`)

`PASS_B` (`0101`) and `PASS_A` (`1101`) differ **only in bit 3 (`Alu_Op[3]`)**, allowing `swap_sel = swap_phase AND is_swap` to select both the SWAP pass operand (`0 → PASS_B`, `1 → PASS_A`) and the SWAP destination register (`0 → Rdst = Ra`, `1 → Rb`) simultaneously:

| `Alu_Op[3:0]` | Operation | Result (`Alu_out`) | Carry (`C_out`) | Instructions |
|---|---|---|---|---|
| `0000` | `ADD` | `A + B` | Adder carry-out | `ADD`, `IADD` |
| `0001` | `SUB` | `A − B` | **Borrow** (`'1'` iff `unsigned(A) < unsigned(B)`) | `SUB`, `CMP` |
| `0010` | `AND` | `A & B` | — | `AND` |
| `0011` | `NOT` | `~A` | — | `NOT` |
| `0100` | `INC` | `A + 1` | Carry-out | `INC` |
| **`0101`** | **`PASS_B`** | **`B`** | — | **`LDM`, `OUT`, `LDD`, `STD`, `JZ/JN/JC/JMP/CALL`, `SWAP` Phase 0 (`swap_sel = 0`)** |
| `0110` | `SHL` | `A << Imm[4:0]` | Last bit shifted out (`0` if shift = 0) | `SHL` |
| `0111` | `SHR` | `A >> Imm[4:0]` (logical) | — | `SHR` |
| **`1101`** | **`PASS_A`** | **`A`** | — | **`MOV`, `SWAP` Phase 1 (`swap_sel = 1`)** |
| `1001` | `SETC` | — | `'1'` | `SETC` |

- `Alu_Op[2:0]` preserves Phase 1's 3-bit codes; `Alu_Op[3] = is_MOV OR is_SETC OR (is_swap AND swap_phase)`.
- `CCR_en[1:0]`: `00` = hold CCR; `01` = update `C ← ALU.C_out` only; `10` = update `Z, N` from ALU; `11` = update `Z, N, C` from ALU.

### 3.2 Complete 29-Instruction Control Table

All side effects are valid-qualified (`V = 1`) in their active stage.

| Inst | Opcode | Funct | W | `Alu_Op` | `SrcB` | `CCR_en` | `IN` | `RW`/`MR` | `MemR`/`W` | `AddrSel` | `DataSel` | `ST`/`Push` | `Br_c`/`Jmp` | Other / Notes |
|---|---|---|---:|---|---:|---|---:|---|---|---|---|---|---|---|
| **NOP** | `000000` | `000000` | 1 | `0000` | 0 | `00` | 0 | 0/0 | 0/0 | `00` | `00` | 0/0 | 0/`00` | No state change |
| **SETC** | `001000` | `000000` | 1 | `1001` | 0 | `01` | 0 | 0/0 | 0/0 | `00` | `00` | 0/0 | 0/`00` | `C ← ALU.C_out ('1')` |
| **HLT** | `001001` | `000000` | 1 | `0000` | 0 | `00` | 0 | 0/0 | 0/0 | `00` | `00` | 0/0 | 0/`00` | `is_HLT=1`; halts in WB |
| **SWAP** | `001010` | `000000` | 1 | P0:`0101` P1:`1101` | 0 | `00` | 0 | 1/0 | 0/0 | `00` | `00` | 0/0 | 0/`00` | `is_swap=1`; P0: `Ra←Rb`, P1: `Rb←Ra` |
| **LDD** | `010001` | `000000` | 2 | `0101` | 1 | `00` | 0 | 1/1 | 1/0 | `00` | `00` | 0/0 | 0/`00` | `R[d] ← M[R[a]+off]` |
| **IN** | `010010` | `000000` | 1 | `0000` | 0 | `00` | 1 | 1/**0** | 0/0 | `00` | `00` | 0/0 | 0/`00` | `R[d] ← IN_Port` via EX1 |
| **POP** | `010101` | `000000` | 1 | `0000` | 0 | `00` | 0 | 1/1 | 1/0 | `01` | `00` | 1/0 | 0/`00` | `SP←SP+1; R[d]←M[new SP]` |
| **STD** | `011001` | `000000` | 2 | `0101` | 1 | `00` | 0 | 0/0 | 0/1 | `00` | `00` | 0/0 | 0/`00` | `M[R[a]+off] ← R[b]` |
| **OUT** | `011010` | `000000` | 1 | `0101` | 0 | `00` | 0 | 0/0 | 0/0 | `00` | `00` | 0/0 | 0/`00` | `OUT_en=1`; `Rsrc` in `Rb` |
| **PUSH** | `011101` | `000000` | 1 | `0000` | 0 | `00` | 0 | 0/0 | 0/1 | `01` | `00` | 1/1 | 0/`00` | `M[old SP]←R[b]; SP←SP−1` |
| **JZ** | `100000` | `000000` | 2 | `0101` | 1 | `00` | 0 | 0/0 | 0/0 | `00` | `00` | 0/0 | 1/`00` | If `Z=1`: jump & clear `Z` |
| **JN** | `100001` | `000000` | 2 | `0101` | 1 | `00` | 0 | 0/0 | 0/0 | `00` | `00` | 0/0 | 1/`01` | If `N=1`: jump & clear `N` |
| **JC** | `100010` | `000000` | 2 | `0101` | 1 | `00` | 0 | 0/0 | 0/0 | `00` | `00` | 0/0 | 1/`10` | If `C=1`: jump & clear `C` |
| **JMP** | `100011` | `000000` | 2 | `0101` | 1 | `00` | 0 | 0/0 | 0/0 | `00` | `00` | 0/0 | 1/`11` | Unconditional jump; flags unchanged |
| **CALL** | `100111` | `000000` | 2 | `0101` | 1 | `00` | 0 | 0/0 | 0/1 | `01` | `01` | 1/1 | 1/`11` | `CALL=1`; push `PC+2`, jump |
| **RET** | `101000` | `000000` | 1 | `0000` | 0 | `00` | 0 | 0/0 | 1/0 | `01` | `00` | 1/0 | 0/`00` | `RET=1`, `LOAD_PC_MEM=1` |
| **RTI** | `101001` | `000000` | 1 | `0000` | 0 | `00` | 0 | 0/0 | 1/0 | `01` | `00` | 1/0 | 0/`00` | `RTI=1`, `LOAD_PC_MEM=1`, restore CCR |
| **INT** | `101010` | `000000` | 1 | `0000` | 0 | `00` | 0 | 0/0 | µ1:0/1 µ2:1/0 | µ1:`01` µ2:`10` | `10` | µ1:1/1 µ2:0/0 | 0/`00` | `INT_op=10/11` (`bit 6=idx`); µ2: `LOAD_PC_MEM=1` |
| **ADD** | `110000` | `111000` | 1 | `0000` | 0 | `11` | 0 | 1/0 | 0/0 | `00` | `00` | 0/0 | 0/`00` | `R[d] ← R[a] + R[b]` |
| **SUB** | `110000` | `111001` | 1 | `0001` | 0 | `11` | 0 | 1/0 | 0/0 | `00` | `00` | 0/0 | 0/`00` | `R[d] ← R[a] − R[b]` |
| **CMP** | `110000` | `110001` | 1 | `0001` | 0 | `11` | 0 | 0/0 | 0/0 | `00` | `00` | 0/0 | 0/`00` | Flags from `R[a] − R[b]` |
| **AND** | `110000` | `101010` | 1 | `0010` | 0 | `10` | 0 | 1/0 | 0/0 | `00` | `00` | 0/0 | 0/`00` | `R[d] ← R[a] & R[b]` |
| **NOT** | `110000` | `101011` | 1 | `0011` | 0 | `10` | 0 | 1/0 | 0/0 | `00` | `00` | 0/0 | 0/`00` | `R[d] ← ~R[a]` |
| **INC** | `110000` | `111100` | 1 | `0100` | 0 | `11` | 0 | 1/0 | 0/0 | `00` | `00` | 0/0 | 0/`00` | `R[d] ← R[a] + 1` |
| **MOV** | `110000` | `001101` | 1 | `1101` | 0 | `00` | 0 | 1/0 | 0/0 | `00` | `00` | 0/0 | 0/`00` | `R[d] ← R[a]` (`PASS_A`) |
| **IADD** | `111000` | `111000` | 2 | `0000` | 1 | `11` | 0 | 1/0 | 0/0 | `00` | `00` | 0/0 | 0/`00` | `R[d] ← R[a] + Imm` |
| **LDM** | `111000` | `001101` | 2 | `0101` | 1 | `00` | 0 | 1/0 | 0/0 | `00` | `00` | 0/0 | 0/`00` | `R[d] ← Imm` (`PASS_B`) |
| **SHL** | `111000` | `111110` | 2 | `0110` | 1 | `11` | 0 | 1/0 | 0/0 | `00` | `00` | 0/0 | 0/`00` | `R[d] ← R[a] << Imm[4:0]` |
| **SHR** | `111000` | `101111` | 2 | `0111` | 1 | `10` | 0 | 1/0 | 0/0 | `00` | `00` | 0/0 | 0/`00` | `R[d] ← R[a] >> Imm[4:0]` |

*Mux & assembler notes:* `MemAddress_sel`: `00` = EX2 adder (`E2_add`), `01` = stack address (`SP` on push, `SP + 1` on pop), `10` = interrupt vector (`1` HW, `2 + idx` SW). `MemData_sel`: `00` = `R2_fwd` (`STD`/`PUSH`), `01` = `PC + 2` (`CALL`), `10` = `{Z, N, C, 17'b0, PC_save[11:0]}` (`INT` µop 1). For university assembly syntax `STD R_data, offset(R_base)`, the assembler maps `R_data → Rb` (`[20:16]`) and `R_base → Ra` (`[25:21]`).

---

## 4. Memory, Fetch & Response Routing

### 4.1 Rising-Edge M10K Timing & Arbitration

```text
Cycle before edge E : requester drives combinational address / write data / write enable
Rising edge E       : RAM samples addr/data/wren (writes commit once here); pipeline regs advance
Cycle E .. E+1      : RAM output q (Read data) holds M[addr]
Rising edge E+1     : consumer latches q (MEM/WB, IF/ID, ID/EX1.Imm, PC_reg, or CCR)
```

Because **EX2, MEM, and WB never stall**, port arbitration is purely combinational (data request and fetch grant are mutually exclusive):
- `data_req = (boot_st = RUN) AND EX1_EX2.V AND (EX1_EX2.MemRead OR EX1_EX2.MemWrite)`
- `ram_addr = ex2_m_address` when `data_req = '1'`, else `next_pc`
- `ram_wren = data_req AND EX1_EX2.MemWrite AND Global_EN AND (NOT Rst)`
- `ram_wdata = ex2_m_data`

### 4.2 Fetch, Boot & Optimized `pc_mux` Contract (`next_pc → RAM`)

IF keeps three small state registers: `PC_reg[11:0]`, `fetch_granted` (1 bit: `'1'` if IF won the RAM port at edge E), and `boot_st[1:0]` (`BOOT_ADDR → boot_wait_q → RUN`). Because `next_pc` drives both `PC_reg` and `RAM.addr_reg` on the same rising edge, **`PC_reg` directly holds the PC of the word currently on `q`** (no separate `fetch_pc_hold` register or skid buffer needed).

**Optimized `PC_en` & flat 4:1 `pc_mux` (estimated ~12–18 ALMs saved on Cyclone V; unmeasured):**
- **`PC_en`** is driven **solely by `hazard_detection_unit`** (`docs/units/04_Hazard_Detection_Unit.md`) — including `BOOT_RUN`, `fetch_granted`, `IF_ID_EN`, `drain_consume_w2`, `~hw_active`, `~load_pc_in_pipe`, and `~hlt_in_pipe` — and is applied inside `pc_mux` *before* the tap to `ram_addr` via a carry-in incrementer so `PC_reg` and RAM never drift apart on holds:
  - `pc_seq[11:0] = PC_reg + PC_en` (`PC_reg + 1` when `PC_en = '1'`, `PC_reg` hold when `PC_en = '0'` — eliminates the 12-bit hold mux).
- All three `q[11:0]` sources (`boot_wait_q`, `LOAD_PC_MEM`, and dynamic `IF_BR_DST`) share a single mux input, collapsing next-PC selection into one **2-bit `pc_sel[1:0]`** priority encoder + one flat 12-bit 4:1 mux:

| Priority | Condition | `pc_sel` | `next_pc[11:0]` |
|---:|---|---:|---|
| 1 | `Rst = '1'` or `boot_st = BOOT_ADDR` | `00` | `0` (reads boot vector `M[0]`; safe for sync or async reset) |
| 2 | `boot_st = boot_wait_q` or valid `LOAD_PC_MEM` in MEM (`EX2_MEM.V & MemRead & LOAD_PC_MEM`) | `01` | `q[11:0]` (`PC ← M[0]` or `RET`/`RTI`/`INT` vector) |
| 3 | Valid EX2 redirect/mispredict (`ex2_redirect = '1'`) | `10` | `ex2_target` (`BR_DST` or dynamic `PC + 2` recovery) |
| 4 | `DYNAMIC_PREDICT = true` and `dyn_id_redirect = '1'` *(omitted when static)* | `01` | `q[11:0]` (`IF_BR_DST`, Word-2 target already on `q`) |
| 5 | Default (advance or hold) | `11` | `pc_seq` (`PC_reg + PC_en`) |

**Edge updates (gated only by `Global_EN` for `HLT`):**
- `PC_reg <= next_pc`
- `fetch_granted <= (boot_st /= BOOT_ADDR) AND (NOT data_req)`
- `boot_st <= boot_wait_q` when `boot_st = BOOT_ADDR`, else `RUN` *(note: if reset is guaranteed synchronous across a rising edge, `BOOT_ADDR` can optionally be omitted to save 1 FF).*

### 4.3 Response Routing Using Existing Pipeline Controls

No multi-kind RAM tag register is needed. Every `q` (`Read data`) appearing after edge `E` is routed exclusively by `boot_st`, `fetch_granted`, `IF_ID.V & w`, and the response-side controls in `EX2/MEM`:

| Request granted at edge E | State saved at edge E | Qualification before edge E+1 | Destination for `q` at edge E+1 |
|---|---|---|---|
| **Reset boot (`M[0]`)** | `boot_st = boot_wait_q` | `boot_st = boot_wait_q` | `next_pc ← q[11:0]` (`PC_reg` & RAM); then `RUN`. |
| **IF Word 1** | `fetch_granted = 1`; `PC_reg = req PC` | `fetch_granted AND (NOT word1_kill) AND IF_ID_EN AND (NOT id_is_2word)` | `IF/ID` (`Instruction ← q`, `PC ← PC_reg`, `V ← 1`). |
| **IF Word 2 (Cargo)** | `fetch_granted = 1`; `IF/ID` holds Word 1 (`w = 1`) | `fetch_granted AND (NOT Rst) AND (NOT FlushID) AND IF_ID_EN AND id_is_2word` | `ID/EX1.Imm ← q` (and `IF_BR_DST` in dynamic mode); `IF/ID ← bubble (V=0)`. |
| **`LDD` / `POP` read** | `EX2/MEM`: `V=1, MemRead=1, LOAD_PC_MEM=0, RegWrite=1`; `fetch_granted=0` | `EX2_MEM.V AND EX2_MEM.MemRead AND EX2_MEM.RegWrite AND (NOT EX2_MEM.LOAD_PC_MEM)` | `MEM/WB.Read_data ← q`. |
| **`RET` / `RTI` / `INT` vector read** | `EX2/MEM`: `V=1, MemRead=1, LOAD_PC_MEM=1, RTI`; `fetch_granted=0` | `EX2_MEM.V AND EX2_MEM.MemRead AND EX2_MEM.LOAD_PC_MEM` | `next_pc ← q[11:0]`; if `EX2_MEM.RTI=1`, `CCR ← q[31:29]` (`Z,N,C`). |
| **Store (`STD`/`PUSH`/`CALL`/`INT µ1`) or idle** | `fetch_granted=0`; `EX2/MEM.MemRead=0` | None true | Ignore `q` (write already committed once at edge E). |

*Note:* `word1_kill = Rst OR FlushID OR hw_draining` blocks **new Word-1 admission into `IF/ID` only**; **`hw_draining` never blocks Word-2 Cargo capture** (`ID/EX1.Imm ← q`) so an already-fetched 2-word instruction sitting in `IF/ID` completes cleanly during `HW_DRAIN` while `drain_consume_w2` advances `PC_reg` once. `id_is_2word = IF_ID.V AND w` aligns Word-2 capture without an extra `fetch_is_cargo` flip-flop.

---

## 5. Stage Responsibilities & Pipeline Registers

**EX1 (2026-12-18):** Predecoded operand controls feed one arithmetic chain (logic and pass operations add zero). `shift_amount[4:0]` comes directly from `ID/EX1.Imm[4:0]`, independently of `b`. For distance `16h + k`, two combinational 16 × 16 products form `P = A × 2^k` for SHL or `P = A × 2^(15−k)` for SHR. SHL selects the low 32 bits of `P << 16h` and bit 32 as carry. SHR selects the low 32 bits of `P >> (15 + 16h)` and preserves CCR.C. Zero detection checks only the contributing result bits, excluding carry. No extra pipeline stage.

**Pipeline cleanup:** No separate `is_call` or `is_ret` fields. Preserve `is_ret_rti` and `is_rti`; recognize CALL by `br_c` and `MDATA_PC2`. Flush kills EX1/EX2 valid, prediction and controls; the 113-bit payload (PC, operands, result, INT_op, Rdst) advances on every enabled edge and is ignored when invalid.

### 5.1 Stage Summary

- **IF:** Selects `next_pc`, arbitrates RAM address against EX2, maintains `PC_reg`, `fetch_granted`, and `boot_st`.
- **ID:** Decodes Word 1, reads `R[Ra]` and `R[Rb]` from Register File (second half of cycle), captures Word 2 (`ID/EX1.Imm ← q`) for `w = 1` instructions while bubbling `IF/ID`, and sequences SWAP phases and Interrupt micro-ops with HDU.
- **EX1:** Applies 3-tap operand forwarding (`EX1/EX2`, `EX2/MEM`, `MEM/WB`) to `R1` and `R2`; selects `ALUSrcB_Sel` (`R2_fwd` vs `Imm`); executes 4-bit `Alu_Op[3:0]`; updates `CCR` via `CCR_en`; muxes `IN_Port` via `IN_en` into `Alu_out`; selects destination via `swap_sel = swap_phase AND is_swap` (`0 → Rdst`, `1 → Rb`) before `EX1/EX2.Rdst`; latches **forwarded** `R1_fwd` and `R2_fwd` into `EX1/EX2`.
- **EX2:**
  - Unified adder: `E2_add = (E2_BaseSel ? R1_fwd : 0) + Alu_out`, where `E2_BaseSel = NOT Br_c`.
  - Stack pointer: one adder selects a 32-bit step of −1 or +1. `PUSH`/`CALL`/`INT µ1` address `SP` then commit `SP ← SP − 1`; `POP`/`RET`/`RTI` address `SP + 1` then commit `SP ← SP + 1`.
  - Branch resolution: evaluates `Z`/`N`/`C`/`1` under `Jump_sel` & `Br_c` → `branch_taken`; clears only the tested flag on a valid taken `JZ`/`JN`/`JC` (younger valid EX1 flag write wins same-bit edge conflict); computes `PC_add = PC + {0, 1, 2}` from `INT_op[1:0]` (`01 → +0`, `10/11 → +1`, `00 → +2`).
  - Drives combinational `ex2_m_address`, `ex2_m_data`, `MemRead`, `MemWrite` directly to RAM.
- **MEM:** Routes synchronous RAM output `q` to `MEM/WB`, `next_pc` (`LOAD_PC_MEM`), and `CCR` (`RTI`); latches `OUT_Reg ← EX2_MEM.Alu_out` when `EX2_MEM.V AND EX2_MEM.OUT_en`.
- **WB:** Selects `WB_data = MemtoReg ? Read_data : Alu_out`; writes Register File on `falling_edge(clk)` when `MEM_WB.V AND MEM_WB.RegWrite`; sets `halted <= '1'` (dropping `Global_EN`) when `MEM_WB.V AND MEM_WB.is_HLT`.

### 5.2 Pipeline Registers & Exact Bit Widths

All five pipeline registers (`IF/ID`, `ID/EX1`, `EX1/EX2`, `EX2/MEM`, `MEM/WB`) use **explicit named `_in`/`_out` ports** consistently (no flat `d_in`/`q` vectors). All valid bits and controls clear to `0` on asynchronous `rst` or flush; clocked updates are gated by `Global_EN`.

| Register | Fields (bits) | Width (static) |
|---|---|---:|
| **IF/ID** | `Instruction` (32), `PC` (12), `V` (1) | **45** |
| **ID/EX1** | WB (2), MEM (5), EX2 (9), EX1 (10: `Alu_Op[3:0]`, `CCR_en[1:0]`, `IN_en`, `ALUSrcB_Sel`, `swap_phase`, `is_swap`), `is_HLT` (1), `PC` (12), `R1` (32), `R2` (32), `Imm` (32), `Rsrc1` (3), `Rsrc2` (3), `Rdst` (3), `INT_op` (2), `V` (1) *(+1 `pred_taken` if dynamic)* | **147** |
| **EX1/EX2** | Named ports (`DYNAMIC_PREDICT` generic): WB (2), MEM (5), EX2 (9), `is_HLT` (1), `PC` (12), `R1_fwd` (32), `R2_fwd` (32), `Alu_out` (32), `INT_op` (2), `Rdst` (3), `V` (1) *(+1 `pred_taken` if dynamic)* | **131** |
| **EX2/MEM** | WB (2), MEM response (4: `MemRead`, `OUT_en`, `LOAD_PC_MEM`, `RTI`), `is_HLT` (1), `Alu_out` (32), `Rdst` (3), `V` (1) | **43** |
| **MEM/WB** | WB (2), `is_HLT` (1), `Read_data` (32), `Alu_out` (32), `Rdst` (3), `V` (1) | **71** |

---

## 6. Hazards, Forwarding & Special Control Mechanisms

### 6.1 Forwarding Unit (3 Taps to EX1)

Priority order (nearest valid producer wins; no memory-to-memory forwarding):
1. **`EX1/EX2.Alu_out` (ALU-to-ALU):** enabled when `EX1_EX2.V AND EX1_EX2.RegWrite AND (NOT EX1_EX2.MemtoReg) AND (NOT swap_fwd_inhibit)`.
2. **`EX2/MEM.Alu_out` (MEM-to-ALU):** enabled when `EX2_MEM.V AND EX2_MEM.RegWrite AND (NOT EX2_MEM.MemtoReg)`.
3. **`MEM/WB.WB_data` (WB-to-ALU, after `MemtoReg` mux):** enabled when `MEM_WB.V AND MEM_WB.RegWrite`.
4. **Register File (`ID/EX1.R1` / `R2`):** default.

### 6.2 Hazard Detection Unit (HDU) Rules

- **Load-Use Stall:** Stall ID (`IF_ID_EN = 0`, `BubbleE1 = 1`) whenever a valid load (`MemtoReg = 1`) in `ID/EX1` or `EX1/EX2` matches any source register read by the valid instruction in `IF/ID` (for `SWAP`, check **both `Ra` and `Rb`** before Phase 0 launches so both halves always launch on consecutive cycles).
- **2-Word Payload Wait:** If `IF_ID.V = 1` and `w = 1` while `fetch_granted = 0`, stall ID 1 cycle (`IF_ID_EN = 0`, `BubbleE1 = 1`) until `fetch_granted = 1` delivers Word 2 on `q`.
- **Structural Port Conflict:** Resolved automatically by `data_req` priority and `fetch_granted <= NOT data_req`.
- **`LOAD_PC_MEM` Protection (`RET`, `RTI`, `INT µop2`):** While a valid `LOAD_PC_MEM` op is in ID, EX1, EX2, or MEM, suppress younger instructions (`FlushID` / hold fetch) through the MEM PC-load edge.
- **`HLT` Protection:** Once a valid `HLT` enters ID, block younger instructions until `HLT` commits in WB and asserts `halted`.
- **HLT versus HWINT (2026-12-16):** An admitted, unflushed HLT wins over a simultaneous or pending HW interrupt, including admission on the edge that starts DRAIN. Older work completes; HLT commits without an interrupt push or ISR entry. Only reset wakes the CPU and clears pending state. If DRAIN already blocks admission, the unfetched HLT waits until after service. A wrong-path HLT can still be flushed by an older redirect.

### 6.3 `SWAP` Control (1-FF Phase + Selective ALU-to-ALU Inhibit)

- **State:** 1 flip-flop `swap_phase` (cleared on `Rst` or `FlushID`; held on any ID stall).
- **Phase 0 (`IF_ID.V AND is_swap AND NOT swap_phase`, no stall):** `SwapHold = 1` (`IF_ID_EN = 0`), `swap_sel = 0` → `Alu_Op = 0101 (PASS_B)` and `Rdst_mux = Rdst (= Ra)` → writes `Ra ← old Rb`; sets `swap_phase <= '1'`.
- **Phase 1 (`IF_ID.V AND is_swap AND swap_phase`):** `SwapHold = 0` (`IF_ID_EN = 1`, releases `IF/ID` for next instruction), `swap_sel = 1` → `Alu_Op = 1101 (PASS_A)` and `Rdst_mux = Rb` → writes `Rb ← old Ra`; sets `swap_phase <= '0'`.
- **`swap_fwd_inhibit` (HDU/EX1 → Forwarding Unit):** `ID_EX1.V AND ID_EX1.is_swap AND ID_EX1.swap_phase` (asserted **only in Phase 1**). Gates off **only the `EX1/EX2` (ALU-to-ALU) tap**, blocking Phase 0 from overwriting `old Ra` while preserving forwarding from older producers in `EX2/MEM`, `MEM/WB`, and the falling-edge RF.

### 6.4 Interrupt Control (HW & SW — No Nested Interrupts)

- **Scope:** **No nested interrupts** are required.
- **`INT_op[1:0]`:** `00` none, `01` HW (`M[1]`), `10` SW `INT 0` (`M[2]`), `11` SW `INT 1` (`M[3]`). Micro-op sequencing uses HDU `sw_int_step_q` / `hw_state_q`.
- **HW interrupt (`HWINT_IN`):** Rising edge latches `intr_pending <= '1'` (ignored while `halted = '1'`).
  1. **DRAIN:** `hw_draining = '1'` blocks **new Word-1 fetches** into `IF/ID` while letting any instruction already in `IF/ID` (including a 2-word op consuming Word 2 or an already-fetched/in-progress `SW INT` finishing both micro-ops) and `EX1..WB` drain until all five stage valids are `0` (in-flight redirects still update `PC_reg`).
  2. **µop 1 (`PUSH`):** Injects `MemWrite=1`, `ST_op=1`, `PUSH_CALL_INT=1`, `MemAddress_sel=01`, `MemData_sel=10`, `INT_op=01` → pushes `{Z, N, C, 17'b0, PC_reg[11:0]}` (`PC_reg + 0`) at `SP`, decrements `SP`.
  3. **µop 2 (`LOAD_PC`):** Injects `MemRead=1`, `MemAddress_sel=10`, `INT_op=01`, `LOAD_PC_MEM=1` → reads `M[1]` into `next_pc` under RET-class protection; clears `intr_pending` upon completion.
- **SW interrupt (`INT idx`):** Skips drain; holds `IF/ID` 1 cycle to issue µop 1 (`PUSH` with `PC + 1`, `INT_op = 10/11`), then µop 2 (`LOAD_PC_MEM` from `M[2 + idx]`) under RET-class protection. A `FlushID` from an older redirect resets `sw_int_step_q <= '0'`. Because `sw_int_active` is not gated off by `hw_draining`, an already-started `SW INT` always finishes µop 2 cleanly and never leaves an orphaned stack push.

### 6.5 Branch Prediction (`DYNAMIC_PREDICT : boolean` Generic)

Switching between static and dynamic modes is controlled by a single top-level VHDL generic **`DYNAMIC_PREDICT : boolean := false`** with **zero conflict** and **zero area overhead** in the static ranking build:

- **Unified EX2 equation (both modes, all 5 branch/jump ops):**
  - `mispredict = EX1_EX2.V AND EX1_EX2.Br_c AND (EX1_EX2.pred_taken XOR branch_taken)` (where `branch_taken = '1'` for `JMP`/`CALL`, and `Z`/`N`/`C` for `JZ`/`JN`/`JC`).
  - `ex2_redirect_target = BR_DST` when `branch_taken = '1'`, else `PC + 2` (recovery when `pred=1, actual=0`).
  - On `mispredict = '1'`, flush `IF/ID`, `ID/EX1`, and `EX1/EX2` and redirect `next_pc <= ex2_redirect_target`.
- **When `DYNAMIC_PREDICT = false` (mandatory static build for Quartus ranking):**
  - `if DYNAMIC_PREDICT generate` omits the 2-bit counter, the `IF_BR_DST` fetch mux input, the `pred_taken` pipeline FFs, and the `PC + 2` recovery mux (**0 extra ALMs, 0 extra FFs**).
  - `EX1_EX2.pred_taken` is constant `'0'`, so `mispredict` collapses automatically to `EX1_EX2.V AND EX1_EX2.Br_c AND branch_taken`: taken `JZ`/`JN`/`JC` and unconditional `JMP`/`CALL` all redirect to `BR_DST` in EX2 and flush 3 younger slots.
- **When `DYNAMIC_PREDICT = true` (dynamic prediction build — `rtl/fetch/dynamic_predictor.vhd` implemented & unit-verified):**
  - Single global 2-bit saturating counter (`00` Strong NT, `01` Weak NT, `10` Weak T, `11` Strong T), initialized to **`01` (Weak Not Taken)** on asynchronous active-high `rst` (overrides `global_en`) and trained in EX2 **only** on valid conditional branches (`Update_EN = EX1_EX2.V AND EX1_EX2.Br_c AND (Jump_sel /= "11")`).
  - No BTB/target cache: when a branch/jump (`JZ/JN/JC/JMP/CALL`) is in ID with `fetch_granted = 1` and `IF_ID_EN = 1`, Word 2 on `q` supplies `IF_BR_DST` directly.
  - `pred_intent = counter_pred` for `JZ`/`JN`/`JC`, and `'1'` (unconditional) for `JMP`/`CALL` (without consulting or training the counter). `dyn_id_redirect` qualifies `pred_intent` with `id_valid AND fetch_granted AND if_id_en AND (NOT flush_id) AND (NOT hw_draining)`. Whenever `dyn_id_redirect = '1'`, ID redirects `next_pc <= IF_BR_DST` immediately, and **`pred_taken_id = dyn_id_redirect`** is what latches into `ID/EX1.pred_taken` (the *actually accepted* redirect, never raw predictor intent, so `JMP`/`CALL` cannot skip EX2 correction if ID redirect was suppressed).
  - In EX2, `JMP`/`CALL` evaluate `1 XOR 1 = 0` (no second flush; `CALL` still pushes `PC + 2` cleanly in EX2 while `M[target]` is only in ID), and conditional branches flush 3 slots only on true mispredictions.

### 6.6 PC/CCR Priority & Estimated Cycle Penalties (To Be Measured in Integrated Simulation)

**PC event priority:** `1. Rst/boot` > `2. Valid LOAD_PC_MEM` > `3. Valid EX2 redirect/mispredict` > `4. Dynamic ID redirect` > `5. Local stall/hold` > `6. PC_reg + 1`.  
**CCR priority:** `1. Rst` > `2. Valid RTI restore (q[31:29])` > `3. Valid EX1 ALU write (CCR_en)` > `4. Valid EX2 taken JZ/JN/JC tested-flag clear`.

| Event | Extra Cycles | Notes |
|---|---:|---|
| ALU → ALU / `IN` → ALU | 0 | 3-tap forwarding |
| `LDD` → use / `POP` → use | 1 / 2 | `LDD` Word-2 slot absorbs 1 cycle |
| Any data memory access | 1 | Displaces 1 fetch (`fetch_granted = 0`) |
| 2-word instruction | 1 | Word-2 payload cycle |
| `SWAP` | 1 | 1-FF `swap_phase` held-word model |
| Static `JZ/JN/JC` NT / Taken | 1 / 3 | Includes Word-2 cycle |
| Static `JMP` / `CALL` | 3 / 4 | `CALL` push steals port on redirect edge |
| Dynamic correct Taken / Mispredict | 1 / 3 | `IF_BR_DST` taken directly from `q` in ID |
| `RET` / `RTI` | 4 | Protected through MEM `LOAD_PC_MEM` edge |
| SW `INT` / HW `INT` | ~5 / Drain + ~5 | 2 micro-ops + vector read |

---

## 7. Signal Naming Map (Cross-Reference)

| Master Spec Name | Phase 1 / Draw.io / `Architecture_Spec.md` Alias | Owner → Consumer |
|---|---|---|
| `q` | `Read data`, `Read_data[31:0]` | M10K RAM → IF/ID, ID/EX1.Imm, MEM/WB, PC, CCR |
| `PC_reg`, `next_pc` | `PC`, `fetch_pc_hold` (reused) | IF → RAM arbiter, IF/ID |
| `fetch_granted`, `fetch_kill`, `boot_st`/`boot_wait_q` | IF request bookkeeping & reset wait state | IF/HDU → IF/ID, ID/EX1.Imm, PC mux |
| `ex2_m_address`, `ex2_m_data`, `data_req` | `m_address`, `m_data`, `me_access` | EX2 combinational → RAM arbiter |
| `EX2_MEM.MemRead`, `LOAD_PC_MEM`, `RTI`, `OUT_en` | Response-side MEM controls | EX2/MEM → MEM/WB, PC mux, CCR, OUT_Reg |
| `Alu_Op[3:0]`, `swap_sel` | `Alu_Op`, `swap_phase & is_swap`, `swap_phase(Alu_ctrl)` | Control/EX1 → ALU, `Rdst` mux |
| `swap_fwd_inhibit` | HDU → Forwarding Unit (Phase 1 ALU-to-ALU inhibit) | HDU/EX1 → Forwarding Unit |
| `IF_BR_DST`, `BR_DST`, `pred_taken`, `mispredict` | Dynamic/static branch steering | Predictor/EX2 → IF, HDU |
| `Global_EN` | HLT register/RAM enable (no clock gating) | WB `halted` FF → all CPU state & M10K |

---

## 8. Verification Obligations & Planned Per-Unit Breakdown

**Verification & integration requirements:**
- **No RTL stage wrappers:** Keep `rtl/` flat per `Folder_Architecture.md` (`memory_stage.vhd` + `processor_top.vhd` + `de1soc_top.vhd`).
- **Incremental integration testbenches:** Run 3 focused boundary testbenches (`sim/tb/tb_if_id.vhd`, `sim/tb/tb_id_ex1_ex2.vhd`, `sim/tb/tb_ex2_mem_wb.vhd`) before `sim/tb/tb_processor_top.vhd`.
- **Full static regression:** Simulate all 29 instructions, 2-word boundaries, out-of-range address assertions, all forwarding taps (incl. `R0`), load-use, EX2/IF collisions, `SWAP` (incl. `ADD R1; ADD R2; SWAP R1,R2` and `POP; SWAP`), `CALL`/`RET`, `INT 0/1`/`RTI`, HW interrupt during 2-word/branch/`RET`/`SW INT`, `HLT` with in-flight writes, and reset `PC ← M[0]` (including reset while halted).
- **Assembler image formats:** `scripts/assemble.py` outputs **plain 4096-line `.hex`** (8 hex digits/line for ModelSim/GHDL `textio`) and **`.mif`** (for Quartus M10K init).
- **Integration generics:** `de1soc_top` and CPU benches expose `DYNAMIC_PREDICT : boolean := DYNAMIC_PREDICT_DEFAULT`. The board passes through `INIT_FILE : string := "program.mif"`; override it with a plain `.hex` for simulation.
- Verify the static build (`DYNAMIC_PREDICT = false`, ranking baseline) end-to-end first, then verify the already-implemented dynamic build (`DYNAMIC_PREDICT = true`) on full-CPU tests including loop prediction/mispredict recovery.
- Confirm in **Quartus Prime Lite 16.1.0.196** (`5CSEMA5F31C6`, default settings) Flow Summary: `Total block memory bits = 131,072` (non-zero M10K blocks), zero inferred latches, `.sof` generated, and clean ModelSim `.do` waveform (`R0`–`R7`, `PC`, `SP`, `CCR`, `clk`, `Rst`, `HWINT_IN`, `IN_Port`, `OUT_Port`).

**Per-unit contracts under `docs/units/` (mapped 1-to-1 to `Folder_Architecture.md`):**
1. `01_Packages_and_ISA.md` (`rtl/pkg/isa_pkg.vhd`, `config_pkg.vhd`, `scripts/assemble.py`)
2. `02_Fetch_Stage_IF.md` (`rtl/fetch/pc_reg.vhd`, `pc_mux.vhd`, `if_id_reg.vhd`, `dynamic_predictor.vhd`)
3. `03_Decode_Stage_ID.md` (`rtl/decode/control_unit.vhd`, `register_file.vhd`, `id_ex1_reg.vhd`)
4. `04_Hazard_Detection_Unit.md` (`rtl/decode/hazard_detection_unit.vhd`)
5. `05_Forwarding_Unit.md` (`rtl/decode/forwarding_unit.vhd`)
6. `06_Execute1_Stage_EX1.md` (`rtl/execute1/alu.vhd`, `ccr.vhd`, `ex1_ex2_reg.vhd`)
7. `07_Execute2_Stage_EX2.md` (`rtl/execute2/branch_unit.vhd`, `target_adder.vhd`, `stack_pointer.vhd`, `ex2_mem_reg.vhd`)
8. `08_Memory_Stage_MEM.md` (`rtl/memory/m10k_wrapper.vhd`, `memory_stage.vhd`, `mem_wb_reg.vhd`)
9. `09_WriteBack_and_Halt_WB.md` (`rtl/writeback/writeback_mux.vhd`)
10. `10_Top_Level_Verification_and_Quartus.md` (`rtl/top/processor_top.vhd`, `board/de1soc_top.vhd`, `sim/*`, `quartus/*`)
