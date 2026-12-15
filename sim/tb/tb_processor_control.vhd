library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;

entity tb_processor_control is
    generic (DYNAMIC_PREDICT : boolean := DYNAMIC_PREDICT_DEFAULT);
end entity tb_processor_control;

architecture sim of tb_processor_control is
    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal out_port, pc_dbg, sp_dbg : word_type;
    signal ccr_dbg : std_logic_vector(3 downto 0);
    signal r0, r1, r2, r3, r4, r5, r6, r7 : word_type;
begin
    clk <= not clk after 5 ns;
    dut : entity work.processor_top
        generic map (DYNAMIC_PREDICT => DYNAMIC_PREDICT, INIT_FILE => "work/control.hex")
        port map (clk => clk, rst => rst, hwint_in => '0',
                  in_port => x"00000000", out_port => out_port,
                  pc_dbg => pc_dbg, sp_dbg => sp_dbg, ccr_dbg => ccr_dbg,
                  r0_dbg => r0, r1_dbg => r1, r2_dbg => r2, r3_dbg => r3,
                  r4_dbg => r4, r5_dbg => r5, r6_dbg => r6, r7_dbg => r7);
    test_proc : process
        variable first_out, second_out, third_out : boolean := false;
    begin
        wait for 12 ns;
        rst <= '0';
        for cycle in 1 to 240 loop
            wait until rising_edge(clk);
            wait for 1 ns;
            if out_port = x"00000004" then
                first_out := true;
            end if;
            if out_port = x"00000007" then
                second_out := true;
            end if;
            if out_port = x"00000009" then
                third_out := true;
                exit;
            end if;
        end loop;
        assert first_out and second_out and third_out
            report "CALL/RET and both SW INT/RTI did not reach all OUTs" severity failure;
        for cycle in 1 to 8 loop
            wait until rising_edge(clk);
            wait for 1 ns;
        end loop;
        assert r1 = x"00000004" and r2 = x"00000004" and
               r3 = x"00000007" and r4 = x"00000009" and
               sp_dbg = x"00000FFF" and
               ccr_dbg = "0000"
            report "return/interrupt flags or stack not restored" severity failure;
        report "PASS tb_processor_control CALL/RET/INT/RTI" severity note;
        wait;
    end process test_proc;
end architecture sim;
