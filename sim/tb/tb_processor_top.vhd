library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;

entity tb_processor_top is
    generic (DYNAMIC_PREDICT : boolean := DYNAMIC_PREDICT_DEFAULT);
end entity tb_processor_top;

architecture sim of tb_processor_top is
    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal hwint_in : std_logic := '0';
    signal in_port : word_type := (others => '0');
    signal out_port, pc_dbg, sp_dbg : word_type;
    signal ccr_dbg : std_logic_vector(3 downto 0);
    signal r0, r1, r2, r3, r4, r5, r6, r7 : word_type;
begin
    clk <= not clk after 5 ns;
    dut : entity work.processor_top
        generic map (DYNAMIC_PREDICT => DYNAMIC_PREDICT, INIT_FILE => "work/boot.hex")
        port map (
            clk => clk, rst => rst, hwint_in => hwint_in,
            in_port => in_port, out_port => out_port,
            pc_dbg => pc_dbg, sp_dbg => sp_dbg, ccr_dbg => ccr_dbg,
            r0_dbg => r0, r1_dbg => r1, r2_dbg => r2, r3_dbg => r3,
            r4_dbg => r4, r5_dbg => r5, r6_dbg => r6, r7_dbg => r7);

    test_proc : process
        variable reached : boolean;
    begin
        wait for 12 ns;
        assert r0 = x"00000000" and sp_dbg = x"00000FFF" and
               out_port = x"00000000"
            report "asynchronous reset failed" severity failure;
        rst <= '0';
        reached := false;
        for cycle in 1 to 100 loop
            wait until rising_edge(clk);
            wait for 1 ns;
            if out_port = x"00000003" then
                reached := true;
                exit;
            end if;
        end loop;
        assert reached and r0 = x"00000003"
            report "boot/LDM/INC forwarding/OUT did not complete" severity failure;
        for cycle in 1 to 8 loop
            wait until rising_edge(clk);
            wait for 1 ns;
        end loop;
        assert r0 = x"00000003" and out_port = x"00000003"
            report "HLT did not preserve committed state" severity failure;
        rst <= '1';
        wait for 1 ns;
        assert r0 = x"00000000" and sp_dbg = x"00000FFF" and
               out_port = x"00000000"
            report "reset did not wake halted processor" severity failure;
        rst <= '0';
        reached := false;
        for cycle in 1 to 100 loop
            wait until rising_edge(clk);
            wait for 1 ns;
            if out_port = x"00000003" then
                reached := true;
                exit;
            end if;
        end loop;
        assert reached and r0 = x"00000003"
            report "second boot after HLT reset failed" severity failure;
        report "PASS tb_processor_top boot, one-op, HLT reset" severity note;
        wait;
    end process test_proc;
end architecture sim;
