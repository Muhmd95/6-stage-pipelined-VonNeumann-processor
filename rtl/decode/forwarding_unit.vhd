--=============================================================================
-- File   : rtl/decode/forwarding_unit.vhd
-- Owner  : Agent 3 (EX1).  Unit brief: docs/units/05_Forwarding_Unit.md
--
-- Three-tap operand forwarding for the EX1 stage.
--
--   fwd = "00" register file (ID/EX1 operand, no forwarding)
--   fwd = "01" EX1/EX2  (ALU result of the immediately preceding instruction)
--   fwd = "10" EX2/MEM
--   fwd = "11" MEM/WB   (wb_data, already passed through the MemtoReg mux)
--
-- Nearest producer wins; taps 1 and 2 are suppressed when the producer is a
-- load (its alu_out is an effective address, not data).  Tap 3 carries wb_data,
-- which is valid for loads too.
--
-- swap_fwd_inhibit blocks TAP 1 ONLY, for the second SWAP issue: the first
-- issue's own result is still in EX1/EX2 carrying rdst = this issue's source,
-- so forwarding it would rewrite a register with the value it already holds.
--
-- There is deliberately NO "rdst /= 000" term here.  R0 writes are prevented
-- upstream by regwrite_eff in the EX1 glue, so a zero-destination producer
-- already appears with reg_write = '0' and can never forward.  Adding a guard
-- per tap would be redundant and would mask a mis-wired regwrite_eff.
--
-- Self-checking testbench: sim/tb_agent3/tb_forwarding_unit.vhd
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;

entity forwarding_unit is
    port (
        -- sources of the instruction currently in EX1
        ex1_rsrc1          : in  std_logic_vector(2 downto 0);
        ex1_rsrc2          : in  std_logic_vector(2 downto 0);

        -- SWAP phase-1 tap guard (from the latched ID/EX1 phase bit)
        swap_fwd_inhibit   : in  std_logic;

        -- producer in EX1/EX2
        ex1_ex2_v          : in  std_logic;
        ex1_ex2_reg_write  : in  std_logic;   -- regwrite_eff, already R0 gated
        ex1_ex2_mem_to_reg : in  std_logic;
        ex1_ex2_rdst       : in  std_logic_vector(2 downto 0);

        -- producer in EX2/MEM
        ex2_mem_v          : in  std_logic;
        ex2_mem_reg_write  : in  std_logic;
        ex2_mem_mem_to_reg : in  std_logic;
        ex2_mem_rdst       : in  std_logic_vector(2 downto 0);

        -- producer in MEM/WB
        mem_wb_v           : in  std_logic;
        mem_wb_reg_write   : in  std_logic;
        mem_wb_rdst        : in  std_logic_vector(2 downto 0);

        -- selectors consumed by the EX1 4:1 operand muxes
        fwd_a              : out std_logic_vector(1 downto 0);
        fwd_b              : out std_logic_vector(1 downto 0)
    );
end entity forwarding_unit;

architecture rtl of forwarding_unit is

    constant FWD_RF      : std_logic_vector(1 downto 0) := "00";
    constant FWD_EX1_EX2 : std_logic_vector(1 downto 0) := "01";
    constant FWD_EX2_MEM : std_logic_vector(1 downto 0) := "10";
    constant FWD_MEM_WB  : std_logic_vector(1 downto 0) := "11";

    signal can_fwd_ex2 : std_logic;
    signal can_fwd_mem : std_logic;
    signal can_fwd_wb  : std_logic;

begin

    can_fwd_ex2 <= ex1_ex2_v and ex1_ex2_reg_write and (not ex1_ex2_mem_to_reg)
                   and (not swap_fwd_inhibit);
    can_fwd_mem <= ex2_mem_v and ex2_mem_reg_write and (not ex2_mem_mem_to_reg);
    can_fwd_wb  <= mem_wb_v  and mem_wb_reg_write;

    fwd_a <= FWD_EX1_EX2 when (can_fwd_ex2 = '1') and (ex1_ex2_rdst = ex1_rsrc1) else
             FWD_EX2_MEM when (can_fwd_mem = '1') and (ex2_mem_rdst = ex1_rsrc1) else
             FWD_MEM_WB  when (can_fwd_wb  = '1') and (mem_wb_rdst  = ex1_rsrc1) else
             FWD_RF;

    fwd_b <= FWD_EX1_EX2 when (can_fwd_ex2 = '1') and (ex1_ex2_rdst = ex1_rsrc2) else
             FWD_EX2_MEM when (can_fwd_mem = '1') and (ex2_mem_rdst = ex1_rsrc2) else
             FWD_MEM_WB  when (can_fwd_wb  = '1') and (mem_wb_rdst  = ex1_rsrc2) else
             FWD_RF;

end architecture rtl;
