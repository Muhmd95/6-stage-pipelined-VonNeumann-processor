-- IF/ID with the real arbiter and HDU. Only LDM needs Cargo in boot.hex.
library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;
use work.isa_pkg.all;

entity tb_if_id is
    generic (DYNAMIC_PREDICT : boolean := DYNAMIC_PREDICT_DEFAULT);
end entity;

architecture sim of tb_if_id is
    signal clk, irq, collision : std_logic := '0';
    signal rst : std_logic := '1';
    signal pc, next_pc, id_pc : addr_type;
    signal q, instr, cargo : word_type;
    signal boot : boot_st_type;
    signal grant, request, pc_en, id_en, flush, bubble, drain : std_logic;
    signal take, valid, two_words, cargo_valid : std_logic;
begin
    clk <= not clk after 5 ns;
    pc_inst : entity work.pc_reg
        port map (clk => clk, rst => rst, global_en => '1', next_pc => next_pc,
                  data_req => request, pc_out => pc, fetch_granted => grant, boot_st => boot);
    mux_inst : entity work.pc_mux
        generic map (DYNAMIC_PREDICT => DYNAMIC_PREDICT)
        port map (rst => rst, boot_st => boot, pc_curr => pc, pc_en => pc_en,
                  ram_q_pc => q(11 downto 0), load_pc_mem_valid => '0',
                  ex2_redirect => '0', ex2_target => x"000", dyn_id_redirect => '0',
                  next_pc => next_pc);
    memory_inst : entity work.memory_stage
        generic map (INIT_FILE => "work/boot.hex")
        port map (clk => clk, rst => rst, global_en => '1', boot_st => boot,
                  if_next_pc => next_pc, ex2_v => collision, ex2_mem_read => '1',
                  ex2_mem_write => '0', ex2_m_address => x"000", ex2_m_data => x"00000000",
                  mem_v => '0', mem_read_resp => '0', mem_load_pc => '0', mem_is_rti => '0',
                  mem_out_en => '0', mem_alu_out => x"00000000", data_req => request,
                  ram_q => q, load_pc_mem_valid => open, rti_valid => open, out_port => open);
    two_words <= '1' when instr(31 downto 26) = OP_ALU_I else '0';
    take <= grant and not drain and not (valid and two_words) when boot = BOOT_RUN else '0';
    if_id_inst : entity work.if_id_reg
        port map (clk => clk, rst => rst, global_en => '1', if_id_en => id_en,
                  flush_id => flush, if_take_valid => take, instr_in => q, pc_in => pc,
                  instr_out => instr, pc_out => id_pc, v_out => valid);
    hdu_inst : entity work.hazard_detection_unit
        port map (clk => clk, rst => rst, global_en => '1', boot_st => boot,
                  fetch_granted => grant, if_id_v => valid, id_rsrc1 => "000",
                  id_rsrc2 => "000", id_reads_ra => '0', id_reads_rb => '0',
                  id_w_2word => two_words, id_is_swap => '0', id_is_sw_int => '0',
                  id_is_ret_rti => '0', id_is_hlt => '0', id_int_idx => '0',
                  id_ex1_v => cargo_valid, id_ex1_rdst => "000", id_ex1_mem_to_reg => '0',
                  id_ex1_is_swap => '0', id_ex1_swap_phase => '0', id_ex1_load_pc => '0',
                  id_ex1_is_hlt => '0', ex1_ex2_v => '0', ex1_ex2_rdst => "000",
                  ex1_ex2_mem_to_reg => '0', ex1_ex2_load_pc => '0', ex1_ex2_is_hlt => '0',
                  ex2_mem_v => '0', ex2_mem_load_pc => '0', ex2_mem_is_hlt => '0',
                  ex2_mispredict => '0', load_pc_mem_valid => '0', mem_wb_v => '0',
                  mem_wb_is_hlt => '0', hwint_in => irq, pc_en => pc_en, if_id_en => id_en,
                  flush_id => flush, flush_e1 => open, flush_e2 => open, bubble_e1 => bubble,
                  swap_phase => open, swap_fwd_inhibit => open, hw_draining => drain,
                  int_inject_hw_uop1 => open, int_inject_uop1 => open,
                  int_inject_uop2 => open, int_op_override => open, hw_state_dbg => open);

    -- Sample the ID/EX1 immediate and issue qualifier at the consuming edge.
    capture_proc : process (clk, rst)
    begin
        if rst = '1' then
            cargo_valid <= '0';
        elsif rising_edge(clk) then
            cargo_valid <= valid and two_words and not bubble;
            cargo <= q;
        end if;
    end process;

    test_proc : process
        procedure tick is
        begin
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;
    begin
        for interrupt in 0 to 1 loop
            rst <= '1';
            tick;
            rst <= '0';
            tick;
            assert boot = BOOT_WAIT_Q and q = x"00000010" and valid = '0'
                report "Boot vector leaked into decode" severity failure;
            tick;
            assert boot = BOOT_RUN and pc = x"010" and grant = '1' and valid = '0'
                report "Boot PC misaligned" severity failure;
            collision <= '1';
            if interrupt = 1 then irq <= '1'; end if;
            tick;
            collision <= '0';
            irq <= '0';
            assert valid = '1' and id_pc = x"010" and instr = x"E000000D" and
                   pc = x"011" and grant = '0' and q = x"00000010" and
                   id_en = '0' and bubble = '1'
                report "Collision lost granted LDM or accepted data as Cargo" severity failure;
            tick;
            assert valid = '1' and id_pc = x"010" and pc = x"011" and
                   grant = '1' and cargo_valid = '0' and bubble = '0' and
                   (drain = '1') = (interrupt = 1)
                report "Cargo retry/drain timing failed" severity failure;
            tick;
            assert valid = '0' and cargo_valid = '1' and cargo = x"00000002" and pc = x"012"
                report "LDM did not consume exactly one payload" severity failure;
            tick;
            if interrupt = 1 then
                assert valid = '0' and pc = x"012" and drain = '1'
                    report "Drain admitted next instruction" severity failure;
            else
                assert valid = '1' and id_pc = x"012" and instr(5 downto 0) = FN_INC
                    report "Sequential fetch after Cargo failed" severity failure;
            end if;
        end loop;
        report "PASS tb_if_id" severity note;
        wait;
    end process;
end architecture sim;
