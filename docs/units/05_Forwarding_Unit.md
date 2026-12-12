# Unit 05 — Operand Forwarding Unit

**Repo file covered:** `rtl/decode/forwarding_unit.vhd` *(purely combinational; controls the two 4:1 EX1 operand forwarding muxes in `processor_top.vhd`)*

**Role:** Resolves ALU-to-ALU, MEM-to-ALU, and WB-to-ALU data hazards for EX1 operands A (`Rsrc1`) and B (`Rsrc2`) with nearest-producer priority, and applies `swap_fwd_inhibit` to block **only the `EX1/EX2` (ALU-to-ALU) tap** during `SWAP` Phase 1.

---

## 1. Entity Ports

| Port | Dir | Type / Width | Source / Consumer |
|---|---|---|---|
| `ex1_rsrc1` | in | `std_logic_vector(2 downto 0)` | `id_ex1_reg.rsrc1_out` (`Ra[2:0]`) |
| `ex1_rsrc2` | in | `std_logic_vector(2 downto 0)` | `id_ex1_reg.rsrc2_out` (`Rb[2:0]`) |
| `swap_fwd_inhibit` | in | `std_logic` | From `hdu` (`ID_EX1.V & is_swap & swap_phase` — `'1'` in Phase 1 only!) |
| **Producer 1: `EX1/EX2` (ALU-to-ALU tap)** | | | |
| `ex1_ex2_v` | in | `std_logic` | `ex1_ex2_reg.v_out` |
| `ex1_ex2_reg_write` | in | `std_logic` | `ex1_ex2_reg.reg_write_out` |
| `ex1_ex2_mem_to_reg` | in | `std_logic` | `ex1_ex2_reg.mem_to_reg_out` (blocks forwarding load address!) |
| `ex1_ex2_rdst` | in | `std_logic_vector(2 downto 0)` | `ex1_ex2_reg.rdst_out` (post-SWAP destination mux) |
| **Producer 2: `EX2/MEM` (MEM-to-ALU tap)** | | | |
| `ex2_mem_v` | in | `std_logic` | `ex2_mem_reg.v_out` |
| `ex2_mem_reg_write` | in | `std_logic` | `ex2_mem_reg.reg_write_out` |
| `ex2_mem_mem_to_reg` | in | `std_logic` | `ex2_mem_reg.mem_to_reg_out` (RAM data not in `Alu_out`!) |
| `ex2_mem_rdst` | in | `std_logic_vector(2 downto 0)` | `ex2_mem_reg.rdst_out` |
| **Producer 3: `MEM/WB` (WB-to-ALU tap — carries ALU + Load data!)** | | | |
| `mem_wb_v` | in | `std_logic` | `mem_wb_reg.v_out` |
| `mem_wb_reg_write` | in | `std_logic` | `mem_wb_reg.reg_write_out` |
| `mem_wb_rdst` | in | `std_logic_vector(2 downto 0)` | `mem_wb_reg.rdst_out` |
| **Outputs** | | | |
| `fwd_a` | out | `std_logic_vector(1 downto 0)` | To EX1 Operand-A 4:1 mux in `processor_top.vhd` |
| `fwd_b` | out | `std_logic_vector(1 downto 0)` | To EX1 Operand-B 4:1 mux in `processor_top.vhd` |

---

## 2. Exact Combinational Equations

### 2.1 Per-Tap Forward-Enable Qualification

```vhdl
-- DO NOT add an "Rdst /= 000" guard here.
-- R0 is held at zero by regwrite_eff in the EX1 glue, so a producer aimed at R0
-- already arrives with reg_write = '0' and can never forward. Adding a guard
-- here would be redundant AND would mask a mis-wired regwrite_eff.
--
-- Tap 1 (EX1/EX2): disabled for loads (MemtoReg=1) AND disabled during SWAP Phase 1 (swap_fwd_inhibit=1)!
can_fwd_ex2 <= ex1_ex2_v and ex1_ex2_reg_write and (not ex1_ex2_mem_to_reg) and (not swap_fwd_inhibit);

-- Tap 2 (EX2/MEM): disabled for loads (MemtoReg=1); STILL ENABLED during SWAP Phase 1!
can_fwd_mem <= ex2_mem_v and ex2_mem_reg_write and (not ex2_mem_mem_to_reg);

-- Tap 3 (MEM/WB): enabled for ALL valid writers (both ALU and loaded RAM values via wb_data)!
can_fwd_wb  <= mem_wb_v  and mem_wb_reg_write;
```

### 2.2 Priority Mux Selection (`FwdA` & `FwdB`)

| Priority | Condition (for `X` = `A`/`rsrc1` or `B`/`rsrc2`) | `fwd_x[1:0]` | Constant | Value Selected in EX1 |
|---:|---|---:|---|---|
| 1 (nearest) | `can_fwd_ex2 = '1'` and `ex1_ex2_rdst = ex1_rsrcX` | `"01"` | `FWD_EX1_EX2` | `ex1_ex2_reg.alu_out` |
| 2 | `can_fwd_mem = '1'` and `ex2_mem_rdst = ex1_rsrcX` | `"10"` | `FWD_EX2_MEM` | `ex2_mem_reg.alu_out` |
| 3 | `can_fwd_wb = '1'` and `mem_wb_rdst = ex1_rsrcX` | `"11"` | `FWD_MEM_WB` | `writeback_mux.wb_data` *(post-`MemtoReg` mux!)* |
| 4 (default) | Otherwise | `"00"` | `FWD_RF` | `id_ex1_reg.r1_out` / `r2_out` |

---

## 3. Critical Rules & Verification Checklist

1. **No `R0` suppression in this unit:** R0 is held at zero architecturally, by the single `regwrite_eff = reg_write and (rdst_eff /= "000")` gate in the EX1 glue — not by the forwarding unit. The test `rdst="000"` with `reg_write='1'` must therefore still select a tap (`"01"` etc.); if it selects `"00"`, an R0 guard has leaked in and the wiring bug it hides is real. `ex1_ex2_reg_write` / `ex2_mem_reg_write` / `mem_wb_reg_write` are all the *effective* (already gated) write enables.
2. **Post-mux WB tap:** `FWD_MEM_WB` must wire to `writeback_mux.wb_data` (NOT `mem_wb_reg.alu_out`), so `LDD` and `POP` forward loaded RAM data cleanly to EX1.
3. **Store & Stack forwarding:** Forwarded `r1_fwd` and `r2_fwd` (outputs of the EX1 forwarding muxes, *before* `ALUSrcB`) are latched into `EX1/EX2`, so `STD` base (`r1_fwd`), `STD` store data (`r2_fwd`), `PUSH` data (`r2_fwd`), and `OUT` (`PASS_B` of `r2_fwd`) all get full 3-tap forwarding with **no memory-to-memory path** needed.
4. **SWAP back-to-back writer tests:**
   - `ADD R1, R3, R4; ADD R2, R5, R6; SWAP R1, R2`: Phase 0 forwards `ADD R2` from `EX1/EX2`; Phase 1 asserts `swap_fwd_inhibit=1` (skipping Phase 0 in `EX1/EX2`) and forwards `ADD R1` from `MEM/WB`!
   - `ADD R1, R3, R4; SWAP R1, R2`: Phase 1 skips `EX1/EX2` and forwards `ADD R1` from `EX2/MEM`!
   - `SWAP R1, R1`: Phase 1 skips `EX1/EX2` and writes `old R1` back to `R1`.

---

## 4. Observed results

Recorded 2026-12-12 with GHDL 6.1.0, `--std=93`, transcript in
`sim/tb_agent3/logs/agent3_ghdl_2026-12-12.log`: `tb_forwarding_unit`
**PASS (17 checks)**, covering all three taps for A and B, nearest-producer
priority, load suppression of taps 1 and 2, tap 3 carrying load data,
`swap_fwd_inhibit` blocking tap 1 only, and the `rdst="000"` must-forward check
that proves no R0 guard lives in this file.

Simulation only — no Quartus synthesis or timing result exists for this file.
