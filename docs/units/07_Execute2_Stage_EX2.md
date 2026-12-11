# Unit 07 — Execute-2 Stage (EX2): Branch, Address, SP & EX2/MEM Register

**Repo files covered:**
- `rtl/execute2/target_adder.vhd`
- `rtl/execute2/branch_unit.vhd`
- `rtl/execute2/stack_pointer.vhd`
- `rtl/execute2/ex2_mem_reg.vhd`
- *(EX2 RAM request muxes documented in §5 reside in `rtl/top/processor_top.vhd`)*

**Stage summary:** Computes effective memory/branch addresses (`E2_add`), resolves conditional/unconditional branches and unified `mispredict`, computes `PC + {0, 1, 2}`, updates `SP`, drives combinational RAM requests directly to `memory_stage` (bypassing `EX2/MEM`), and latches only response-side metadata into the revised 44-bit `EX2/MEM` register. **EX2 never stalls.**

---

## 1. `rtl/execute2/target_adder.vhd` — Unified EX2 Address / Target Adder

### Ports

| Port | Dir | Type / Width | Source / Consumer |
|---|---|---|---|
| `r1_fwd` | in | `std_logic_vector(31 downto 0)` | `ex1_ex2_reg.r1_fwd_out` (`LDD`/`STD` base) |
| `alu_out` | in | `std_logic_vector(31 downto 0)` | `ex1_ex2_reg.alu_out` (Word-2 offset or absolute target passed via `PASS_B`) |
| `br_c` | in | `std_logic` | `ex1_ex2_reg.br_c_out` (`'1'` for `JZ/JN/JC/JMP/CALL`, `'0'` for `LDD/STD`) |
| `e2_add_full` | out | `std_logic_vector(31 downto 0)` | Full 32-bit sum (for simulation range assertion) |
| `e2_add_addr` | out | `std_logic_vector(11 downto 0)` | Low 12 bits → `branch_unit.br_dst` and EX2 `MemAddress_sel = "00"` |

### Equations

```vhdl
-- R0 is a normal GP register, so branch/jump base MUST be muxed to constant 0 via E2_BaseSel = NOT br_c:
base_op     <= (others => '0') when br_c = '1' else r1_fwd;
e2_add_full <= std_logic_vector(unsigned(base_op) + unsigned(alu_out));
e2_add_addr <= e2_add_full(11 downto 0);
```
*Simulation assertion (`-- synthesis translate_off`):* When `ex2_v = '1'` and either `br_c = '1'` or `((mem_read='1' or mem_write='1') and mem_addr_sel="00")`, assert `e2_add_full(31 downto 12) = x"00000"` (`0..4095` legal address contract).

---

## 2. `rtl/execute2/branch_unit.vhd` — Branch Resolver, `PC_add` & Unified Mispredict

### Generic & Ports

| Name | Kind / Dir | Type / Width | Source / Consumer |
|---|---|---|---|
| `DYNAMIC_PREDICT` | generic | `boolean := false` | Strips `PC + 2` recovery mux when `false` |
| `ex2_v` | in | `std_logic` | `ex1_ex2_reg.v_out` |
| `br_c` | in | `std_logic` | `ex1_ex2_reg.br_c_out` |
| `jump_sel` | in | `std_logic_vector(1 downto 0)` | `ex1_ex2_reg.jump_sel_out` (`00`=Z, `01`=N, `10`=C, `11`=uncond) |
| `ccr_z`, `ccr_n`, `ccr_c` | in | `std_logic` | From `ccr` |
| `ex2_pred_taken` | in | `std_logic` | `ex1_ex2_reg.pred_taken_out` (`'0'` when static) |
| `ex2_pc` | in | `std_logic_vector(11 downto 0)` | `ex1_ex2_reg.pc_out` |
| `ex2_int_op` | in | `std_logic_vector(1 downto 0)` | `ex1_ex2_reg.int_op_out` (`01`=+0, `10/11`=+1, `00`=+2) |
| `br_dst` | in | `std_logic_vector(11 downto 0)` | `target_adder.e2_add_addr` |
| `branch_taken` | out | `std_logic` | To `dynamic_predictor` |
| `update_en` | out | `std_logic` | To `dynamic_predictor` (conditional branches only!) |
| `mispredict` | out | `std_logic` | To `hdu.ex2_mispredict` and `pc_mux.ex2_redirect` |
| `ex2_target` | out | `std_logic_vector(11 downto 0)` | To `pc_mux.ex2_target` |
| `pc_add` | out | `std_logic_vector(11 downto 0)` | To EX2 `MemData_sel` (`CALL` `PC+2`, `SW INT` `PC+1`, `HW INT` `PC+0`) |
| `ex2_clr_z`, `ex2_clr_n`, `ex2_clr_c` | out | `std_logic` | To `ccr` (valid taken `JZ`/`JN`/`JC` tested-flag clear) |

### Combinational Equations

```vhdl
-- 1. Condition evaluation:
with jump_sel select
    cond_met <= ccr_z when JMP_Z,
                ccr_n when JMP_N,
                ccr_c when JMP_C,
                '1'   when others;                      -- JMP_UNCOND (JMP, CALL)

branch_taken <= br_c and cond_met;
is_cond_br   <= ex2_v and br_c and to_sl(jump_sel /= JMP_UNCOND);

-- 2. Predictor training (NEVER trains on JMP/CALL):
update_en <= is_cond_br;

-- 3. Unified mispredict (works identically for static & dynamic across all 5 ops!):
--    Static (pred_eff='0'): mispredict = ex2_v & br_c & branch_taken (taken JZ/JN/JC + JMP/CALL)
--    Dynamic: conditional = pred XOR taken; JMP/CALL = 1 XOR 1 = 0 (already redirected in ID!)
pred_eff   <= ex2_pred_taken when DYNAMIC_PREDICT else '0';
mispredict <= ex2_v and br_c and (pred_eff xor branch_taken);

-- 4. Tested-flag clear (ONLY on valid TAKEN JZ/JN/JC; JMP/not-taken clear nothing):
clr_en    <= is_cond_br and branch_taken;
ex2_clr_z <= clr_en and to_sl(jump_sel = JMP_Z);
ex2_clr_n <= clr_en and to_sl(jump_sel = JMP_N);
ex2_clr_c <= clr_en and to_sl(jump_sel = JMP_C);

-- 5. PC + addend derived directly from ex2_int_op (0 extra control bits!):
with ex2_int_op select
    pc_addend <= "00" when INT_HW,                      -- +0 (HW INT)
                 "01" when INT_SW0 | INT_SW1,           -- +1 (SW INT)
                 "10" when others;                      -- +2 (CALL & dynamic recovery)

pc_add <= std_logic_vector(unsigned(ex2_pc) + resize(unsigned(pc_addend), 12));

-- 6. Redirect target (static build optimizes away the 12-bit recovery mux!):
ex2_target <= br_dst when (not DYNAMIC_PREDICT) or (branch_taken = '1') else pc_add;
```

---

## 3. `rtl/execute2/stack_pointer.vhd` — 32-Bit Stack Pointer Counter

### Ports

| Port | Dir | Type / Width | Reset Value | Source / Consumer |
|---|---|---|---|---|
| `clk`, `rst`, `global_en` | in | `std_logic` | — | Clock (`rising_edge`), active-high reset, HLT enable |
| `ex2_v` | in | `std_logic` | — | `ex1_ex2_reg.v_out` |
| `st_op` | in | `std_logic` | — | `ex1_ex2_reg.st_op_out` (`'1'` for `PUSH/POP/CALL/RET/RTI/INT µ1`) |
| `push_call_int` | in | `std_logic` | — | `ex1_ex2_reg.push_call_int_out` (`'1'`=decrement/push, `'0'`=increment/pop) |
| `sp_out` | out | `std_logic_vector(31 downto 0)` | `x"00000FFF"` | To `processor_top` waveform (`SP`) |
| `sp_mem_addr` | out | `std_logic_vector(11 downto 0)` | `x"FFF"` | To EX2 `MemAddress_sel = "01"` |

### Equations

```vhdl
sp_plus1  <= std_logic_vector(unsigned(sp_q) + 1);
sp_minus1 <= std_logic_vector(unsigned(sp_q) - 1);

-- PUSH/CALL/INT µ1 write at old SP, then commit SP <= SP - 1.
-- POP/RET/RTI increment first, so they address (old SP + 1) and commit SP <= SP + 1!
sp_mem_addr <= sp_q(11 downto 0) when push_call_int = '1' else sp_plus1(11 downto 0);
sp_out      <= sp_q;

-- Sequential on rising_edge(clk):
-- Reset: sp_q <= SP_INIT (x"00000FFF" = 4095)
-- When global_en = '1' and ex2_v = '1' and st_op = '1':
if push_call_int = '1' then
    sp_q <= sp_minus1;
else
    sp_q <= sp_plus1;
end if;
```

---

## 4. `rtl/execute2/ex2_mem_reg.vhd` — Revised EX2/MEM Register (44 bits)

**Key change vs. Phase 1:** `m_address` (32) and `m_data` (32) are **removed** (−64 FFs) because EX2 drives RAM directly. `mem_read` is kept strictly as a **response-side qualifier** (never replayed to RAM). **Never stalls; only cleared by `rst`.**

### Exact Field Map (Total = 44 FFs)

| Group | Fields | Bits | Input Source |
|---|---|---:|---|
| **WB** | `reg_write`, `mem_to_reg` | 2 | `ex1_ex2_reg` |
| **MEM response** | `mem_read`, `out_en`, `load_pc_mem`, `is_ret`, `is_rti` | 5 | `ex1_ex2_reg` |
| **HLT** | `is_hlt` | 1 | `ex1_ex2_reg` |
| **Data & ID** | `alu_out[31:0]`, `rdst[2:0]`, `v` (1) | 36 | `ex1_ex2_reg` |

---

## 5. EX2 Combinational RAM Request Muxes (in `rtl/top/processor_top.vhd`)

Bypass `EX2/MEM` straight into `memory_stage`:

```vhdl
-- Interrupt vector address (MemAddress_sel = "10"):
with ex1_ex2_int_op select
    int_vec_addr <= VEC_HW_INT  when INT_HW,   -- x"001" (M[1])
                    VEC_SW_INT0 when INT_SW0,  -- x"002" (M[2])
                    VEC_SW_INT1 when INT_SW1,  -- x"003" (M[3])
                    (others => '0') when others;

-- EX2 memory address (12-bit):
with ex1_ex2_mem_addr_sel select
    ex2_m_address <= e2_add_addr  when MADDR_ALU,  -- "00": LDD/STD
                     sp_mem_addr  when MADDR_SP,   -- "01": PUSH/POP/CALL/RET/RTI/INT µ1
                     int_vec_addr when others;     -- "10": INT µ2 (HW/SW vector)

-- EX2 memory write data (32-bit):
-- Interrupt packed word: [31:29]={Z,N,C}, [28:12]=0, [11:0]=PC_save
int_packed_word <= ccr_z & ccr_n & ccr_c & (16 downto 0 => '0') & pc_add;

with ex1_ex2_mem_data_sel select
    ex2_m_data <= ex1_ex2_r2_fwd               when MDATA_R2,   -- "00": STD, PUSH
                  (19 downto 0 => '0') & pc_add when MDATA_PC2,  -- "01": CALL (PC+2)
                  int_packed_word              when others;     -- "10": INT µ1
```

---

## 6. Verification Checklist

1. Verify `LDD`/`STD` with `R0` holding a non-zero base address (`E2_BaseSel = 1`) and `JZ`/`JMP`/`CALL` ignoring `R0` (`E2_BaseSel = 0`).
2. Verify `PUSH R1; POP R2` writes at `0xFFF`, decrements SP to `0xFFE`, then reads at `0xFFE + 1 = 0xFFF` and restores SP to `0xFFF`.
3. Verify `INT` packed word bit positions: `bit 31 = Z`, `bit 30 = N`, `bit 29 = C`, `[11:0] = PC_save` (`+0` HW, `+1` SW).
4. Verify `branch_unit.mispredict` on both `DYNAMIC_PREDICT = false` and `true`, including `CALL` / `JMP` (`1 XOR 1 = 0` in dynamic mode).
