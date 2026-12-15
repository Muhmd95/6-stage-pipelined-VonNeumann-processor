--=============================================================================
-- File    : sim/tb_agent1/tb_id_ex1_reg.vhd
-- Owner   : Member 1 (Unit 03). Self-checking testbench for id_ex1_reg.vhd
-- Standard: VHDL-93 (ModelSim -93 / GHDL)
--
-- Instantiates BOTH static (DYNAMIC_PREDICT=false) and dynamic
-- (DYNAMIC_PREDICT=true) configurations and verifies:
--   1. Async active-high reset clears all outputs immediately (no clock edge).
--   2. Full 149-bit (static) and 150-bit (dynamic) capture on rising_edge(clk).
--   3. Static build hardwires pred_taken_out = '0' even with pred_taken_in = '1'.
--   4. HW INT uop 1 PC capture (pc_in = pc_reg instead of stale if_id_pc).
--   5. bubble_e1 = '1' and flush_e1 = '1' clear v and all control outputs.
--   6. global_en = '0' (HLT freeze) blocks captures, bubbles, and flushes.
--   7. Async rst = '1' overrides global_en = '0' immediately (HLT wake).
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;
use work.isa_pkg.all;

entity tb_id_ex1_reg is
end entity tb_id_ex1_reg;

architecture sim of tb_id_ex1_reg is

    constant CLK_PERIOD : time := 20 ns;

    signal clk               : std_logic := '0';
    signal rst               : std_logic := '0';
    signal global_en         : std_logic := '1';
    signal flush_e1          : std_logic := '0';
    signal bubble_e1         : std_logic := '0';

    -- Shared inputs
    signal reg_write_in      : std_logic := '0';
    signal mem_to_reg_in     : std_logic := '0';
    signal mem_read_in       : std_logic := '0';
    signal mem_write_in      : std_logic := '0';
    signal out_en_in         : std_logic := '0';
    signal load_pc_mem_in    : std_logic := '0';
    signal is_ret_in         : std_logic := '0';
    signal is_rti_in         : std_logic := '0';
    signal jump_sel_in       : jump_sel_type := (others => '0');
    signal br_c_in           : std_logic := '0';
    signal mem_addr_sel_in   : maddr_sel_type := (others => '0');
    signal mem_data_sel_in   : mdata_sel_type := (others => '0');
    signal st_op_in          : std_logic := '0';
    signal push_call_int_in  : std_logic := '0';
    signal is_call_in        : std_logic := '0';
    signal alu_op_in         : alu_op_type := (others => '0');
    signal ccr_en_in         : ccr_en_type := (others => '0');
    signal in_en_in          : std_logic := '0';
    signal alu_src_b_in      : std_logic := '0';
    signal swap_phase_in     : std_logic := '0';
    signal is_swap_in        : std_logic := '0';
    signal is_hlt_in         : std_logic := '0';
    signal pc_in             : addr_type := (others => '0');
    signal r1_in             : word_type := (others => '0');
    signal r2_in             : word_type := (others => '0');
    signal imm_in            : word_type := (others => '0');
    signal rsrc1_in          : reg_id_type := (others => '0');
    signal rsrc2_in          : reg_id_type := (others => '0');
    signal rdst_in           : reg_id_type := (others => '0');
    signal int_op_in         : int_op_type := (others => '0');
    signal v_in              : std_logic := '0';
    signal pred_taken_in     : std_logic := '0';

    -- Static DUT outputs
    signal s_reg_write_out     : std_logic;
    signal s_mem_to_reg_out    : std_logic;
    signal s_mem_read_out      : std_logic;
    signal s_mem_write_out     : std_logic;
    signal s_out_en_out        : std_logic;
    signal s_load_pc_mem_out   : std_logic;
    signal s_is_ret_out        : std_logic;
    signal s_is_rti_out        : std_logic;
    signal s_jump_sel_out      : jump_sel_type;
    signal s_br_c_out          : std_logic;
    signal s_mem_addr_sel_out  : maddr_sel_type;
    signal s_mem_data_sel_out  : mdata_sel_type;
    signal s_st_op_out         : std_logic;
    signal s_push_call_int_out : std_logic;
    signal s_is_call_out       : std_logic;
    signal s_alu_op_out        : alu_op_type;
    signal s_ccr_en_out        : ccr_en_type;
    signal s_in_en_out         : std_logic;
    signal s_alu_src_b_out     : std_logic;
    signal s_swap_phase_out    : std_logic;
    signal s_is_swap_out       : std_logic;
    signal s_is_hlt_out        : std_logic;
    signal s_pc_out            : addr_type;
    signal s_r1_out            : word_type;
    signal s_r2_out            : word_type;
    signal s_imm_out           : word_type;
    signal s_rsrc1_out         : reg_id_type;
    signal s_rsrc2_out         : reg_id_type;
    signal s_rdst_out          : reg_id_type;
    signal s_int_op_out        : int_op_type;
    signal s_v_out             : std_logic;
    signal s_pred_taken_out    : std_logic;

    -- Dynamic DUT outputs (pred_taken + v checked alongside static)
    signal d_v_out             : std_logic;
    signal d_pred_taken_out    : std_logic;

    signal sim_done            : boolean := false;

begin

    dut_static_inst : entity work.id_ex1_reg
        generic map (
            DYNAMIC_PREDICT => false
        )
        port map (
            clk               => clk,
            rst               => rst,
            global_en         => global_en,
            flush_e1          => flush_e1,
            bubble_e1         => bubble_e1,
            reg_write_in      => reg_write_in,
            mem_to_reg_in     => mem_to_reg_in,
            reg_write_out     => s_reg_write_out,
            mem_to_reg_out    => s_mem_to_reg_out,
            mem_read_in       => mem_read_in,
            mem_write_in      => mem_write_in,
            out_en_in         => out_en_in,
            load_pc_mem_in    => load_pc_mem_in,
            is_ret_in         => is_ret_in,
            is_rti_in         => is_rti_in,
            mem_read_out      => s_mem_read_out,
            mem_write_out     => s_mem_write_out,
            out_en_out        => s_out_en_out,
            load_pc_mem_out   => s_load_pc_mem_out,
            is_ret_out        => s_is_ret_out,
            is_rti_out        => s_is_rti_out,
            jump_sel_in       => jump_sel_in,
            br_c_in           => br_c_in,
            mem_addr_sel_in   => mem_addr_sel_in,
            mem_data_sel_in   => mem_data_sel_in,
            st_op_in          => st_op_in,
            push_call_int_in  => push_call_int_in,
            is_call_in        => is_call_in,
            jump_sel_out      => s_jump_sel_out,
            br_c_out          => s_br_c_out,
            mem_addr_sel_out  => s_mem_addr_sel_out,
            mem_data_sel_out  => s_mem_data_sel_out,
            st_op_out         => s_st_op_out,
            push_call_int_out => s_push_call_int_out,
            is_call_out       => s_is_call_out,
            alu_op_in         => alu_op_in,
            ccr_en_in         => ccr_en_in,
            in_en_in          => in_en_in,
            alu_src_b_in      => alu_src_b_in,
            swap_phase_in     => swap_phase_in,
            is_swap_in        => is_swap_in,
            alu_op_out        => s_alu_op_out,
            ccr_en_out        => s_ccr_en_out,
            in_en_out         => s_in_en_out,
            alu_src_b_out     => s_alu_src_b_out,
            swap_phase_out    => s_swap_phase_out,
            is_swap_out       => s_is_swap_out,
            is_hlt_in         => is_hlt_in,
            pc_in             => pc_in,
            r1_in             => r1_in,
            r2_in             => r2_in,
            imm_in            => imm_in,
            rsrc1_in          => rsrc1_in,
            rsrc2_in          => rsrc2_in,
            rdst_in           => rdst_in,
            int_op_in         => int_op_in,
            v_in              => v_in,
            is_hlt_out        => s_is_hlt_out,
            pc_out            => s_pc_out,
            r1_out            => s_r1_out,
            r2_out            => s_r2_out,
            imm_out           => s_imm_out,
            rsrc1_out         => s_rsrc1_out,
            rsrc2_out         => s_rsrc2_out,
            rdst_out          => s_rdst_out,
            int_op_out        => s_int_op_out,
            v_out             => s_v_out,
            pred_taken_in     => pred_taken_in,
            pred_taken_out    => s_pred_taken_out
        );

    dut_dyn_inst : entity work.id_ex1_reg
        generic map (
            DYNAMIC_PREDICT => true
        )
        port map (
            clk               => clk,
            rst               => rst,
            global_en         => global_en,
            flush_e1          => flush_e1,
            bubble_e1         => bubble_e1,
            reg_write_in      => reg_write_in,
            mem_to_reg_in     => mem_to_reg_in,
            reg_write_out     => open,
            mem_to_reg_out    => open,
            mem_read_in       => mem_read_in,
            mem_write_in      => mem_write_in,
            out_en_in         => out_en_in,
            load_pc_mem_in    => load_pc_mem_in,
            is_ret_in         => is_ret_in,
            is_rti_in         => is_rti_in,
            mem_read_out      => open,
            mem_write_out     => open,
            out_en_out        => open,
            load_pc_mem_out   => open,
            is_ret_out        => open,
            is_rti_out        => open,
            jump_sel_in       => jump_sel_in,
            br_c_in           => br_c_in,
            mem_addr_sel_in   => mem_addr_sel_in,
            mem_data_sel_in   => mem_data_sel_in,
            st_op_in          => st_op_in,
            push_call_int_in  => push_call_int_in,
            is_call_in        => is_call_in,
            jump_sel_out      => open,
            br_c_out          => open,
            mem_addr_sel_out  => open,
            mem_data_sel_out  => open,
            st_op_out         => open,
            push_call_int_out => open,
            is_call_out       => open,
            alu_op_in         => alu_op_in,
            ccr_en_in         => ccr_en_in,
            in_en_in          => in_en_in,
            alu_src_b_in      => alu_src_b_in,
            swap_phase_in     => swap_phase_in,
            is_swap_in        => is_swap_in,
            alu_op_out        => open,
            ccr_en_out        => open,
            in_en_out         => open,
            alu_src_b_out     => open,
            swap_phase_out    => open,
            is_swap_out       => open,
            is_hlt_in         => is_hlt_in,
            pc_in             => pc_in,
            r1_in             => r1_in,
            r2_in             => r2_in,
            imm_in            => imm_in,
            rsrc1_in          => rsrc1_in,
            rsrc2_in          => rsrc2_in,
            rdst_in           => rdst_in,
            int_op_in         => int_op_in,
            v_in              => v_in,
            is_hlt_out        => open,
            pc_out            => open,
            r1_out            => open,
            r2_out            => open,
            imm_out           => open,
            rsrc1_out         => open,
            rsrc2_out         => open,
            rdst_out          => open,
            int_op_out        => open,
            v_out             => d_v_out,
            pred_taken_in     => pred_taken_in,
            pred_taken_out    => d_pred_taken_out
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

        procedure expect_bool(cond_v : in boolean; label_v : in string) is
        begin
            checks_v := checks_v + 1;
            if not cond_v then
                errors_v := errors_v + 1;
                report "FAIL [" & label_v & "]" severity error;
            end if;
        end procedure expect_bool;

        procedure check_all_controls_zero(label_v : in string) is
        begin
            expect_bool(
                s_reg_write_out = '0' and s_mem_to_reg_out = '0' and
                s_mem_read_out = '0' and s_mem_write_out = '0' and
                s_out_en_out = '0' and s_load_pc_mem_out = '0' and
                s_is_ret_out = '0' and s_is_rti_out = '0' and
                s_jump_sel_out = "00" and s_br_c_out = '0' and
                s_mem_addr_sel_out = "00" and s_mem_data_sel_out = "00" and
                s_st_op_out = '0' and s_push_call_int_out = '0' and
                s_is_call_out = '0' and s_alu_op_out = "0000" and
                s_ccr_en_out = "00" and s_in_en_out = '0' and
                s_alu_src_b_out = '0' and s_swap_phase_out = '0' and
                s_is_swap_out = '0' and s_is_hlt_out = '0' and
                s_int_op_out = "00" and s_v_out = '0' and
                s_pred_taken_out = '0' and d_v_out = '0' and
                d_pred_taken_out = '0',
                label_v
            );
        end procedure check_all_controls_zero;

        procedure drive_full_pattern is
        begin
            reg_write_in     <= '1';
            mem_to_reg_in    <= '1';
            mem_read_in      <= '1';
            mem_write_in     <= '1';
            out_en_in        <= '1';
            load_pc_mem_in   <= '1';
            is_ret_in        <= '1';
            is_rti_in        <= '1';
            jump_sel_in      <= "10";
            br_c_in          <= '1';
            mem_addr_sel_in  <= "01";
            mem_data_sel_in  <= "10";
            st_op_in         <= '1';
            push_call_int_in <= '1';
            is_call_in       <= '1';
            alu_op_in        <= ALU_PASS_A;
            ccr_en_in        <= CCR_ZNC;
            in_en_in         <= '1';
            alu_src_b_in     <= '1';
            swap_phase_in    <= '1';
            is_swap_in       <= '1';
            is_hlt_in        <= '1';
            pc_in            <= x"3A5";
            r1_in            <= x"11223344";
            r2_in            <= x"55667788";
            imm_in           <= x"99AABBCC";
            rsrc1_in         <= "011";
            rsrc2_in         <= "101";
            rdst_in          <= "111";
            int_op_in        <= INT_SW1;
            v_in             <= '1';
            pred_taken_in    <= '1';
        end procedure drive_full_pattern;

    begin
        -- 1. Async reset at startup (no clock edge)
        rst <= '1';
        wait for 2 ns;
        check_all_controls_zero("init_async_rst_ctrls");
        expect_bool(
            s_pc_out = x"000" and s_r1_out = x"00000000" and
            s_r2_out = x"00000000" and s_imm_out = x"00000000" and
            s_rsrc1_out = "000" and s_rsrc2_out = "000" and s_rdst_out = "000",
            "init_async_rst_data"
        );
        rst <= '0';

        -- 2. Full 149-bit (static) / 150-bit (dynamic) capture
        drive_full_pattern;
        wait until rising_edge(clk);
        wait for 1 ns;
        expect_bool(s_reg_write_out = '1' and s_mem_to_reg_out = '1', "cap_wb");
        expect_bool(
            s_mem_read_out = '1' and s_mem_write_out = '1' and
            s_out_en_out = '1' and s_load_pc_mem_out = '1' and
            s_is_ret_out = '1' and s_is_rti_out = '1',
            "cap_mem"
        );
        expect_bool(
            s_jump_sel_out = "10" and s_br_c_out = '1' and
            s_mem_addr_sel_out = "01" and s_mem_data_sel_out = "10" and
            s_st_op_out = '1' and s_push_call_int_out = '1' and
            s_is_call_out = '1',
            "cap_ex2"
        );
        expect_bool(
            s_alu_op_out = ALU_PASS_A and s_ccr_en_out = CCR_ZNC and
            s_in_en_out = '1' and s_alu_src_b_out = '1' and
            s_swap_phase_out = '1' and s_is_swap_out = '1',
            "cap_ex1"
        );
        expect_bool(
            s_is_hlt_out = '1' and s_pc_out = x"3A5" and
            s_r1_out = x"11223344" and s_r2_out = x"55667788" and
            s_imm_out = x"99AABBCC" and s_rsrc1_out = "011" and
            s_rsrc2_out = "101" and s_rdst_out = "111" and
            s_int_op_out = INT_SW1 and s_v_out = '1',
            "cap_payload"
        );
        -- Static build hardwires pred_taken_out='0', dynamic latches '1'
        expect_bool(s_pred_taken_out = '0', "static_pred_zero");
        expect_bool(d_pred_taken_out = '1' and d_v_out = '1', "dyn_pred_one");

        -- 3. bubble_e1 = '1' clears v and all control outputs
        bubble_e1 <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        check_all_controls_zero("bubble_e1_clears_ctrls");
        bubble_e1 <= '0';

        -- 4. HW INT uop 1 PC capture (latches pc_reg instead of stale if_id_pc)
        reg_write_in     <= '0';
        mem_to_reg_in    <= '0';
        mem_read_in      <= '0';
        mem_write_in     <= '1';
        out_en_in        <= '0';
        load_pc_mem_in   <= '0';
        is_ret_in        <= '0';
        is_rti_in        <= '0';
        br_c_in          <= '0';
        mem_addr_sel_in  <= MADDR_SP;
        mem_data_sel_in  <= MDATA_INT;
        st_op_in         <= '1';
        push_call_int_in <= '1';
        is_call_in       <= '0';
        is_hlt_in        <= '0';
        int_op_in        <= INT_HW;
        pc_in            <= x"123"; -- pc_reg.pc_out selected by top-level mux
        v_in             <= '1';
        pred_taken_in    <= '0';
        wait until rising_edge(clk);
        wait for 1 ns;
        expect_bool(
            s_v_out = '1' and s_pc_out = x"123" and s_int_op_out = INT_HW and
            s_mem_write_out = '1' and s_mem_addr_sel_out = MADDR_SP and
            s_mem_data_sel_out = MDATA_INT and s_st_op_out = '1' and
            s_push_call_int_out = '1',
            "hw_int_uop1_pc_capture"
        );

        -- 5. flush_e1 = '1' clears v and all control outputs
        drive_full_pattern;
        wait until rising_edge(clk);
        wait for 1 ns;
        expect_bool(s_v_out = '1' and d_pred_taken_out = '1', "pre_flush_loaded");

        flush_e1 <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        check_all_controls_zero("flush_e1_clears_ctrls");
        flush_e1 <= '0';

        -- 6. global_en = '0' (HLT freeze) blocks captures, bubbles, and flushes
        drive_full_pattern;
        wait until rising_edge(clk);
        wait for 1 ns;
        global_en <= '0';
        flush_e1  <= '1';
        bubble_e1 <= '1';
        pc_in     <= x"FFF";
        v_in      <= '0';
        wait until rising_edge(clk);
        wait for 1 ns;
        expect_bool(
            s_v_out = '1' and s_pc_out = x"3A5" and s_reg_write_out = '1' and
            d_pred_taken_out = '1',
            "hlt_freeze_holds_state"
        );

        -- 7. Async reset overrides global_en = '0' immediately (no clock edge)
        rst <= '1';
        wait for 2 ns;
        check_all_controls_zero("async_rst_wakes_hlt_ctrls");
        expect_bool(s_pc_out = x"000" and s_r1_out = x"00000000", "async_rst_wakes_hlt_data");
        rst <= '0';

        if errors_v = 0 then
            report "PASS: tb_id_ex1_reg (" & integer'image(checks_v) & " checks, 0 errors)" severity note;
        else
            report "FAIL: tb_id_ex1_reg (" & integer'image(errors_v) & " / " & integer'image(checks_v) & " failed)" severity failure;
        end if;

        sim_done <= true;
        wait;
    end process stim_proc;

end architecture sim;
