library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;

entity tb_processor_branches is
    generic (DYNAMIC_PREDICT : boolean := DYNAMIC_PREDICT_DEFAULT);
end entity tb_processor_branches;

architecture sim of tb_processor_branches is
    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal out_port, pc_dbg, sp_dbg : word_type;
    signal ccr_dbg : std_logic_vector(3 downto 0);
    signal r0, r1, r2, r3, r4, r5, r6, r7 : word_type;
begin
    clk <= not clk after 5 ns;
    dut : entity work.processor_top
        generic map (DYNAMIC_PREDICT => DYNAMIC_PREDICT, INIT_FILE => "work/branches.hex")
        port map (clk => clk, rst => rst, hwint_in => '0',
                  in_port => x"00000000", out_port => out_port,
                  pc_dbg => pc_dbg, sp_dbg => sp_dbg, ccr_dbg => ccr_dbg,
                  r0_dbg => r0, r1_dbg => r1, r2_dbg => r2, r3_dbg => r3,
                  r4_dbg => r4, r5_dbg => r5, r6_dbg => r6, r7_dbg => r7);
    test_proc : process
        variable reached : boolean := false;
    begin
        wait for 12 ns;
        rst <= '0';
        for cycle in 1 to 170 loop
            wait until rising_edge(clk);
            wait for 1 ns;
            assert r7 = x"00000000" report "Wrong-path register write" severity failure;
            if cycle = 8 then
                assert ccr_dbg = "0001" report "CMP did not set Z" severity failure;
            elsif cycle = 10 then
                assert ccr_dbg = "0000" and pc_dbg = x"00000018"
                    report "JZ did not clear Z and redirect together" severity failure;
            end if;
            if out_port = x"00000006" then
                reached := true;
                exit;
            end if;
        end loop;
        assert reached report "JZ/JMP did not reach OUT" severity failure;
        for cycle in 1 to 8 loop
            wait until rising_edge(clk);
            wait for 1 ns;
        end loop;
        assert r0 = x"00000000" and r6 = x"00000006" and
               r7 = x"00000000" and ccr_dbg = "0000"
            report "JZ/JMP wrong-path write or flag clear failed" severity failure;
        report "PASS tb_processor_branches JZ/JMP" severity note;
        wait;
    end process test_proc;
end architecture sim;
