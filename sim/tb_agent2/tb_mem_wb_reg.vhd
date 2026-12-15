library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;

entity tb_mem_wb_reg is
end entity tb_mem_wb_reg;

architecture sim of tb_mem_wb_reg is
    -- Packing is a test-only scoreboard; the DUT exposes named ports.
    constant FIELD_BITS : positive := 4 + REG_ID_W + 2 * DATA_W;
    subtype fields_type is std_logic_vector(FIELD_BITS - 1 downto 0);
    constant ZERO_FIELDS : fields_type := (others => '0');
    signal input_fields : fields_type := (others => '0');
    signal output_fields : fields_type;
    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal global_en : std_logic := '0';
    signal done : boolean := false;
begin
    dut_inst : entity work.mem_wb_reg
        port map (
            clk => clk, rst => rst, global_en => global_en,
            reg_write_in => input_fields(FIELD_BITS - 1),
            mem_to_reg_in => input_fields(FIELD_BITS - 2),
            is_hlt_in => input_fields(FIELD_BITS - 3),
            read_data_in => input_fields(REG_ID_W + 2 * DATA_W downto REG_ID_W + DATA_W + 1),
            alu_out_in => input_fields(REG_ID_W + DATA_W downto REG_ID_W + 1),
            rdst_in => input_fields(REG_ID_W downto 1), v_in => input_fields(0),
            reg_write_out => output_fields(FIELD_BITS - 1),
            mem_to_reg_out => output_fields(FIELD_BITS - 2),
            is_hlt_out => output_fields(FIELD_BITS - 3),
            read_data_out => output_fields(REG_ID_W + 2 * DATA_W downto REG_ID_W + DATA_W + 1),
            alu_out_out => output_fields(REG_ID_W + DATA_W downto REG_ID_W + 1),
            rdst_out => output_fields(REG_ID_W downto 1), v_out => output_fields(0)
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
        variable pattern_v : fields_type;
        procedure check(constant expected : fields_type; constant scenario : string) is
        begin
            checks_v := checks_v + 1;
            assert output_fields = expected report scenario severity failure;
        end procedure;
        procedure capture(constant value : fields_type) is
        begin
            wait until falling_edge(clk);
            input_fields <= value;
            wait until rising_edge(clk);
            wait for 1 ns;
            check(value, "enabled edge must capture all named fields");
        end procedure;
    begin
        wait for 1 ns;
        check(ZERO_FIELDS, "async reset clears all fields while disabled");
        wait until falling_edge(clk);
        rst <= '0'; global_en <= '1';
        capture((others => '1'));
        capture(ZERO_FIELDS);
        -- Walk every control/data/ID/valid bit, including v=0 entries and R0.
        for bit_index in fields_type'range loop
            pattern_v := (others => '0');
            pattern_v(bit_index) := '1';
            capture(pattern_v);
        end loop;
        for bit_index in fields_type'range loop
            pattern_v := (others => '1');
            pattern_v(bit_index) := '0';
            capture(pattern_v);
        end loop;
        -- Freeze a nonzero entry, then change inputs on both clock phases.
        capture((others => '1'));
        wait until falling_edge(clk);
        global_en <= '0'; input_fields <= (others => '0');
        wait for 1 ns;
        check((others => '1'), "falling edge must not update state");
        for cycle_index in 0 to 2 loop
            wait until rising_edge(clk);
            wait for 1 ns;
            check((others => '1'), "global disable holds all 71 bits");
        end loop;
        wait until falling_edge(clk);
        rst <= '1';
        wait for 1 ns;
        check(ZERO_FIELDS, "asynchronous reset overrides HLT before rising edge");
        wait until rising_edge(clk);
        wait for 1 ns;
        check(ZERO_FIELDS, "reset remains active with global enable low");
        wait until falling_edge(clk);
        rst <= '0'; input_fields <= (others => '1');
        wait until rising_edge(clk);
        wait for 1 ns;
        check(ZERO_FIELDS, "reset release does not bypass disabled hold");
        wait until falling_edge(clk);
        global_en <= '1';
        capture((others => '1'));
        -- An invalid entry replaces the valid entry; no implicit stall on v=0.
        pattern_v := (others => '1'); pattern_v(0) := '0';
        capture(pattern_v);
        wait until falling_edge(clk);
        rst <= '1';
        wait for 1 ns;
        check(ZERO_FIELDS, "async reset also clears enabled nonzero state");
        report "tb_mem_wb_reg: PASS (" & natural'image(checks_v) & " checks)" severity note;
        done <= true;
        wait;
    end process stimulus_proc;
    timeout_proc : process
    begin
        wait until done for 5 us;
        assert done report "tb_mem_wb_reg: TIMEOUT" severity failure;
        wait;
    end process timeout_proc;
end architecture sim;
