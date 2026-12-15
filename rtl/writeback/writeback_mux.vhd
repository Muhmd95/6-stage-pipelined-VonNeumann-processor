-- Unit 09: final write-back selection and sticky HLT commit state.
library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;

entity writeback_mux is
    port (
        clk        : in  std_logic;
        rst        : in  std_logic;
        mem_wb_v   : in  std_logic;
        reg_write  : in  std_logic;
        mem_to_reg : in  std_logic;
        is_hlt     : in  std_logic;
        read_data  : in  word_type;
        alu_out    : in  word_type;
        wb_data    : out word_type;
        wb_we      : out std_logic;
        global_en  : out std_logic
    );
end entity writeback_mux;

architecture rtl of writeback_mux is
    signal halted : std_logic;
begin
    -- IN already travels in alu_out; loads/POP select RAM read_data.
    wb_data <= read_data when mem_to_reg = '1' else alu_out;
    wb_we   <= mem_wb_v and reg_write;

    -- HLT commits in WB. Only reset clears this state; the clock stays ungated.
    halt_proc : process(clk, rst)
    begin
        if rst = '1' then
            halted <= '0';
        elsif rising_edge(clk) then
            if mem_wb_v = '1' and is_hlt = '1' then
                halted <= '1';
            end if;
        end if;
    end process halt_proc;
    global_en <= not halted;
end architecture rtl;
