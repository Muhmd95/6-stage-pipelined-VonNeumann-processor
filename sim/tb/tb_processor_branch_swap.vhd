library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;

entity tb_processor_branch_swap is
    generic (DYNAMIC_PREDICT : boolean := DYNAMIC_PREDICT_DEFAULT);
end entity tb_processor_branch_swap;

architecture sim of tb_processor_branch_swap is
    type marker_array is array (natural range <>) of word_type;
    constant markers : marker_array(0 to 21) := (
        0 => x"00000B01", 1 => x"00000B02", 2 => x"00000B03",
        3 => x"00000B04", 4 => x"00000B05", 5 => x"00000B06",
        6 => x"00000B07", 7 => x"00000B08", 8 => x"00000B09",
        9 => x"00000B0A", 10 => x"00000B0B", 11 => x"00000B0C",
        12 => x"00000B0D", 13 => x"00000B0E", 14 => x"00000B0F",
        15 => x"00000B10", 16 => x"00000B11", 17 => x"00000B12",
        18 => x"00000B13", 19 => x"00000B14", 20 => x"00000B15",
        21 => x"00000B16");

    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal out_port, pc_dbg, sp_dbg : word_type;
    signal ccr_dbg : std_logic_vector(3 downto 0);
    signal r0, r1, r2, r3, r4, r5, r6, r7 : word_type;
    signal started : std_logic := '0';
begin
    clk <= not clk after 5 ns;
    started <= '1' after 12 ns;

    dut : entity work.processor_top
        generic map (DYNAMIC_PREDICT => DYNAMIC_PREDICT,
                     INIT_FILE => "work/09_branch_swap_call.hex")
        port map (clk => clk, rst => rst, hwint_in => '0',
                  in_port => x"00000000", out_port => out_port,
                  pc_dbg => pc_dbg, sp_dbg => sp_dbg, ccr_dbg => ccr_dbg,
                  r0_dbg => r0, r1_dbg => r1, r2_dbg => r2, r3_dbg => r3,
                  r4_dbg => r4, r5_dbg => r5, r6_dbg => r6, r7_dbg => r7);

    guard : process (clk)
    begin
        if rising_edge(clk) and started = '1' then
            assert r7 = x"00000000" report "R7 wrong-path/SWAP trap changed" severity failure;
        end if;
    end process guard;

    test_proc : process
    begin
        wait for 12 ns;
        rst <= '0';
        for i in markers'range loop
            wait until out_port = markers(i) for 3 us;
            assert out_port = markers(i)
                report "Missing OUT checkpoint " & integer'image(i) & " in program 09"
                severity failure;
        end loop;

        for cycle in 1 to 10 loop
            wait until rising_edge(clk);
        end loop;
        assert r0 = x"000000A5" report "Program 09 final R0 incorrect" severity failure;
        assert r1 = x"000000AA" report "Program 09 final R1 incorrect" severity failure;
        assert r2 = x"00000099" report "Program 09 final R2 incorrect" severity failure;
        assert r3 = x"00000002" report "Program 09 final R3 incorrect" severity failure;
        assert r4 = x"00000001" report "Program 09 final R4 incorrect" severity failure;
        assert r5 = x"0000005A" report "Program 09 final R5 incorrect" severity failure;
        assert r6 = x"00000B16" report "Program 09 final R6 incorrect" severity failure;
        assert r7 = x"00000000" report "Program 09 final R7 incorrect" severity failure;
        assert sp_dbg = SP_INIT report "Program 09 final SP incorrect" severity failure;
        assert ccr_dbg = "0000" report "Program 09 final CCR incorrect" severity failure;
        assert out_port = x"00000B16" report "Program 09 final OUT incorrect" severity failure;

        for cycle in 1 to 8 loop
            wait until rising_edge(clk);
        end loop;
        assert out_port = x"00000B16" and r7 = x"00000000"
            report "Program 09 HLT did not freeze younger work" severity failure;
        report "PASS tb_processor_branch_swap" severity note;
        wait;
    end process test_proc;
end architecture sim;
