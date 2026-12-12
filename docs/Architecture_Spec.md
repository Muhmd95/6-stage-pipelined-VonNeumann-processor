# Processor architecture specification

**Status:** implementation specification for the next unit-by-unit breakdown.  
**Primary source:** `Phase1_Arch_Project.pdf` (Phase 1, pages 2–14).  
**Complementary source:** `Design_Description.md` (the page-1 design explanation).  
**Precedence:** Phase 1 wins when the two original sources disagree. The later user decisions in §6 and §7 supersede Phase 1's falling-edge RAM and the note's underspecified SWAP forwarding rule. A design-note detail is included when it fills a gap and is identified as such. Items that cannot safely be derived are collected in §15; they are not silent RTL requirements.

This file is the single working reference for the architecture. The Phase 1 PDF remains the authoritative record if this transcription is questioned. Signal names preserve those in Phase 1 where possible; aliases from the design note are explicitly mapped below. The processor drawing is Phase 1 page 14. The design note describes an earlier named schematic export; do not treat its claims about that export as independent proof of a wire in the current `Final-Design.drawio.xml`.

## 1. Machine contract and organization

- Six stages: **IF → ID → EX1 → EX2 → MEM → WB**, with five pipeline registers: IF/ID, ID/EX1, EX1/EX2, EX2/MEM, MEM/WB.
- 32-bit instruction and data words. Word 1 encodes the instruction. Eleven of the 29 instructions have a full 32-bit word 2. The payload is data, never an opcode.
- Eight architectural registers, addressed with three bits in the low bits of each five-bit register field. Unused bits/fields are zero. The design note treats `R0` as hardwired zero; Phase 1's branch adder also relies on a zero base. Verify this in the RTL interface (§15).
- `PC` is carried as a **32-bit field** through the pipeline. Memory is a single shared, synchronous **4K × 32** port (131,072 bits). **User decision:** every instruction fetch, vector, stack or data access must resolve to word address `0..4095`; an out-of-range computed address is invalid program behavior. No architectural wraparound or trap behavior is promised. The assembler/testbench should flag invalid constant targets/vectors and simulations should assert on invalid dynamic addresses.
- `SP` is a stack counter, initialized to 4095 according to the design note. Stack direction is down for PUSH/CALL/INT and up for POP/RET/RTI. Phase 1 puts SP update in EX2.
- `CCR` is exactly three architectural bits: `Z`, `N`, `C` (confirmed by the user). The interrupt stack word is `[31:29]={Z,N,C}`, `[28:12]=0`, `[11:0]=PC_save`. RTI restores all three flags from `[31:29]` and the PC from `[11:0]`. Legal PC addresses are only `0..4095`, so the saved 12 bits retain the complete legal address.
- A single register-file write port forces SWAP to issue two writes. The normal register file has two read ports. IN is sampled through the EX1 input mux; OUT is written in MEM through `OUT Reg`/`OUT_en`.
- All CPU state and the single-port M10K use the **rising edge of the same `clk`** (later user decision). `Global_EN` is a register/port enable for HLT, not a clock gate. Normal hazards use **local** stage holds, bubbles and flushes so older instructions can continue.
- The final Quartus build targets the course-required **DE1-SoC (Cyclone V, `5CSEMA5F31C6`)**. This user decision supersedes the DE1-CV device named in the complementary design note.

### Reset and boot

The input/interrupt table supplied by the user fixes the vector semantics: on reset, **`PC ← M[0]`**; on hardware interrupt, **`PC ← M[1]`**; on `INT index`, **`PC ← M[index+2]`**, where `index` is 0 or 1. Here `M[x]` means the **contents** of memory word x. Therefore `M[0]` contains the starting instruction address and is not itself decoded as the first instruction; `M[1]`, `M[2]` and `M[3]` contain handler addresses. Those contents must be valid RAM word addresses (`0..4095`). With rising-edge synchronous RAM, the reset controller requests word 0 and uses its own next-cycle state to install PC before starting the first instruction fetch.

## 2. Instruction encoding and semantics

Word 1: `opcode[31:26] | Ra[25:21] | Rb[20:16] | Rdst[15:11] | misc[10:6] | funct[5:0]`. Register IDs occupy the low three bits of their five-bit fields. `0` in the table means the entire field is zero. `—` means the field is unused/zero. All word-2 values are full 32-bit words. `W` is the number of words, while the decode control `w` is 1 for a two-word instruction.

| Instruction | opcode | Ra | Rb | Rdst | misc | funct | W | Architectural effect / word 2 |
|---|---|---|---|---|---|---:|---:|---|
| NOP | `000000` | — | — | — | — | `000000` | 1 | No state change. The all-zero word is NOP. |
| SETC | `001000` | — | — | — | — | `000000` | 1 | `C ← 1`; other flags preserved. |
| HLT | `001001` | — | — | — | — | `000000` | 1 | Freeze CPU state until reset via `Global_EN`. |
| SWAP `d,s` | `001010` | d | s | d | `00000` | `000000` | 1 | Exchange old `R[d]` and old `R[s]` with two writes; flags unchanged. |
| LDD `d,off(a)` | `010001` | a | 0 | d | `00000` | `000000` | 2 | `R[d] ← M[R[a]+off]`; word 2 is a 32-bit signed offset. |
| IN `d` | `010010` | 0 | 0 | d | `00000` | `000000` | 1 | `R[d] ← IN_Port`, sampled in EX1 and carried to WB. |
| POP `d` | `010101` | 0 | 0 | d | `00000` | `000000` | 1 | Increment SP, then load `R[d] ← M[new SP]`. |
| STD `s,off(a)` | `011001` | a | s | 0 | `00000` | `000000` | 2 | `M[R[a]+off] ← R[s]`; word 2 is a 32-bit signed offset. |
| OUT `s` | `011010` | 0 | s | 0 | `00000` | `000000` | 1 | `OUT_Port ← R[s]` in MEM. Phase 1 encodes source in **Rb**. |
| PUSH `s` | `011101` | 0 | s | 0 | `00000` | `000000` | 1 | Store `R[s]` at old SP, then decrement SP. |
| JZ `target` | `100000` | — | — | — | — | `000000` | 2 | If `Z=1`, jump to absolute word index and clear Z; word 2 is target. |
| JN `target` | `100001` | — | — | — | — | `000000` | 2 | If `N=1`, jump and clear N; word 2 is target. |
| JC `target` | `100010` | — | — | — | — | `000000` | 2 | If `C=1`, jump and clear C; word 2 is target. |
| JMP `target` | `100011` | — | — | — | — | `000000` | 2 | Unconditional jump to absolute target in word 2; flags unchanged. |
| CALL `target` | `100111` | — | — | — | — | `000000` | 2 | Push `PC+2`, decrement SP, jump to absolute target in word 2. |
| RET | `101000` | — | — | — | — | `000000` | 1 | Increment SP, then load PC from `M[new SP]`. |
| RTI | `101001` | — | — | — | — | `000000` | 1 | Increment SP; restore PC and CCR from `M[new SP]`. |
| INT `idx` | `101010` | — | — | — | bit 6 = idx | `000000` | 1 | Push packed state with `PC+1`; load PC from `M[2+idx]`. |
| ADD `d,a,b` | `110000` | a | b | d | `00000` | `111000` | 1 | `R[d] ← R[a]+R[b]`; update Z,N,C. |
| SUB `d,a,b` | `110000` | a | b | d | `00000` | `111001` | 1 | `R[d] ← R[a]−R[b]`; update Z,N,C. |
| CMP `a,b` | `110000` | a | b | 0 | `00000` | `110001` | 1 | Subtract for flags Z,N,C; no register write. |
| AND `d,a,b` | `110000` | a | b | d | `00000` | `101010` | 1 | `R[d] ← R[a] & R[b]`; update Z,N; preserve C. |
| NOT `d` | `110000` | d | 0 | d | `00000` | `101011` | 1 | `R[d] ← ~R[d]`; update Z,N; preserve C. |
| INC `d` | `110000` | d | 0 | d | `00000` | `111100` | 1 | `R[d] ← R[d]+1`; update Z,N,C. |
| MOV `d,s` | `110000` | s | 0 | d | `00000` | `001101` | 1 | `R[d] ← R[s]` via A pass; flags unchanged. Phase 1 prose says Rb once, but its encoding is Ra. |
| IADD `d,s,imm` | `111000` | s | 0 | d | `00000` | `111000` | 2 | `R[d] ← R[s]+imm`; update Z,N,C; word 2 is signed value. |
| LDM `d,imm` | `111000` | 0 | 0 | d | `00000` | `001101` | 2 | `R[d] ← imm` via B pass; flags unchanged. |
| SHL `d,imm` | `111000` | d | 0 | d | `00000` | `111110` | 2 | Shift left by `imm[4:0]`; update Z,N,C. |
| SHR `d,imm` | `111000` | d | 0 | d | `00000` | `101111` | 2 | Shift right by `imm[4:0]`; update Z,N; preserve C. |

The design note's statement that all immediate-consuming operations use EX1 `PASS_B` cannot apply to IADD/SHL/SHR: those must perform their named arithmetic/shift operations and update flags. `PASS_B` is appropriate for LDM and for transferring a branch target or memory offset through EX1 to the EX2 adder. The full 32-bit word 2 must not be reduced to a 16-bit immediate without revising this ISA and assembler together.

## 3. Stage behavior and datapaths

### IF and PC

One shared memory port fetches the word at PC when an EX2 data request does not own it. The normal sequential path increments PC by one word. `W`/cargo sequencing captures word 2 for a two-word instruction; the payload never enters opcode decode. Every flush clears `W`. A data request has priority over IF; on collision IF holds the same PC and retries. With rising-edge synchronous RAM, IF/ID captures a valid fetch result one edge after its request, with the saved fetch PC. `PC_en` and `IF/ID_EN` are local holds, not `Global_EN` deassertions.

The static baseline predicts conditional branches not taken. An optional global two-bit predictor can redirect IF through `pred_taken`/`IF_BR_DST` (§9). Return, RTI, interrupt vector load and reset outrank ordinary branch/prediction choices. The exact mux priority for simultaneous exceptional events is in §11.

### ID and register file

Decode `opcode` and `funct`, read two source registers, capture the instruction PC and cargo, and generate EX1, EX2, MEM and WB control groups. Preserve source/destination IDs for hazards and forwarding. The register file must define same-edge WB-write/ID-read behavior under the rising-edge clock; use explicit WB-to-ID bypass or stall if the inferred register file does not provide write-first semantics. A write to hardwired R0, if adopted, is discarded.

### EX1: ALU, input and flags

Forwarded A/B operands feed ADD, SUB/CMP, AND, NOT, INC, MOV, IADD, LDM, SHL, SHR and SWAP pass paths. `ALUSrcA_Sel`/`ALUSrcB_Sel` are the design-note names for source selection. The Phase 1 three-bit `Alu_Op` values are: `000 ADD`, `001 SUB`, `010 AND`, `011 NOT`, `100 INC`, `101 pass/MOV`, `110 SHL`, `111 SHR`. The table also calls SETC and SWAP pass operations by name; **all eight values are occupied**, so extra PASS_A/PASS_B choices require source-context muxing or a wider/separate control, not a claimed spare code.

`CCR_en` selects no write (`00`), C-only SETC (`01`), Z/N (`10`) or Z/N/C (`11`) in the Phase 1 control table. RTI has `11` there but its flags come from memory, not an EX1 ALU calculation. Normal EX1 flag writes must be qualified by instruction validity and flush status. IN selects `IN_Port` into the result carried to WB. The design note uses an EX1 result field `Alu_out / IN data`; no separate immediate field is carried after EX1.

### EX2: target/address, stack and branch

The unified EX2 address form is `E2_add = R1_sel + EX1_result`, where `R1_sel=R[a]` for LDD/STD and zero for JZ/JN/JC/JMP/CALL. Branch targets are absolute word indices from word 2. The source note describes this as a proposed datapath refinement; the ISA behavior is Phase 1. A carried PC and `PC_addend_sel` select `+0` (HW interrupt save), `+1` (SW INT save) or `+2` (CALL return address and correction after a wrongly predicted taken branch). No separately pipelined `PC+2` field is in Phase 1's register lists.

EX2 resolves conditional flags and branch outcome. Only a **valid taken** JZ/JN/JC clears its own tested flag; JMP does not clear flags. A flushed younger EX1 instruction cannot write flags. If a valid younger EX1 flag writer and an older branch clear the same bit on one edge, the exact precedence must be implemented and tested; the complementary note proposes younger EX1 wins (§15).

EX2 updates SP. PUSH/CALL/INT write at old SP then decrement. POP/RET/RTI increment SP and read at new SP; an RTL implementation must address `old SP+1` for that read. Phase 1's `M[SP++]` shorthand is not a precise edge-order definition.

### MEM and WB

The EX2 combinational request path owns the sole RAM port for any valid load/store, PUSH/POP, CALL/RET/RTI or interrupt micro-op; this is the rising-edge bypass described in §6. `MemRead`/`MemWrite`, address and write data go **directly from EX2 to the RAM arbitration mux**, bypassing EX2/MEM. Qualify them with the current valid EX1/EX2 instruction and kill/issue enables; a flushed instruction must never cause a memory side effect. `MemAddress_sel` chooses computed address, stack address, or interrupt vector. `MemData_sel` chooses register/store data, CALL return PC, or packed interrupt state. EX2/MEM captures response metadata at the same edge as the RAM request. `LOAD_PC_MEM` applies only to a valid read response and supplies the returned/vector PC. OUT writes `OUT Reg` only for a valid OUT in MEM.

WB selects `Alu_out/IN data` or memory read data with `MemtoReg`; `Reg_Write` and `MEM/WB.V` qualify the register-file write. IN should use the EX1 input result, despite the `IN` row's `MemtoReg=1` in Phase 1 page 9: IN has no RAM read on page 10, so selecting memory data would be incorrect. The corrected control is specified in §6.

## 4. Pipeline registers and validity

Phase 1 gives the following physical field budgets. Field names and widths below are transcribed; the `V(n)` bit is included in each total. A stage register with `V=0` is a bubble, and its side-effect controls are ignored.

| Boundary | Fields (bits) | Total |
|---|---|---:|
| IF/ID | Instruction 32; PC 32 | 64 |
| ID/EX1 | WB 2; MEM 6; EX2 10; EX1 9; PC 32; R1 32; R2 32; Immediate/Cargo 32; Rsrc1 3; Rsrc2 3; Rdst 3; INT_VEC 1; V(0) 1 | 166 |
| EX1/EX2 | WB 2; MEM 6; EX2 10; PC 32; R1 32; R2 32; Alu_out/IN data 32; INT_VEC 2; Rdst 3; V(1) 1 | 152 |
| EX2/MEM | **Phase 1 baseline:** WB 2; MEM 6; m_address 32; m_data 32; Alu_out 32; Rdst 3; V(2) 1. **Revised:** omit m_address, m_data, MemRead and MemWrite as RAM request registers; carry WB/result/destination/valid plus read-response, return/RTI/OUT metadata needed at the next edge. | 108 baseline; revised width TBD |
| MEM/WB | WB 2; Memory Read Data 32; Alu_out 32; Rdst 3; V(3) 1 | 70 |

The original listed fields sum to the printed totals. The revised EX2/MEM carries the ordinary WB/result/destination/valid and response-side `MemRead`, `LOAD_PC_MEM`, `RTI`, `OUT_en` controls; it is **not** a registered RAM request. Address and write data need not be latched there. `IF/ID` has no explicit valid bit in its 64-bit count even though ID flush/hold are required. Optional predictor metadata, SWAP phase/source preservation and interrupt state are also absent from these budgets. Derive final RTL widths from actual fields. Each boundary needs local enable, bubble and flush behavior. Holds must freeze only the affected younger stages; older valid entries continue to drain. On reset/flush, clear all valid/side-effect state even if data bits are unspecified.

## 5. Control signal groups and meanings

| Group | Phase 1 fields | Required use |
|---|---|---|
| EX1, printed 9 bits | `Alu_Op[2:0]`, `CCR_en[1:0]`, `IN_en`, `swap_phase`, `is_swap`, `w` | ALU operation/source context, flag mask, input select, SWAP half, cargo presence. The field widths sum to 9. |
| EX2, printed 10 bits | `Jump_sel[1:0]`, `Br_c`, `MemAddress_sel[1:0]`, `MemData_sel[1:0]`, `ST_op`, `PUSH/INT_push`, `CALL` | Branch/condition selection, address and store-data muxes, stack update. Field widths sum to 10. |
| MEM, 6 bits in Phase 1 | `MemRead`, `MemWrite`, `OUT_en`, `LOAD_PC_MEM`, `RET`, `RTI` | Revised timing: `MemRead`/`MemWrite` are EX2→RAM request strobes; response-side `OUT_en`, `LOAD_PC_MEM`, `RET`, `RTI` remain aligned with EX2/MEM metadata. Do not replay the strobes from EX2/MEM. |
| WB, 2 bits | `Reg_Write`, `MemtoReg` | Register-file write and result source. |
| Pipeline/HDU | `PC_en`, `IF/ID_EN`, `FlushID`, `FlushE1`, `BubbleE1`, `Global_EN`, stage valids | Local hazard control, kill and global halt. |

The Phase 1 control tables on pages 9–11 are the raw decode reference. The compact table below records the **effective architectural decode**, resolving documented errors. `R`/`W` are RAM controls, `RW` is register write, `MR` is MemtoReg, `F` is CCR mask, `S` is stack action. A dash means no effect. Every row is valid-qualified. These are per-instruction controls; PC/IF-ID enable is **not** a fixed opcode property because it also depends on hazards.

| Instruction(s) | EX1/result | RW/MR | F | RAM R/W | S / MEM or control action |
|---|---|---|---|---|---|
| NOP | — | 0/0 | — | 0/0 | — |
| SETC | set C | 0/0 | C | 0/0 | — |
| HLT | — | 0/0 | — | 0/0 | deassert Global_EN after valid HLT takes effect |
| SWAP | phase 0 pass A, phase 1 pass **saved old B** | 1/0 each phase | — | 0/0 | two destination writes, one per phase |
| LDD | pass offset; EX2 adds base | 1/1 | — | 1/0 | computed address |
| IN | input mux | **1/0** | — | 0/0 | input result carried to WB; overrides erroneous PDF MR=1 |
| POP | — | 1/1 | — | 1/0 | SP+1, read new top |
| STD | pass offset; EX2 adds base | 0/0 | — | 0/1 | computed address; store Rb |
| OUT | pass Rb toward output | 0/0 | — | 0/0 | `OUT_en` in MEM |
| PUSH | — | 0/0 | — | 0/1 | write Rb at old SP, then SP−1 |
| JZ/JN/JC | pass target | 0/0 | tested flag cleared **if taken** | 0/0 | EX2 condition; redirect on taken/mispredict |
| JMP | pass target | 0/0 | — | 0/0 | unconditional EX2 redirect |
| CALL | pass target | 0/0 | — | 0/1 | push `PC+2`, then SP−1; redirect |
| RET | — | 0/0 | — | 1/0 | SP+1; `LOAD_PC_MEM` |
| RTI | — | 0/0 | restore CCR | 1/0 | SP+1; `LOAD_PC_MEM` and `is_RTI` |
| INT | — | 0/0 | — | µop 1: 0/1; µop 2: 1/0 | push packed state, then load vector PC |
| ADD/SUB/CMP | arithmetic | 1/0 except CMP 0/0 | Z,N,C | 0/0 | — |
| AND/NOT | logic | 1/0 | Z,N | 0/0 | — |
| INC | add one | 1/0 | Z,N,C | 0/0 | — |
| MOV | pass Ra | 1/0 | — | 0/0 | — |
| IADD | add Ra and word 2 | 1/0 | Z,N,C | 0/0 | — |
| LDM | pass word 2 | 1/0 | — | 0/0 | — |
| SHL | left shift by word 2[4:0] | 1/0 | Z,N,C | 0/0 | — |
| SHR | right shift by word 2[4:0] | 1/0 | Z,N | 0/0 | — |

Phase 1 page 10 prints `MemAddress_sel` codes `00` for computed/default, `01` for stack and `10` for interrupt vector; `MemData_sel` uses `00` store/register data, `01` CALL return PC, `10` packed interrupt state. Page 10 has `JN/JC` address select `01` despite no RAM access; their select is a don't-care and must not trigger a memory request. It also prints `IN_Port` in the memory address column while `MemRead=0`; IN belongs to the EX1 input mux. Phase 1 page 11's per-opcode `PC_en`/`IF/ID_EN` zeroes for ordinary memory instructions describe anticipated holds, not permanent decode values. The HDU owns these enables.

## 6. Memory and timing contract — all rising edge

**Later user decision:** `m_address`, `m_data`, `MemRead` and `MemWrite` bypass EX2/MEM as RAM **request** signals. This is feasible for a synchronous single-port RAM. EX2 calculates and presents a valid request before edge **E**; both RAM and EX2/MEM sample at E. EX2/MEM keeps ordinary response-side controls and WB metadata, while the RAM output `q` appears **after E**. At edge **E+1**, MEM/WB or the PC/CCR load logic can capture that response. Thus the bypass removes a registered request delay; it does **not** make a synchronous read available before the same rising edge that requested it.

**Latency clarification:** E to E+1 is **one clock period and one MEM-stage cycle**, not two memory-operation cycles. The address/control are prepared during EX2 *before* MEM begins; the RAM samples them at E, and the data travels through MEM to be latched at E+1. Another independent request can be sampled at E+1, so the port can accept one access per cycle after filling. Do not put another output register after the M10K `q`, because that would add a cycle. A dependent instruction may still stall for the load value, and a data request still displaces one instruction fetch on the single port.

| Interval/edge | Data and control |
|---|---|
| Before E | EX1/EX2 holds the valid instruction. Combinational EX2 forms address, write data, read/write request and stack/branch effects. Arbitration grants the RAM port to a valid EX2 data access, otherwise to IF fetch. |
| At E | RAM samples granted address/data/write enable on `rising_edge(clk)`. EX2/MEM captures ordinary response-side `MemRead`/`LOAD_PC_MEM`/`RTI` and WB metadata. A granted write commits once at E; never replay it from EX2/MEM. IF records whether fetch was granted and its request PC. |
| After E | Synchronous RAM read output `q` belongs to the request granted at E. It may feed combinational response routing, but no state sampled at E can use the new `q`. |
| At E+1 | MEM/WB captures valid load data; `LOAD_PC_MEM` may install a valid return/vector PC and RTI flags. IF/ID may capture a granted instruction word with its saved fetch PC. RAM may simultaneously accept the next unrelated request. |

Use one arbiter and the **already pipelined control bits** to identify the RAM output. Let `ex2_issue` mean the current EX2 operation will actually advance/commit at E, including stall/flush qualification. Then `data_req = EX1_EX2.V AND ex2_issue AND (MemRead OR MemWrite)`; `ram_addr = data_req ? ex2_m_address : if_pc`; `ram_wren = data_req AND MemWrite AND NOT reset`. `ram_data` comes directly from `ex2_m_data`. A blocked IF request does not advance PC or IF/ID and retries its same fetch PC. IF/ID uses only a previously granted fetch result, not every change on `q`. A flush invalidates a pending wrong-path fetch; it cannot undo an already committed older store.

### Response routing using pipeline controls

There is **no separate multi-kind RAM tag or new RAM port**. The EX2/MEM copy of existing controls identifies data responses. The IF path needs to remember that its request won arbitration: `fetch_granted` (one registered bit), the requested PC (`fetch_pc_hold`, 32 bits unless safely reused from an existing register), and whether that request was for word 2 (`fetch_is_cargo`, one bit unless the existing `W` state is already aligned to that request). These are IF request bookkeeping, not fields stored in RAM. `ex2_issue` and `data_req` are combinational enable wires, not additional pipeline state.

| Request actually granted at edge E | Signals/state saved at E | Condition checked before edge E+1 | Destination for `q` at E+1 |
|---|---|---|---|
| IF word 1 | `fetch_granted=1`; `fetch_is_cargo=0`; `fetch_pc_hold=PC` | `fetch_granted AND NOT fetch_kill AND NOT fetch_is_cargo` | IF/ID instruction and its saved PC. |
| IF word 2 | `fetch_granted=1`; `fetch_is_cargo=1`; `fetch_pc_hold=PC` | `fetch_granted AND NOT fetch_kill AND fetch_is_cargo` | Cargo Reg; never opcode Decode. |
| LDD/POP read | Existing `EX2/MEM.V=1`, `MemRead=1`, `LOAD_PC_MEM=0`, `Reg_Write=1`, destination and WB controls; `fetch_granted=0` | `EX2/MEM.V AND MemRead AND Reg_Write AND NOT LOAD_PC_MEM` | MEM/WB load data for that destination. |
| RET/RTI/HW/SW vector read | Existing `EX2/MEM.V=1`, `MemRead=1`, `LOAD_PC_MEM=1`, `RTI` as appropriate; `fetch_granted=0` | `EX2/MEM.V AND MemRead AND LOAD_PC_MEM` | PC from `q[11:0]`; also CCR from `q[31:29]` if `RTI=1`. |
| Reset read of `M[0]` | Reset controller enters its `boot_wait_q` state; normal fetch/data issue suppressed | `boot_wait_q` | Initial PC from `q[11:0]`; then enable IF. |
| Store or idle | `fetch_granted=0`; `EX2/MEM.MemRead=0` | No read condition true | Ignore `q`. |

`fetch_kill` above is the existing flush/reset/redirect condition applied to the pending IF response, not a required extra flip-flop. The arbiter makes a data request and a fetch grant mutually exclusive. The `MemRead` copy in EX2/MEM is **response-side control only**; the RAM request strobe still bypasses EX2/MEM. A branch/return/reset invalidates a pending wrong-path fetch. If IF/ID cannot accept a returned fetch, either hold that word and its PC in an existing slot or add a one-entry skid buffer; do not silently lose it. This backpressure choice is separate from the response-routing signals.

The interface still has a logical MEM stage: it consumes the RAM response and performs OUT/return/RTI handling. It simply has no registered RAM request. Existing Phase 1 one-cycle memory penalties and four-cycle return window are **provisional** under this revised schedule; derive them from a cycle trace. There is no memory-to-memory forwarding. Loaded data reaches EX1 only after its read response is available. The RAM and CPU use one ungated rising-edge clock; `Global_EN` is for HLT, while local holds control hazards. Keep the RAM array/output reset-free if required for M10K inference. Confirm output latency, read-during-write mode and single-M10K inference in Quartus. This is an architecturally feasible schedule, not a claim of timing closure or unchanged CPI.

Issuing a read one stage earlier from EX1 is a possible **further pipeline redesign**, not required to obtain the one-cycle MEM behavior above. It would require the full effective address in EX1 (changing the current EX1 pass-offset/EX2 add split), earlier stack/vector addresses, forwarding into that address calculation and early port arbitration. Speculative EX1 writes must be suppressed if an older EX2 branch/return flushes them. An EX1 request can move the response earlier in the pipeline, but cannot remove synchronous RAM latency or the shared-port collision. Keep EX2 issue as the current design unless a cycle trace shows an actual extra wait to remove.

## 7. Hazards, holds, forwarding and priority

| Hazard | Required behavior | Phase 1 indicative penalty |
|---|---|---|
| ALU producer → EX1 consumer | Forward nearest valid producer from EX2/MEM or MEM/WB as appropriate; never forward a killed instruction. | 0 |
| Load → EX1 consumer (including store operand) | Hold younger consumer until RAM result can be forwarded to EX1; older load continues. | Phase 1 page 5 gives LDD/POP 2 cycles and an undefined “LDDI” 1 cycle; count must be remeasured with word-2 fetch separated. |
| Fetch versus EX2 data request | Data request gets port; hold IF PC/request state and retry fetch. | At least one displaced fetch request per access; exact CPI depends on response pipeline. |
| Two-word cargo | Capture word 2, suppress decode of payload, clear cargo state on flush. | 1 extra fetch word |
| SWAP one write port | Hold/reissue SWAP halves, write two registers, preserve both old values. | 1 extra issue cycle |
| Stack/return/interrupt | Hold or flush younger instructions while the controlling operation reaches the needed stage. | Return/RTI ~4; HW interrupt drain + 2 µops |
| Branch | Static: taken branch kills three younger slots. Dynamic: **misprediction** kills three; correct prediction kills none. | 0/3 depending on mode and outcome |

Forwarding compares each EX1 source ID with valid older producer destination IDs (`Prod_ID[11:0]` is the Phase 1 aggregate label) and chooses the nearest **available** value. A load's address/ALU output is not its data. Forwarding from RAM goes to EX1 operands, not directly into another memory write port. Source IDs for OUT, PUSH and STD must match their Ra/Rb encodings. The complementary note names `FwdA`/`FwdB` as abstract mux selects and lists `Forward_EX1/EX2`, `Forward_EX2/MEM`, `Forward_MEM/WB` taps.

**New required connection:** `swap_fwd_inhibit` is a one-bit output of the Hazard Detection Unit and input of the Forwarding Unit. Assert it **only for the second SWAP issue** (state `PHASE 1`, `swap_phase=1`, with `is_swap` and valid/issue qualification). On the first issue (`PHASE 0`), normal forwarding selects the most recent **A and B** values, including values from older instructions. Capture both selected values into the held Decode operands on that issue, then keep them stable for the second issue; this is the user's chosen old-value path, with no dedicated `SwapTemp`. When `swap_fwd_inhibit` is high, the Forwarding Unit disables the **ALU-to-ALU bypass into the second issue's B input**, so it uses held old Rb rather than the first issue's new Rb. Unrelated instructions are unaffected. If an older load is not yet forwardable, the normal load-use hold must delay the first issue and operand capture.

Use this priority for a stage's state change: reset/kill of an invalid or wrong-path operation; valid exceptional PC load/return/interrupt; valid branch correction; local hazard hold; normal advance. A precise priority matrix for simultaneous interrupt, branch and return still needs a cycle-level test. Side effects always require the instruction's valid bit and its phase/commit qualification.

## 8. SWAP control

Phase 1 page 13 gives `swap_st`: `00 IDLE → 01 PHASE 0 → 11 PHASE 1 → 00`. These are the first and second SWAP issues, respectively. `SwapHold` is a hold/bubble action; `swap_phase` is a different state bit. The destination mux select is `swap_phase AND is_swap`. The HDU separately drives `swap_fwd_inhibit` to the Forwarding Unit **only on the second issue (`PHASE 1`)**. The held Decode operand values remain unchanged by the first issue's register-file write.

The second issue reaches EX1 **before** the first issue reaches WB, so the first write has not yet overwritten the register file when the second value is selected. The actual risk is the first issue's `Alu_out` being forwarded into the second issue instead of held old Rb. An immediately preceding `ADD` writing either Ra or Rb is handled because the first issue forwards **both** current operands and refreshes both held Decode operands. The operand-hold register needs a capture enable for the first issued SWAP half and a hold enable for the second; merely forwarding into a transient EX1 mux without capturing its output would not refresh the held value. A bubble must not advance in place of the second SWAP issue; it occupies a separate invalid pipeline slot.

| Phase | ALU/result | Destination | Required source preservation |
|---|---|---|---|
| 0 | forwarded current Ra (`PASS_A`) | Rb | Normal forwarding selects both current Ra/Rb; capture both selected values into held Decode operands. |
| 1 (second issue) | **held old** Rb (`PASS_B`) | Ra | `swap_fwd_inhibit` blocks phase-0 new Rb from replacing held old Rb. |

`Reg_Write` is asserted for each valid phase; CCR remains unchanged. The held instruction must not be issued a third time, and a wrong-path SWAP must not write either half. Phase 0/1 need distinct valid tags or equivalent commit gating through WB; the single port must receive at most one write per edge. With same-register operands, behavior is a no-op value-wise but should still obey control timing.

## 9. Branches and predictor

The mandatory static mode uses predict-not-taken. JZ/JN/JC resolve in EX2; a taken branch redirects to the absolute word-2 target and flushes IF/ID, ID/EX1 and EX1/EX2, clearing `W`. JMP/CALL are unconditional EX2 redirects with the same three younger slots in static mode. CALL's return value is `PC+2`.

The optional dynamic mode is a **single global saturating two-bit counter** for conditional branches. States `00/01` predict not taken; `10/11` predict taken. On not taken, decrement toward `00`; on taken, increment toward `11`. **Every two-word instruction uses the same word-2 capture into the Immediate/Cargo field of ID/EX1.** For JZ/JN/JC/JMP/CALL, this field supplies `IF_BR_DST` once cargo-valid is set; no target cache is needed. A conditional branch redirects early only when `pred_taken=1`. JMP and CALL are unconditional, so in the **dynamic build** they redirect from the same cargo target as soon as it is valid, without consulting the two-bit counter. The **mandatory static baseline** retains Phase 1's EX2 redirect/three-slot flush for JMP/CALL; its cargo capture hardware is identical. The prediction associated with a conditional branch must travel to EX2 so the resolved valid branch can compare its **own** prediction with actual `branch_taken`; a current global counter output at EX2 is insufficient. Phase 1's shorthand is `mispredict = pred_taken XOR branch_taken`, but qualify this by valid conditional branch and a meaningful stored prediction. Do not XOR JMP/CALL outcomes with the conditional predictor bit.

| Predicted | Actual | EX2 action |
|---:|---:|---|
| 0 | 0 | Continue; train toward not taken. |
| 0 | 1 | Redirect to `BR_DST`; kill three younger slots; train toward taken. |
| 1 | 0 | Redirect to branch `PC+2`; kill three younger slots; train toward not taken. |
| 1 | 1 | Continue predicted path; train toward taken. |

The HDU gets `mispredict` for conditional branches, not a direct `branch_taken` flush wire, in the dynamic design. Correct prediction costs zero **flush** cycles; the normal second-word fetch still occurs. The predictor-off build must still pass all ISA tests. Verify that a cargo-valid target reaches the fetch address mux before the rising edge issuing the redirected fetch, and that the branch's prediction bit/PC stay aligned with it through EX2 (§15).

## 10. Interrupts and returns

`INT_op[1:0]` is an interrupt kind/index, not a micro-op number: `00` none, `01` hardware, `10` software index 0, `11` software index 1. `int_step`/internal HDU state sequences the two micro-ops. Software INT is one ISA word, while its implementation uses two memory operations. Each micro-op presents its RAM request from EX2 before the rising edge and carries its response metadata through EX2/MEM; the LOAD_PC response is consumed on the following rising edge.

| State | Work and controls | Exit/younger-instruction rule |
|---|---|---|
| IDLE | Normal instruction flow. | HW request → DRAIN; valid SW INT → PUSH. |
| DRAIN (HW) | Keep `Global_EN=1`; hold incoming fetch, bubble ID/EX1; allow older operations, including redirects, to finish. | Proceed only when all pipeline valids are zero **and `W=0`**. Save the then-current PC. |
| PUSH | µop 1 writes `[31:29]={Z,N,C}`, `[28:12]=0`, `[11:0]=PC_save[11:0]` at old SP; decrement SP. `PC_save=PC+0` for HW, `PC+1` for SW. | After one valid issued push → LOAD_PC; hold/restrict younger fetch. |
| LOAD_PC | µop 2 reads `M[1]` for HW or `M[2+idx]` for SW; `LOAD_PC_MEM=1`, no stack update. | Admit no younger instruction while µop is in EX1/EX2/MEM; at valid MEM read, install vector PC, clear cargo and return to IDLE. |

RET/RTI increment SP then read the new top. Both suppress younger issue until `LOAD_PC_MEM` reaches MEM. RTI restores `CCR={Z,N,C}` from `Read_data[31:29]` and PC from `Read_data[11:0]`. The complementary note requires pending hardware interrupt state to clear only after µop 2 completes, and a flushed speculative SW INT to reset `int_step`. HLT remains frozen until reset; a pending interrupt does not silently unhalt it. Nested interrupts use stack words, without shadow register banks.

The note's `LOAD_PC_MEM` protection is applied to RET, RTI and interrupt vector loads. Every PC load needs the **registered EX2/MEM valid, MemRead and LOAD_PC_MEM controls** from the preceding RAM request; no stale RAM output may redirect PC. Protection lasts through the response/PC-load edge, not merely until the request edge. Simultaneous reset has highest priority.

## 11. PC and CCR event priority

At a rising edge, use this architectural order, with all events valid-qualified:

1. Reset: initialize PC/valid/cargo/interrupt/SWAP/predictor state; suppress writes.
2. Valid `LOAD_PC_MEM`: install return/vector PC; RTI restores CCR from the same read.
3. Valid EX2 branch correction or unconditional redirect: select target or branch `PC+2` recovery and kill appropriate younger slots.
4. Local stall/structural hold: keep affected PC and younger registers, while older stages proceed.
5. Normal sequential or predicted PC advance.

For CCR, RTI restore takes precedence over ordinary flag writes when its valid memory result commits. A taken conditional branch clears only its tested flag; a younger EX1 ALU flag write must be valid and not killed by that same branch's flush. The design note proposes younger EX1 wins a same-bit edge conflict; that specific edge case requires a cycle-level priority implementation (§15).

## 12. Naming map and block interfaces

| Phase 1 / drawing name | Complementary note alias or meaning | Owner / consumer |
|---|---|---|
| `PC_en`, `IF/ID_EN` | local fetch/decode enables | HDU → IF / IF-ID |
| `Global_EN` | global halt enable | HLT/reset → all CPU state and RAM enable |
| `MemAddress_sel`, `MemData_sel` | `AddrSel`, `WriteSel` | EX2 → MEM muxes |
| `MemtoReg`, `Reg_Write` | `WBSel`, `RegWrite` | MEM/WB → register file |
| `Alu_Op`, `CCR_en` | ALU operation and flag mask | Control → EX1/CCR |
| `Jump_sel`, `Br_c`, `branch_taken` | branch selection and resolved outcome | EX2 → PC/predictor |
| `pred_taken`, `IF_BR_DST`, `mispredict` | fetch prediction, target and correction | Predictor/EX2 → IF/HDU |
| `V(0..3)`, `pipe_valids[3:0]` | pipeline validity | pipeline/HDU/side-effect gates |
| `Prod_ID[11:0]` | producer destination IDs | pipeline → forwarding/HDU |
| `Forward_EX1/EX2`, `Forward_EX2/MEM`, `Forward_MEM/WB` | forwarding taps | pipeline → EX1 muxes |
| `swap_fwd_inhibit` | required SWAP ALU-to-ALU bypass disable | HDU → Forwarding Unit |
| `m_address`, `m_data`, `MemRead`, `MemWrite` | rising-edge RAM request, not EX2/MEM registered request | EX2 combinational → RAM arbiter/M10K |
| `EX2/MEM.MemRead`, `LOAD_PC_MEM`, `RTI`; `fetch_granted`, `fetch_is_cargo`, `fetch_pc_hold` | existing response controls plus IF request bookkeeping | EX2/MEM and IF → MEM/WB, PC/CCR, IF/ID |
| `swap_phase`, `is_swap`, `SwapHold` | phase, decode tag, hold | SWAP controller/HDU |
| `INT_op[1:0]`, `int_step`, `LOAD_PC_MEM` | interrupt kind, micro-op sequence, memory PC load | interrupt controller/HDU/MEM/PC |
| `Read_data[31:29]`, `Read_data[11:0]` | RTI flags and low return PC bits | MEM → CCR/PC |

At minimum, separate unit contracts should cover IF/PC/cargo, decode/register file, EX1/ALU/CCR, EX2/branch/address/SP, RAM/IO, WB, pipeline registers, HDU, forwarding, predictor, interrupt/return control, and top-level integration. The interface tables in these future files should derive from the signals and field widths here, with timing/priority and tests per unit.

## 13. Integration and verification obligations

- Assemble all 29 ISA forms with exact word-1 fields and word-2 placement; run a program that crosses every two-word boundary and one that branches around a payload.
- Unit and integration tests: ALU/flags including carry and shifts; IN/OUT source port and result path; LDD/STD signed offset; stack pre/post address; CALL/RET; INT/RTI nested state; HLT/reset.
- Hazard tests: every producer stage to both source ports, load-use and store data, EX2-data/IF collisions, `swap_fwd_inhibit` asserted **only in SWAP phase 2**, SWAP held-old-Rb preservation including a preceding writer of Rb, wrong-path side-effect suppression, and return/vector protection.
- Predictor-off build first. Predictor-on: train through all four counter states, compare stored prediction with resolved outcome, verify both correction directions and exactly three killed slots on misprediction.
- Verify rising-edge RAM inference is a **single 4K×32 M10K** in Quartus for **DE1-SoC `5CSEMA5F31C6`**, not distributed registers. Simulate edge E request/edge E+1 response for fetch, load, RET/RTI and interrupt vector; verify that registered EX2/MEM controls or `fetch_granted` route each `q` correctly and that an EX2 store commits only once. Check same-edge setup/hold paths and timing in TimeQuest; do not rely on simulation alone.
- Deliver assembler, VHDL units/top-level, simulation test benches and waveforms, and Quartus fit/timing/resource evidence as later implementation artifacts. This document specifies them; it does not claim they already exist.

## 14. Source reconciliation decisions already made

| Topic | Adopted reading | Why |
|---|---|---|
| MOV/OUT source | MOV reads Ra; OUT reads Rb. | Phase 1 word-1 encoding outranks conflicting prose/note port labels. |
| Immediate operations | IADD/SHL/SHR execute arithmetic/shift with flags; LDM uses pass B. | Phase 1 ISA and control table. |
| Conditional flag clear | Clear tested flag only on a **taken** valid JZ/JN/JC. | Phase 1 ISA semantics; the note's unconditional clear describes an optimization but obscures commit behavior. |
| IN write-back | Carry `IN_Port` through EX1 result path and select it at WB (`MemtoReg=0`). | Phase 1 has no IN RAM read; its page-9 `MemtoReg=1` is inconsistent. |
| HLT versus stalls | Only HLT deasserts `Global_EN`; hazards use local controls. | Older valid operations must drain during stalls and HW interrupt drain. |
| POP/RET/RTI stack read | Address `old SP+1`, then commit SP increment. | Matches “increment then read” behavior; avoids ambiguous `SP++` shorthand. |
| SWAP | First issue forwards both operands and captures them into held Decode operands; second issue inhibits ALU-to-ALU bypass into B. | User clarification; no dedicated `SwapTemp`. |
| Branch predictor | Static build is complete; dynamic is optional and stores per-branch prediction metadata. | Phase 1 page 12 names a global counter but the EX2 comparison needs the originating prediction. |
| RAM clock/request | Use rising-edge M10K; EX2 address/data/read/write request bypasses EX2/MEM. | Later user decision. EX2/MEM carries response metadata, and synchronous reads are consumed at the next rising edge. |
| SWAP forwarding connection | HDU output `swap_fwd_inhibit` disables ALU-to-ALU forwarding **into SWAP phase 2 only**. | Later user clarification. |

## 15. Decisions/proofs required before freezing unit RTL

These are the few issues that materially affect interfaces or correctness. They can be resolved during the relevant unit design; no need to block all file splitting.

1. **Reset sequencing.** The vector meanings are fixed: `PC ← M[0]` on reset, `PC ← M[1]` on hardware interrupt and `PC ← M[index+2]` on software INT. All resulting addresses must be `0..4095`; out-of-range addresses are invalid program behavior with no specified wraparound or trap. Define the rising-edge reset-read/first-fetch state sequence using the reset controller's wait state.
2. **CCR word layout — resolved.** The user confirmed a three-bit CCR `{Z,N,C}`. INT/HW interrupt push `[31:29]={Z,N,C}`, `[28:12]=0`, `[11:0]=PC_save`; RTI restores those fields. There is no fourth CCR bit.
3. **SWAP operand path — resolved, RTL wiring to verify.** The first SWAP issue forwards both current operands and captures both selected values into held Decode Ra/Rb; the second uses held Rb with `swap_fwd_inhibit` active only for that second issue. There is no dedicated `SwapTemp`. Carry both SWAP WB phase tags. The pass source uses the separate `swap_phase AND is_swap` override mux; do not assume a spare three-bit `Alu_Op` code. Verify the held-operand capture/enable path in RTL and simulation.
4. **Dynamic target path — resolved, timing to verify.** All two-word instructions use the same ID/EX1 Immediate/Cargo capture. Its valid output drives `IF_BR_DST` for branches. In the dynamic build, a predicted-taken conditional branch or unconditional JMP/CALL redirects from that cargo target; JMP/CALL do not use the two-bit counter. The static build retains Phase 1's EX2 JMP/CALL behavior. No target cache is used. Verify target setup before the redirect edge, carry aligned prediction/branch-PC metadata, and qualify `mispredict` only for valid conditional branches.
5. **Clock schedule and response routing — contract defined, RTL to verify.** Reuse EX2/MEM valid/read/PC-load/RTI/WB controls plus IF request bookkeeping `fetch_granted`, `fetch_is_cargo` (or aligned existing `W`) and `fetch_pc_hold` (or proven existing PC slot); no separate multi-kind tag register. Verify edge-by-edge alignment of RAM output, WB, return/RTI, fetch and flush. Resolve fetch-response backpressure with an existing holding slot or a one-entry skid buffer. Establish register-file same-edge write/read behavior. Confirm RAM output latency/read-during-write behavior and Quartus M10K inference. The rising-edge choice and EX2 request bypass are fixed; timing still needs proof.
6. **Exact local stall/flush equations.** Phase 1's penalty table contains undefined `LDDI` and mixes payload fetch with load-use stalls. Define cycle-accurate enables/bubbles for load-use, structural collision, SWAP, RET/RTI and interrupts; measure penalties from those traces.
7. **Simultaneous events.** Implement and test CCR write versus taken-branch clear, RTI restore, HLT and pending HW interrupt, SW INT killed by older branch, and return/branch PC priority. The high-level priority in §11 is the required architectural outcome.
8. **Physical target — resolved.** The user chose the course-required DE1-SoC (Cyclone V, `5CSEMA5F31C6`), confirmed in `Architecture_Project_F26.pdf` page 4. The complementary note's DE1-CV `5CEBA4F23C7` is not the build target.

