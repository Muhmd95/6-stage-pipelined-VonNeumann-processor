-- Drive decoded instruction fields; downstream stages model fixed-latency
-- producers with a known POP response. HDU issue timing is tested at CPU level.
library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;
use work.isa_pkg.all;

entity tb_id_ex1_ex2 is
    generic (DYNAMIC_PREDICT : boolean := DYNAMIC_PREDICT_DEFAULT);
end entity;

architecture sim of tb_id_ex1_ex2 is
    signal clk, phase, kill : std_logic := '0';
    signal rst : std_logic := '1';
    signal op : opcode_type := OP_NOP;
    signal fn : funct_type := FN_ADD;
    signal ra, rb, rd : reg_id_type := "000";
    signal reg_write, load, store, swap, src_b : std_logic;
    signal alu_op, e1_op : alu_op_type;
    signal flags, e1_flags : ccr_en_type;
    signal rf_a, rf_b, raw_a, raw_b, a, b, imm, alu_b, result : word_type;
    signal e1_ra, e1_rb, e1_rd, dest, e2_rd, mem_rd, wb_rd : reg_id_type;
    signal e1_write, e1_load, e1_store, e1_swap, e1_phase, e1_src_b, inhibit : std_logic;
    signal e1_v, live, z, n, c, carry, e2_v, e2_write, e2_load, e2_store : std_logic;
    signal sel_a, sel_b : fwd_sel_type;
    signal e2_a, e2_b, e2_result, mem_result, wb_data : word_type;
    signal mem_reg_we, mem_load, wb_write : std_logic := '0';
begin
    clk <= not clk after 5 ns;
    decode_inst : entity work.control_unit
        port map (id_valid => '1', opcode => op, funct => fn, int_idx => '0',
                  swap_phase => phase, int_inject_uop1 => '0', int_inject_uop2 => '0',
                  int_op_override => INT_NONE, alu_op => alu_op, ccr_en => flags,
                  in_en => open, alu_src_b => src_b, is_swap => swap, jump_sel => open,
                  br_c => open, mem_addr_sel => open, mem_data_sel => open, st_op => open,
                  push_call_int => open, is_call => open, mem_read => open,
                  mem_write => store, out_en => open, load_pc_mem => open,
                  is_ret => open, is_rti => open, reg_write => reg_write,
                  mem_to_reg => load, is_hlt => open, int_op_out => open,
                  w_2word => open, is_sw_int => open, is_ret_rti => open,
                  reads_ra => open, reads_rb => open);
    rf_inst : entity work.register_file
        port map (clk => clk, rst => rst, global_en => '1', rsrc1_addr => ra, rsrc2_addr => rb,
                  wb_we => wb_write, wb_addr => wb_rd, wb_data => wb_data,
                  r1_data => rf_a, r2_data => rf_b, r0_dbg => open, r1_dbg => open,
                  r2_dbg => open, r3_dbg => open, r4_dbg => open, r5_dbg => open,
                  r6_dbg => open, r7_dbg => open);
    id_ex1_inst : entity work.id_ex1_reg
        generic map (DYNAMIC_PREDICT => DYNAMIC_PREDICT)
        port map (clk => clk, rst => rst, global_en => '1', flush_e1 => kill, bubble_e1 => '0',
                  reg_write_in => reg_write, mem_to_reg_in => load, mem_read_in => load,
                  mem_write_in => store, out_en_in => '0', load_pc_mem_in => '0',
                  is_ret_in => '0', is_rti_in => '0', jump_sel_in => JMP_Z, br_c_in => '0',
                  mem_addr_sel_in => MADDR_ALU, mem_data_sel_in => MDATA_R2,
                  st_op_in => '0', push_call_int_in => '0', is_call_in => '0',
                  alu_op_in => alu_op, ccr_en_in => flags, in_en_in => '0',
                  alu_src_b_in => src_b, swap_phase_in => phase, is_swap_in => swap,
                  is_hlt_in => '0', pc_in => x"010", r1_in => rf_a, r2_in => rf_b,
                  imm_in => x"FFFFFFFF", rsrc1_in => ra, rsrc2_in => rb, rdst_in => rd,
                  int_op_in => INT_NONE, v_in => '1', pred_taken_in => '0',
                  reg_write_out => e1_write, mem_to_reg_out => e1_load, mem_write_out => e1_store,
                  alu_op_out => e1_op, ccr_en_out => e1_flags, alu_src_b_out => e1_src_b,
                  swap_phase_out => e1_phase, is_swap_out => e1_swap, r1_out => raw_a,
                  r2_out => raw_b, imm_out => imm, rsrc1_out => e1_ra, rsrc2_out => e1_rb,
                  rdst_out => e1_rd, v_out => e1_v);

    inhibit <= e1_v and e1_swap and e1_phase;
    dest <= e1_rb when inhibit = '1' else e1_rd;
    fwd_inst : entity work.forwarding_unit
        port map (ex1_rsrc1 => e1_ra, ex1_rsrc2 => e1_rb, swap_fwd_inhibit => inhibit,
                  ex1_ex2_v => e2_v, ex1_ex2_reg_write => e2_write,
                  ex1_ex2_mem_to_reg => e2_load, ex1_ex2_rdst => e2_rd,
                  ex2_mem_v => mem_reg_we, ex2_mem_reg_write => mem_reg_we,
                  ex2_mem_mem_to_reg => mem_load, ex2_mem_rdst => mem_rd,
                  mem_wb_v => wb_write, mem_wb_reg_write => wb_write,
                  mem_wb_rdst => wb_rd, fwd_a => sel_a, fwd_b => sel_b);
    with sel_a select a <= e2_result when FWD_EX1_EX2, mem_result when FWD_EX2_MEM,
                           wb_data when FWD_MEM_WB, raw_a when others;
    with sel_b select b <= e2_result when FWD_EX1_EX2, mem_result when FWD_EX2_MEM,
                           wb_data when FWD_MEM_WB, raw_b when others;
    alu_b <= imm when e1_src_b = '1' else b;
    alu_inst : entity work.alu
        port map (alu_op => e1_op, a => a, b => alu_b, result => result,
                  z_out => z, n_out => n, c_out => c);
    live <= e1_v and not kill;
    ccr_inst : entity work.ccr
        port map (clk => clk, rst => rst, global_en => '1', ex1_valid => live,
                  ccr_en => e1_flags, alu_z => z, alu_n => n, alu_c => c,
                  ex2_clr_z => '0', ex2_clr_n => '0', ex2_clr_c => '0',
                  rti_valid => '0', rti_flags => "000", z_out => open, n_out => open,
                  c_out => carry);
    ex1_ex2_inst : entity work.ex1_ex2_reg
        generic map (DYNAMIC_PREDICT => DYNAMIC_PREDICT)
        port map (clk => clk, rst => rst, global_en => '1', flush_e2 => kill,
                  reg_write_in => e1_write, mem_to_reg_in => e1_load, mem_read_in => e1_load,
                  mem_write_in => e1_store, out_en_in => '0', load_pc_mem_in => '0',
                  is_ret_in => '0', is_rti_in => '0', jump_sel_in => JMP_Z,
                  br_c_in => '0', mem_addr_sel_in => MADDR_ALU, mem_data_sel_in => MDATA_R2,
                  st_op_in => '0', push_call_int_in => '0', is_call_in => '0',
                  is_hlt_in => '0', pc_in => x"010", r1_fwd_in => a, r2_fwd_in => b,
                  alu_out_in => result, int_op_in => INT_NONE, rdst_in => dest, v_in => e1_v,
                  reg_write_out => e2_write, mem_to_reg_out => e2_load,
                  mem_write_out => e2_store, r1_fwd_out => e2_a, r2_fwd_out => e2_b,
                  alu_out_out => e2_result, rdst_out => e2_rd, v_out => e2_v);

    producers_proc : process (clk)
    begin
        if rising_edge(clk) then
            mem_reg_we <= e2_v and e2_write;
            mem_load <= e2_load;
            mem_rd <= e2_rd;
            mem_result <= e2_result;
            wb_write <= mem_reg_we;
            wb_rd <= mem_rd;
            if mem_load = '1' then wb_data <= x"000000AA";
            else wb_data <= mem_result;
            end if;
        end if;
    end process;

    test_proc : process
        procedure issue(code : opcode_type; dst, lhs, rhs : reg_id_type := "000";
                        second : std_logic := '0'; func : funct_type := FN_ADD) is
        begin
            op <= code; rd <= dst; ra <= lhs; rb <= rhs; phase <= second; fn <= func;
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;
    begin
        wait for 12 ns;
        rst <= '0';
        issue(OP_ALU_R, func => FN_INC); -- R0 = 1
        issue(OP_ALU_R, "001");          -- R1 = R0 + R0
        assert a = x"00000001" and b = a report "R0 forwarding failed" severity failure;
        issue(OP_ALU_R, "010", "001");   -- R2 = R1 + R0
        issue(OP_SWAP, "001", "001", "010");
        assert a = x"00000002" and b = x"00000003" report "ADD pair lost" severity failure;
        issue(OP_SWAP, "001", "001", "010", '1');
        assert e2_rd = "001" and e2_result = x"00000003" and sel_a = FWD_MEM_WB
            report "SWAP phase 0 or selective inhibit failed" severity failure;
        issue(OP_STD, "000", "001", "010");
        assert e2_rd = "010" and e2_result = x"00000002" report "SWAP phase 1" severity failure;
        issue(OP_POP, "001");
        assert e2_store = '1' and e2_a = x"00000003" and e2_b = x"00000002" and
               e2_result = x"FFFFFFFF" report "Forwarded STD base/data/offset" severity failure;
        issue(OP_NOP);
        issue(OP_NOP);
        issue(OP_SWAP, "001", "001", "010");
        assert sel_a = FWD_MEM_WB and a = x"000000AA" report "POP WB tap" severity failure;
        issue(OP_SWAP, "001", "001", "010", '1');
        assert e2_result = x"00000002" and a = x"000000AA"
            report "POP to SWAP falling-edge RF handoff" severity failure;
        issue(OP_SETC);
        assert e2_result = x"000000AA" and c = '1' and carry = '0'
            report "POP to SWAP phase 1 or SETC setup" severity failure;
        kill <= '1';
        issue(OP_NOP);
        assert e2_v = '0' and carry = '0' report "Killed SETC changed CCR" severity failure;
        report "PASS tb_id_ex1_ex2" severity note;
        wait;
    end process;
end architecture sim;
