# Unit 04 — Hazard Detection, SWAP & Interrupt Controller (HDU)

**Repo file covered:** `rtl/decode/hazard_detection_unit.vhd`

**Role:** Central hazard/control unit implementing Load-Use stalls, 2-word payload wait, 1-FF `SWAP` phase FSM + `swap_fwd_inhibit`, HW & SW Interrupt 2-µop FSM, `LOAD_PC_MEM` (`RET`/`RTI`/`INT µ2`) protection, `HLT` fetch blocking, and `PC_en` / `IF_ID_EN` / `FlushID` / `FlushE1` / `FlushE2` / `BubbleE1` generation.

---

## 1. Entity Ports

| Port | Dir | Type / Width | Source / Consumer |
|---|---|---|---|
| `clk`, `rst`, `global_en` | in | `std_logic` | Clock (`rising_edge`), active-high reset, HLT enable |
| **IF / Boot status** | | | |
| `boot_st` | in | `std_logic_vector(1 downto 0)` | From `pc_reg` |
| `fetch_granted` | in | `std_logic` | From `pc_reg` |
| **ID stage inputs** | | | |
| `if_id_v` | in | `std_logic` | `if_id_reg.v_out` |
| `id_rsrc1`, `id_rsrc2` | in | `std_logic_vector(2 downto 0)` | `if_id_reg.instr_out(23:21)`, `(18:16)` |
| `id_reads_ra`, `id_reads_rb` | in | `std_logic` | From `control_unit` |
| `id_w_2word` | in | `std_logic` | From `control_unit` |
| `id_is_swap` | in | `std_logic` | From `control_unit` |
| `id_is_sw_int` | in | `std_logic` | From `control_unit` |
| `id_int_idx` | in | `std_logic` | `if_id_reg.instr_out(6)` |
| `id_is_ret_rti` | in | `std_logic` | From `control_unit` |
| `id_is_hlt` | in | `std_logic` | From `control_unit` |
| **Pipeline stage status (`EX1`, `EX2`, `MEM`, `WB`)** | | | |
| `id_ex1_v`, `ex1_ex2_v`, `ex2_mem_v`, `mem_wb_v` | in | `std_logic` | `pipe_valids[3:0]` |
| `id_ex1_rdst`, `ex1_ex2_rdst` | in | `std_logic_vector(2 downto 0)` | Load producer destination IDs |
| `id_ex1_mem_to_reg`, `ex1_ex2_mem_to_reg` | in | `std_logic` | Identifies loads (`LDD`, `POP`) in EX1/EX2 |
| `id_ex1_is_swap`, `id_ex1_swap_phase` | in | `std_logic` | For `swap_fwd_inhibit` |
| `id_ex1_load_pc`, `ex1_ex2_load_pc`, `ex2_mem_load_pc` | in | `std_logic` | `LOAD_PC_MEM` in EX1/EX2/MEM |
| `id_ex1_is_hlt`, `ex1_ex2_is_hlt`, `ex2_mem_is_hlt`, `mem_wb_is_hlt` | in | `std_logic` | `HLT` in flight |
| **EX2 / MEM events & External Interrupt** | | | |
| `ex2_mispredict` | in | `std_logic` | From `branch_unit` (`mispredict` — covers static taken & dynamic mispredict) |
| `load_pc_mem_valid` | in | `std_logic` | From `memory_stage` (`EX2_MEM.V & MemRead & LOAD_PC_MEM`) |
| `hwint_in` | in | `std_logic` | External `INTR.IN` |
| **Outputs to Pipeline, Control Unit & Forwarding** | | | |
| `pc_en` | out | `std_logic` | To `pc_mux` |
| `if_id_en` | out | `std_logic` | To `if_id_reg`, `dynamic_predictor` |
| `flush_id` | out | `std_logic` | To `if_id_reg`, `dynamic_predictor` |
| `flush_e1` | out | `std_logic` | To `id_ex1_reg` |
| `flush_e2` | out | `std_logic` | To `ex1_ex2_reg` |
| `bubble_e1` | out | `std_logic` | To `id_ex1_reg` |
| `swap_phase` | out | `std_logic` | To `control_unit`, `id_ex1_reg` |
| `swap_fwd_inhibit` | out | `std_logic` | To `forwarding_unit` (Phase 1 ALU-to-ALU inhibit) |
| `hw_draining` | out | `std_logic` | To `if_id_reg`, `dynamic_predictor` |
| `int_inject_uop1` | out | `std_logic` | To `control_unit`, `id_ex1_reg` |
| `int_inject_uop2` | out | `std_logic` | To `control_unit`, `id_ex1_reg` |
| `int_inject_hw_uop1` | out | `std_logic` | To `id_ex1_reg` PC mux (`'1'` selects `pc_reg.pc_out`) |
| `int_op_override` | out | `std_logic_vector(1 downto 0)` | To `control_unit` |
| `hw_state_dbg` | out | `std_logic_vector(2 downto 0)` | Debug/TB visibility of `hw_state_q` (connect `open` in top if unused) |

---

## 2. Internal State Flip-Flops (7 Logical FFs Total: 1 + 1 + 1 + 1 + 3)

| Register | Width | Reset | Purpose |
|---|---:|---|---|
| `swap_phase_q` | 1 | `'0'` | 1-FF SWAP phase (`'0'` = Phase 0, `'1'` = Phase 1) |
| `sw_int_step_q` | 1 | `'0'` | 1-FF SW `INT` micro-op phase (`'0'` = µop 1 PUSH, `'1'` = µop 2 LOAD_PC) |
| `hwint_prev_q` | 1 | `'0'` | Rising-edge detector for `hwint_in` |
| `intr_pending_q` | 1 | `'0'` | Latched hardware interrupt request (cleared only after HW µop 2 completes MEM) |
| `hw_state_q` | 3 (or 2+1) | `HW_IDLE` | 5-state HW interrupt FSM: `HW_IDLE(000)`, `HW_DRAIN(001)`, `HW_PUSH(010)`, `HW_LOAD(011)`, `HW_WAIT_MEM(100)` |

**Reset policy (uniform asynchronous active-high `rst`):** `p_state : process (clk, rst)`
checks `if rst = '1'` asynchronously before `elsif rising_edge(clk)` and `global_en`.
`HLT` drops `global_en` and `rst` is the only wake path out of `HLT`, so asynchronous
`rst` immediately clears all SWAP/interrupt state even while halted. The same async
reset pattern is used across all clocked CPU state (`ccr.vhd`, `ex1_ex2_reg.vhd`, etc.).

---

## 3. Exact Combinational Equations

### 3.1 Load-Use Hazard Stall (Includes Both SWAP Operands)

```vhdl
ex1_load_v <= id_ex1_v  and id_ex1_mem_to_reg;
ex2_load_v <= ex1_ex2_v and ex1_ex2_mem_to_reg;

ra_match_ex1 <= ex1_load_v and id_reads_ra and b2s(id_rsrc1 = id_ex1_rdst);
rb_match_ex1 <= ex1_load_v and id_reads_rb and b2s(id_rsrc2 = id_ex1_rdst);
ra_match_ex2 <= ex2_load_v and id_reads_ra and b2s(id_rsrc1 = ex1_ex2_rdst);
rb_match_ex2 <= ex2_load_v and id_reads_rb and b2s(id_rsrc2 = ex1_ex2_rdst);

-- Only check normal ID instructions (not during HW interrupt injection)
load_use_stall <= if_id_v and (not hw_active) and
                  (ra_match_ex1 or rb_match_ex1 or ra_match_ex2 or rb_match_ex2);
```

*Helper:* `b2s()` is a local boolean→`std_logic` function. VHDL-93 has no
implicit conversion, and `(a and (x = y))` mixes `std_logic` with `boolean`.

*R0 note:* there is deliberately **no** `rdst /= "000"` qualifier on the
producer. `R0` is a normal general-purpose read/write register (Unit 03,
Unit 05 rule 1, master plan §1), so a load into R0 stalls its consumer exactly
like a load into any other register (`tb_hazard_detection_unit` scenario 3b).
A zero-R0 qualifier was briefly implemented here and reverted 2026-12-12 at
the user's decision, together with the `regwrite_eff` gate it depended on —
reverting only one half of that pair is a silent-data bug (see `decisions.md` C1).

*Note:* Because `SWAP` sets both `id_reads_ra = '1'` and `id_reads_rb = '1'`, `load_use_stall` delays SWAP Phase 0 until any older load to `Ra` or `Rb` reaches MEM, guaranteeing Phase 0 and Phase 1 always issue on consecutive cycles.

### 3.2 Two-Word Payload Wait Stall

```vhdl
-- If Word 1 in IF/ID needs Word 2 (w=1), but EX2 stole RAM on the previous edge (fetch_granted=0),
-- hold ID 1 cycle until fetch_granted=1 delivers Word 2 on q:
word2_wait_stall <= if_id_v and id_w_2word and (not fetch_granted) and (not hw_active);
```

### 3.3 Protection & Pipeline Empty Conditions

```vhdl
load_pc_in_pipe <= (id_ex1_v and id_ex1_load_pc) or
                   (ex1_ex2_v and ex1_ex2_load_pc) or
                   (ex2_mem_v and ex2_mem_load_pc);

hlt_in_pipe     <= (id_ex1_v and id_ex1_is_hlt) or (ex1_ex2_v and ex1_ex2_is_hlt) or
                   (ex2_mem_v and ex2_mem_is_hlt) or (mem_wb_v and mem_wb_is_hlt);

-- Same signals WITHOUT the ID/EX1 term.  Used only by bubble_e1: a bubble must
-- never clear the register that still holds the instruction being protected.
load_pc_past_entry <= (ex1_ex2_v and ex1_ex2_load_pc) or
                      (ex2_mem_v and ex2_mem_load_pc);

hlt_past_entry     <= (ex1_ex2_v and ex1_ex2_is_hlt) or
                      (ex2_mem_v and ex2_mem_is_hlt) or
                      (mem_wb_v and mem_wb_is_hlt);

all_pipe_empty  <= (not if_id_v) and (not id_ex1_v) and (not ex1_ex2_v) and
                   (not ex2_mem_v) and (not mem_wb_v) and to_sl(boot_st = BOOT_RUN);

hw_active       <= '1' when (hw_state_q = HW_PUSH or hw_state_q = HW_LOAD or hw_state_q = HW_WAIT_MEM) else '0';
hw_draining     <= '1' when (hw_state_q = HW_DRAIN) else '0';
```

### 3.4 SWAP 1-FF Hold & `swap_fwd_inhibit`

```vhdl
-- Phase 0 holds IF/ID (SwapHold=1); Phase 1 releases IF/ID (SwapHold=0)!
swap_hold        <= if_id_v and id_is_swap and (not swap_phase_q) and (not hw_active)
                    and (not load_pc_in_pipe) and (not hlt_in_pipe);
swap_phase       <= swap_phase_q;

-- Asserted ONLY while SWAP Phase 1 is in EX1 -> disables EX1/EX2 ALU-to-ALU tap only!
swap_fwd_inhibit <= id_ex1_v and id_ex1_is_swap and id_ex1_swap_phase;
```

### 3.5 Software & Hardware Interrupt Micro-Op Injection

```vhdl
-- Not gated by hw_draining: an already-fetched/in-progress SW INT in IF/ID must finish
-- both micro-ops even if HW_DRAIN enters, so uop1's stack push is never orphaned.
sw_int_active      <= if_id_v and id_is_sw_int and (not hw_active) and
                      (not load_pc_in_pipe) and (not hlt_in_pipe) and (not ex2_mispredict);
sw_int_hold        <= sw_int_active and (not sw_int_step_q);  -- holds IF/ID during SW µop 1

int_inject_hw_uop1 <= '1' when (hw_state_q = HW_PUSH) else '0';
int_inject_uop1    <= int_inject_hw_uop1 or (sw_int_active and (not sw_int_step_q));
int_inject_uop2    <= ('1' when hw_state_q = HW_LOAD else '0') or (sw_int_active and sw_int_step_q);
int_op_override    <= INT_HW when (hw_state_q = HW_PUSH or hw_state_q = HW_LOAD) else
                      ("1" & id_int_idx) when sw_int_active = '1' else
                      INT_NONE;  -- "10"/"11" for INT 0/1, "00" when idle: no phantom vector
```

### 3.6 Final Stage Control Outputs (`Flush`, `Bubble`, `Enable`)

```vhdl
-- Stage flushes (highest priority):
--   ex2_mispredict kills IF/ID, ID/EX1, EX1/EX2 (3 younger slots).
--   RET / RTI / SW INT µop2 / HLT issuing in ID flushes IF/ID on that same edge so no younger instruction enters.
--   load_pc_in_pipe / hlt_in_pipe / hw_active keeps IF/ID flushed until target/halt completes.
id_blocks_younger <= if_id_v and (id_is_ret_rti or id_is_hlt or (sw_int_active and sw_int_step_q)) and
                     (not id_stall);

flush_e2 <= ex2_mispredict;
flush_e1 <= ex2_mispredict;
flush_id <= ex2_mispredict or load_pc_in_pipe or hlt_in_pipe or hw_active or id_blocks_younger;

-- Local stalls (hold IF/ID, bubble ID/EX1):
id_stall  <= load_use_stall or word2_wait_stall;
wait_mem  <= '1' when hw_state_q = HW_WAIT_MEM else '0';

-- The *_past_entry terms, NOT the *_in_pipe terms: the protected HLT / RET /
-- RTI / INT-uop2 is in ID/EX1 on the cycle its own protection asserts, so
-- clearing ID/EX1 there would destroy the very instruction being protected.
bubble_e1 <= id_stall or (hw_draining and (not if_id_v)) or
             load_pc_past_entry or hlt_past_entry or wait_mem;
-- Note: during hw_draining, if IF/ID still holds an instruction (e.g. a 2-word op), bubble_e1=0 lets it finish!

if_id_en  <= not (id_stall or swap_hold or sw_int_hold);
-- During hw_draining, PC_reg only advances once if IF/ID is finishing a 2-word instruction (consuming Word 2 at PC_reg):
drain_consume_w2 <= hw_draining and if_id_v and id_w_2word;
pc_en     <= to_sl(boot_st = BOOT_RUN) and fetch_granted and if_id_en and
             ((not hw_draining) or drain_consume_w2) and
             (not hw_active) and (not load_pc_in_pipe) and (not hlt_in_pipe);
```

**`drain_consume_w2` has a partner outside this file.** This equation is only
correct if the Word-2 cargo capture in `id_ex1_reg` is *not* killed by
`hw_draining`. See §8 for the trace and the exact change required in Agent 1's
and Agent 2's files.

---

## 4. Sequential FSM Transitions (`rising_edge(clk)`; `rst` before `global_en`)

### 4.1 `swap_phase_q` & `sw_int_step_q`

```vhdl
-- SWAP 1-FF phase.  Master §6.3: "cleared on Rst or FlushID; held on any ID
-- stall".  A SWAP is one word, so its own issue cannot raise flush_id
-- (id_blocks_younger covers only RET/RTI/HLT/SW-INT-step-1).  A FlushID can
-- therefore only come from an older redirect / RET / HLT, and the half-finished
-- SWAP must restart at phase 0.  flush_id does not depend on swap_phase_q, so
-- this adds no combinational loop.
if rst = '1' or ex2_mispredict = '1' then
    swap_phase_q  <= '0';
    sw_int_step_q <= '0';               -- speculative SW INT flushed by older branch resets step!
elsif flush_id = '1' then
    swap_phase_q <= '0';
    if (sw_int_active = '1') and (id_stall = '0') then
        sw_int_step_q <= not sw_int_step_q;
        -- SW INT step 1 raises flush_id by design (id_blocks_younger), so this
        -- toggle is always 1 -> 0: the intended end of the micro-sequence.
        -- Step 0 can never see flush_id = 1 (see §3.5), so 0 -> 1 is unaffected.
    end if;
elsif if_id_v = '1' and id_is_swap = '1' and id_stall = '0' and hw_active = '0' and
      load_pc_in_pipe = '0' and hlt_in_pipe = '0' then
    swap_phase_q <= not swap_phase_q;   -- 0 -> 1 after Phase 0, 1 -> 0 after Phase 1
end if;

-- SW INT 1-FF step:
if ex2_mispredict = '1' then
    sw_int_step_q <= '0';
elsif ...
```

*Reset note:* `rst` clears all six flip-flops. `ex2_mispredict` clears both phase
bits. `flush_id` clears only `swap_phase_q` (plus the step-1 → 0 toggle above).
The `elsif` order matters: a FlushID on the edge where Phase 0 would toggle must
win, or a killed SWAP would leave the FSM in phase 1 and the next SWAP would
execute Phase 1 first.

### 4.2 Hardware Interrupt Latch & 5-State FSM

```vhdl
-- rst clears all six flip-flops and sits OUTSIDE the global_en gate (§2).
-- Everything below the reset branch is inside if rising_edge(clk) and global_en = '1'.
hwint_prev_q <= hwint_in;               -- edge detector is gated too: an edge
                                        -- arriving while halted is ignored
if rst = '1' then
    intr_pending_q <= '0';
elsif (hw_state_q = HW_WAIT_MEM) and (load_pc_mem_valid = '1') then
    intr_pending_q <= '0';              -- clear ONLY after HW µop 2 completes MEM!
elsif (hwint_in = '1') and (hwint_prev_q = '0') and (hw_state_q = HW_IDLE) then
    intr_pending_q <= '1';              -- latch rising edge while idle
end if;

case hw_state_q is
    when HW_IDLE =>
        if intr_pending_q = '1' and boot_st = BOOT_RUN and hlt_in_pipe = '0' then
            hw_state_q <= HW_DRAIN;
        end if;
    when HW_DRAIN =>
        if all_pipe_empty = '1' then
            hw_state_q <= HW_PUSH;
        end if;
    when HW_PUSH =>
        hw_state_q <= HW_LOAD;          -- µop 1 pushed; issue µop 2 next cycle
    when HW_LOAD =>
        hw_state_q <= HW_WAIT_MEM;      -- µop 2 issued; wait for MEM PC load
    when HW_WAIT_MEM =>
        if load_pc_mem_valid = '1' then
            hw_state_q <= HW_IDLE;      -- M[1] installed in PC; resume normal execution!
        end if;
    when others =>
        hw_state_q <= HW_IDLE;
end case;
```

---

## 5. Edge Cases & Verification Checklist

1. **HW interrupt during a 2-word instruction in `IF/ID`:** `hw_draining` blocks NEW fetches while letting the 2-word op in `IF/ID` capture Word 2 and drain through WB; `PC_reg` advances exactly once (`drain_consume_w2`), so `PC_save = PC_reg` is exact — **provided the cargo capture in `id_ex1_reg` is not gated by `hw_draining`. See §8 for the change that file needs.**
2. **HW interrupt with a taken branch in EX2:** The branch executes and updates `PC_reg <= BR_DST` during `HW_DRAIN`; once empty, HW µop 1 pushes `BR_DST`, so `RTI` resumes at `BR_DST`.
3. **Speculative SW `INT` behind a taken branch:** `ex2_mispredict = '1'` kills `IF/ID` and clears `sw_int_step_q <= '0'`.
4. **SWAP killed by *any* `flush_id`:** an older `RET`/`RTI`/`HLT`/branch (not only `ex2_mispredict`) clears `swap_phase_q`, so the next SWAP starts at Phase 0. Covered by scenario 6b.
5. **HW interrupt while halted (`HLT`):** `global_en = '0'` freezes all HDU flip-flops except `rst`, so `HLT` remains halted until `rst` (which clears the FSM, phase and pending latch — see §2).
6. **Back-to-back `SWAP` after `POP`:** `load_use_stall` holds Phase 0 (keeping `swap_phase_q = '0'`), then launches Phase 0 and Phase 1 on consecutive cycles.
7. **`HLT` / `RET` / `RTI` / INT µop 2 in `ID/EX1` must not be bubbled.** See §6.

---

## 6. The `bubble_e1` defect and why the two flavours exist

An earlier revision drove `bubble_e1` from the same `load_pc_in_pipe` /
`hlt_in_pipe` terms that drive `flush_id`. Those terms include `id_ex1_v`, so
the protected instruction was inside `ID/EX1` on the very cycle its own
protection asserted, and `ID/EX1` cleared one cycle after the instruction
entered it:

| Cycle | Where the `HLT` is | Signal | Outcome |
|---|---|---|---|
| t | `IF/ID` | — | latched into `ID/EX1`, `v='1'` |
| t+1 | `ID/EX1` | `hlt_in_pipe='1'` → `bubble_e1='1'` | `ID/EX1` cleared |
| t+2 | gone | `v='0'` | never reaches MEM/WB; `halted` never asserts |

`RET`/`RTI`/INT µop 2 failed the same way, silently: the program continued at
the wrong PC instead of loading one. The bubble idiom is correct only for
`id_stall`, where the stalled instruction is still in `IF/ID` and clearing
`ID/EX1` merely refuses the newcomer.

The fix splits the terms:

* `*_in_pipe` (includes `ID/EX1`) → `flush_id`, `pc_en`. These suppress fetch.
* `*_past_entry` (`EX1/EX2` onwards) → `bubble_e1`. These only refuse newcomers.

The two mechanisms cannot both kill the same instruction: while the protected
op sits in `ID/EX1`, `flush_id` is already high, so `IF/ID` is cleared and
`ID/EX1` latches `v='0'` next cycle; `bubble_e1` then covers the tail once
`IF/ID` is already empty.

Regression coverage: `tb_hazard_detection_unit.vhd` scenario 2 asserts
`flush_id='1'` **and** `bubble_e1='0'` with `HLT` in `ID/EX1`, and the same for
`id_ex1_load_pc`.

## 7. `SWAP`: "held Decode values" does not mean a capture latch

Phase 0 "captures both operands into held Decode values" is satisfied by
holding `IF/ID` (`if_id_en='0'` for one cycle). The register file write does not
land until WB, four stages later, so Phase 1's re-read of `Ra`/`Rb` still returns
the old values. No 32-bit `SwapTemp` register is needed and none exists. Do not
add one: it would be dead logic that never affects a result.

With the ordering fixed by `docs/units` (Phase 0 = `PASS_B` → `Rdst=Ra` writes
`Ra ← old Rb`; Phase 1 = `PASS_A` → `Rdst=Rb` writes `Rb ← old Ra`), a waveform
reader will see Phase 0 write the register that the assembly put in the *source*
position. That is expected, not a bug: `SWAP R_dst,R_src` maps `R_dst` to `Ra`
and `R_src` to `Rb`, and Phase 0 writes `Ra`.

---

## 8. HW DRAIN with a 2-word instruction — the half of the contract this file cannot enforce

Master §6.4 says DRAIN lets `IF/ID`, "including any 2-word op", drain until all
five stage valids are `0`. This file supplies one half of that promise:

* `bubble_e1` uses `(hw_draining AND NOT if_id_v)`, so the instruction sitting
  in `IF/ID` is **not** bubbled — it may still issue.
* `drain_consume_w2 = hw_draining AND if_id_v AND id_w_2word` adds *one* PC
  advance during DRAIN, so `PC_reg` ends one past Word 2 and the µop-1 payload
  (`MemData_sel = 10`, `PC_reg + 0`) is the next un-executed instruction instead
  of the immediate word.

The other half lives where Word 2 is captured (`id_ex1_reg.Imm`, Agent 1) and
**cannot be fixed from this file**: the Word-2 capture must not be qualified by
`hw_draining`.

Master §4.3 writes the cargo path as
`fetch_granted AND (NOT fetch_kill) AND IF_ID_EN AND id_is_2word` with
`fetch_kill = Rst OR FlushID OR hw_draining`. With that term the cargo is never
latched during DRAIN, so `PC_reg` advances for nothing, the instruction is
silently dropped, and `RTI` resumes on the immediate word:

| Cycle | `hw_draining` | `IF/ID` | `q` (cargo) | cargo capture | `PC_reg` | pushed `PC_save` | resumes at |
|---|---|---|---|---|---|---|---|
| n   | 0 | `CALL f` w=1 | Word 2 | — (request in flight) | A+1 | — | — |
| n+1 | 1 | `CALL f` w=1 | Word 2 | **blocked by `hw_draining`** | A+1 (held) | A+2 | A+2 — `CALL` skipped |
| n+2 | 1 | bubble | Word 2 | — | A+1 | A+2 | — |

Correct behaviour (the one `drain_consume_w2` assumes):

| Cycle | `hw_draining` | `IF/ID` | `q` (cargo) | cargo capture | `PC_reg` | pushed `PC_save` | resumes at |
|---|---|---|---|---|---|---|---|
| n   | 0 | `CALL f` w=1 | Word 2 | — (request in flight) | A+1 | — | — |
| n+1 | 1 | `CALL f` w=1 | Word 2 | **yes** (`Rst`/`FlushID` only) | A+2 | A+2 | next instruction |

**Required change (Agent 1 `id_ex1_reg`; Agent 2 Word-2 routing):** the cargo
gate is `fetch_granted AND IF_ID_EN AND id_is_2word AND NOT FlushID` — i.e.
`fetch_kill` must be qualified `AND (NOT id_is_2word)`, or the `hw_draining` term
removed from the cargo path only. `FlushID` is sufficient protection on its own:
it already covers an EX2 mispredict, a `RET`/`RTI`/`HLT` in flight, and interrupt
µop injection, and `bubble_e1` independently kills the `ID/EX1` valid of any
younger instruction. Word-1 capture (the `IF/ID` write) keeps `hw_draining` and
is unaffected.

Verified here: `tb_hazard_detection_unit` scenario 7c holds
`if_id_v='1' AND id_w_2word='1'` across a HWINT and asserts DRAIN gives
`flush_id='0'`, `bubble_e1='0'`, `if_id_en='1'`, `pc_en='1'`; that the FSM stays
in `HW_DRAIN` while `IF/ID` is still valid; and that `bubble_e1='1'`,
`pc_en='0'` once `IF/ID` is empty. Removing `drain_consume_w2` from `pc_en`
fails the scenario, and so does bubbling `IF/ID` unconditionally during DRAIN.

---

## 9. Why `pc_en` keeps the Unit 04 equation

Two equations exist for the same signal:

| Source | Equation |
|---|---|
| Master §4.2 / Unit 02 | `(boot_st = RUN) AND fetch_granted AND IF_ID_EN AND (NOT hw_draining)` |
| Unit 04 / this RTL | the same, plus `AND (NOT hw_active) AND (NOT load_pc_in_pipe) AND (NOT hlt_in_pipe)`, and `((NOT hw_draining) OR drain_consume_w2)` |

This file keeps the longer form because the short one cannot express four real
situations:

* `hw_active` (`PUSH`/`LOAD`/`WAIT_MEM`): the injected µop owns the RAM port and
  the PC must not walk away from the `PC_save` it just pushed.
* `load_pc_in_pipe`: between a `RET`/`RTI`/INT-µop2 issuing and its
  `LOAD_PC_MEM` edge, an advance would race the vector load and could admit a
  younger instruction.
* `hlt_in_pipe`: once a `HLT` has issued, no further fetch may advance, or the
  instruction after `HLT` is captured before WB drops `global_en`.
* `drain_consume_w2`: master §6.4 promises the 2-word op drains; without one
  advance the pushed `PC_save` is the immediate word (§8).

All of the extra terms except the last only *remove* `pc_en` pulses relative to
the short form, so the master's penalty table is unaffected; `drain_consume_w2`
adds exactly the single DRAIN pulse that §6.4 requires. `pc_en` has one driver,
this file.

---

## 10. Observed results

Recorded 2026-12-12 with GHDL 6.1.0, `--std=93`, transcript in
`sim/tb_agent3/logs/agent3_ghdl_2026-12-12.log`: `tb_hazard_detection_unit`
**PASS (78 checks)**, including the §6 regression (scenario 2), the R0 load-use
case, scenario 6b (`flush_id` clears the SWAP phase without any mispredict),
scenario 7c (§8: DRAIN does not flush/bubble a 2-word op and gives exactly one
PC advance) and scenario 10 (reset clears phase/FSM while halted, `global_en='0'`).

Mutation checks (each re-injected and observed to fail):

| Mutation | Failing check printed |
|---|---|
| `bubble_e1` back to `load_pc_in_pipe`/`hlt_in_pipe` | `MISMATCH P1 HLT in ID/EX1 must NOT bubble` |
| `rdst /= "000"` qualifier added to `load_v_e1`/`load_v_e2` | `MISMATCH load into R0 stalls like any register expected '0' got '1'` |
| `elsif flush_id` branch removed | `MISMATCH flush_id clears SWAP phase` |
| `drain_consume_w2` removed from `pc_en` | `MISMATCH drain consumes Word 2: one PC advance` |
| drain bubbles `IF/ID` unconditionally | `MISMATCH drain lets the 2-word op issue` |
| `rst` gated by `global_en` in `hazard_detection_unit.vhd` | `MISMATCH reset while halted clears swap phase expected '0' got '1'` |

Simulation only — no Quartus synthesis, M10K inference or timing result exists
for this file.
