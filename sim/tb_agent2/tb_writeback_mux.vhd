-- Focused Unit 09 contract checks. Full instruction retirement and HWINT
-- handling require integration with the RF, pipeline and HDU, not this TB.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.config_pkg.all;

entity tb_writeback_mux is
end entity tb_writeback_mux;

architecture sim of tb_writeback_mux is
    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal mem_wb_v, reg_write, mem_to_reg, is_hlt : std_logic := '0';
    signal read_data, alu_out : word_type := (others => '0');
    signal wb_data : word_type;
    signal wb_we, global_en : std_logic;
    signal done : boolean := false;
begin
    dut_inst : entity work.writeback_mux
        port map (
            clk => clk, rst => rst, mem_wb_v => mem_wb_v,
            reg_write => reg_write, mem_to_reg => mem_to_reg, is_hlt => is_hlt,
            read_data => read_data, alu_out => alu_out,
            wb_data => wb_data, wb_we => wb_we, global_en => global_en
        );
    clock_proc : process
    begin
        while not done loop
            wait for 5 ns;
            clk <= not clk;
        end loop;
        wait;
    end process clock_proc;
    stimulus_proc : process
        variable checks_v : natural := 0;
        variable bits_v : std_logic_vector(1 downto 0);
        variable pattern_v : word_type;
        procedure check(constant condition : boolean; constant scenario : string) is
        begin
            checks_v := checks_v + 1;
            assert condition report scenario severity failure;
        end procedure;
        procedure edge is
        begin
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;
    begin
        wait for 1 ns;
        check(global_en = '1', "reset starts CPU running");
        check(wb_we = '0', "invalid entry cannot write");
        wait until falling_edge(clk);
        rst <= '0';

        -- Distinct complementary words exercise both mux paths and every bit.
        -- Observations precede a clock edge: wb_data is combinational.
        for bit_index in 0 to DATA_W - 1 loop
            wait until falling_edge(clk);
            pattern_v := std_logic_vector(shift_left(to_unsigned(1, DATA_W), bit_index));
            read_data <= pattern_v; alu_out <= not pattern_v;
            mem_to_reg <= '0';
            wait for 1 ns;
            check(wb_data = not pattern_v, "ALU/IN data selection");
            mem_to_reg <= '1';
            wait for 1 ns;
            check(wb_data = pattern_v, "RAM load data selection");
        end loop;
        for combination in 0 to 3 loop
            wait until falling_edge(clk);
            bits_v := std_logic_vector(to_unsigned(combination, 2));
            mem_wb_v <= bits_v(1); reg_write <= bits_v(0);
            wait for 1 ns;
            if combination = 3 then
                check(wb_we = '1', "valid write enabled");
            else
                check(wb_we = '0', "invalid or non-writing entry suppressed");
            end if;
        end loop;

        -- A killed/speculative HLT must not stop execution, even when held.
        wait until falling_edge(clk);
        mem_wb_v <= '0'; is_hlt <= '1'; reg_write <= '0';
        edge;
        check(global_en = '1', "invalid HLT ignored");
        edge;
        check(global_en = '1', "held invalid HLT still ignored");
        wait until falling_edge(clk);
        mem_wb_v <= '1'; is_hlt <= '0'; reg_write <= '1';
        mem_to_reg <= '0'; alu_out <= x"00000005";
        wait for 1 ns;
        check(wb_we = '1' and wb_data = x"00000005", "older result available before HLT");
        edge;
        check(global_en = '1', "ordinary valid entry does not halt");

        wait until falling_edge(clk);
        is_hlt <= '1'; reg_write <= '0';
        wait for 1 ns;
        check(global_en = '1', "HLT cannot commit on falling edge/input change");
        edge;
        check(global_en = '0', "valid HLT commits on rising edge");
        check(wb_we = '0', "HLT entry does not request a register write");
        wait until falling_edge(clk);
        mem_wb_v <= '0'; is_hlt <= '0';
        edge;
        check(global_en = '0', "clearing HLT inputs cannot wake CPU");
        edge;
        check(global_en = '0', "halt is sticky over subsequent clocks");

        -- A short asynchronous reset pulse wakes CPU without a rising edge.
        wait until falling_edge(clk);
        rst <= '1';
        wait for 1 ns;
        check(global_en = '1', "async reset immediately releases HLT");
        rst <= '0';
        wait for 1 ns;
        check(global_en = '1', "short reset pulse remains effective");
        edge;
        check(global_en = '1', "running after reset release");

        wait until falling_edge(clk);
        mem_wb_v <= '1'; is_hlt <= '1'; rst <= '1';
        edge;
        check(global_en = '1', "reset overrides a simultaneous valid HLT");
        wait until falling_edge(clk);
        rst <= '0';
        edge;
        check(global_en = '0', "a later valid HLT can halt again");
        report "tb_writeback_mux: PASS (" & natural'image(checks_v) & " checks)" severity note;
        done <= true;
        wait;
    end process stimulus_proc;
    timeout_proc : process
    begin
        wait until done for 2 us;
        assert done report "tb_writeback_mux: TIMEOUT" severity failure;
        wait;
    end process timeout_proc;
end architecture sim;
