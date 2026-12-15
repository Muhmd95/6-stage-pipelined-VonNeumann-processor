library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;

entity tb_processor_predictor is
    generic (DYNAMIC_PREDICT : boolean := DYNAMIC_PREDICT_DEFAULT);
end entity tb_processor_predictor;

architecture sim of tb_processor_predictor is
    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal pc, r1, r2, output : word_type;
begin
    clk <= not clk after 5 ns;
    dut : entity work.processor_top
        generic map (DYNAMIC_PREDICT => DYNAMIC_PREDICT, INIT_FILE => "work/predictor.hex")
        port map (clk => clk, rst => rst, hwint_in => '0', in_port => x"00000000",
                  out_port => output, pc_dbg => pc, sp_dbg => open, ccr_dbg => open,
                  r0_dbg => open, r1_dbg => r1, r2_dbg => r2, r3_dbg => open,
                  r4_dbg => open, r5_dbg => open, r6_dbg => open, r7_dbg => open);

    test_proc : process
        procedure next_fetch(expected : word_type) is
        begin
            wait until rising_edge(clk);
            wait for 1 ns;
            assert pc = expected report "Unexpected loop fetch or recovery PC" severity failure;
        end procedure;
    begin
        wait for 12 ns;
        rst <= '0';
        for iteration in 1 to 4 loop
            wait until pc = x"00000015" for 100 ns;  -- JC target word
            assert pc = x"00000015" report "JC fetch timeout" severity failure;
            if DYNAMIC_PREDICT and iteration > 1 then
                next_fetch(x"00000012"); -- trained taken
                next_fetch(x"00000013");
                if iteration = 4 then
                    next_fetch(x"00000016"); -- EX2 corrects to PC+2
                end if;
            else
                next_fetch(x"00000016"); -- static or cold prediction
                next_fetch(x"00000017");
                if iteration < 4 then
                    next_fetch(x"00000012");
                end if;
            end if;
        end loop;
        wait until output = x"00000001" for 150 ns;
        assert output = x"00000001" and r1 = x"FFFFFFFF" and r2 = x"00000001"
            report "Loop exit skipped or wrong-path INC committed" severity failure;
        report "PASS tb_processor_predictor" severity note;
        wait;
    end process;
end architecture sim;
