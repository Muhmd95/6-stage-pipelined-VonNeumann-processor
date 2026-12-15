-- Focused Unit 02 test. next_pc/data_req are controlled inputs here;
-- actual RAM, pc_mux, IF/ID and HDU integration are tested separately.
library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;

entity tb_pc_reg is
end entity tb_pc_reg;

architecture sim of tb_pc_reg is
    constant CLOCK_PERIOD : time := 10 ns;
    signal clk           : std_logic := '0';
    signal rst           : std_logic := '0';
    signal global_en     : std_logic := '0';
    signal next_pc       : addr_type := VEC_RESET;
    signal data_req      : std_logic := '0';
    signal pc_out        : addr_type;
    signal fetch_granted : std_logic;
    signal boot_st       : boot_st_type;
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

    pc_reg_inst : entity work.pc_reg
        port map (
            clk           => clk,
            rst           => rst,
            global_en     => global_en,
            next_pc       => next_pc,
            data_req      => data_req,
            pc_out        => pc_out,
            fetch_granted => fetch_granted,
            boot_st       => boot_st
        );

    stimulus_proc : process
        variable checks_v   : natural := 0;
        variable failures_v : natural := 0;

        procedure check_state(
            constant expected_pc    : in addr_type;
            constant expected_grant : in std_logic;
            constant expected_boot  : in boot_st_type;
            constant scenario       : in string
        ) is
        begin
            checks_v := checks_v + 3;
            if pc_out /= expected_pc then
                failures_v := failures_v + 1;
                report scenario & ": PC mismatch" severity error;
            end if;
            if fetch_granted /= expected_grant then
                failures_v := failures_v + 1;
                report scenario & ": fetch grant mismatch" severity error;
            end if;
            if boot_st /= expected_boot then
                failures_v := failures_v + 1;
                report scenario & ": boot state mismatch" severity error;
            end if;
        end procedure check_state;

        procedure sample_rising(
            constant expected_pc    : in addr_type;
            constant expected_grant : in std_logic;
            constant expected_boot  : in boot_st_type;
            constant scenario       : in string
        ) is
        begin
            wait until rising_edge(clk);
            wait for 1 ns; -- allow register and output-assignment delta cycles
            check_state(expected_pc, expected_grant, expected_boot, scenario);
        end procedure sample_rising;
    begin
        -- Reset asserted between edges with global_en already disabled.
        wait for 2 ns;
        rst <= '1';
        wait for 1 ns;
        check_state(VEC_RESET, '0', BOOT_ADDR, "initial async reset");
        rst <= '0';
        next_pc <= x"044";
        sample_rising(VEC_RESET, '0', BOOT_ADDR, "halt holds initial state");

        wait until falling_edge(clk);
        global_en <= '1';
        next_pc <= VEC_RESET;
        sample_rising(VEC_RESET, '0', BOOT_WAIT_Q, "boot vector request");

        wait until falling_edge(clk);
        global_en <= '0';
        next_pc <= x"064";
        data_req <= '1';
        sample_rising(VEC_RESET, '0', BOOT_WAIT_Q, "halt pauses boot wait");

        wait until falling_edge(clk);
        global_en <= '1';
        data_req <= '0';
        sample_rising(x"064", '1', BOOT_RUN, "entry fetch after boot vector");

        wait until falling_edge(clk);
        next_pc <= x"065";
        data_req <= '1';
        wait for 1 ns;
        check_state(x"064", '1', BOOT_RUN, "grant stays registered before edge");
        sample_rising(x"065", '0', BOOT_RUN, "data wins; PC still captures next_pc");

        wait until falling_edge(clk);
        data_req <= '0';
        sample_rising(x"065", '1', BOOT_RUN, "retry displaced fetch");

        wait until falling_edge(clk);
        sample_rising(x"065", '1', BOOT_RUN, "local hold supplied through next_pc");

        wait until falling_edge(clk);
        next_pc <= x"FFF";
        sample_rising(x"FFF", '1', BOOT_RUN, "highest legal address");

        wait until falling_edge(clk);
        next_pc <= x"123";
        data_req <= '1';
        sample_rising(x"123", '0', BOOT_RUN, "redirect value captured during data access");

        wait until falling_edge(clk);
        global_en <= '0';
        next_pc <= x"456";
        data_req <= '0';
        sample_rising(x"123", '0', BOOT_RUN, "halt retains zero grant");

        wait until falling_edge(clk);
        global_en <= '1';
        sample_rising(x"456", '1', BOOT_RUN, "resume captures inputs");

        wait until falling_edge(clk);
        global_en <= '0';
        next_pc <= x"789";
        data_req <= '1';
        sample_rising(x"456", '1', BOOT_RUN, "halt retains one grant");

        wait for 1 ns;
        rst <= '1';
        wait for 1 ns;
        check_state(VEC_RESET, '0', BOOT_ADDR, "async reset while halted before next edge");
        rst <= '0';
        sample_rising(VEC_RESET, '0', BOOT_ADDR, "reset release does not bypass halt");

        wait until falling_edge(clk);
        global_en <= '1';
        next_pc <= VEC_RESET;
        data_req <= '0';
        sample_rising(VEC_RESET, '0', BOOT_WAIT_Q, "boot restarts after halt reset");

        wait until falling_edge(clk);
        rst <= '1';
        next_pc <= x"A55";
        data_req <= '1';
        wait for 1 ns;
        check_state(VEC_RESET, '0', BOOT_ADDR, "reset during boot overrides inputs");
        sample_rising(VEC_RESET, '0', BOOT_ADDR, "held reset overrides clock update");

        wait until falling_edge(clk);
        rst <= '0';
        next_pc <= VEC_RESET;
        data_req <= '0';
        sample_rising(VEC_RESET, '0', BOOT_WAIT_Q, "second boot vector request");

        wait until falling_edge(clk);
        next_pc <= x"ABC";
        sample_rising(x"ABC", '1', BOOT_RUN, "second entry fetch");

        if failures_v /= 0 then
            assert false report "tb_pc_reg: FAIL " & natural'image(failures_v)
                & "/" & natural'image(checks_v) severity failure;
        else
            report "tb_pc_reg: PASS (" & natural'image(checks_v) & " checks)" severity note;
        end if;
        done <= true;
        wait;
    end process stimulus_proc;

    timeout_proc : process
    begin
        wait until done for 2 us;
        assert done report "tb_pc_reg: TIMEOUT" severity failure;
        wait;
    end process timeout_proc;
end architecture sim;
