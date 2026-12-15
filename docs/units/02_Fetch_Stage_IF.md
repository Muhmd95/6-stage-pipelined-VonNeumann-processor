# Unit 02 — Instruction Fetch Stage (IF) & Dynamic Predictor

**Repo files covered:**
- `rtl/fetch/pc_reg.vhd`
- `rtl/fetch/pc_mux.vhd`
- `rtl/fetch/if_id_reg.vhd`
- `rtl/fetch/dynamic_predictor.vhd`

**Stage summary:** Drives `next_pc` directly into both `pc_reg` and the M10K RAM address mux (via `memory_stage`), maintains `fetch_granted` and reset sequencer `boot_st`, latches incoming instructions into `IF/ID`, and provides 2-bit dynamic branch prediction (`dynamic_predictor.vhd`, implemented & unit-verified) when `DYNAMIC_PREDICT = true` (stripped to 0 ALMs / 0 FFs when `DYNAMIC_PREDICT = false`).

---

## 1. `rtl/fetch/pc_reg.vhd` — PC, `fetch_granted` & Boot Sequencer

### Ports

| Port | Dir | Type / Width | Reset Value | Source / Consumer |
|---|---|---|---|---|
| `clk` | in | `std_logic` | — | Global rising-edge clock |
| `rst` | in | `std_logic` | — | Active-high reset (`RESET.IN`) |
| `global_en` | in | `std_logic` | — | From `writeback_mux` (`'0'` when halted) |
| `next_pc` | in | `std_logic_vector(11 downto 0)` | — | From `pc_mux` |
| `data_req` | in | `std_logic` | — | From `memory_stage` (EX2 RAM port grant) |
| `pc_out` | out | `std_logic_vector(11 downto 0)` | `x"000"` | To `pc_mux`, `if_id_reg`, `processor_top` (zero-ext to 32-bit) |
| `fetch_granted` | out | `std_logic` | `'0'` | To `hdu`, `pc_mux`, `if_id_reg`, `dynamic_predictor` |
| `boot_st` | out | `std_logic_vector(1 downto 0)` | `BOOT_ADDR` (`"01"`) | To `pc_mux`, `memory_stage`, `if_id_reg`, `hdu` |

### Sequential Equations (`rising_edge(clk)`)

```vhdl
-- Uniform reset policy: asynchronous active-high rst (immediately wakes HLT).
-- process(clk, rst):
--   if rst = '1' then
--       boot_st <= BOOT_ADDR; pc_out <= (others => '0'); fetch_granted <= '0';
--   elsif rising_edge(clk) then
--       if global_en = '1' then
pc_out        <= next_pc;
fetch_granted <= '1' when (boot_st /= BOOT_ADDR) and (data_req = '0') else '0';

case boot_st is
    when BOOT_ADDR   => boot_st <= BOOT_WAIT_Q;   -- RAM just sampled M[0]
    when BOOT_WAIT_Q => boot_st <= BOOT_RUN;      -- RAM & PC just sampled M[M[0]] address
    when others      => boot_st <= BOOT_RUN;      -- Normal execution
end case;
```

**Why `pc_out` always matches `q`:** Because `pc_out` and `m10k_wrapper.addr_reg` both latch `next_pc` on the same rising edge whenever `data_req = '0'`, `pc_out` directly serves as `fetch_pc_hold` — zero extra PC hold register needed.

---

## 2. `rtl/fetch/pc_mux.vhd` — Optimized Next-PC & `PC_en` Carry-In Unit

### Generic & Ports

| Name | Kind / Dir | Type / Width | Source / Consumer |
|---|---|---|---|
| `DYNAMIC_PREDICT` | generic | `boolean := false` | From `processor_top` |
| `rst` | in | `std_logic` | Active-high reset |
| `boot_st` | in | `std_logic_vector(1 downto 0)` | From `pc_reg` |
| `pc_curr` | in | `std_logic_vector(11 downto 0)` | From `pc_reg.pc_out` |
| `pc_en` | in | `std_logic` | Solely driven by `hdu` (`docs/units/04_Hazard_Detection_Unit.md`) |
| `ram_q_pc` | in | `std_logic_vector(11 downto 0)` | `q(11 downto 0)` from `memory_stage` (boot / `LOAD_PC_MEM` / `IF_BR_DST`) |
| `load_pc_mem_valid` | in | `std_logic` | From `memory_stage` (`EX2_MEM.V & MemRead & LOAD_PC_MEM`) |
| `ex2_redirect` | in | `std_logic` | From `branch_unit` (`mispredict`) |
| `ex2_target` | in | `std_logic_vector(11 downto 0)` | From `branch_unit` (`BR_DST` or dynamic `PC + 2`) |
| `dyn_id_redirect` | in | `std_logic` | From `dynamic_predictor` (unused when `DYNAMIC_PREDICT = false`) |
| `next_pc` | out | `std_logic_vector(11 downto 0)` | To `pc_reg` **and** `memory_stage` RAM address mux |

### Combinational Equations (Cyclone V Area-Optimized)

1. **Carry-in incrementer (`PC_en` merged into `+1`, eliminating 12-bit hold mux):**
   ```vhdl
   pc_seq <= std_logic_vector(unsigned(pc_curr) + unsigned'("" & pc_en));
   -- pc_en = '1' -> pc_curr + 1 (advance)
   -- pc_en = '0' -> pc_curr     (hold / retry — keeps RAM aligned with pc_curr)
   ```

2. **2-bit priority encoder (`pc_sel[1:0]`):**
   ```vhdl
   if (rst = '1') or (boot_st = BOOT_ADDR) then
       pc_sel <= PCSEL_ZERO;                                      -- "00": 0 (read M[0])
   elsif (boot_st = BOOT_WAIT_Q) or (load_pc_mem_valid = '1') then
       pc_sel <= PCSEL_Q;                                         -- "01": q[11:0] (M[0] or RET/RTI/INT)
   elsif (ex2_redirect = '1') then
       pc_sel <= PCSEL_EX2;                                       -- "10": ex2_target (EX2 redirect)
   elsif DYNAMIC_PREDICT and (dyn_id_redirect = '1') then
       pc_sel <= PCSEL_Q;                                         -- "01": q[11:0] (IF_BR_DST; stripped in static)
   else
       pc_sel <= PCSEL_SEQ;                                       -- "11": pc_seq (PC_reg + PC_en)
   end if;
   ```

3. **Flat 12-bit 4:1 mux (`"00"` is constant zero → 5-input LUT per bit):**
   ```vhdl
   with pc_sel select
       next_pc <= (others => '0') when PCSEL_ZERO,
                  ram_q_pc        when PCSEL_Q,
                  ex2_target      when PCSEL_EX2,
                  pc_seq          when others;
   ```

---

## 3. `rtl/fetch/if_id_reg.vhd` — IF/ID Pipeline Register (45 bits)

### Ports

| Port | Dir | Type / Width | Reset Value | Source / Consumer |
|---|---|---|---|---|
| `clk`, `rst`, `global_en` | in | `std_logic` | — | Clock, reset, HLT enable |
| `if_id_en` | in | `std_logic` | — | From `hdu` (`'0'` = hold current instruction) |
| `flush_id` | in | `std_logic` | — | From `hdu` (`'1'` = kill to bubble, overrides hold!) |
| `if_take_valid` | in | `std_logic` | — | `(boot_st = BOOT_RUN) AND fetch_granted AND (NOT hw_draining) AND (NOT id_consume_word2)` |
| `instr_in` | in | `std_logic_vector(31 downto 0)` | — | `q(31 downto 0)` from `memory_stage` |
| `pc_in` | in | `std_logic_vector(11 downto 0)` | — | `pc_out` from `pc_reg` |
| `instr_out` | out | `std_logic_vector(31 downto 0)` | `x"00000000"` | To `control_unit`, `register_file`, `hdu`, `dynamic_predictor` |
| `pc_out` | out | `std_logic_vector(11 downto 0)` | `x"000"` | To `id_ex1_reg` |
| `v_out` | out | `std_logic` | `'0'` | To `control_unit`, `hdu`, `id_ex1_reg`, `dynamic_predictor` |

### Register Bit Budget & Update Priority

- **Total bits:** `32 (Instruction) + 12 (PC) + 1 (V) = 45 FFs`.
- **Priority (`process(clk, rst)`, asynchronous active-high `rst`):**
  1. **`rst = '1'` (async):** immediately clears `v_out <= '0'`, `instr_out <= (others => '0')`, `pc_out <= (others => '0')` (regardless of `global_en`).
  2. **Else on `rising_edge(clk)` when `global_en = '1'`:**
     - **`flush_id = '1'`:** `v_out <= '0'`, `instr_out <= (others => '0')`.
     - **`if_id_en = '1'` and `if_take_valid = '0'`:** inject bubble (`v_out <= '0'`, `instr_out <= (others => '0')`) — covers boot cycles, structural conflict (`fetch_granted = 0`), HW drain (`hw_draining` blocks **new Word-1 admission only**), and Word-2 consumption (`id_consume_word2 = IF_ID.V AND id_w`).
     - **`if_id_en = '1'` and `if_take_valid = '1'`:** latch `instr_out <= instr_in`, `pc_out <= pc_in`, `v_out <= '1'`.
     - **`if_id_en = '0'`:** hold all fields unchanged.

---

## 4. `rtl/fetch/dynamic_predictor.vhd` — 2-Bit Global Predictor (Implemented; Gated by `DYNAMIC_PREDICT`)

### Generic & Ports

| Name | Kind / Dir | Type / Width | Reset Value | Source / Consumer |
|---|---|---|---|---|
| `DYNAMIC_PREDICT` | generic | `boolean := false` | — | `false` strips all predictor hardware (**0 ALMs, 0 FFs**) |
| `clk`, `rst`, `global_en` | in | `std_logic` | — | Clock, reset, HLT enable |
| `id_valid` | in | `std_logic` | — | `if_id_reg.v_out` |
| `id_opcode` | in | `std_logic_vector(5 downto 0)` | — | `if_id_reg.instr_out(31 downto 26)` |
| `fetch_granted` | in | `std_logic` | — | From `pc_reg` (ensures Word-2 target is valid on `q`) |
| `if_id_en` | in | `std_logic` | — | From `hdu` (do not redirect while ID is stalled) |
| `flush_id` | in | `std_logic` | — | From `hdu` |
| `hw_draining` | in | `std_logic` | — | From `hdu` |
| `ex2_update_en` | in | `std_logic` | — | From `branch_unit` (`EX1_EX2.V & Br_c & (Jump_sel /= "11")`) |
| `ex2_branch_taken` | in | `std_logic` | — | From `branch_unit` |
| `pred_taken_id` | out | `std_logic` | `'0'` | Accepted early redirect (= `dyn_id_redirect`) → `id_ex1_reg` (`'0'` when static) |
| `dyn_id_redirect` | out | `std_logic` | `'0'` | To `pc_mux` (always `'0'` when `DYNAMIC_PREDICT = false`) |

### Equations

- **When `DYNAMIC_PREDICT = false` (`generate`):**
  ```vhdl
  pred_taken_id   <= '0';
  dyn_id_redirect <= '0';
  ```
- **When `DYNAMIC_PREDICT = true` (`generate`):**
  - 2-bit saturating counter `cnt[1:0]`, asynchronously reset to **`"01"` (Weak Not Taken)** (adopted in `DECISIONS.md` 2026-12-15; overrides `global_en`):
    - `00` (Strong NT) → NT:`00`, T:`01` (`counter_pred = cnt(1) = '0'`)
    - `01` (Weak NT)   → NT:`00`, T:`10` (`counter_pred = cnt(1) = '0'`)
    - `10` (Weak T)    → NT:`01`, T:`11` (`counter_pred = cnt(1) = '1'`)
    - `11` (Strong T)  → NT:`10`, T:`11` (`counter_pred = cnt(1) = '1'`)
    - Updates on `rising_edge(clk)` when `global_en = '1' and ex2_update_en = '1'`.
  - Branch classification in ID:
    - `is_cond_br_id = '1'` when `id_opcode = OP_JZ or OP_JN or OP_JC` else `'0'`
    - `is_uncond_id  = '1'` when `id_opcode = OP_JMP or OP_CALL` else `'0'`
  - Prediction & early ID redirect (Word-2 `IF_BR_DST` is already on `q[11:0]`):
    - `pred_intent     = is_uncond_id OR (is_cond_br_id AND cnt(1))`
    - `dyn_id_redirect = id_valid AND fetch_granted AND if_id_en AND (NOT flush_id) AND (NOT hw_draining) AND pred_intent`
    - `pred_taken_id   = dyn_id_redirect` *(carry only the **actually accepted** redirect into `ID/EX1` so `JMP`/`CALL` cannot skip EX2 correction if ID redirect was suppressed)*

---

## 5. Edge Cases & Verification Checklist

1. **Reset (sync & async pulse):** Verify `BOOT_ADDR → BOOT_WAIT_Q → BOOT_RUN` reads `M[0]`, never decodes `M[0]`, and delivers `M[M[0]]` into `IF/ID` with `PC = M[0]` and `V = 1`.
2. **Stall (`PC_en = 0`):** Verify `next_pc = pc_curr` so RAM keeps outputting the held instruction without losing a word.
3. **Structural conflict (`data_req = 1`):** Verify `IF/ID` takes the valid word already on `q` during that cycle while `PC_reg` advances and `fetch_granted <= 0`, then inserts 1 bubble and retries `PC_reg` on the next cycle.
4. **Static build resource check:** Confirm `DYNAMIC_PREDICT = false` adds **0 FFs / 0 ALMs** in Quartus synthesis report.
5. **Dynamic loop test:** Train counter `01 → 10 → 11` across loop iterations (0 flush cycles after warm-up), then exit loop with 1 mispredict recovering to `PC + 2`.
