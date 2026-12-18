library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;

entity tb_processor_int_stack is
    generic (DYNAMIC_PREDICT : boolean := DYNAMIC_PREDICT_DEFAULT);
end entity tb_processor_int_stack;

architecture sim of tb_processor_int_stack is
    type marker_array is array (natural range <>) of word_type;
    constant markers : marker_array(0 to 11) := (
        0 => x"00000004", 1 => x"00000C01", 2 => x"00000C02",
        3 => x"00000C03", 4 => x"00000C04", 5 => x"00000C05",
        6 => x"00000C06", 7 => x"00000C07", 8 => x"00000C08",
        9 => x"00000C09", 10 => x"00000C0A", 11 => x"0000005B");

    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal hwint : std_logic := '0';
    signal out_port, pc_dbg, sp_dbg : word_type;
    signal ccr_dbg : std_logic_vector(3 downto 0);
    signal r0, r1, r2, r3, r4, r5, r6, r7 : word_type;
    signal started : std_logic := '0';
begin
    clk <= not clk after 5 ns;
    started <= '1' after 12 ns;

    dut : entity work.processor_top
        generic map (DYNAMIC_PREDICT => DYNAMIC_PREDICT,
                     INIT_FILE => "work/10_int_stack_full.hex")
        port map (clk => clk, rst => rst, hwint_in => hwint,
                  in_port => x"00000000", out_port => out_port,
                  pc_dbg => pc_dbg, sp_dbg => sp_dbg, ccr_dbg => ccr_dbg,
                  r0_dbg => r0, r1_dbg => r1, r2_dbg => r2, r3_dbg => r3,
                  r4_dbg => r4, r5_dbg => r5, r6_dbg => r6, r7_dbg => r7);

    guard : process (clk)
    begin
        if rising_edge(clk) and started = '1' then
            assert r7 = x"00000000" report "R7 trap sentinel changed" severity failure;
        end if;
    end process guard;

    test_proc : process
    begin
        wait for 12 ns;
        rst <= '0';

        wait until r1 = x"00000001" for 1 us;
        assert r1 = x"00000001" report "HWINT marker not reached" severity failure;
        hwint <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        hwint <= '0';

        wait until r5 = x"00000005" for 1 us;
        assert r5 = x"00000005" report "HW interrupt ISR did not execute" severity failure;
        for i in markers'range loop
            wait until out_port = markers(i) for 3 us;
            assert out_port = markers(i)
                report "Missing OUT checkpoint " & integer'image(i) & " in program 10"
                severity failure;
            if i = 1 then
                assert r5 = x"00000005" and sp_dbg = SP_INIT
                    report "HWINT drain/RTI did not restore state" severity failure;
            end if;
        end loop;

        for cycle in 1 to 10 loop
            wait until rising_edge(clk);
        end loop;
        assert r0 = x"00000000" and r1 = x"000000EE" and
               r2 = x"000000EE" and r3 = x"000000B1" and
               r4 = x"00000200" and r5 = x"000000EE" and
               r6 = x"0000005B" and r7 = x"00000000" and
               sp_dbg = SP_INIT and ccr_dbg = "0000" and
               out_port = x"0000005B"
            report "Program 10 final architectural state incorrect" severity failure;

        -- A halted CPU ignores HWINT; only asynchronous reset wakes it.
        hwint <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        hwint <= '0';
        for cycle in 1 to 6 loop
            wait until rising_edge(clk);
        end loop;
        assert out_port = x"0000005B" and r5 = x"000000EE" and
               sp_dbg = SP_INIT and r7 = x"00000000"
            report "HWINT serviced while halted" severity failure;

        rst <= '1';
        wait for 1 ns;
        assert r1 = x"00000000" and r5 = x"00000000" and
               sp_dbg = SP_INIT and out_port = x"00000000"
            report "Asynchronous reset did not clear halted CPU state" severity failure;
        wait until falling_edge(clk);
        rst <= '0';
        wait until out_port = x"00000004" for 2 us;
        assert out_port = x"00000004" report "CPU did not restart after reset" severity failure;
        report "PASS tb_processor_int_stack" severity note;
        wait;
    end process test_proc;
end architecture sim;
