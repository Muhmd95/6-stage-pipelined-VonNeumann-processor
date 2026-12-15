-- Both variants, all opcodes/gates, counter histories and real pc_mux hookup.
-- EX2 branch resolution and full CPU loop recovery remain integration tests.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.config_pkg.all;
use work.isa_pkg.all;

entity tb_dynamic_predictor is
end entity;
architecture sim of tb_dynamic_predictor is
    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal global_en : std_logic := '1';
    signal id_valid, fetch_granted, if_id_en : std_logic := '1';
    signal flush_id, hw_draining, ex2_update_en, ex2_branch_taken : std_logic := '0';
    signal id_opcode : opcode_type := OP_JZ;
    signal pred_taken_id, dyn_id_redirect, static_pred, static_redirect : std_logic;
    signal ex2_redirect, load_pc_mem_valid : std_logic := '0';
    signal next_pc : addr_type;
    signal done : boolean := false;
begin
    dynamic_inst : entity work.dynamic_predictor
        generic map (DYNAMIC_PREDICT => true)
        port map (clk => clk, rst => rst, global_en => global_en,
            id_valid => id_valid, id_opcode => id_opcode,
            fetch_granted => fetch_granted, if_id_en => if_id_en,
            flush_id => flush_id, hw_draining => hw_draining,
            ex2_update_en => ex2_update_en, ex2_branch_taken => ex2_branch_taken,
            pred_taken_id => pred_taken_id, dyn_id_redirect => dyn_id_redirect);
    static_inst : entity work.dynamic_predictor
        generic map (DYNAMIC_PREDICT => false)
        port map (clk => clk, rst => rst, global_en => global_en,
            id_valid => id_valid, id_opcode => id_opcode,
            fetch_granted => fetch_granted, if_id_en => if_id_en,
            flush_id => flush_id, hw_draining => hw_draining,
            ex2_update_en => ex2_update_en, ex2_branch_taken => ex2_branch_taken,
            pred_taken_id => static_pred, dyn_id_redirect => static_redirect);
    mux_inst : entity work.pc_mux
        generic map (DYNAMIC_PREDICT => true)
        port map (rst => rst, boot_st => BOOT_RUN, pc_curr => x"100",
            pc_en => '1', ram_q_pc => x"300", load_pc_mem_valid => load_pc_mem_valid,
            ex2_redirect => ex2_redirect, ex2_target => x"200",
            dyn_id_redirect => dyn_id_redirect, next_pc => next_pc);
    clock_proc : process
    begin
        while not done loop
            wait for 5 ns;
            clk <= not clk;
        end loop;
        wait;
    end process;
    stimulus_proc : process
        -- Explicit transition table is independent of the RTL incrementer.
        type transition_type is array (0 to 3, 0 to 1) of integer range 0 to 3;
        constant NEXT_STATE : transition_type := ((0,1), (0,2), (1,3), (2,3));
        variable state_v : integer range 0 to 3 := 1;
        variable checks_v : natural := 0;
        variable gates_v : std_logic_vector(4 downto 0);
        variable expected_v, taken_v : std_logic;
        variable history_v : unsigned(5 downto 0);
        procedure check(constant condition : boolean; constant scenario : string) is
        begin
            checks_v := checks_v + 1;
            assert condition report scenario severity failure;
        end procedure;
        procedure outputs(constant expected : std_logic) is
        begin
            check(pred_taken_id = expected, "accepted prediction mismatch");
            check(dyn_id_redirect = expected, "redirect mismatch");
            check(static_pred = '0' and static_redirect = '0', "static outputs must remain zero");
        end procedure;
        procedure reset_counter is
        begin
            wait until falling_edge(clk);
            rst <= '1'; ex2_update_en <= '0'; global_en <= '1';
            id_valid <= '1'; fetch_granted <= '1'; if_id_en <= '1';
            flush_id <= '0'; hw_draining <= '0'; id_opcode <= OP_JZ;
            wait for 1 ns;
            outputs('0');
            state_v := 1;
            rst <= '0';
            wait for 1 ns;
        end procedure;
        procedure train(constant outcome : std_logic) is
        begin
            wait until falling_edge(clk);
            ex2_update_en <= '1'; ex2_branch_taken <= outcome;
            wait for 1 ns;
            if state_v < 2 then outputs('0'); else outputs('1'); end if;
            wait until rising_edge(clk);
            if outcome = '0' then state_v := NEXT_STATE(state_v, 0);
            else state_v := NEXT_STATE(state_v, 1); end if;
            wait for 1 ns;
            if state_v < 2 then outputs('0'); else outputs('1'); end if;
            ex2_update_en <= '0';
        end procedure;
    begin
        wait for 1 ns;
        outputs('0');
        -- Exhaustively inspect every opcode and admission gate at all states.
        for initial_state in 0 to 3 loop
            reset_counter;
            case initial_state is
                when 0 => train('0');
                when 2 => train('1');
                when 3 => train('1'); train('1');
                when others => null;
            end case;
            for opcode_value in 0 to 63 loop
                for gate_value in 0 to 31 loop
                    id_opcode <= std_logic_vector(to_unsigned(opcode_value, 6));
                    gates_v := std_logic_vector(to_unsigned(gate_value, 5));
                    id_valid <= gates_v(4); fetch_granted <= gates_v(3);
                    if_id_en <= gates_v(2); flush_id <= gates_v(1);
                    hw_draining <= gates_v(0);
                    expected_v := '0';
                    -- Raw ISA codes independently classify only the five branches.
                    if gate_value = 28 then
                        if opcode_value = 35 or opcode_value = 39 then
                            expected_v := '1';
                        elsif opcode_value >= 32 and opcode_value <= 34 and initial_state >= 2 then
                            expected_v := '1';
                        end if;
                    end if;
                    wait for 1 ns;
                    outputs(expected_v);
                    if expected_v = '1' then
                        check(next_pc = x"300", "accepted Word-2 target reaches pc_mux");
                    else
                        check(next_pc = x"101", "blocked prediction leaves sequential PC");
                    end if;
                end loop;
            end loop;
        end loop;

        -- Every six-outcome history from reset, testing hysteresis/saturation.
        for history_index in 0 to 63 loop
            reset_counter;
            history_v := to_unsigned(history_index, 6);
            for outcome_index in 0 to 5 loop
                train(history_v(outcome_index));
            end loop;
        end loop;

        reset_counter;
        -- No update-enable: even taken outcomes cannot train the state.
        wait until falling_edge(clk);
        ex2_branch_taken <= '1';
        for cycle_index in 0 to 2 loop
            wait until rising_edge(clk); wait for 1 ns; outputs('0');
        end loop;
        -- HLT/global enable freezes counter even with valid EX2 training.
        wait until falling_edge(clk);
        global_en <= '0'; ex2_update_en <= '1';
        for cycle_index in 0 to 2 loop
            wait until rising_edge(clk); wait for 1 ns; outputs('0');
        end loop;
        wait until falling_edge(clk);
        ex2_update_en <= '0'; global_en <= '1';
        train('1'); -- exactly one enabled taken outcome changes 01 -> 10

        -- A younger ID flush/drain blocks redirect but does not kill EX2 training.
        wait until falling_edge(clk);
        flush_id <= '1'; hw_draining <= '1'; ex2_update_en <= '1';
        ex2_branch_taken <= '0'; id_opcode <= OP_NOP;
        wait until rising_edge(clk); wait for 1 ns; outputs('0');
        ex2_update_en <= '0';
        wait until falling_edge(clk);
        flush_id <= '0'; hw_draining <= '0'; id_opcode <= OP_JZ;
        wait for 1 ns; outputs('0'); -- state is now 01, not frozen at 10
        state_v := 1;
        train('1');
        -- ID opcode does not control the older branch's training eligibility.
        wait until falling_edge(clk);
        id_opcode <= OP_JMP; ex2_update_en <= '1'; ex2_branch_taken <= '0';
        wait until rising_edge(clk); wait for 1 ns; outputs('1');
        ex2_update_en <= '0'; id_opcode <= OP_JZ;
        wait for 1 ns; outputs('0');

        -- Higher-priority PC redirects must override accepted ID predictions.
        id_opcode <= OP_CALL;
        wait for 1 ns; outputs('1');
        ex2_redirect <= '1';
        wait for 1 ns; check(next_pc = x"200", "EX2 redirect overrides prediction");
        load_pc_mem_valid <= '1';
        wait for 1 ns; check(next_pc = x"300", "MEM PC load overrides EX2 redirect");
        ex2_redirect <= '0'; load_pc_mem_valid <= '0'; id_opcode <= OP_JZ;

        -- Reset wakes/reset state even while counter enable is frozen.
        state_v := 1;
        train('1');
        wait until falling_edge(clk);
        global_en <= '0'; rst <= '1'; ex2_update_en <= '1'; ex2_branch_taken <= '1';
        wait for 1 ns; outputs('0');
        check(next_pc = VEC_RESET, "reset dominates all PC choices");
        wait until rising_edge(clk); wait for 1 ns; outputs('0');
        wait until falling_edge(clk);
        rst <= '0'; ex2_update_en <= '0';
        wait until rising_edge(clk); wait for 1 ns; outputs('0');
        report "tb_dynamic_predictor: PASS (" & natural'image(checks_v) & " checks)" severity note;
        done <= true;
        wait;
    end process;
    timeout_proc : process
    begin
        wait until done for 100 us;
        assert done report "tb_dynamic_predictor: TIMEOUT" severity failure;
        wait;
    end process;
end architecture sim;
