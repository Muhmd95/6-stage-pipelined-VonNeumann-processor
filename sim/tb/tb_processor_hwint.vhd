library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;

entity tb_processor_hwint is
end entity tb_processor_hwint;

architecture sim of tb_processor_hwint is
    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal hwint : std_logic := '0';
    signal out_port, pc_dbg, sp_dbg : word_type;
    signal ccr_dbg : std_logic_vector(3 downto 0);
    signal r0, r1, r2, r3, r4, r5, r6, r7 : word_type;
begin
    clk <= not clk after 5 ns;
    dut : entity work.processor_top
        generic map (DYNAMIC_PREDICT => false, INIT_FILE => "work/hwint.hex")
        port map (clk => clk, rst => rst, hwint_in => hwint,
                  in_port => x"00000000", out_port => out_port,
                  pc_dbg => pc_dbg, sp_dbg => sp_dbg, ccr_dbg => ccr_dbg,
                  r0_dbg => r0, r1_dbg => r1, r2_dbg => r2, r3_dbg => r3,
                  r4_dbg => r4, r5_dbg => r5, r6_dbg => r6, r7_dbg => r7);
    test_proc : process
        variable reached : boolean := false;
    begin
        wait for 12 ns;
        rst <= '0';
        for cycle in 1 to 100 loop
            wait until rising_edge(clk);
            wait for 1 ns;
            if r1 = x"00000001" then
                reached := true;
                exit;
            end if;
        end loop;
        assert reached report "HW INT trigger program did not start" severity failure;
        hwint <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        hwint <= '0';
        reached := false;
        for cycle in 1 to 250 loop
            wait until rising_edge(clk);
            wait for 1 ns;
            if r5 = x"00000005" and out_port = x"00000004" then
                reached := true;
                exit;
            end if;
        end loop;
        assert reached report "HW interrupt did not return to program" severity failure;
        for cycle in 1 to 8 loop
            wait until rising_edge(clk);
            wait for 1 ns;
        end loop;
        assert r1 = x"00000001" and r2 = x"00000002" and
               r3 = x"00000003" and r4 = x"00000004" and
               r5 = x"00000005" and sp_dbg = x"00000FFF" and
               ccr_dbg = "0000"
            report "HW interrupt drain/stack/flag restoration incorrect" severity failure;
        report "PASS tb_processor_hwint static drain/RTI" severity note;
        wait;
    end process test_proc;
end architecture sim;
