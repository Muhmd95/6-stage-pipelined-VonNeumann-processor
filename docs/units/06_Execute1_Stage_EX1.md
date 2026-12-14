# Unit 06 — Execute-1 Stage (EX1): ALU, CCR & EX1/EX2 Register

**Repo files covered:**
- `rtl/execute1/alu.vhd`
- `rtl/execute1/ccr.vhd`
- `rtl/execute1/ex1_ex2_reg.vhd`
- *(EX1 glue muxes documented in §4 reside in `rtl/top/processor_top.vhd`)*

**Stage summary:** Applies 3-tap forwarding to `R1`/`R2`, selects `Imm` vs `R2_fwd` on Operand B, executes the 4-bit `Alu_Op[3:0]` (with `PASS_B = 0101`, `PASS_A = 1101`, `SETC = 1001`), updates the 3-bit `CCR` (`{Z,N,C}`), muxes `IN_Port`, selects SWAP `Rdst` via `swap_phase & is_swap`, and latches forwarded `R1_fwd`/`R2_fwd` and `Alu_out` into `EX1/EX2`.

---

## 1. `rtl/execute1/alu.vhd` — 32-Bit 4-Bit-Control ALU

### Ports

| Port | Dir | Type / Width | Source / Consumer |
|---|---|---|---|
| `a` | in | `std_logic_vector(31 downto 0)` | `r1_fwd` (after EX1 Operand-A forwarding mux) |
| `b` | in | `std_logic_vector(31 downto 0)` | `alu_in_b` (`id_ex1.imm` when `alu_src_b='1'` else `r2_fwd`) |
| `alu_op` | in | `std_logic_vector(3 downto 0)` | `id_ex1_reg.alu_op_out` |
| `result` | out | `std_logic_vector(31 downto 0)` | To EX1 `IN_Port` mux |
| `z_out` | out | `std_logic` | To `ccr` (`'1'` when `result = x"00000000"`) |
| `n_out` | out | `std_logic` | To `ccr` (`result(31)`) |
| `c_out` | out | `std_logic` | To `ccr` (carry/borrow/shift-out or `'1'` for `SETC`) |

### Exact ALU Equations

Use a 33-bit unsigned intermediate (`sum_33`, `diff_33`, `inc_33`) so carry/borrow extraction is 100% unambiguous and synthesizes cleanly to one Cyclone V carry chain:

| `alu_op[3:0]` | Constant | `result[31:0]` | `c_out` |
|---|---|---|---|
| `"0000"` | `ALU_ADD` | `('0' & unsigned(a)) + ('0' & unsigned(b))` → bits `31:0` | bit `32` |
| `"0001"` | `ALU_SUB` | `('0' & unsigned(a)) - ('0' & unsigned(b))` → bits `31:0` | bit `32` — **`C = borrow` (user-confirmed, and `CMP` same)**: `'1'` iff `unsigned(a) < unsigned(b)` |
| `"0010"` | `ALU_AND` | `a and b` | `'0'` *(ignored: `ccr_en="10"`)* |
| `"0011"` | `ALU_NOT` | `not a` | `'0'` *(ignored: `ccr_en="10"`)* |
| `"0100"` | `ALU_INC` | `('0' & unsigned(a)) + 1` → bits `31:0` | bit `32` |
| **`"0101"`** | **`ALU_PASS_B`** | **`b`** | `'0'` *(ignored: `ccr_en="00"`)* |
| `"0110"` | `ALU_SHL` | `std_logic_vector(shift_left(unsigned(a), shamt))` (`shamt = to_integer(unsigned(b(4 downto 0)))`) | `wide(32)` where `wide := shift_left(unsigned('0' & a), shamt)` — equals `a(32-shamt)`, and is `'0'` when `shamt = 0` with **no out-of-range index** |
| `"0111"` | `ALU_SHR` | `std_logic_vector(shift_right(unsigned(a), shamt))` (logical zero-fill) | `'0'` *(ignored: `ccr_en="10"`)* |
| **`"1001"`** | **`ALU_SETC`** | `(others => '0')` | **`'1'`** *(loaded by `ccr_en="01"`)* |
| **`"1101"`** | **`ALU_PASS_A`** | **`a`** | `'0'` *(ignored: `ccr_en="00"`)* |
| others | default | `(others => '0')` | `'0'` |

- **`z_out <= '1' when result = x"00000000" else '0';`** — inside a `process` this must be written as `if result = x"00000000" then z_out <= '1'; else z_out <= '0'; end if;` because a conditional *signal assignment* is not a sequential statement before VHDL-2008 (Quartus 16.1 / `vcom -93` rejects it).
- **`n_out <= result(31);`**
- *VHDL-93 rule:* a comparison such as `(a and (x = y))` mixes `std_logic` with `boolean` and does not compile. Use the local `b2s()` helper (see Unit 04) wherever a comparison feeds a `std_logic` expression.
- *Resource note:* `ALU_ADD`, `ALU_SUB`, and `ALU_INC` can share one 33-bit add/sub core in Quartus to save ~16 ALMs. **Not measured.**
- *Flag meaning after `CMP a,b` with `C = borrow`:* `Z = '1'` iff `a = b`, `N = result(31)` (sign bit of `a - b`; equals signed `a < b` only when no signed overflow occurs), `C = '1'` iff `unsigned(a) < unsigned(b)` (`JC` therefore means unsigned-less-than). Agent 4's branch tests must match this. `CMP` has no opcode of its own in EX1: Unit 03 decodes `FN_CMP` as `alu_op=0001` (`ALU_SUB`), `ccr_en="11"`, `reg_write=0`, so `CMP` inherits exactly the `SUB` borrow and writes no register.

---

## 2. `rtl/execute1/ccr.vhd` — 3-Bit Condition Code Register (`{Z, N, C}`)

### Ports

| Port | Dir | Type / Width | Reset Value | Source / Consumer |
|---|---|---|---|---|
| `clk`, `rst`, `global_en` | in | `std_logic` | — | Clock (`rising_edge`), active-high reset, HLT enable |
| `ex1_valid` | in | `std_logic` | — | `id_ex1_reg.v_out AND (NOT flush_e1)` *(flushed younger EX1 op NEVER writes flags!)* |
| `ccr_en` | in | `std_logic_vector(1 downto 0)` | — | `id_ex1_reg.ccr_en_out` (`00` hold, `01` C only, `10` Z/N, `11` Z/N/C) |
| `alu_z`, `alu_n`, `alu_c` | in | `std_logic` | — | From `alu` |
| `ex2_clr_z`, `ex2_clr_n`, `ex2_clr_c` | in | `std_logic` | — | From `branch_unit` (asserted ONLY on valid **taken** `JZ`/`JN`/`JC`!) |
| `rti_valid` | in | `std_logic` | — | From `memory_stage` (`EX2_MEM.V & MemRead & RTI`) |
| `rti_flags` | in | `std_logic_vector(2 downto 0)` | — | `q(31 downto 29)` (`rti_flags(2)=Z, rti_flags(1)=N, rti_flags(0)=C`) |
| `z_out`, `n_out`, `c_out` | out | `std_logic` | `'0'` | To `branch_unit`, EX2 interrupt packer, `processor_top` (`ccr_dbg = '0' & C & N & Z`) |

### Per-Bit Priority Equations (`process(clk, rst)`: asynchronous active-high `rst`, rising-edge `clk`)

Priority order: **`1. Rst` > `2. Valid RTI restore` > `3. Valid EX1 ALU write` > `4. Valid EX2 taken branch clear` > `5. Hold`**:

```vhdl
-- Reset: z_q <= '0'; n_q <= '0'; c_q <= '0';
-- On rising_edge(clk) when global_en = '1':
if rti_valid = '1' then
    z_q <= rti_flags(2);   -- q(31) = Z
    n_q <= rti_flags(1);   -- q(30) = N
    c_q <= rti_flags(0);   -- q(29) = C
else
    -- Z flag (ccr_en = "10" or "11" writes Z; EX1 wins over EX2 clear on same-bit edge conflict):
    if ex1_valid = '1' and ccr_en(1) = '1' then
        z_q <= alu_z;
    elsif ex2_clr_z = '1' then
        z_q <= '0';
    end if;

    -- N flag (ccr_en = "10" or "11" writes N):
    if ex1_valid = '1' and ccr_en(1) = '1' then
        n_q <= alu_n;
    elsif ex2_clr_n = '1' then
        n_q <= '0';
    end if;

    -- C flag (ccr_en = "01" or "11" writes C):
    if ex1_valid = '1' and ccr_en(0) = '1' then
        c_q <= alu_c;
    elsif ex2_clr_c = '1' then
        c_q <= '0';
    end if;
end if;
```
*Notice how clean `ccr_en` bit decoding is:* `ccr_en(1) = '1'` means "write Z & N" (`10`, `11`), and `ccr_en(0) = '1'` means "write C" (`01`, `11`)!

**Reset ordering (defect found 2026-12-12):** `rst` is tested **before** `global_en`, not inside it.
`HLT` drops `global_en` (`halted_q` in Unit 09), and `rst` is the only wake path out of `HLT`, so
a reset hidden behind `if global_en = '1'` would never clear `{Z,N,C}` after `HLT` — the CPU
would restart from `M[0]` carrying the halted program's flags. The same ordering now applies in
`ccr.vhd`, `ex1_ex2_reg.vhd` and `hazard_detection_unit.vhd`; `flush_e2`/`flush_id` stay inside
the `global_en` branch (a frozen machine needs no flush). Pinned by `tb_ccr` scenario 12,
`tb_ex1_ex2_reg` scenario 7 and `tb_hazard_detection_unit` scenario 10.

---

## 3. `rtl/execute1/ex1_ex2_reg.vhd` — EX1/EX2 Pipeline Register (133 bits static / 134 dynamic)

### Generic & Control Ports

- Generic: `WIDTH : integer := 133`  *(no `DYNAMIC_PREDICT` data path is instantiated until the optional predictor is approved; a `pred_taken` bit would make it 134)*
- Controls: `clk`, `rst`, `global_en`, `flush_e2` (from `hdu`, clears `v` and side-effect controls on EX2 redirect/mispredict). Never stalls!
- Data: `d_in : in std_logic_vector(WIDTH-1 downto 0)`, `q : out std_logic_vector(WIDTH-1 downto 0)`.
  The register is a **flat word** so that `processor_top.vhd` wires slices, not 30 named signals.

Both `rst` and `flush_e2` assign `q <= (others => '0')`, which clears `v` **and** every side-effect control in one statement. `rst` is tested **before** `global_en` (see §2 "Reset ordering"), so a reset pressed while halted clears the whole word; `flush_e2` remains inside the `global_en` branch.

### Exact Field Map (Total = 133 FFs static / 134 FFs dynamic)

| Group | Fields | Bits | Input Source |
|---|---|---:|---|
| **WB** | `reg_write`, `mem_to_reg` | 2 | `id_ex1_reg` |
| **MEM** | `mem_read`, `mem_write`, `out_en`, `load_pc_mem`, `is_ret`, `is_rti` | 6 | `id_ex1_reg` |
| **EX2** | `jump_sel[1:0]`, `br_c`, `mem_addr_sel[1:0]`, `mem_data_sel[1:0]`, `st_op`, `push_call_int`, `is_call` | 10 | `id_ex1_reg` |
| **HLT** | `is_hlt` | 1 | `id_ex1_reg` |
| **PC** | `pc[11:0]` | 12 | `id_ex1_reg.pc_out` |
| **Data** | **`r1_fwd[31:0]`**, **`r2_fwd[31:0]`**, `alu_out[31:0]` | 96 | EX1 forwarding mux outputs (**NOT raw R1/R2!**) + EX1 `IN_Port` mux output |
| **INT** | `int_op[1:0]` | 2 | `id_ex1_reg.int_op_out` |
| **Rdst** | **`rdst[2:0]`** | 3 | **Output of SWAP destination mux** (`rdst_eff`) |
| **Valid** | `v` | 1 | `id_ex1_reg.v_out` (cleared to `'0'` on `rst` or `flush_e2`) |
| **Predictor** | `pred_taken` *(only if `DYNAMIC_PREDICT`)* | 0 / 1 | `id_ex1_reg.pred_taken_out` |

### Frozen bit positions (`q(132 downto 0)`)

| Bits | Field | Bits | Bits | Field | Bits |
|---|---|---|---:|---|---:|
| 132 | `v` | 1 | 18 | `is_hlt` | 1 |
| 131:130 | `int_op` | 2 | 17:16 | `jump_sel` | 2 |
| 129:127 | `rdst` | 3 | 15 | `br_c` | 1 |
| 126:95 | `alu_out` | 32 | 14:13 | `mem_addr_sel` | 2 |
| 94:63 | `r2_fwd` | 32 | 12:11 | `mem_data_sel` | 2 |
| 62:31 | `r1_fwd` | 32 | 10 | `st_op` | 1 |
| 30:19 | `pc` | 12 | 9 | `push_call_int` | 1 |
| | | | 8 | `is_call` | 1 |
| | | | 7 | `is_ret` | 1 |
| | | | 6 | `is_rti` | 1 |
| | | | 5 | `mem_read` | 1 |
| | | | 4 | `mem_write` | 1 |
| | | | 3 | `out_en` | 1 |
| | | | 2 | `load_pc_mem` | 1 |
| | | | 1 | `mem_to_reg` | 1 |
| | | | 0 | `reg_write` (raw, from `id_ex1_reg`) | 1 |

Bit 0 is the raw `RegWrite` out of `id_ex1_reg`. `R0` is a normal read/write
general-purpose register (Unit 03, master plan §1), so there is **no R0 gate** anywhere in this
path: a write aimed at R0 proceeds, and R0 producers forward, exactly like any other register.
(A `regwrite_eff` gate here was briefly specified and reverted 2026-12-12 at the user's decision;
see `decisions.md` C1.)

**Dynamic build (when/if approved):** `pred_taken` is appended at **bit 133** and
`WIDTH` becomes 134. No existing field moves, so every slice above stays valid;
only `q(133)` is added. `rst`/`flush_e2` already assign `(others => '0')`, so the
new bit clears with the rest. Enabling the generic must not renumber bits 132..0,
or Agent 4's top-level slices break silently.

---

## 4. EX1 Glue Muxes (in `rtl/top/processor_top.vhd`)

```vhdl
-- 1. 4:1 Operand-A & Operand-B Forwarding Muxes:
with fwd_a select
    r1_fwd <= id_ex1_r1       when FWD_RF,
              ex1_ex2_alu_out when FWD_EX1_EX2,
              ex2_mem_alu_out when FWD_EX2_MEM,
              wb_data         when others;       -- FWD_MEM_WB (post-MemtoReg!)

with fwd_b select
    r2_fwd <= id_ex1_r2       when FWD_RF,
              ex1_ex2_alu_out when FWD_EX1_EX2,
              ex2_mem_alu_out when FWD_EX2_MEM,
              wb_data         when others;       -- FWD_MEM_WB (post-MemtoReg!)

-- 2. ALU Operand-B Immediate Mux:
alu_in_b <= id_ex1_imm when id_ex1_alu_src_b = '1' else r2_fwd;

-- 3. IN_Port Result Mux (before EX1/EX2.alu_out):
ex1_result <= in_port when id_ex1_in_en = '1' else alu_result;

-- 4. SWAP Destination Register Mux (before EX1/EX2.rdst!):
swap_sel <= id_ex1_swap_phase and id_ex1_is_swap;
rdst_eff <= id_ex1_rsrc2 when swap_sel = '1' else id_ex1_rdst;
-- Normal ops (is_swap=0): swap_sel='0' -> id_ex1_rdst
-- SWAP Phase 0 (swap_phase=0): swap_sel='0' -> id_ex1_rdst (= Ra)
-- SWAP Phase 1 (swap_phase=1): swap_sel='1' -> id_ex1_rsrc2 (= Rb)
```

**Handoff warning.** If these muxes are built differently in `processor_top.vhd` — raw
`id_ex1_r1`/`r2` latched into `EX1/EX2` instead of `r1_fwd`/`r2_fwd` — **every Agent 3 focused
testbench still passes** and the CPU silently stores stale operands. This block is
the contract, not a suggestion. Note there is deliberately **no R0 gate** in this glue:
`RegWrite` passes through raw (Unit 03 / master §1: R0 is a normal GP register).

---

## 5. Verification Checklist

1. `tb_alu.vhd`: test all 10 valid `Alu_Op[3:0]` codes, overflow/carry on `ADD`/`INC`/`SUB`, `SUB`/`CMP` borrow for `a<b`, `a=b`, `a>b` and unsigned-vs-signed (`7FFFFFFF - 80000000`), `SHL` carry for `shamt = 0, 1, 31`, `SHR` logical zero-fill, `PASS_B (0101)` vs `PASS_A (1101)`, and `SETC (1001)` (`c_out = '1'`).
2. `ccr`: verify `flush_e1 = '1'` blocks flag writes of a killed younger EX1 ALU instruction; verify `RTI` restores `{Z,N,C}` from `q[31:29]` overriding EX1/EX2; verify dynamic-mode same-bit conflict (EX1 write beats EX2 clear); verify `rst` clears the flags while `global_en = '0'` (halted).
3. Verify `r1_fwd` and `r2_fwd` (NOT raw `id_ex1_r1`/`r2`) are latched into `EX1/EX2` so `ADD R1; STD R1, 0(R2)` stores the new `R1`.

### Observed results

Recorded 2026-12-12 with GHDL 6.1.0, `--std=93`, transcript in
`sim/tb_agent3/logs/agent3_ghdl_2026-12-12.log`:

| Suite | Result |
|---|---|
| `tb_alu` | **PASS (104 checks)** |
| `tb_ccr` | **PASS (37 checks)** |
| `tb_forwarding_unit` | **PASS (17 checks)** |
| `tb_ex1_ex2_reg` | **PASS (141 checks)** — one-hot walk over all 133 bit positions |
| `tb_hazard_detection_unit` | **PASS (78 checks)** |

Two mutation checks confirm the suites are not vacuous:

* forcing `bubble_e1` back to the `*_in_pipe` terms ⇒ `MISMATCH P1 HLT in ID/EX1 must NOT bubble expected '0' got '1'`
* adding the `rdst /= "000"` qualifier to `load_v_e1/e2` ⇒ `MISMATCH load into R0 stalls like any register expected '0' got '1'`

Four more, added with the reset-ordering fix (each re-injected in a scratch copy and observed to fail):

* `if (rst = '1') and (global_en = '1')` in `ccr.vhd` - `MISMATCH reset while halted Z expected '0' got '1'`
* same in `ex1_ex2_reg.vhd` - `MISMATCH rst clears while global_en=0 expected 0x000... got 0x1FFF...`
* same in `hazard_detection_unit.vhd` - `MISMATCH reset while halted clears swap phase expected '0' got '1'`
* `ALU_SUB` carry flipped to `not wide(32)` - `MISMATCH SUB a>b C expected '0' got '1'` (proves `C = borrow`, not `C = not borrow`)

**These are simulation results only.** No Quartus synthesis, no M10K inference and no
timing closure has been run for any file in this unit; all area figures remain estimates.
