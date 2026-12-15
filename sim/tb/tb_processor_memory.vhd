library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;

entity tb_processor_memory is
    generic (DYNAMIC_PREDICT : boolean := DYNAMIC_PREDICT_DEFAULT);
end entity tb_processor_memory;

architecture sim of tb_processor_memory is
    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal out_port, pc_dbg, sp_dbg : word_type;
    signal ccr_dbg : std_logic_vector(3 downto 0);
    signal r0, r1, r2, r3, r4, r5, r6, r7 : word_type;
begin
    clk <= not clk after 5 ns;
    dut : entity work.processor_top
        generic map (DYNAMIC_PREDICT => DYNAMIC_PREDICT, INIT_FILE => "work/memory.hex")
        port map (clk => clk, rst => rst, hwint_in => '0',
                  in_port => x"12345678", out_port => out_port,
                  pc_dbg => pc_dbg, sp_dbg => sp_dbg, ccr_dbg => ccr_dbg,
                  r0_dbg => r0, r1_dbg => r1, r2_dbg => r2, r3_dbg => r3,
                  r4_dbg => r4, r5_dbg => r5, r6_dbg => r6, r7_dbg => r7);
    test_proc : process
        variable reached : boolean := false;
    begin
        wait for 12 ns;
        rst <= '0';
        for cycle in 1 to 220 loop
            wait until rising_edge(clk);
            wait for 1 ns;
            if out_port = x"0000000E" then
                reached := true;
                exit;
            end if;
        end loop;
        assert reached report "memory/branch program did not reach OUT" severity failure;
        for cycle in 1 to 8 loop
            wait until rising_edge(clk);
            wait for 1 ns;
        end loop;
        assert r0 = x"0000000E" and r1 = x"00000050" and
               r2 = x"00000007" and r3 = x"00000007" and
               r4 = x"0000000E" and r5 = x"12345678" and
               r6 = x"12345678" and r7 = x"00000000" and
               sp_dbg = x"00000FFF" and ccr_dbg = "0100"
            report "memory/stack/SWAP/branch/IN final state incorrect" severity failure;
        report "PASS tb_processor_memory" severity note;
        wait;
    end process test_proc;
end architecture sim;
