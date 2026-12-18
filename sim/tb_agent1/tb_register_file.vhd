--=============================================================================
-- File    : sim/tb_agent1/tb_register_file.vhd
-- Owner   : Member 1 (Unit 03). Self-checking testbench for register_file.vhd
-- Standard: VHDL-93 (ModelSim -93 / GHDL)
--
-- Verifies:
--   1. Async active-high reset clears R0..R7 immediately (no clock edge).
--   2. All 8 registers R0..R7 are normal GP read/write (R0 is NOT hardwired 0).
--   3. Falling-edge write timing: NOT updated on rising_edge, updated on
--      falling_edge, and visible combinationally before next rising_edge.
--   4. wb_we = '0' write protection and global_en = '0' (HLT) freeze.
--   5. Dual combinational read ports (distinct and identical addresses).
--   6. Async reset overrides global_en = '0' (HLT wake).
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.config_pkg.all;

entity tb_register_file is
end entity tb_register_file;

architecture sim of tb_register_file is

    constant CLK_PERIOD : time := 20 ns;

    signal clk        : std_logic := '0';
    signal rst        : std_logic := '0';
    signal global_en  : std_logic := '1';
    signal rsrc1_addr : reg_id_type := (others => '0');
    signal rsrc2_addr : reg_id_type := (others => '0');
    signal wb_we      : std_logic := '0';
    signal wb_addr    : reg_id_type := (others => '0');
    signal wb_data    : word_type := (others => '0');
    signal r1_data    : word_type;
    signal r2_data    : word_type;
    signal r0_dbg     : word_type;
    signal r1_dbg     : word_type;
    signal r2_dbg     : word_type;
    signal r3_dbg     : word_type;
    signal r4_dbg     : word_type;
    signal r5_dbg     : word_type;
    signal r6_dbg     : word_type;
    signal r7_dbg     : word_type;

    signal sim_done   : boolean := false;

begin

    dut_inst : entity work.register_file
        port map (
            clk        => clk,
            rst        => rst,
            global_en  => global_en,
            rsrc1_addr => rsrc1_addr,
            rsrc2_addr => rsrc2_addr,
            wb_we      => wb_we,
            wb_addr    => wb_addr,
            wb_data    => wb_data,
            r1_data    => r1_data,
            r2_data    => r2_data,
            r0_dbg     => r0_dbg,
            r1_dbg     => r1_dbg,
            r2_dbg     => r2_dbg,
            r3_dbg     => r3_dbg,
            r4_dbg     => r4_dbg,
            r5_dbg     => r5_dbg,
            r6_dbg     => r6_dbg,
            r7_dbg     => r7_dbg
        );

    clk_proc : process
    begin
        while not sim_done loop
            clk <= '0';
            wait for CLK_PERIOD / 2;
            clk <= '1';
            wait for CLK_PERIOD / 2;
        end loop;
        wait;
    end process clk_proc;

    stim_proc : process
        variable checks_v : integer := 0;
        variable errors_v : integer := 0;

        procedure check_word(
            actual_v   : in word_type;
            expected_v : in word_type;
            label_v    : in string
        ) is
        begin
            checks_v := checks_v + 1;
            if actual_v /= expected_v then
                errors_v := errors_v + 1;
                report "FAIL [" & label_v & "]" severity error;
            end if;
        end procedure check_word;

        constant ZERO_W : word_type := x"00000000";
        type pat_array_type is array (0 to 7) of word_type;
        constant PATTERNS : pat_array_type := (
            0 => x"1010A000", -- R0 MUST be normal R/W (non-zero!)
            1 => x"1111B111",
            2 => x"2222C222",
            3 => x"3333D333",
            4 => x"4444E444",
            5 => x"5555F555",
            6 => x"66660666",
            7 => x"77771777"
        );
    begin
        -- 1. Async reset at startup (no clock edge needed)
        rst       <= '1';
        global_en <= '1';
        wb_we     <= '0';
        wait for 2 ns;
        check_word(r0_dbg, ZERO_W, "init_rst_r0");
        check_word(r1_dbg, ZERO_W, "init_rst_r1");
        check_word(r2_dbg, ZERO_W, "init_rst_r2");
        check_word(r3_dbg, ZERO_W, "init_rst_r3");
        check_word(r4_dbg, ZERO_W, "init_rst_r4");
        check_word(r5_dbg, ZERO_W, "init_rst_r5");
        check_word(r6_dbg, ZERO_W, "init_rst_r6");
        check_word(r7_dbg, ZERO_W, "init_rst_r7");
        rst <= '0';

        -- 2. Write all 8 registers R0..R7 (verifying falling-edge write & R0 R/W)
        for i in 0 to 7 loop
            wait until rising_edge(clk);
            wait for 1 ns;
            wb_we      <= '1';
            wb_addr    <= std_logic_vector(to_unsigned(i, REG_ID_W));
            wb_data    <= PATTERNS(i);
            rsrc1_addr <= std_logic_vector(to_unsigned(i, REG_ID_W));
            wait for 1 ns;
            -- First half of cycle (before falling_edge): must still read old 0
            check_word(r1_data, ZERO_W, "pre_fall_old_r" & integer'image(i));

            wait until falling_edge(clk);
            wait for 1 ns;
            -- Second half of cycle (after falling_edge): must read new value
            check_word(r1_data, PATTERNS(i), "post_fall_new_r" & integer'image(i));
        end loop;

        wb_we <= '0';

        -- Verify all 8 debug outputs hold their distinct values
        check_word(r0_dbg, PATTERNS(0), "dbg_r0_non_zero");
        check_word(r1_dbg, PATTERNS(1), "dbg_r1");
        check_word(r2_dbg, PATTERNS(2), "dbg_r2");
        check_word(r3_dbg, PATTERNS(3), "dbg_r3");
        check_word(r4_dbg, PATTERNS(4), "dbg_r4");
        check_word(r5_dbg, PATTERNS(5), "dbg_r5");
        check_word(r6_dbg, PATTERNS(6), "dbg_r6");
        check_word(r7_dbg, PATTERNS(7), "dbg_r7");

        -- Check the actual read paths independently of the debug outputs.
        -- R7 is the most recent write; R0..R6 must come from storage.
        for i in 0 to 7 loop
            rsrc1_addr <= std_logic_vector(to_unsigned(i, REG_ID_W));
            rsrc2_addr <= std_logic_vector(to_unsigned(7 - i, REG_ID_W));
            wait for 1 ns;
            check_word(r1_data, PATTERNS(i), "stored_a_r" & integer'image(i));
            check_word(r2_data, PATTERNS(7 - i), "stored_b_r" & integer'image(7 - i));
        end loop;

        -- 3. Dual combinational reads (distinct and identical addresses, no clk)
        rsrc1_addr <= "000"; -- R0
        rsrc2_addr <= "111"; -- R7
        wait for 1 ns;
        check_word(r1_data, PATTERNS(0), "dual_read_r0");
        check_word(r2_data, PATTERNS(7), "dual_read_r7");

        rsrc1_addr <= "101"; -- R5
        rsrc2_addr <= "101"; -- R5
        wait for 1 ns;
        check_word(r1_data, PATTERNS(5), "same_port_r5_a");
        check_word(r2_data, PATTERNS(5), "same_port_r5_b");

        -- 4. wb_we = '0' must NOT overwrite existing register
        wait until rising_edge(clk);
        wait for 1 ns;
        wb_we   <= '0';
        wb_addr <= "011"; -- R3
        wb_data <= x"DEADBEEF";
        rsrc1_addr <= "011";
        wait until falling_edge(clk);
        wait for 1 ns;
        check_word(r3_dbg, PATTERNS(3), "we_disabled_holds_r3");
        check_word(r1_data, PATTERNS(3), "we_disabled_read_r3");

        -- 5. global_en = '0' (HLT freeze) must block writes even with wb_we = '1'
        wait until rising_edge(clk);
        wait for 1 ns;
        global_en <= '0';
        wb_we     <= '1';
        wb_addr   <= "000"; -- R0
        wb_data   <= x"BAD00000";
        rsrc2_addr <= "000";
        wait until falling_edge(clk);
        wait for 1 ns;
        check_word(r0_dbg, PATTERNS(0), "hlt_freeze_blocks_r0_write");
        check_word(r2_data, PATTERNS(0), "hlt_freeze_read_r0");

        -- 6. Same-cycle overwrite (WB->ID) on R3 when global_en = '1'
        wait until rising_edge(clk);
        wait for 1 ns;
        global_en  <= '1';
        wb_we      <= '1';
        wb_addr    <= "011";
        wb_data    <= x"CAFEBABE";
        rsrc1_addr <= "011";
        rsrc2_addr <= "011";
        wait for 1 ns;
        check_word(r1_data, PATTERNS(3), "overwrite_pre_fall_r1");
        check_word(r2_data, PATTERNS(3), "overwrite_pre_fall_r2");
        wait until falling_edge(clk);
        wait for 1 ns;
        check_word(r1_data, x"CAFEBABE", "overwrite_post_fall_r1");
        check_word(r2_data, x"CAFEBABE", "overwrite_post_fall_r2");

        -- Change WB without committing, then write another register. Both
        -- ports must keep reading the overwrite after the bypass moves on.
        wb_addr <= "100";
        wb_data <= x"DEADBEEF";
        wait for 1 ns;
        check_word(r1_data, x"CAFEBABE", "committed_not_live_wb");
        wait until falling_edge(clk);
        wait for 1 ns;
        check_word(r1_data, x"CAFEBABE", "overwrite_stored_a");
        check_word(r2_data, x"CAFEBABE", "overwrite_stored_b");

        -- 7. Async reset overrides global_en = '0' (HLT wake) without clock edge
        wait until rising_edge(clk);
        wait for 1 ns;
        global_en <= '0';
        wb_we     <= '0';
        rst       <= '1';
        wait for 2 ns;
        check_word(r0_dbg, ZERO_W, "async_rst_hlt_r0");
        check_word(r1_dbg, ZERO_W, "async_rst_hlt_r1");
        check_word(r2_dbg, ZERO_W, "async_rst_hlt_r2");
        check_word(r3_dbg, ZERO_W, "async_rst_hlt_r3");
        check_word(r4_dbg, ZERO_W, "async_rst_hlt_r4");
        check_word(r5_dbg, ZERO_W, "async_rst_hlt_r5");
        check_word(r6_dbg, ZERO_W, "async_rst_hlt_r6");
        check_word(r7_dbg, ZERO_W, "async_rst_hlt_r7");
        check_word(r1_data, ZERO_W, "async_rst_read_a");
        check_word(r2_data, ZERO_W, "async_rst_read_b");
        rst <= '0';

        -- Release reset between edges. Refilling one word must never expose
        -- the old contents of another word through either read port.
        global_en <= '1';
        wb_we <= '1';
        wb_addr <= "000";
        wb_data <= x"FEDCBA98";
        rsrc1_addr <= "000";
        wait for 1 ns;
        check_word(r1_data, ZERO_W, "reset_release_before_write");
        check_word(r2_data, ZERO_W, "reset_release_old_r3");
        wait until falling_edge(clk);
        wb_we <= '0';
        wait for 1 ns;
        check_word(r0_dbg, x"FEDCBA98", "refilled_debug_r0");
        for i in 1 to 7 loop
            rsrc2_addr <= std_logic_vector(to_unsigned(i, REG_ID_W));
            wait for 1 ns;
            check_word(r1_data, x"FEDCBA98", "refilled_r0_a");
            check_word(r2_data, ZERO_W, "stale_b_r" & integer'image(i));
            rsrc1_addr <= rsrc2_addr;
            rsrc2_addr <= "000";
            wait for 1 ns;
            check_word(r1_data, ZERO_W, "stale_a_r" & integer'image(i));
            check_word(r2_data, x"FEDCBA98", "refilled_r0_b");
            rsrc1_addr <= "000";
        end loop;

        if errors_v = 0 then
            report "PASS: tb_register_file (" & integer'image(checks_v) & " checks, 0 errors)" severity note;
        else
            report "FAIL: tb_register_file (" & integer'image(errors_v) & " / " & integer'image(checks_v) & " failed)" severity failure;
        end if;

        sim_done <= true;
        wait;
    end process stim_proc;

end architecture sim;
