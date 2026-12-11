# Unit 08 — Memory Stage (MEM): M10K RAM, Arbiter, OUT_Reg & MEM/WB Register

**Repo files covered:**
- `rtl/memory/m10k_wrapper.vhd`
- `rtl/memory/memory_stage.vhd`
- `rtl/memory/mem_wb_reg.vhd`

**Stage summary:** Houses the single-port rising-edge 4K×32 M10K RAM (`131,072` bits, unregistered `q`), arbitrates EX2 data requests over IF `next_pc` fetches, routes synchronous RAM responses (`q`) using existing pipeline controls, drives `OUT_Reg`, and latches load/ALU results into `MEM/WB`.

---

## 1. `rtl/memory/m10k_wrapper.vhd` — Single-Port 4K×32 Rising-Edge M10K RAM

### Generic & Ports

| Name | Kind / Dir | Type / Width | Source / Consumer |
|---|---|---|---|
| `INIT_FILE` | generic | `string := ""` | Optional `.hex` / `.mif` program image for ModelSim & Quartus |
| `clk` | in | `std_logic` | Global clock (**`rising_edge(clk)`** only!) |
| `clken` | in | `std_logic` | `global_en` (freezes RAM on `HLT`, never gates clock) |
| `addr` | in | `std_logic_vector(11 downto 0)` | `ram_addr` from `memory_stage` arbiter (`0..4095`) |
| `wdata` | in | `std_logic_vector(31 downto 0)` | `ram_wdata` from EX2 |
| `wren` | in | `std_logic` | `ram_wren` from `memory_stage` |
| `q` | out | `std_logic_vector(31 downto 0)` | Unregistered read output (`Read data`) → `IF/ID`, `ID/EX1.Imm`, `MEM/WB`, `pc_mux`, `ccr` |

### Quartus Cyclone V M10K Inference Template (Mandatory Rules)

1. **NO reset on `ram` array or `addr_reg`** (a reset forces Quartus into 131,072 flip-flops instead of M10K!).
2. **Registered address (`addr_reg`), UNREGISTERED `q`** (adding an output register on `q` adds a 2nd cycle of latency and breaks the pipeline schedule!).
3. **Single `rising_edge(clk)` process** with `if clken = '1'` clock enable:

```vhdl
type ram_t is array (0 to 4095) of std_logic_vector(31 downto 0);
signal ram      : ram_t := init_ram_from_file(INIT_FILE); -- synthesis attribute ram_init_file for .mif
signal addr_reg : std_logic_vector(11 downto 0);

process(clk)
begin
    if rising_edge(clk) then
        if clken = '1' then
            if wren = '1' then
                ram(to_integer(unsigned(addr))) <= wdata;
            end if;
            addr_reg <= addr;
        end if;
    end if;
end process;

q <= ram(to_integer(unsigned(addr_reg)));
```
*Verification obligation:* In Quartus 16.1 (`5CSEMA5F31C6`) Compilation Report → Flow Summary, confirm **`Total block memory bits = 131,072`** (13 M10K blocks or 16×8K mapping; non-zero is mandatory for ranking!).

---

## 2. `rtl/memory/memory_stage.vhd` — Port Arbiter, Response Routing & `OUT_Reg`

### Generic & Ports

| Name | Kind / Dir | Type / Width | Source / Consumer |
|---|---|---|---|
| `INIT_FILE` | generic | `string := ""` | Passed to `m10k_wrapper` |
| `clk`, `rst`, `global_en` | in | `std_logic` | Clock (`rising_edge`), active-high reset, HLT enable |
| **Arbitration inputs (from IF & EX2)** | | | |
| `boot_st` | in | `std_logic_vector(1 downto 0)` | From `pc_reg` |
| `if_next_pc` | in | `std_logic_vector(11 downto 0)` | `pc_mux.next_pc` |
| `ex2_v` | in | `std_logic` | `ex1_ex2_reg.v_out` |
| `ex2_mem_read` | in | `std_logic` | `ex1_ex2_reg.mem_read_out` |
| `ex2_mem_write` | in | `std_logic` | `ex1_ex2_reg.mem_write_out` |
| `ex2_m_address` | in | `std_logic_vector(11 downto 0)` | EX2 combinational address mux |
| `ex2_m_data` | in | `std_logic_vector(31 downto 0)` | EX2 combinational write-data mux |
| **MEM response-side inputs (from `EX2/MEM`)** | | | |
| `mem_v` | in | `std_logic` | `ex2_mem_reg.v_out` |
| `mem_read_resp` | in | `std_logic` | `ex2_mem_reg.mem_read_out` *(response qualifier ONLY!)* |
| `mem_load_pc` | in | `std_logic` | `ex2_mem_reg.load_pc_mem_out` |
| `mem_is_rti` | in | `std_logic` | `ex2_mem_reg.is_rti_out` |
| `mem_out_en` | in | `std_logic` | `ex2_mem_reg.out_en_out` |
| `mem_alu_out` | in | `std_logic_vector(31 downto 0)` | `ex2_mem_reg.alu_out` (data for `OUT_Reg`) |
| **Outputs** | | | |
| `data_req` | out | `std_logic` | To `pc_reg` (`fetch_granted <= ... AND NOT data_req`) |
| `ram_q` | out | `std_logic_vector(31 downto 0)` | Unregistered `q` → `if_id_reg`, `id_ex1_reg.imm`, `mem_wb_reg`, `pc_mux`, `ccr` |
| `load_pc_mem_valid` | out | `std_logic` | To `pc_mux` & `hdu` |
| `rti_valid` | out | `std_logic` | To `ccr` |
| `out_port` | out | `std_logic_vector(31 downto 0)` | Registered `OUT.PORT` → `processor_top` |

### Exact Equations

```vhdl
-- 1. Single-port RAM arbiter (EX2 always beats IF; writes suppressed during rst or boot):
data_req  <= to_sl(boot_st = BOOT_RUN) and ex2_v and (ex2_mem_read or ex2_mem_write);
ram_addr  <= ex2_m_address when data_req = '1' else if_next_pc;
ram_wren  <= data_req and ex2_mem_write and (not rst);
ram_wdata <= ex2_m_data;

-- 2. Response qualifiers (gated by EX2/MEM.V and response-side MemRead — never stale q!):
load_pc_mem_valid <= mem_v and mem_read_resp and mem_load_pc;
rti_valid         <= mem_v and mem_read_resp and mem_is_rti;

-- 3. OUT_Reg (32-bit output register, rising_edge, cleared on rst, gated by global_en):
process(clk, rst)
begin
    if rst = '1' then
        out_reg_q <= (others => '0');
    elsif rising_edge(clk) then
        if global_en = '1' and mem_v = '1' and mem_out_en = '1' then
            out_reg_q <= mem_alu_out;
        end if;
    end if;
end process;
out_port <= out_reg_q;
```

### Complete Edge-E / Edge-(E+1) Response Routing Summary

| Granted at Edge E | State Saved at Edge E | Destination for `ram_q` at Edge E+1 |
|---|---|---|
| Boot (`M[0]`) | `boot_st = BOOT_WAIT_Q` | `pc_mux` → `PC_reg` & `ram_addr` (`q[11:0]`) |
| IF Word 1 | `fetch_granted = '1'`, `id_w = '0'` | `if_id_reg` (`Instruction ← q`, `PC ← PC_reg`, `V ← '1'`) |
| IF Word 2 | `fetch_granted = '1'`, `IF_ID.V & id_w = '1'` | `id_ex1_reg.imm ← q` (+ `IF_BR_DST` if dynamic); `IF/ID ← bubble` |
| `LDD` / `POP` | `EX2/MEM`: `V=1, MemRead=1, LOAD_PC=0, RegWrite=1` | `mem_wb_reg.read_data ← q` |
| `RET` / `RTI` / `INT µ2` | `EX2/MEM`: `V=1, MemRead=1, LOAD_PC=1, RTI` | `pc_mux ← q[11:0]`; if `RTI=1`, `ccr ← q[31:29]` |
| Store / Idle | `fetch_granted = '0'`, `EX2/MEM.MemRead = '0'` | `q` ignored (write committed once at edge E) |

---

## 3. `rtl/memory/mem_wb_reg.vhd` — MEM/WB Pipeline Register (71 bits)

**Never stalls; cleared only by `rst`, gated by `global_en`.**

| Group | Fields | Bits | Input Source |
|---|---|---:|---|
| **WB** | `reg_write`, `mem_to_reg` | 2 | `ex2_mem_reg` |
| **HLT** | `is_hlt` | 1 | `ex2_mem_reg` |
| **Data** | `read_data[31:0]`, `alu_out[31:0]` | 64 | `memory_stage.ram_q`, `ex2_mem_reg.alu_out` |
| **ID / Valid** | `rdst[2:0]`, `v` (1) | 4 | `ex2_mem_reg` |

**Total = `2 + 1 + 64 + 4 = 71 FFs`.**

---

## 4. Verification Checklist

1. `tb_memory.vhd`: write `x"DEADBEEF"` to `0x050` on edge E, read `0x050` on edge E+1 → verify `q = x"DEADBEEF"` right after edge E+1 (store-then-load RAW works in 1 cycle).
2. Verify EX2 store commits **exactly once** (never replayed on edge E+1 from `EX2/MEM`).
3. Verify `OUT_Reg` updates only when `mem_v = '1' and mem_out_en = '1'` (flushed wrong-path `OUT` never changes `OUT.PORT`).
4. Confirm Quartus Flow Summary shows **`Total block memory bits = 131,072`** and zero inferred latches.
