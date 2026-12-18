# Unit 03 — Instruction Decode Stage (ID)

**Repo files covered:**
- `rtl/decode/control_unit.vhd`
- `rtl/decode/register_file.vhd`
- `rtl/decode/id_ex1_reg.vhd`

**Stage summary:** Decodes Word 1 (or injects Interrupt µop 1/2 overrides from HDU), reads `R[Ra]` and `R[Rb]` from the falling-edge Register File (`R0`–`R7` all general-purpose), captures Word 2 (`Imm ← q`) directly for `w = 1` instructions, and latches all EX1/EX2/MEM/WB controls and operands into `ID/EX1`.

---

## 1. `rtl/decode/control_unit.vhd` — Main Decoder & Interrupt µop Override

### Ports

| Port | Dir | Type / Width | Source / Consumer |
|---|---|---|---|
| `id_valid` | in | `std_logic` | `if_id_reg.v_out` |
| `opcode` | in | `std_logic_vector(5 downto 0)` | `if_id_reg.instr_out(31 downto 26)` |
| `funct` | in | `std_logic_vector(5 downto 0)` | `if_id_reg.instr_out(5 downto 0)` |
| `int_idx` | in | `std_logic` | `if_id_reg.instr_out(6)` (`0` or `1` for SW `INT`) |
| `swap_phase` | in | `std_logic` | From `hdu` (registered 1-FF SWAP phase) |
| `int_inject_uop1` | in | `std_logic` | From `hdu` (`'1'` to emit Interrupt µop 1 `PUSH`) |
| `int_inject_uop2` | in | `std_logic` | From `hdu` (`'1'` to emit Interrupt µop 2 `LOAD_PC_MEM`) |
| `int_op_override` | in | `std_logic_vector(1 downto 0)` | From `hdu` (`"01"` HW, `"10"` SW0, `"11"` SW1) |
| **EX1 controls** | | | |
| `alu_op` | out | `std_logic_vector(3 downto 0)` | To `id_ex1_reg` (`Alu_Op[3:0]`) |
| `ccr_en` | out | `std_logic_vector(1 downto 0)` | To `id_ex1_reg` |
| `in_en` | out | `std_logic` | To `id_ex1_reg` |
| `alu_src_b` | out | `std_logic` | To `id_ex1_reg` (`'0'`=`R2_fwd`, `'1'`=`Imm`) |
| `is_swap` | out | `std_logic` | To `id_ex1_reg` and `hdu` |
| **EX2 controls** | | | |
| `jump_sel` | out | `std_logic_vector(1 downto 0)` | To `id_ex1_reg` |
| `br_c` | out | `std_logic` | To `id_ex1_reg` |
| `mem_addr_sel` | out | `std_logic_vector(1 downto 0)` | To `id_ex1_reg` |
| `mem_data_sel` | out | `std_logic_vector(1 downto 0)` | To `id_ex1_reg` |
| `st_op` | out | `std_logic` | To `id_ex1_reg` |
| `push_call_int` | out | `std_logic` | To `id_ex1_reg` (`'1'`=push/dec, `'0'`=pop/inc) |
| **MEM controls** | | | |
| `mem_read` | out | `std_logic` | To `id_ex1_reg` |
| `mem_write` | out | `std_logic` | To `id_ex1_reg` |
| `out_en` | out | `std_logic` | To `id_ex1_reg` |
| `load_pc_mem` | out | `std_logic` | To `id_ex1_reg` |
| `is_rti` | out | `std_logic` | To `id_ex1_reg` |
| **WB & Misc** | | | |
| `reg_write` | out | `std_logic` | To `id_ex1_reg` |
| `mem_to_reg` | out | `std_logic` | To `id_ex1_reg` |
| `is_hlt` | out | `std_logic` | To `id_ex1_reg` and `hdu` |
| `int_op_out` | out | `std_logic_vector(1 downto 0)` | To `id_ex1_reg` (`"00"` normal, `"01"` HW, `"10"/"11"` SW) |
| **HDU decode helpers (purely from `opcode`/`funct`, zero loop)** | | | |
| `w_2word` | out | `std_logic` | `'1'` for the 11 two-word instructions → `hdu`, `if_id_reg` |
| `is_sw_int` | out | `std_logic` | `'1'` when `opcode = OP_INT` → `hdu` |
| `is_ret_rti` | out | `std_logic` | `'1'` when `opcode = OP_RET or OP_RTI` → `hdu` |
| `reads_ra` | out | `std_logic` | `'1'` if instruction reads `Ra` → `hdu` load-use check |
| `reads_rb` | out | `std_logic` | `'1'` if instruction reads `Rb` → `hdu` load-use check |

### Combinational Decode Equations

1. **Interrupt µop Override (checked FIRST, before normal opcode decode):**
   - **When `int_inject_uop1 = '1'` (HW or SW µop 1 — `PUSH {Z,N,C, 0s, PC_save}`):**
     - `mem_write <= '1'`, `st_op <= '1'`, `push_call_int <= '1'`, `mem_addr_sel <= MADDR_SP ("01")`, `mem_data_sel <= MDATA_INT ("10")`, `int_op_out <= int_op_override`; all other control outputs `'0'`.
   - **When `int_inject_uop2 = '1'` (HW or SW µop 2 — `LOAD_PC` from vector):**
     - `mem_read <= '1'`, `load_pc_mem <= '1'`, `mem_addr_sel <= MADDR_INT ("10")`, `int_op_out <= int_op_override`; all other control outputs `'0'`.
   - **When `id_valid = '0'` (and neither `int_inject_uop1` nor `int_inject_uop2`):**
     - All control outputs forced to `'0'`.

2. **Normal Decode (`id_valid = '1'` and no interrupt override):**
   - Default every output to `'0'` at the top of the combinational process (prevents inferred latches!), then assign per `(opcode, funct)` exactly per Master Spec §3.2:
     - **`OP_SWAP`:** `is_swap <= '1'`, `reg_write <= '1'`, **`alu_op <= ALU_PASS_A ("1101")` when `swap_phase = '1'` else `ALU_PASS_B ("0101")`** (only bit 3 changes with `swap_phase`!).
     - **`OP_IN`:** `in_en <= '1'`, `reg_write <= '1'`, **`mem_to_reg <= '0'`** (critical Phase-1 correction!).
     - **`OP_OUT`:** `out_en <= '1'`, `alu_op <= ALU_PASS_B ("0101")`, `alu_src_b <= '0'`.
     - **`OP_SETC`:** `alu_op <= ALU_SETC ("1001")`, `ccr_en <= CCR_C_ONLY ("01")`.
     - **`OP_HLT`:** `is_hlt <= '1'`.
     - **`OP_LDD`:** `w_2word <= '1'`, `alu_op <= ALU_PASS_B ("0101")`, `alu_src_b <= '1'`, `mem_read <= '1'`, `mem_addr_sel <= MADDR_ALU`, `reg_write <= '1'`, `mem_to_reg <= '1'`.
     - **`OP_STD`:** `w_2word <= '1'`, `alu_op <= ALU_PASS_B ("0101")`, `alu_src_b <= '1'`, `mem_write <= '1'`, `mem_addr_sel <= MADDR_ALU`, `mem_data_sel <= MDATA_R2`.
     - **`OP_POP`:** `mem_read <= '1'`, `mem_addr_sel <= MADDR_SP`, `st_op <= '1'`, `push_call_int <= '0'`, `reg_write <= '1'`, `mem_to_reg <= '1'`.
     - **`OP_PUSH`:** `mem_write <= '1'`, `mem_addr_sel <= MADDR_SP`, `mem_data_sel <= MDATA_R2`, `st_op <= '1'`, `push_call_int <= '1'`.
     - **`OP_JZ`/`OP_JN`/`OP_JC`/`OP_JMP`:** `w_2word <= '1'`, `alu_op <= ALU_PASS_B ("0101")`, `alu_src_b <= '1'`, `br_c <= '1'`, `jump_sel <= "00"/"01"/"10"/"11"`.
     - **`OP_CALL`:** `w_2word <= '1'`, `alu_op <= ALU_PASS_B ("0101")`, `alu_src_b <= '1'`, `br_c <= '1'`, `jump_sel <= "11"`, `mem_write <= '1'`, `mem_addr_sel <= MADDR_SP`, `mem_data_sel <= MDATA_PC2`, `st_op <= '1'`, `push_call_int <= '1'`. EX2 identifies CALL by `br_c` and `MDATA_PC2`.
     - **`OP_RET`:** `mem_read <= '1'`, `mem_addr_sel <= MADDR_SP`, `st_op <= '1'`, `push_call_int <= '0'`, `load_pc_mem <= '1'`.
     - **`OP_RTI`:** same as `OP_RET` except `is_rti <= '1'`.
     - **`OP_ALU_R` (`110000`):**
       - `FN_ADD`: `alu_op=0000`, `ccr_en=11`, `reg_write=1`
       - `FN_SUB`: `alu_op=0001`, `ccr_en=11`, `reg_write=1`
       - `FN_CMP`: `alu_op=0001`, `ccr_en=11`, `reg_write=0`
       - `FN_AND`: `alu_op=0010`, `ccr_en=10`, `reg_write=1`
       - `FN_NOT`: `alu_op=0011`, `ccr_en=10`, `reg_write=1`
       - `FN_INC`: `alu_op=0100`, `ccr_en=11`, `reg_write=1`
       - `FN_MOV_LDM`: `alu_op=1101 (PASS_A)`, `ccr_en=00`, `reg_write=1`
     - **`OP_ALU_I` (`111000`):** `w_2word <= '1'`, `alu_src_b <= '1'`, `reg_write <= '1'`:
       - `FN_ADD` (`IADD`): `alu_op=0000`, `ccr_en=11`
       - `FN_MOV_LDM` (`LDM`): `alu_op=0101 (PASS_B)`, `ccr_en=00`
       - `FN_SHL`: `alu_op=0110`, `ccr_en=11`
       - `FN_SHR`: `alu_op=0111`, `ccr_en=10`

3. **Exact HDU Helper Equations (evaluated directly from `opcode`/`funct`, independent of HDU outputs):**
   - `w_2word    = '1'` when `opcode` in `{OP_LDD, OP_STD, OP_JZ, OP_JN, OP_JC, OP_JMP, OP_CALL, OP_ALU_I}` else `'0'`
   - `is_sw_int  = '1'` when `opcode = OP_INT` else `'0'`
   - `is_ret_rti = '1'` when `opcode = OP_RET or opcode = OP_RTI` else `'0'`
   - `reads_ra   = '1'` when `opcode` in `{OP_SWAP, OP_LDD, OP_STD, OP_ALU_R}` or `(opcode = OP_ALU_I and funct /= FN_MOV_LDM)` else `'0'`
   - `reads_rb   = '1'` when `opcode` in `{OP_SWAP, OP_STD, OP_OUT, OP_PUSH}` or `(opcode = OP_ALU_R and funct in {FN_ADD, FN_SUB, FN_CMP, FN_AND})` else `'0'`

---

## 2. `rtl/decode/register_file.vhd` — 8 × 32-bit Register File (Falling-Edge Write)

### Ports

| Port | Dir | Type / Width | Reset Value | Source / Consumer |
|---|---|---|---|---|
| `clk` | in | `std_logic` | — | Global clock (writes on **`falling_edge(clk)`**) |
| `rst` | in | `std_logic` | — | Active-high reset (clears `R0`–`R7` to `0`) |
| `global_en` | in | `std_logic` | — | From `writeback_mux` (`'0'` freezes RF on `HLT`) |
| `rsrc1_addr` | in | `std_logic_vector(2 downto 0)` | — | `if_id_reg.instr_out(23 downto 21)` (`Ra[2:0]`) |
| `rsrc2_addr` | in | `std_logic_vector(2 downto 0)` | — | `if_id_reg.instr_out(18 downto 16)` (`Rb[2:0]`) |
| `wb_we` | in | `std_logic` | — | `mem_wb_reg.v_out AND mem_wb_reg.reg_write` |
| `wb_addr` | in | `std_logic_vector(2 downto 0)` | — | `mem_wb_reg.rdst_out` |
| `wb_data` | in | `std_logic_vector(31 downto 0)` | — | From `writeback_mux.wb_data` |
| `r1_data` | out | `std_logic_vector(31 downto 0)` | — | Combinational read → `id_ex1_reg.r1_in` |
| `r2_data` | out | `std_logic_vector(31 downto 0)` | — | Combinational read → `id_ex1_reg.r2_in` |
| `dbg_regs` | out | array `0..7` of `32-bit` (or 8 ports `r0_dbg..r7_dbg`) | `0` | To `processor_top` for ModelSim `.do` wave (`R0`–`R7`) |

### Behavioral Contract

- **`R0`–`R7` are ALL normal general-purpose read/write registers** (`R0` is **NOT** hardwired zero!).
- **Write (first half of cycle):** on `falling_edge(clk)`, if `global_en = '1'` and `wb_we = '1'`, write `regs(to_integer(unsigned(wb_addr))) <= wb_data`. On `rst = '1'`, clear all 8 registers to `0`.
- **Read (second half of cycle):** both ports are combinational. An instruction in ID sees the falling-edge write before the ending `rising_edge(clk)` latches `ID/EX1`.

**2026-12-18 implementation:** `valid_q` resets asynchronously to zero. For each port, return zero if its word is invalid, otherwise `last_data_q` on an address match with `last_addr_q`, otherwise the addressed `data_q` word. The bypass captures only an enabled falling-edge write, stays stable across holds and disabled writes, and resets asynchronously. `MLAB, no_rw_check` is safe only with this bypass: the colliding memory output is never selected. Two 8 × 32 asynchronous-read MLAB copies supply the ports; the shared 4096 × 32 program/data RAM remains separate. Reset masks stale backing data until that word is rewritten.

The eight debug outputs mirror the same committed writes and asynchronous reset. Fixed-address taps directly on `data_q` prevent MLAB inference. Quartus prunes the mirror when `de1soc_top` leaves these outputs open. `tb_register_file` checks both actual read ports independently of the mirror, including after a second write displaces the bypass and after a reset between edges.

---

## 3. `rtl/decode/id_ex1_reg.vhd` — ID/EX1 Pipeline Register (147 bits static / 148 dynamic)

### Generic & Control Ports

| Name | Kind / Dir | Width | Meaning |
|---|---|---:|---|
| `DYNAMIC_PREDICT` | generic | `boolean` | Includes 1-bit `pred_taken` FF only when `true` |
| `clk`, `rst`, `global_en` | in | 1 each | Clock (`rising_edge`), active-high reset, HLT enable |
| `flush_e1` | in | 1 | From `hdu` (EX2 mispredict/redirect kill) |
| `bubble_e1` | in | 1 | From `hdu` (stall/drain bubble injection) |

### Exact Field Map (147 bits static / 148 dynamic)

| Group | Fields | Bits | Input Source |
|---|---|---:|---|
| **WB** | `reg_write`, `mem_to_reg` | 2 | `control_unit` |
| **MEM** | `mem_read`, `mem_write`, `out_en`, `load_pc_mem`, `is_rti` | 5 | `control_unit` |
| **EX2** | `jump_sel[1:0]`, `br_c`, `mem_addr_sel[1:0]`, `mem_data_sel[1:0]`, `st_op`, `push_call_int` | 9 | `control_unit` |
| **EX1** | `alu_op[3:0]`, `ccr_en[1:0]`, `in_en`, `alu_src_b`, `swap_phase`, `is_swap` | 10 | `control_unit` + `hdu.swap_phase` |
| **HLT** | `is_hlt` | 1 | `control_unit` |
| **PC** | `pc[11:0]` | 12 | `pc_reg.pc_out` when `int_inject_hw_uop1 = '1'`, else `if_id_reg.pc_out` |
| **Operands** | `r1[31:0]`, `r2[31:0]`, `imm[31:0]` | 96 | `register_file.r1_data`, `r2_data`, **`memory_stage.q`** (Word 2!) |
| **Reg IDs** | `rsrc1[2:0]`, `rsrc2[2:0]`, `rdst[2:0]` | 9 | `instr(23:21)`, `instr(18:16)`, `instr(13:11)` |
| **INT** | `int_op[1:0]` | 2 | `control_unit.int_op_out` |
| **Valid** | `v` | 1 | `(if_id_reg.v_out OR int_inject_uop1 OR int_inject_uop2)` |
| **Predictor** | `pred_taken` *(only if `DYNAMIC_PREDICT`)* | 0 / 1 | `dynamic_predictor.pred_taken_id` |

### Update Priority (`rising_edge(clk)`, gated by `global_en = '1'`)

1. **`rst = '1'` or `flush_e1 = '1'` or `bubble_e1 = '1'`:** clear `v <= '0'` and all side-effect control bits (`reg_write`, `mem_read`, `mem_write`, `out_en`, `load_pc_mem`, `is_rti`, `br_c`, `st_op`, `ccr_en`, `is_swap`, `is_hlt`) to `'0'`.
2. **Otherwise:** latch all inputs unconditionally (`ID/EX1` never holds; stalls hold `IF/ID` and bubble `ID/EX1`).

---

## 4. Verification Checklist

1. Verify every row of the 29-instruction truth table in `tb_control_unit.vhd`, explicitly checking `IN` (`mem_to_reg='0'`), `OUT` (`alu_op=0101`), `SETC` (`alu_op=1001, ccr_en=01`), `SWAP` (`0101` in phase 0, `1101` in phase 1), and `reads_ra`/`reads_rb` on `LDM` (`reads_ra='0'`) and `R0`.
2. Verify `register_file` writes `R0` normally and delivers freshly written WB data to ID in the second half of the same cycle.
3. Verify `id_ex1_reg` latches `pc_reg.pc_out` (not stale `if_id_reg.pc_out`) during HW interrupt µop 1.
