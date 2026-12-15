-- Focused register test; upstream grant/Cargo/drain qualification is supplied
-- as if_take_valid. It is not a whole-fetch or CPU integration test.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.config_pkg.all;

entity tb_if_id_reg is
end entity tb_if_id_reg;

architecture sim of tb_if_id_reg is
    constant CLOCK_PERIOD : time := 10 ns;
    constant ZERO_WORD    : word_type := (others => '0');
    constant ONES_WORD    : word_type := (others => '1');
    signal clk           : std_logic := '0';
    signal rst           : std_logic := '0';
    signal global_en     : std_logic := '0';
    signal if_id_en      : std_logic := '0';
    signal flush_id      : std_logic := '0';
    signal if_take_valid : std_logic := '0';
    signal instr_in      : word_type := ZERO_WORD;
    signal pc_in         : addr_type := VEC_RESET;
    signal instr_out     : word_type;
    signal pc_out        : addr_type;
    signal v_out         : std_logic;
    signal done          : boolean := false;
begin
    clock_proc : process
    begin
        while not done loop
            wait for CLOCK_PERIOD / 2;
            clk <= not clk;
        end loop;
        wait;
    end process clock_proc;

    if_id_reg_inst : entity work.if_id_reg
        port map (
            clk => clk, rst => rst, global_en => global_en,
            if_id_en => if_id_en, flush_id => flush_id,
            if_take_valid => if_take_valid, instr_in => instr_in,
            pc_in => pc_in, instr_out => instr_out,
            pc_out => pc_out, v_out => v_out
        );

    stimulus_proc : process
        variable checks_v   : natural := 0;
        variable failures_v : natural := 0;

        procedure check_state(
            constant expected_instr : in word_type;
            constant expected_pc    : in addr_type;
            constant expected_valid : in std_logic;
            constant scenario       : in string;
            constant check_pc       : in boolean := true
        ) is
        begin
            checks_v := checks_v + 2;
            if instr_out /= expected_instr then
                failures_v := failures_v + 1;
                report scenario & ": instruction mismatch" severity error;
            end if;
            if v_out /= expected_valid then
                failures_v := failures_v + 1;
                report scenario & ": valid mismatch" severity error;
            end if;
            if check_pc then
                checks_v := checks_v + 1;
                if pc_out /= expected_pc then
                    failures_v := failures_v + 1;
                    report scenario & ": PC mismatch" severity error;
                end if;
            end if;
        end procedure check_state;

        procedure sample_rising(
            constant expected_instr : in word_type;
            constant expected_pc    : in addr_type;
            constant expected_valid : in std_logic;
            constant scenario       : in string;
            constant check_pc       : in boolean := true
        ) is
        begin
            wait until rising_edge(clk);
            wait for 1 ns;
            check_state(expected_instr, expected_pc, expected_valid, scenario, check_pc);
        end procedure sample_rising;

        procedure drive_next(
            constant enable_global : in std_logic;
            constant enable_local  : in std_logic;
            constant flush_value   : in std_logic;
            constant take_value    : in std_logic;
            constant input_instr   : in word_type;
            constant input_pc      : in addr_type
        ) is
        begin
            wait until falling_edge(clk);
            global_en <= enable_global;
            if_id_en <= enable_local;
            flush_id <= flush_value;
            if_take_valid <= take_value;
            instr_in <= input_instr;
            pc_in <= input_pc;
        end procedure drive_next;
    begin
        wait for 2 ns;
        rst <= '1';
        wait for 1 ns;
        check_state(ZERO_WORD, VEC_RESET, '0', "async reset before first rising edge");
        rst <= '0';
        sample_rising(ZERO_WORD, VEC_RESET, '0', "global hold after reset release");

        drive_next('1', '1', '0', '1', x"12345678", x"064");
        wait for 1 ns;
        check_state(ZERO_WORD, VEC_RESET, '0', "no capture on falling edge or data change");
        sample_rising(x"12345678", x"064", '1', "capture instruction and matching PC");

        drive_next('1', '1', '0', '1', x"87654321", x"065");
        sample_rising(x"87654321", x"065", '1', "back-to-back valid capture");
        drive_next('1', '0', '0', '1', ONES_WORD, x"FFF");
        sample_rising(x"87654321", x"065", '1', "local hold preserves valid instruction");
        drive_next('1', '0', '0', '0', ZERO_WORD, VEC_RESET);
        sample_rising(x"87654321", x"065", '1', "local hold beats invalid input");

        drive_next('1', '0', '1', '1', ONES_WORD, x"ABC");
        wait for 1 ns;
        check_state(x"87654321", x"065", '1', "flush is synchronous");
        sample_rising(ZERO_WORD, VEC_RESET, '0', "flush overrides local hold and valid input", false);
        drive_next('1', '0', '0', '1', ONES_WORD, x"AAA");
        sample_rising(ZERO_WORD, VEC_RESET, '0', "hold keeps bubble invalid", false);

        drive_next('1', '1', '0', '1', ZERO_WORD, x"100");
        sample_rising(ZERO_WORD, x"100", '1', "zero-word NOP is valid, not a bubble");
        drive_next('1', '1', '0', '0', ONES_WORD, x"101");
        sample_rising(ZERO_WORD, VEC_RESET, '0', "no granted Word 1 inserts a bubble", false);
        drive_next('1', '1', '0', '0', x"DEADBEEF", x"102");
        sample_rising(ZERO_WORD, VEC_RESET, '0', "Cargo not admitted as a new instruction", false);

        drive_next('1', '1', '0', '1', x"AAAAAAAA", x"200");
        sample_rising(x"AAAAAAAA", x"200", '1', "capture after bubbles");
        drive_next('0', '1', '1', '1', x"55555555", x"201");
        sample_rising(x"AAAAAAAA", x"200", '1', "global freeze beats flush and capture");
        drive_next('0', '0', '0', '0', ONES_WORD, x"202");
        sample_rising(x"AAAAAAAA", x"200", '1', "all state held while halted");

        wait for 1 ns;
        rst <= '1';
        wait for 1 ns;
        check_state(ZERO_WORD, VEC_RESET, '0', "async reset clears valid payload while halted");
        rst <= '0';
        sample_rising(ZERO_WORD, VEC_RESET, '0', "reset release still respects global hold");

        drive_next('1', '1', '0', '1', ONES_WORD, x"FFF");
        sample_rising(ONES_WORD, x"FFF", '1', "capture all instruction bits and highest PC");
        drive_next('1', '1', '1', '1', x"13579BDF", x"300");
        sample_rising(ZERO_WORD, VEC_RESET, '0', "flush overrides enabled capture", false);

        -- Walk each instruction and address bit through a valid entry. This
        -- catches missing/truncated port wiring without assuming a packed bus.
        for bit_index in 0 to DATA_W - 1 loop
            drive_next('1', '1', '0', '1',
                std_logic_vector(shift_left(to_unsigned(1, DATA_W), bit_index)), x"321");
            sample_rising(std_logic_vector(shift_left(to_unsigned(1, DATA_W), bit_index)),
                x"321", '1', "instruction bit " & integer'image(bit_index));
        end loop;
        for bit_index in 0 to ADDR_W - 1 loop
            drive_next('1', '1', '0', '1', x"CAFE1234",
                std_logic_vector(shift_left(to_unsigned(1, ADDR_W), bit_index)));
            sample_rising(x"CAFE1234",
                std_logic_vector(shift_left(to_unsigned(1, ADDR_W), bit_index)),
                '1', "address bit " & integer'image(bit_index));
        end loop;

        drive_next('1', '1', '1', '1', ONES_WORD, x"FFF");
        rst <= '1';
        wait for 1 ns;
        check_state(ZERO_WORD, VEC_RESET, '0', "reset clears PC even with simultaneous flush");
        sample_rising(ZERO_WORD, VEC_RESET, '0', "held reset beats all controls");
        rst <= '0';

        if failures_v /= 0 then
            assert false report "tb_if_id_reg: FAIL " & natural'image(failures_v)
                & "/" & natural'image(checks_v) severity failure;
        else
            report "tb_if_id_reg: PASS (" & natural'image(checks_v) & " checks)" severity note;
        end if;
        done <= true;
        wait;
    end process stimulus_proc;

    timeout_proc : process
    begin
        wait until done for 2 us;
        assert done report "tb_if_id_reg: TIMEOUT" severity failure;
        wait;
    end process timeout_proc;
end architecture sim;
