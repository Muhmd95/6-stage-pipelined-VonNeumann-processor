library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.config_pkg.all;

entity stack_pointer is
    port (
        clk           : in  std_logic;
        rst           : in  std_logic;
        global_en     : in  std_logic;
        ex2_v         : in  std_logic;
        st_op         : in  std_logic;
        push_call_int : in  std_logic;
        sp_out        : out std_logic_vector(31 downto 0);
        sp_mem_addr   : out std_logic_vector(11 downto 0)
    );
end entity stack_pointer;

architecture rtl of stack_pointer is
    signal sp_q      : std_logic_vector(31 downto 0);
    signal sp_plus1  : std_logic_vector(31 downto 0);
begin
    sp_plus1 <= std_logic_vector(unsigned(sp_q) + 1);
    -- Push writes at old SP; pop reads from SP + 1 before the edge.
    sp_mem_addr <= sp_q(11 downto 0) when push_call_int = '1'
                   else sp_plus1(11 downto 0);
    sp_out <= sp_q;

    sp_proc : process (clk, rst)
    begin
        if rst = '1' then
            sp_q <= SP_INIT;
        elsif rising_edge(clk) then
            if global_en = '1' and ex2_v = '1' and st_op = '1' then
                if push_call_int = '1' then
                    sp_q <= std_logic_vector(unsigned(sp_q) - 1);
                else
                    sp_q <= sp_plus1;
                end if;
            end if;
        end if;
    end process sp_proc;
end architecture rtl;
