library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;
use work.isa_pkg.all;

entity tb_ex2_mem_wb is
    generic (DYNAMIC_PREDICT : boolean := DYNAMIC_PREDICT_DEFAULT);
end entity;

architecture sim of tb_ex2_mem_wb is
    type action_type is (idle, store, load, call_op, ret_op, push_flags, rti_op, output, halt);
    signal action : action_type := idle;
    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal en, valid, stack, push, call_req, rd, wr, reg_we, load_pc, ret, rti, out_en, hlt : std_logic;
    signal mem_v, mem_read, mem_load_pc, mem_rti, mem_out, mem_hlt, mem_we, mem_sel : std_logic;
    signal wb_v, wb_hlt, wb_write, wb_sel, wb_we, request, redirect, pc_valid, restore : std_logic;
    signal sp, data, q, alu, mem_alu, wb_alu, wb_q, wb_data, out_port : word_type;
    signal addr, target, pc_add, sp_addr, ram_addr : addr_type;
    signal mem_dest, wb_dest : reg_id_type;
begin
    clk <= not clk after 5 ns;
    valid <= '0' when action = idle else '1';
    call_req <= '1' when action = call_op else '0';
    push <= '1' when action = call_op or action = push_flags else '0';
    ret <= '1' when action = ret_op else '0';
    rti <= '1' when action = rti_op else '0';
    load_pc <= ret or rti;
    stack <= push or load_pc;
    reg_we <= '1' when action = load else '0';
    rd <= reg_we or load_pc;
    wr <= '1' when action = store else push;
    out_en <= '1' when action = output else '0';
    hlt <= '1' when action = halt else '0';
    alu <= x"00000070" when action = call_op else x"00000004";
    ram_addr <= sp_addr when stack = '1' else addr;
    data <= x"00000" & pc_add when action = call_op else
            x"A0000024" when action = push_flags else x"DEADBEEF";
    adder_inst : entity work.target_adder
        port map (r1_fwd => x"00000100", alu_out => alu, br_c => call_req,
                  e2_add_full => open, e2_add_addr => addr);
    branch_inst : entity work.branch_unit
        generic map (DYNAMIC_PREDICT => DYNAMIC_PREDICT)
        port map (ex2_v => valid, br_c => call_req, jump_sel => JMP_UNCOND,
                  ccr_z => '0', ccr_n => '0', ccr_c => '0', ex2_pred_taken => call_req,
                  ex2_pc => x"020", ex2_int_op => INT_NONE, br_dst => addr,
                  branch_taken => open, update_en => open, mispredict => redirect,
                  ex2_target => target, pc_add => pc_add, ex2_clr_z => open,
                  ex2_clr_n => open, ex2_clr_c => open);
    stack_inst : entity work.stack_pointer
        port map (clk => clk, rst => rst, global_en => en, ex2_v => valid, st_op => stack,
                  push_call_int => push, sp_out => sp, sp_mem_addr => sp_addr);
    ex2_mem_inst : entity work.ex2_mem_reg
        port map (clk => clk, rst => rst, global_en => en, reg_write_in => reg_we,
                  mem_to_reg_in => reg_we, mem_read_in => rd, out_en_in => out_en,
                  load_pc_mem_in => load_pc, is_ret_in => ret, is_rti_in => rti,
                  is_hlt_in => hlt, alu_out_in => alu, rdst_in => "101", v_in => valid,
                  reg_write_out => mem_we, mem_to_reg_out => mem_sel, mem_read_out => mem_read,
                  out_en_out => mem_out, load_pc_mem_out => mem_load_pc, is_ret_out => open,
                  is_rti_out => mem_rti, is_hlt_out => mem_hlt, alu_out_out => mem_alu,
                  rdst_out => mem_dest, v_out => mem_v);
    memory_inst : entity work.memory_stage
        port map (clk => clk, rst => rst, global_en => en, boot_st => BOOT_RUN,
                  if_next_pc => x"010", ex2_v => valid, ex2_mem_read => rd,
                  ex2_mem_write => wr, ex2_m_address => ram_addr, ex2_m_data => data,
                  mem_v => mem_v, mem_read_resp => mem_read, mem_load_pc => mem_load_pc,
                  mem_is_rti => mem_rti, mem_out_en => mem_out, mem_alu_out => mem_alu,
                  data_req => request, ram_q => q, load_pc_mem_valid => pc_valid,
                  rti_valid => restore, out_port => out_port);
    mem_wb_inst : entity work.mem_wb_reg
        port map (clk => clk, rst => rst, global_en => en, reg_write_in => mem_we,
                  mem_to_reg_in => mem_sel, is_hlt_in => mem_hlt, read_data_in => q,
                  alu_out_in => mem_alu, rdst_in => mem_dest, v_in => mem_v,
                  reg_write_out => wb_write, mem_to_reg_out => wb_sel, is_hlt_out => wb_hlt,
                  read_data_out => wb_q, alu_out_out => wb_alu, rdst_out => wb_dest, v_out => wb_v);
    wb_inst : entity work.writeback_mux
        port map (clk => clk, rst => rst, mem_wb_v => wb_v, reg_write => wb_write,
                  mem_to_reg => wb_sel, is_hlt => wb_hlt, read_data => wb_q,
                  alu_out => wb_alu, wb_data => wb_data, wb_we => wb_we, global_en => en);

    test_proc : process
        procedure step(op : action_type) is
        begin
            action <= op;
            wait for 1 ns;
            if op = call_op then
                assert target = x"070" and ((DYNAMIC_PREDICT and redirect = '0') or
                       (not DYNAMIC_PREDICT and redirect = '1'))
                    report "CALL redirect or redundant mispredict" severity failure;
            end if;
            if stack = '1' then
                assert request = '1' and ram_addr = x"FFF" report "Stack pre/post address" severity failure;
            elsif rd = '1' or wr = '1' then
                assert request = '1' and ram_addr = x"104" report "Data arbitration" severity failure;
            end if;
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;
    begin
        wait for 12 ns;
        rst <= '0';
        step(store);
        step(load);
        assert q = x"DEADBEEF" and wb_we = '0' and pc_valid = '0'
            report "Store/load response at E" severity failure;
        step(call_op);
        assert wb_we = '1' and wb_dest = "101" and wb_data = x"DEADBEEF" and sp = x"00000FFE"
            report "Load WB at E+1 or CALL decrement" severity failure;
        step(ret_op);
        assert pc_valid = '1' and restore = '0' and q = x"00000022" and sp = SP_INIT and wb_we = '0'
            report "RET did not recover CALL PC+2" severity failure;
        step(push_flags);
        assert pc_valid = '0' and sp = x"00000FFE" report "Replayed RET" severity failure;
        step(rti_op);
        assert pc_valid = '1' and restore = '1' and q = x"A0000024" and sp = SP_INIT
            report "RTI PC/flags response" severity failure;
        step(output);
        step(halt);
        assert out_port = x"00000004" and en = '1' report "OUT lost before HLT" severity failure;
        step(idle);
        assert wb_hlt = '1' and wb_v = '1' and en = '1' report "Early HLT" severity failure;
        step(idle);
        assert en = '0' report "HLT did not commit" severity failure;
        rst <= '1';
        wait for 1 ns;
        assert en = '1' and out_port = x"00000000" and wb_v = '0'
            report "Reset failed to wake HLT" severity failure;
        report "PASS tb_ex2_mem_wb" severity note;
        wait;
    end process;
end architecture sim;
