# Unit 01 — Shared Packages, ISA Encodings & Assembler Specification

**Repo files covered:**
- `rtl/pkg/config_pkg.vhd`
- `rtl/pkg/isa_pkg.vhd`
- `scripts/assemble.py`

**Role:** Single source of truth for all widths, constants, opcode/funct encodings, control codes, bit layouts, and assembler rules imported by every RTL entity and testbench.

---

## 1. `rtl/pkg/config_pkg.vhd` — Machine Configuration Constants

| Constant | Type | Value | Meaning |
|---|---|---|---|
| `DATA_W` | `integer` | `32` | Instruction & data word width |
| `ADDR_W` | `integer` | `12` | Physical RAM word address width (`0..4095`) |
| `RAM_DEPTH` | `integer` | `4096` | Single-port M10K word depth (`131,072` bits) |
| `REG_ID_W` | `integer` | `3` | Architectural register address width (`R0`–`R7`) |
| `NUM_REGS` | `integer` | `8` | Number of general-purpose registers |
| `ALU_OP_W` | `integer` | `4` | Widened `Alu_Op[3:0]` width |
| `CCR_W` | `integer` | `3` | Active CCR flags (`Z=0, N=1, C=2`) |
| `SP_INIT` | `std_logic_vector(31 downto 0)` | `x"00000FFF"` | Initial stack pointer (`2^12 - 1 = 4095`) |
| `VEC_RESET` | `std_logic_vector(11 downto 0)` | `x"000"` | Boot vector memory address (`M[0]`) |
| `VEC_HW_INT` | `std_logic_vector(11 downto 0)` | `x"001"` | Hardware interrupt vector address (`M[1]`) |
| `VEC_SW_INT0` | `std_logic_vector(11 downto 0)` | `x"002"` | Software `INT 0` vector address (`M[2]`) |
| `VEC_SW_INT1` | `std_logic_vector(11 downto 0)` | `x"003"` | Software `INT 1` vector address (`M[3]`) |
| `DYNAMIC_PREDICT_DEFAULT` | `boolean` | `false` | Default for top-level `DYNAMIC_PREDICT` generic (ranking uses `false`) |

### Boot State Encoding (`boot_st[1:0]`)

| Constant | Value | Meaning |
|---|---|---|
| `BOOT_RUN` | `"00"` | Normal execution *(imported by `pc_reg`, `pc_mux`, `if_id_reg`, `memory_stage`, `hazard_detection_unit`)* |
| `BOOT_ADDR` | `"01"` | Reset entry: forces `ram_addr = 0` so M10K samples `M[0]` |
| `BOOT_WAIT_Q` | `"10"` | Captures `q[11:0]` (`M[0]`) into `next_pc` / `PC_reg` / `ram_addr` |

### Frozen `ex1_ex2_reg` Flat-Vector Slice Constants (`EX1_EX2_W = 133`)

Matches implemented `rtl/execute1/ex1_ex2_reg.vhd` (`d_in`/`q` `132 downto 0`; optional dynamic `pred_taken` appends at bit `133`):

| Slice Constant(s) | Bit(s) | Field |
|---|---|---|
| `E12_V` | `132` | `v` (valid) |
| `E12_INT_OP_HI` / `LO` | `131 downto 130` | `int_op[1:0]` |
| `E12_RDST_HI` / `LO` | `129 downto 127` | `rdst[2:0]` (post-SWAP `rdst_eff`) |
| `E12_ALU_OUT_HI` / `LO` | `126 downto 95` | `alu_out[31:0]` (post-`IN_Port` mux) |
| `E12_R2_FWD_HI` / `LO` | `94 downto 63` | `r2_fwd[31:0]` (forwarded `Rb`) |
| `E12_R1_FWD_HI` / `LO` | `62 downto 31` | `r1_fwd[31:0]` (forwarded `Ra`) |
| `E12_PC_HI` / `LO` | `30 downto 19` | `pc[11:0]` |
| `E12_IS_HLT` | `18` | `is_hlt` |
| `E12_JUMP_SEL_HI` / `LO` | `17 downto 16` | `jump_sel[1:0]` |
| `E12_BR_C` | `15` | `br_c` |
| `E12_MADDR_SEL_HI` / `LO` | `14 downto 13` | `mem_addr_sel[1:0]` |
| `E12_MDATA_SEL_HI` / `LO` | `12 downto 11` | `mem_data_sel[1:0]` |
| `E12_ST_OP` | `10` | `st_op` |
| `E12_PUSH_CALL_INT` | `9` | `push_call_int` |
| `E12_IS_CALL` | `8` | `is_call` |
| `E12_IS_RET` | `7` | `is_ret` |
| `E12_IS_RTI` | `6` | `is_rti` |
| `E12_MEM_READ` | `5` | `mem_read` |
| `E12_MEM_WRITE` | `4` | `mem_write` |
| `E12_OUT_EN` | `3` | `out_en` |
| `E12_LOAD_PC_MEM` | `2` | `load_pc_mem` |
| `E12_MEM_TO_REG` | `1` | `mem_to_reg` |
| `E12_REG_WRITE` | `0` | `reg_write` |

---

## 2. `rtl/pkg/isa_pkg.vhd` — Encodings & Control Codes

### 2.1 Word-1 Bit Slices

| Field | Bit Range | Width | Usage |
|---|---|---|---|
| `OPCODE` | `31 downto 26` | 6 | Instruction class & operation |
| `RA_FIELD` | `25 downto 21` | 5 | Source 1 (`Rsrc1 = instr(23 downto 21)`); upper 2 bits `00` |
| `RB_FIELD` | `20 downto 16` | 5 | Source 2 (`Rsrc2 = instr(18 downto 16)`); upper 2 bits `00` |
| `RDST_FIELD` | `15 downto 11` | 5 | Destination (`Rdst = instr(13 downto 11)`); upper 2 bits `00` |
| `MISC_FIELD` | `10 downto 6` | 5 | `INT` index on `instr(6)`; `00000` for all other ops |
| `FUNCT` | `5 downto 0` | 6 | ALU sub-operation for opcodes `110000` and `111000` |

### 2.2 Opcode Constants (`Opcode[5:0]`)

| Constant | Binary | Words (`W`) | Instruction |
|---|---|---:|---|
| `OP_NOP` | `"000000"` | 1 | `NOP` |
| `OP_SETC` | `"001000"` | 1 | `SETC` |
| `OP_HLT` | `"001001"` | 1 | `HLT` |
| `OP_SWAP` | `"001010"` | 1 | `SWAP Rdst, Rsrc` |
| `OP_LDD` | `"010001"` | 2 | `LDD Rdst, off(Rsrc)` |
| `OP_IN` | `"010010"` | 1 | `IN Rdst` |
| `OP_POP` | `"010101"` | 1 | `POP Rdst` |
| `OP_STD` | `"011001"` | 2 | `STD Rsrc_data, off(Rsrc_base)` |
| `OP_OUT` | `"011010"` | 1 | `OUT Rsrc` |
| `OP_PUSH` | `"011101"` | 1 | `PUSH Rsrc` |
| `OP_JZ` | `"100000"` | 2 | `JZ target` |
| `OP_JN` | `"100001"` | 2 | `JN target` |
| `OP_JC` | `"100010"` | 2 | `JC target` |
| `OP_JMP` | `"100011"` | 2 | `JMP target` |
| `OP_CALL` | `"100111"` | 2 | `CALL target` |
| `OP_RET` | `"101000"` | 1 | `RET` |
| `OP_RTI` | `"101001"` | 1 | `RTI` |
| `OP_INT` | `"101010"` | 1 | `INT idx` (`idx = instr(6)`) |
| `OP_ALU_R` | `"110000"` | 1 | Register ALU (`ADD, SUB, CMP, AND, NOT, INC, MOV`) |
| `OP_ALU_I` | `"111000"` | 2 | Immediate ALU (`IADD, LDM, SHL, SHR`) |

### 2.3 Funct Constants (`Funct[5:0]`)

| Constant | Binary | Instruction(s) |
|---|---|---|
| `FN_ADD` | `"111000"` | `ADD` (`110000`), `IADD` (`111000`) |
| `FN_SUB` | `"111001"` | `SUB` (`110000`) |
| `FN_CMP` | `"110001"` | `CMP` (`110000`, `funct(3) = '0'` → no `RegWrite`) |
| `FN_AND` | `"101010"` | `AND` (`110000`) |
| `FN_NOT` | `"101011"` | `NOT` (`110000`) |
| `FN_INC` | `"111100"` | `INC` (`110000`) |
| `FN_MOV_LDM` | `"001101"` | `MOV` (`110000` → `PASS_A`), `LDM` (`111000` → `PASS_B`) |
| `FN_SHL` | `"111110"` | `SHL` (`111000`) |
| `FN_SHR` | `"101111"` | `SHR` (`111000`) |

### 2.4 Control Signal Encoding Constants

| Group | Constants & Values |
|---|---|
| **`Alu_Op[3:0]`** | `ALU_ADD="0000"`, `ALU_SUB="0001"`, `ALU_AND="0010"`, `ALU_NOT="0011"`, `ALU_INC="0100"`, **`ALU_PASS_B="0101"`**, `ALU_SHL="0110"`, `ALU_SHR="0111"`, **`ALU_SETC="1001"`**, **`ALU_PASS_A="1101"`** *(note: `PASS_B` and `PASS_A` differ ONLY in bit 3)* |
| **`CCR_en[1:0]`** | `CCR_NONE="00"`, `CCR_C_ONLY="01"`, `CCR_ZN="10"`, `CCR_ZNC="11"` |
| **`CCR` bit indices** | `FLAG_Z=0`, `FLAG_N=1`, `FLAG_C=2`; external debug `ccr_dbg(3 downto 0) = '0' & C & N & Z` |
| **Interrupt stack word** | `word(31)=Z`, `word(30)=N`, `word(29)=C`, `word(28 downto 12)=(others=>'0')`, `word(11 downto 0)=PC_save(11 downto 0)` |
| **`Jump_sel[1:0]`** | `JMP_Z="00"`, `JMP_N="01"`, `JMP_C="10"`, `JMP_UNCOND="11"` |
| **`MemAddress_sel[1:0]`** | `MADDR_ALU="00"`, `MADDR_SP="01"`, `MADDR_INT="10"` |
| **`MemData_sel[1:0]`** | `MDATA_R2="00"`, `MDATA_PC2="01"`, `MDATA_INT="10"` |
| **`INT_op[1:0]`** | `INT_NONE="00"`, `INT_HW="01"`, `INT_SW0="10"`, `INT_SW1="11"` |
| **`FwdA`/`FwdB[1:0]`** | `FWD_RF="00"`, `FWD_EX1_EX2="01"`, `FWD_EX2_MEM="10"`, `FWD_MEM_WB="11"` |
| **`pc_sel[1:0]`** | `PCSEL_ZERO="00"`, `PCSEL_Q="01"`, `PCSEL_EX2="10"`, `PCSEL_SEQ="11"` |

---

## 3. `scripts/assemble.py` — Assembler Contract

- **Directives supported:** `.ORG <hex_addr>` (sets current word address `0..4095`), raw hex data lines (e.g. boot vector at `.ORG 0`, ISR vectors at `.ORG 1`, `.ORG 2`, `.ORG 3`, data constants), comments (`#` or `;`), case-insensitive mnemonics and registers (`R0`–`R7`).
- **Critical operand-mapping rules (match university test programs!):**
  - **`STD R_data, offset(R_base)`:** first operand `R_data` → **`Rb` (`[20:16]`)**; parenthesized `R_base` → **`Ra` (`[25:21]`)**; `Rdst = 00000`; Word 2 = 32-bit sign-extended `offset`.
  - **`LDD R_dst, offset(R_base)`:** `R_dst` → **`Rdst` (`[15:11]`)**; `R_base` → **`Ra` (`[25:21]`)**; `Rb = 00000`; Word 2 = 32-bit sign-extended `offset`.
  - **`OUT R_src` / `PUSH R_src`:** `R_src` → **`Rb` (`[20:16]`)**; `Ra = 00000`, `Rdst = 00000`.
  - **`MOV R_dst, R_src`:** `R_dst` → **`Rdst` (`[15:11]`)**; `R_src` → **`Ra` (`[25:21]`)**; `Rb = 00000`.
  - **`SWAP R_dst, R_src`:** `R_dst` → **`Ra` (`[25:21]`) AND `Rdst` (`[15:11]`)**; `R_src` → **`Rb` (`[20:16]`)**.
  - **`NOT R_dst` / `INC R_dst` / `SHL R_dst, imm` / `SHR R_dst, imm`:** `R_dst` → **`Ra` (`[25:21]`) AND `Rdst` (`[15:11]`)**.
  - **`CMP R_a, R_b`:** `R_a` → **`Ra`**, `R_b` → **`Rb`**, `Rdst = 00000`.
  - **`INT idx`:** `idx` (`0` or `1`) placed at **`bit 6`** (`misc = "0000" & idx`).
  - **2-word immediates / offsets / targets:**
    - `IADD`, `LDD`, `STD`: sign-extend 16-bit (or accept full 32-bit) value into 32-bit Word 2.
    - `LDM`, `SHL`, `SHR`: zero-extend 16-bit hex constant (or accept full 32-bit) into 32-bit Word 2.
    - `JZ`, `JN`, `JC`, `JMP`, `CALL`: absolute word address in `0..4095`; **assembler raises an error** if target or `.ORG` vector content exceeds `4095`.
- **Output formats (frozen):**
  - **ModelSim / GHDL (`<name>.hex`):** **plain 4096-line word image** (NOT Intel HEX) — line `i` (`0..4095`) is exactly 8 uppercase hex digits (`00000000` for unused words / `NOP`), directly readable via VHDL-93 `textio` `hread`.
  - **Quartus M10K (`<name>.mif`):** standard Altera Memory Initialization File (`DEPTH = 4096; WIDTH = 32; ADDRESS_RADIX = HEX; DATA_RADIX = HEX;`).
