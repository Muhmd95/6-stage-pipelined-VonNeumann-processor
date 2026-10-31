# CMPS 301: 6-Stage Pipelined Von-Neumann Processor — Master Specification & Agent Context

## 1. Project Overview & Core Objectives
* **Course:** CMPS 301 — Computer Architecture (Cairo University, Faculty of Engineering, Computer Engineering Dept.)
* **Goal:** Design, simulate (ModelSim), and synthesize (Quartus Prime Lite 16.1) a custom 32-bit, **6-stage pipelined RISC-like processor** based on a **Von-Neumann architecture** (unified memory for instructions and data).
* **Target FPGA Hardware:** Altera/Intel Cyclone V (`5CSEMA5F31C6` on DE1-SoC) using default compiler settings.
* **Primary Optimization Metric:** Lowest FPGA Logic Utilization (**ALMs**), with ties broken by lowest **Total Registers**, evaluated on the **Static Branch Prediction** configuration.

---

## 2. Hardware & Architectural Specifications

### 2.1 Memory Subsystem (Unified Von-Neumann RAM)
* **Size & Organization:** $4096 \times 32\text{-bit}$ words ($4\text{K}$ words total).
* **Address Bus Width:** 12 bits (`Address<11:0>`, addressing `0x000` to `0xFFF`).
* **Data Bus Width:** 32 bits (`Data<31:0>`).
* **Read/Write Behavior:** **Synchronous Read** (data appears 1 clock cycle after the address is presented) and Synchronous Write.
* **Synthesis Constraint (CRITICAL):** Memory **MUST** be inferred as on-chip **M10K RAM blocks** in Quartus. The Quartus Flow Summary **must** report non-zero `"Total block memory bits"` or the project will be disqualified from ranking.
  * *Agent Rule for VHDL RAM:* Do not use asynchronous/combinational reads or global resets on the RAM array itself, as this forces Quartus to synthesize the memory out of logic flip-flops/ALMs instead of M10K blocks.

### 2.2 Register File & Special Purpose Registers
1. **General Purpose Registers (`R0` to `R7`):**
   * Eight 32-bit registers (`R[0:7]<31:0>`), addressed via 3-bit indices (`000` to `111`).
   * **Simultaneous Read/Write:** To avoid structural hazards between Decode (`ID`) and Write-Back (`WB`), the Register File must support writing in the first half of the clock cycle (or falling edge / internal forwarding) and reading in the second half.
2. **Program Counter (`PC<31:0>`):**
   * 32-bit register (lower 12 bits index the 4K memory) holding the address of the next instruction to fetch.
3. **Stack Pointer (`SP<31:0>`):**
   * 32-bit register pointing to the top of the stack in the unified memory.
   * **Initial Value on Reset:** $2^{12} - 1 = 4095$ (`0x00000FFF`).
   * **Stack Growth Convention:**
     * `PUSH`: Write to `M[SP]`, then decrement (`SP <= SP - 1`).
     * `POP`: Increment first (`SP <= SP + 1`), then read from `M[SP + 1]`.
4. **Condition Code Register (`CCR<3:0>`):**
   * 4-bit register holding processor status flags:
     * `Z` (`CCR<0>`): **Zero Flag** — Updated after arithmetic, logical, or shift operations (`1` if result $= 0$, else `0`). Cleared to `0` when consumed by a taken `JZ`.
     * `N` (`CCR<1>`): **Negative Flag** — Updated after arithmetic, logical, or shift operations (`1` if result $< 0$ [MSB $= 1$], else `0`). Cleared to `0` when consumed by a taken `JN`.
     * `C` (`CCR<2>`): **Carry Flag** — Updated after arithmetic (`ADD`, `SUB`, `INC`, `IADD`, `CMP`), `SHL`, or `SETC`. Cleared to `0` when consumed by a taken `JC`.
     * `CCR<3>`: Reserved / Unused (`0`).
   * **Shadow/Saved Flags:** `INT` and hardware `INTR.IN` must preserve `CCR`, and `RTI` must restore `CCR` (either via a shadow register or by packing flags onto the stack with `PC`).

### 2.3 External Ports & Interrupt/Reset Vectors
* **Inputs:**
  * `CLK`: System clock (frozen on `HLT` until `RESET.IN` is asserted).
  * `RESET.IN<0>`: Asynchronous/synchronous reset signal. Loads `PC <= M[0]` and resets `SP <= 0x00000FFF`, `CCR <= "0000"`.
  * `INTR.IN<0>`: Single, non-maskable hardware interrupt signal.
  * `IN.PORT<31:0>`: 32-bit external input port (read by `IN Rdst`).
* **Outputs:**
  * `OUT.PORT<31:0>`: 32-bit external output port (written by `OUT Rsrc`).
* **Reserved Memory Vectors:**
  * `M[0]`: Reset Vector (`PC <= M[0]`)
  * `M[1]`: Hardware Interrupt Vector (`PC <= M[1]`)
  * `M[2]`: Software Interrupt 0 Vector (`INT 0` $\rightarrow$ `PC <= M[2]`)
  * `M[3]`: Software Interrupt 1 Vector (`INT 1` $\rightarrow$ `PC <= M[3]`)

---

## 3. The 6 Pipeline Stages

Because memory has a 1-cycle synchronous read latency and branch/memory operations are decoupled from main ALU execution, the processor uses **6 stages** separated by 5 pipeline registers (`IF/ID`, `ID/EX1`, `EX1/EX2`, `EX2/MEM`, `MEM/WB`):

1. **Stage 1 — Fetch (`IF`):**
   * Presents `PC` to the unified memory to fetch the next instruction.
   * Updates `PC` (`PC + 1`, branch target from static/dynamic predictor, or stall hold).
2. **Stage 2 — Decode (`ID`):**
   * Receives fetched instruction from synchronous memory output (`IF/ID`).
   * Decodes opcode, generates Control Unit signals, and reads source operands (`Rsrc1`, `Rsrc2`) from the Register File.
   * Sign-extends or zero-extends the 16-bit `Imm` / `Offset` field.
3. **Stage 3 — Execute-1 (`EX1`):**
   * Executes all primary **ALU operations** (`ADD`, `SUB`, `AND`, `NOT`, `INC`, `CMP`, `IADD`, `SHL`, `SHR`).
   * Updates the Condition Code Register (`CCR`: `Z`, `N`, `C`).
   * Receives forwarded operands from `EX1/EX2`, `EX2/MEM`, or `MEM/WB` to resolve data hazards.
4. **Stage 4 — Execute-2 (`EX2`):**
   * **Branch Resolution:** Evaluates conditional branches (`JZ`, `JN`, `JC`) against `CCR` flags and unconditional jumps (`JMP`, `CALL`). If a branch is taken, clears the corresponding flag (`Z`, `N`, or `C`) and triggers a pipeline flush if mispredicted.
   * **Address Calculation:** Computes effective memory addresses (`R[Rsrc] + Offset`) for `LDD` and `STD`, as well as `SP` updates (`SP - 1` or `SP + 1`) for `PUSH`, `POP`, `CALL`, `RET`, `INT`, and `RTI`.
5. **Stage 5 — Memory (`MEM`):**
   * Accesses the unified 4K memory for data reads/writes (`LDD`, `STD`, `PUSH`, `POP`, `CALL`, `RET`, `INT`, `RTI`).
   * Asserts a **Structural Hazard Stall** to the `IF` stage whenever `MEM` uses the memory port.
6. **Stage 6 — Write-Back (`WB`):**
   * Writes the final result (from ALU, Memory read, `LDM` immediate, or `IN.PORT`) into `R[Rdst]` in the Register File.

---

## 4. Complete Instruction Set Architecture (ISA)

> **Note on Instruction Encoding:** Each memory word is 32 bits. A fixed-width 32-bit instruction word can encode all instructions in a single memory word (e.g., `[31:27] Opcode (5b) | [26:24] Rdst (3b) | [23:21] Rsrc1 (3b) | [20:18] Rsrc2 (3b) | [17:16] Unused/Flags (2b) | [15:0] Imm/Offset (16b)`). If the team opts for variable-length encoding (16-bit instructions where instructions with `Imm`/`Offset` occupy 2 words), adjust `PC` increment logic accordingly.

### 4.1 One-Operand Instructions
| Mnemonic | Syntax | Operation / RTL | Flags Affected (`Z, N, C`) | Notes |
| :--- | :--- | :--- | :--- | :--- |
| **NOP** | `NOP` | $PC \leftarrow PC + 1$ | None | No operation (pipeline bubble) |
| **HLT** | `HLT` | Freeze CPU clock / PC until `RESET.IN = 1` | None | Stops fetching/state changes |
| **SETC** | `SETC` | $C \leftarrow 1$ | $C = 1$ | Sets Carry flag |
| **NOT** | `NOT Rdst` | $R[Rdst] \leftarrow \sim R[Rdst]$ (1's complement) | $Z, N$ | $C$ unchanged |
| **INC** | `INC Rdst` | $R[Rdst] \leftarrow R[Rdst] + 1$ | $Z, N, C$ | Standard +1 increment |
| **OUT** | `OUT Rsrc` | $OUT.PORT \leftarrow R[Rsrc]$ | None | Writes register to output pin |
| **IN** | `IN Rdst` | $R[Rdst] \leftarrow IN.PORT$ | None | Reads input pin into register |

### 4.2 Two-Operand & ALU Instructions
| Mnemonic | Syntax | Operation / RTL | Flags Affected (`Z, N, C`) | Notes |
| :--- | :--- | :--- | :--- | :--- |
| **MOV** | `MOV Rdst, Rsrc` | $R[Rdst] \leftarrow R[Rsrc]$ | None | Register-to-register copy |
| **SWAP** | `SWAP Rdst, Rsrc` | $R[Rdst] \leftrightarrow R[Rsrc]$ | None | Can be implemented via 2-cycle micro-op in `ID` or dual RegFile write ports |
| **ADD** | `ADD Rdst, Rsrc1, Rsrc2` | $R[Rdst] \leftarrow R[Rsrc1] + R[Rsrc2]$ | $Z, N, C$ | 3-register addition |
| **SUB** | `SUB Rdst, Rsrc1, Rsrc2` | $R[Rdst] \leftarrow R[Rsrc1] - R[Rsrc2]$ | $Z, N, C$ | 3-register subtraction |
| **AND** | `AND Rdst, Rsrc1, Rsrc2` | $R[Rdst] \leftarrow R[Rsrc1] \ \& \ R[Rsrc2]$ | $Z, N$ | Bitwise AND ($C$ unchanged) |
| **IADD** | `IADD Rdst, Rsrc, Imm` | $R[Rdst] \leftarrow R[Rsrc] + \text{SignExt}(Imm)$ | $Z, N, C$ | Register + 16-bit immediate |
| **CMP** | `CMP Rdst, Rsrc` | $\text{Temp} \leftarrow R[Rsrc1] - R[Rsrc2]$ | $Z, N, C$ | **Result is discarded** (`RegWrite = 0`). Check operand order with testbench (`Rdst - Rsrc`). |
| **SHR** | `SHR Rdst, Imm` | $R[Rdst] \leftarrow R[Rdst] \gg Imm$ | $Z, N$ | Logical shift right by `Imm` |
| **SHL** | `SHL Rdst, Imm` | $R[Rdst] \leftarrow R[Rdst] \ll Imm$ | $Z, N, C$ | Logical shift left by `Imm`, updates Carry |

### 4.3 Memory Instructions
| Mnemonic | Syntax | Operation / RTL | Flags Affected | Notes |
| :--- | :--- | :--- | :--- | :--- |
| **PUSH** | `PUSH Rsrc` | $M[SP] \leftarrow R[Rsrc];\ SP \leftarrow SP - 1$ | None | Uses `MEM` stage |
| **POP** | `POP Rdst` | $SP \leftarrow SP + 1;\ R[Rdst] \leftarrow M[SP]$ | None | Uses new incremented `SP` as memory address |
| **LDM** | `LDM Rdst, Imm` | $R[Rdst] \leftarrow \text{Ext}(Imm\langle 15:0 \rangle)$ | None | Immediate load to register; **does NOT access memory in `MEM`** |
| **LDD** | `LDD Rdst, offset(Rsrc)` | $R[Rdst] \leftarrow M[R[Rsrc] + offset]$ | None | Effective address computed in `EX2` |
| **STD** | `STD Rsrc1, offset(Rsrc2)` | $M[R[Rsrc2] + offset] \leftarrow R[Rsrc1]$ | None | Stores `R[Rsrc1]` into address `R[Rsrc2] + offset` |

### 4.4 Branch, Control & Interrupt Instructions
| Mnemonic | Syntax | Operation / RTL | Flags Affected | Notes |
| :--- | :--- | :--- | :--- | :--- |
| **JZ** | `JZ Imm` | If ($Z = 1$): $PC \leftarrow Imm;\ Z \leftarrow 0$ | $Z \leftarrow 0$ (if taken) | Resolved in `EX2` |
| **JN** | `JN Imm` | If ($N = 1$): $PC \leftarrow Imm;\ N \leftarrow 0$ | $N \leftarrow 0$ (if taken) | Resolved in `EX2` |
| **JC** | `JC Imm` | If ($C = 1$): $PC \leftarrow Imm;\ C \leftarrow 0$ | $C \leftarrow 0$ (if taken) | Resolved in `EX2` |
| **JMP** | `JMP Imm` | $PC \leftarrow Imm$ | None | Unconditional jump |
| **CALL** | `CALL Imm` | $M[SP] \leftarrow PC + 1;\ SP \leftarrow SP - 1;\ PC \leftarrow Imm$ | None | Saves return address to stack and jumps |
| **RET** | `RET` | $SP \leftarrow SP + 1;\ PC \leftarrow M[SP]$ | None | Pops `PC` from stack (flushes pipeline until `MEM` read completes) |
| **INT** | `INT index` | $M[SP] \leftarrow PC + 1;\ SP \leftarrow SP - 1;\ \text{Save } CCR;\ PC \leftarrow M[index + 2]$ | Preserved | `index` $\in \{0, 1\}$. Requires 2 memory operations (stack write + vector read `M[2]` or `M[3]`) |
| **RTI** | `RTI` | $SP \leftarrow SP + 1;\ PC \leftarrow M[SP];\ \text{Restore } CCR$ | Restored | Restores saved flags and pops return `PC` |

---

## 5. Interrupt & Reset Sequencing Rules

### 5.1 Hardware Reset (`RESET.IN = 1`)
* Flush all pipeline registers (`IF/ID`, `ID/EX1`, `EX1/EX2`, `EX2/MEM`, `MEM/WB`).
* Set `SP <= 0x00000FFF` ($2^{12}-1$) and `CCR <= "0000"`.
* Read `M[0]` from memory and load `PC <= M[0]`.

### 5.2 Hardware Interrupt (`INTR.IN = 1`)
* **Specification Rule:** *"When an interrupt occurs, the processor finishes the currently fetched instructions (instructions that have already entered the pipeline), then the address of the next instruction (in PC) is saved on top of the stack, and PC is loaded from address 1 of the memory."*
* **Corner Case — Branching During Interrupt Drain:** If one of the instructions already inside the pipeline is a taken branch (`JZ`, `JN`, `JC`, `JMP`, `CALL`, `RET`), the branch must be allowed to update `PC` to the branch target first, and **that updated target `PC`** is the address pushed onto the stack (`M[SP] <= PC; SP <= SP - 1`) before loading `PC <= M[1]`.
* Preserve `CCR` flags into the shadow flag register (or stack).

---

## 6. Pipeline Hazards & Solutions

### 6.1 Structural Hazards (Unified Memory Conflict)
* **Cause:** Both `IF` (instruction fetch) and `MEM` (`LDD`, `STD`, `PUSH`, `POP`, `CALL`, `RET`, `INT`, `RTI`) share the single port of the 4K Von-Neumann RAM.
* **Solution:** Priority is always given to the **`MEM` stage**. Whenever an instruction in `MEM` asserts `MemRead = 1` or `MemWrite = 1`:
  * The memory address MUX selects the `MEM` stage address instead of `PC`.
  * `PC` write is disabled (`PC_Write = 0`).
  * A `NOP` bubble is injected into `IF/ID` for that clock cycle.

### 6.2 Data Hazards (RAW Dependencies)
* **ALU Operands (`EX1`) & Address/Store Operands (`EX2`):**
  * **Full Forwarding Unit:** Forward register values from downstream stages back to `EX1` (and `EX2` for `LDD`/`STD`/`PUSH` register operands):
    1. **Priority 1 (1-cycle distance):** From `EX1/EX2` pipeline register.
    2. **Priority 2 (2-cycle distance):** From `EX2/MEM` pipeline register.
    3. **Priority 3 (3-cycle distance):** From `MEM/WB` pipeline register.
* **Load-Use Hazard (`LDD` / `POP`):**
  * Data from `LDD` or `POP` is not available until the end of the `MEM` stage (`MEM/WB`).
  * If a subsequent instruction in `ID` needs the loaded register in `EX1` (or `EX2`), the **Hazard Detection Unit** stalls `IF` and `ID` (`PC_Write = 0`, `IF/ID_Write = 0`) and injects `NOP` bubbles into `ID/EX1` until the data reaches `MEM/WB` and can be forwarded.

### 6.3 Control Hazards & Branch Prediction
1. **Static Branch Prediction (Default / Required for FPGA Ranking):**
   * **Policy:** Predict Not-Taken. `IF` continues fetching `PC + 1`.
   * **Resolution in `EX2`:** If the branch in `EX2` evaluates to **Taken**, flush `IF/ID`, `ID/EX1`, and `EX1/EX2` (clear control signals to `0`) and update `PC <= Imm`.
2. **Dynamic Branch Prediction (2-Mark Bonus — Configurable via VHDL Generic):**
   * **Requirement:** *"2-bit dynamic branch prediction with address calculation in fetch"*, controlled by a top-level VHDL generic (`ENABLE_DYNAMIC_PREDICTION : boolean := false`).
   * **Implementation:**
     * When `ENABLE_DYNAMIC_PREDICTION = false`, an `if ... generate` block strips out all BHT/BTB state registers so Quartus synthesizes purely the minimal static predictor for ALM ranking.
     * When `ENABLE_DYNAMIC_PREDICTION = true`, a 2-bit saturation counter table (`00` Strongly Not Taken, `01` Weakly Not Taken, `10` Weakly Taken, `11` Strongly Taken) in `IF` predicts branch direction and redirects `PC <= Imm` immediately in `IF`, verifying and updating the counter in `EX2`.

---

## 7. Deliverables, Tooling & Testing Checklist

### Phase 1 Deliverables (Week 11)
* Complete Instruction Format & Opcode bit allocation table.
* Full digital schematic diagram (drawn in Draw.io / Logisim / Visio) showing all 6 stages, muxes, wire widths, and control lines.
* Control Unit truth table for all instructions.
* Pipeline register bit-level definitions (`IF/ID`, `ID/EX1`, `EX1/EX2`, `EX2/MEM`, `MEM/WB`).
* Hazard Detection, Forwarding Unit, and Branch Prediction logic equations.

### Phase 2 Deliverables (Week 13)
* **Modular VHDL Codebase:** Clean, latch-free VHDL modules integrated into a top-level processor entity.
* **Custom Assembler:** Python/C++ script that parses assembly text files (handling comments, `.ORG` directives, and hex/decimal immediates) and outputs a ModelSim `.mem` / Quartus `.mif` memory initialization file.
* **ModelSim `.do` Script:** Automated waveform script displaying **only** the required top-level signals:
  * `CLK`, `Reset`, `Interrupt`, `IN.port`, `OUT.port`, `PC`, `SP`, `Flags (CCR)`, and `R0`–`R7`.
* **Quartus Prime Lite 16.1 Synthesis Report:**
  * Target Device: Cyclone V `5CSEMA5F31C6`.
  * Verify `Total block memory bits > 0` (M10K inference confirmed).
  * Verify `0` inferred latches in synthesis warnings.
  * Screenshot of **Compilation Report $\rightarrow$ Flow Summary** (ALMs and Total Registers) for the static-prediction build (and dynamic-prediction build if implemented).