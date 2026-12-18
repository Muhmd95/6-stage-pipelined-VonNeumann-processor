library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;

entity tb_processor_fwd_mem is
    generic (DYNAMIC_PREDICT : boolean := DYNAMIC_PREDICT_DEFAULT);
end entity tb_processor_fwd_mem;

architecture sim of tb_processor_fwd_mem is
    type marker_array is array (natural range <>) of word_type;
    constant markers : marker_array(0 to 53) := (
        0 => x"00000A01", 1 => x"00000A02", 2 => x"00000A03",
        3 => x"00000A04", 4 => x"00000A05", 5 => x"00000055",
        6 => x"00000A06", 7 => x"00000056", 8 => x"00000A07",
        9 => x"00000057", 10 => x"00000A08", 11 => x"00000A09",
        12 => x"00000A0A", 13 => x"00008001", 14 => x"80000000",
        15 => x"00010000", 16 => x"00000001", 17 => x"00008000",
        18 => x"00000001", 19 => x"00000A11", 20 => x"00000A12",
        21 => x"00000012", 22 => x"00000024", 23 => x"00000008",
        24 => x"00000032", 25 => x"00000044", 26 => x"0000000C",
        27 => x"00000052", 28 => x"00000064", 29 => x"00000010",
        30 => x"0000000B", 31 => x"00000003", 32 => x"0000000F",
        33 => x"000000AA", 34 => x"00000154", 35 => x"000000BB",
        36 => x"000000CC", 37 => x"000000DD", 38 => x"00000066",
        39 => x"00000055", 40 => x"00000A2C", 41 => x"00000033",
        42 => x"12345678", 43 => x"00000A2E", 44 => x"12345678",
        45 => x"00000A2F", 46 => x"00000099", 47 => x"00003333",
        48 => x"000000EE", 49 => x"00000000", 50 => x"00008000",
        51 => x"00000077", 52 => x"0000005B", 53 => x"00000A36");

    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal out_port, pc_dbg, sp_dbg : word_type;
    signal ccr_dbg : std_logic_vector(3 downto 0);
    signal r0, r1, r2, r3, r4, r5, r6, r7 : word_type;

    -- R7 is the trap sentinel for every wrong-path and post-HLT block.
    signal started : std_logic := '0';
begin
    clk <= not clk after 5 ns;
    started <= '1' after 12 ns;

    dut : entity work.processor_top
        generic map (DYNAMIC_PREDICT => DYNAMIC_PREDICT,
                     INIT_FILE => "work/08_fwd_mem_hazards.hex")
        port map (clk => clk, rst => rst, hwint_in => '0',
                  in_port => x"12345678", out_port => out_port,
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
        for i in markers'range loop
            wait until out_port = markers(i) for 3 us;
            assert out_port = markers(i)
                report "Missing OUT checkpoint " & integer'image(i) & " in program 08"
                severity failure;
        end loop;

        for cycle in 1 to 10 loop
            wait until rising_edge(clk);
        end loop;
        assert r0 = x"00000000" and r1 = x"0000005B" and
               r2 = x"00000077" and r3 = x"00003333" and
               r4 = x"00000804" and r5 = x"00000033" and
               r6 = x"00000A36" and r7 = x"00000000" and
               sp_dbg = SP_INIT and ccr_dbg = "0000" and
               out_port = x"00000A36"
            report "Program 08 final architectural state incorrect" severity failure;

        for cycle in 1 to 8 loop
            wait until rising_edge(clk);
        end loop;
        assert out_port = x"00000A36" and r1 = x"0000005B" and r7 = x"00000000"
            report "Program 08 HLT did not freeze younger work" severity failure;
        report "PASS tb_processor_fwd_mem" severity note;
        wait;
    end process test_proc;
end architecture sim;
