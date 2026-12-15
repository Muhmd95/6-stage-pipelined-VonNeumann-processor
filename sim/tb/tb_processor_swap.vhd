library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;

entity tb_processor_swap is
    generic (DYNAMIC_PREDICT : boolean := DYNAMIC_PREDICT_DEFAULT);
end entity tb_processor_swap;

architecture sim of tb_processor_swap is
    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal r0, r1, r2, r3, r4, r5, r6, r7, sp, output : word_type;
begin
    clk <= not clk after 5 ns;
    dut : entity work.processor_top
        generic map (DYNAMIC_PREDICT => DYNAMIC_PREDICT, INIT_FILE => "work/swap.hex")
        port map (clk => clk, rst => rst, hwint_in => '0', in_port => x"00000000",
                  out_port => output, pc_dbg => open, sp_dbg => sp, ccr_dbg => open,
                  r0_dbg => r0, r1_dbg => r1, r2_dbg => r2, r3_dbg => r3,
                  r4_dbg => r4, r5_dbg => r5, r6_dbg => r6, r7_dbg => r7);

    test_proc : process
    begin
        wait for 12 ns;
        rst <= '0';
        wait until output = x"0000005A" for 1 us;
        assert output = x"0000005A" report "SWAP program OUT timeout" severity failure;
        wait for 80 ns;
        assert r3 = x"00000022" and r4 = x"00000011"
            report "SWAP to dependent MOV failed" severity failure;
        assert r5 = x"00000044" and r6 = x"00000033"
            report "ADD; ADD; SWAP forwarding failed" severity failure;
        assert r1 = x"00000033" and r2 = x"00000011" and sp = SP_INIT
            report "POP; SWAP or self-SWAP failed" severity failure;
        assert r0 = x"0000005A" and r7 = x"000000A5"
            report "SWAP R0,R7 failed" severity failure;
        report "PASS tb_processor_swap" severity note;
        wait;
    end process;
end architecture sim;
