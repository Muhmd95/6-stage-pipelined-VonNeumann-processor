# Unit 09 — Write-Back Stage (WB) & Halt Controller

**Repo file covered:** `rtl/writeback/writeback_mux.vhd`

**Stage summary:** Selects the final 32-bit write-back value (`Read_data` vs `Alu_out`), qualifies the Register File write enable with `MEM/WB.V`, feeds `wb_data` to both `register_file` and the `MEM/WB` forwarding tap in EX1, and commits `HLT` into the 1-FF `halted` state driving `Global_EN`.

---

## 1. Entity Ports

| Port | Dir | Type / Width | Reset Value | Source / Consumer |
|---|---|---|---|---|
| `clk` | in | `std_logic` | — | Global rising-edge clock |
| `rst` | in | `std_logic` | — | Active-high reset (`RESET.IN`, the ONLY wake path from `HLT`) |
| `mem_wb_v` | in | `std_logic` | — | `mem_wb_reg.v_out` |
| `reg_write` | in | `std_logic` | — | `mem_wb_reg.reg_write_out` |
| `mem_to_reg` | in | `std_logic` | — | `mem_wb_reg.mem_to_reg_out` |
| `is_hlt` | in | `std_logic` | — | `mem_wb_reg.is_hlt_out` |
| `read_data` | in | `std_logic_vector(31 downto 0)` | — | `mem_wb_reg.read_data_out` (RAM `q`) |
| `alu_out` | in | `std_logic_vector(31 downto 0)` | — | `mem_wb_reg.alu_out` (ALU / `IN_Port` result) |
| `wb_data` | out | `std_logic_vector(31 downto 0)` | — | To `register_file.wb_data` **and** EX1 `FWD_MEM_WB` forwarding tap |
| `wb_we` | out | `std_logic` | `'0'` | To `register_file.wb_we` |
| `global_en` | out | `std_logic` | `'1'` | Register/RAM clock enable to **all** CPU state & `m10k_wrapper` (no clock gating!) |

---

## 2. Exact Equations

### 2.1 Write-Back Data Mux & Write Enable (Combinational)

```vhdl
wb_data <= read_data when mem_to_reg = '1' else alu_out;
wb_we   <= mem_wb_v and reg_write;
```
*Note:* Because `IN` has `mem_to_reg = '0'` and carries `IN_Port` through `alu_out`, `wb_data` writes `IN_Port` cleanly for `IN`, RAM data for `LDD`/`POP`, and ALU results for all register/immediate ALU ops and both `SWAP` halves.

### 2.2 `HLT` Commit & `Global_EN` (Sequential, 1 FF)

```vhdl
-- Async or sync reset clears halted_q <= '0' (wakes CPU).
-- Once a VALID HLT reaches MEM/WB, every older instruction (register writes, stores, OUT_Reg)
-- has already committed. On the next rising edge, halted_q latches '1' and freezes the CPU.
process(clk, rst)
begin
    if rst = '1' then
        halted_q <= '0';
    elsif rising_edge(clk) then
        if mem_wb_v = '1' and is_hlt = '1' then
            halted_q <= '1';
        end if;
    end if;
end process;

global_en <= not halted_q;
```

---

## 3. Edge Cases & Verification Checklist

1. **`LDM R1, 5; HLT` and `OUT R1; HLT`:** Verify `R1 = 5` and `OUT.PORT = 5` on the waveform before `global_en` drops to `'0'`.
2. **Speculative `HLT` behind a taken branch (`JZ target; HLT`):** `ex2_mispredict` flushes `HLT` before WB (`mem_wb_v = '0'`), so `halted_q` stays `'0'` and execution continues at `target`.
3. **HW interrupt while halted:** Because `global_en = '0'` freezes all HDU flip-flops (including `intr_pending_q`), asserting `INTR.IN` during `HLT` does **not** wake the processor; only `rst = '1'` resumes execution from `M[0]`.
4. **No clock gating:** Confirm `global_en` connects strictly to synchronous enable inputs (`if global_en = '1'`), never `clk and global_en`.
