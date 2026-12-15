-- Logical DE1-SoC integration boundary. Physical pin assignments and
-- reset/clock conditioning require a separately reviewed board contract.
library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;

entity de1soc_top is
    generic (
        DYNAMIC_PREDICT : boolean := DYNAMIC_PREDICT_DEFAULT;
        INIT_FILE       : string := "program.mif"
    );
    port (
        clk      : in  std_logic;
        rst      : in  std_logic;
        hwint_in : in  std_logic;
        in_port  : in  word_type;
        out_port : out word_type
    );
end entity de1soc_top;

architecture rtl of de1soc_top is
begin
    cpu_inst : entity work.processor_top
        generic map (DYNAMIC_PREDICT => DYNAMIC_PREDICT, INIT_FILE => INIT_FILE)
        port map (
            clk => clk, rst => rst, hwint_in => hwint_in,
            in_port => in_port, out_port => out_port,
            pc_dbg => open, sp_dbg => open, ccr_dbg => open,
            r0_dbg => open, r1_dbg => open, r2_dbg => open, r3_dbg => open,
            r4_dbg => open, r5_dbg => open, r6_dbg => open, r7_dbg => open);
end architecture rtl;
