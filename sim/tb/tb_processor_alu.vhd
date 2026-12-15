library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;

entity tb_processor_alu is
    generic (DYNAMIC_PREDICT : boolean := DYNAMIC_PREDICT_DEFAULT);
end entity tb_processor_alu;

architecture sim of tb_processor_alu is
    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal out_port, pc_dbg, sp_dbg : word_type;
    signal ccr_dbg : std_logic_vector(3 downto 0);
    signal r0, r1, r2, r3, r4, r5, r6, r7 : word_type;
begin
    clk <= not clk after 5 ns;
    dut : entity work.processor_top
        generic map (DYNAMIC_PREDICT => DYNAMIC_PREDICT, INIT_FILE => "work/alu.hex")
        port map (clk => clk, rst => rst, hwint_in => '0',
                  in_port => x"4321ABCD", out_port => out_port,
                  pc_dbg => pc_dbg, sp_dbg => sp_dbg, ccr_dbg => ccr_dbg,
                  r0_dbg => r0, r1_dbg => r1, r2_dbg => r2, r3_dbg => r3,
                  r4_dbg => r4, r5_dbg => r5, r6_dbg => r6, r7_dbg => r7);
    test_proc : process
        variable reached : boolean := false;
    begin
        wait for 12 ns;
        rst <= '0';
        for cycle in 1 to 200 loop
            wait until rising_edge(clk);
            wait for 1 ns;
            case cycle is
                when 11 => assert ccr_dbg = "0001" report "AND zero" severity failure;
                when 12 => assert ccr_dbg = "0010" report "NOT negative" severity failure;
                when 21 => assert ccr_dbg = "0100" report "SETC carry" severity failure;
                when 23 => assert ccr_dbg = "0000" report "JC clear" severity failure;
                when others => null;
            end case;
            assert r7 = x"00000000" report "JC wrong-path write" severity failure;
            if out_port = x"00000007" then
                reached := true;
                exit;
            end if;
        end loop;
        assert reached report "ALU/JC program did not finish" severity failure;
        for cycle in 1 to 8 loop
            wait until rising_edge(clk);
            wait for 1 ns;
        end loop;
        assert r0 = x"00000005" and r1 = x"00000003" and
               r2 = x"00000008" and r3 = x"00000005" and
               r4 = x"FFFFFFFF" and r5 = x"00000007" and
               r6 = x"4321ABCD" and r7 = x"00000000" and
               ccr_dbg = "0000" and sp_dbg = x"00000FFF"
            report "ALU/flags/JC/IN final state incorrect" severity failure;
        report "PASS tb_processor_alu ALU and JC" severity note;
        wait;
    end process test_proc;
end architecture sim;
