-- Six-stage processor integration. EX2 requests bypass EX2/MEM; the
-- EX2/MEM controls instead identify the RAM response after the request edge.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.config_pkg.all;
use work.isa_pkg.all;

entity processor_top is
    generic (
        DYNAMIC_PREDICT : boolean := DYNAMIC_PREDICT_DEFAULT;
        INIT_FILE       : string := ""
    );
    port (
        clk, rst, hwint_in : in std_logic;
        in_port            : in word_type;
        out_port           : out word_type;
        pc_dbg, sp_dbg     : out word_type;
        ccr_dbg            : out std_logic_vector(3 downto 0);
        r0_dbg, r1_dbg, r2_dbg, r3_dbg : out word_type;
        r4_dbg, r5_dbg, r6_dbg, r7_dbg : out word_type
    );
end entity processor_top;

architecture rtl of processor_top is
    signal global_en, fetch_granted, data_req, pc_en : std_logic;
    signal if_id_en, flush_id, flush_e1, flush_e2, bubble_e1 : std_logic;
    signal if_take_valid, hw_draining, hw_uop1, inject_uop1, inject_uop2 : std_logic;
    signal swap_phase, swap_fwd_inhibit, pred_taken_id, dyn_id_redirect : std_logic;
    signal boot_st : boot_st_type;
    signal pc_curr, next_pc, if_pc : addr_type;
    signal if_instr, ram_q : word_type;
    signal if_v : std_logic;
    signal opcode : opcode_type;
    signal funct : funct_type;
    signal id_ra, id_rb, id_rdst : reg_id_type;
    signal id_int_idx : std_logic;
    signal w_2word, is_sw_int, is_ret_rti, reads_ra, reads_rb : std_logic;
    signal id_issue_v : std_logic;
    signal id_pc : addr_type;
    signal id_r1, id_r2 : word_type;
    signal id_alu_op : alu_op_type;
    signal id_ccr_en : ccr_en_type;
    signal id_in_en, id_alu_src_b, id_is_swap, id_br_c : std_logic;
    signal id_st_op, id_push_call_int, id_is_call : std_logic;
    signal id_mem_read, id_mem_write, id_out_en, id_load_pc : std_logic;
    signal id_is_ret, id_is_rti, id_reg_write, id_mem_to_reg, id_hlt : std_logic;
    signal id_jump_sel : jump_sel_type;
    signal id_addr_sel : maddr_sel_type;
    signal id_data_sel : mdata_sel_type;
    signal id_int_op, int_override : int_op_type;

    signal e1_v, e1_reg_write, e1_mem_to_reg, e1_mem_read, e1_mem_write : std_logic;
    signal e1_out_en, e1_load_pc, e1_is_ret, e1_is_rti, e1_hlt : std_logic;
    signal e1_br_c, e1_st_op, e1_push_call_int, e1_is_call : std_logic;
    signal e1_in_en, e1_alu_src_b, e1_swap_phase, e1_is_swap, e1_pred : std_logic;
    signal e1_jump_sel : jump_sel_type;
    signal e1_addr_sel : maddr_sel_type;
    signal e1_data_sel : mdata_sel_type;
    signal e1_alu_op : alu_op_type;
    signal e1_ccr_en : ccr_en_type;
    signal e1_int_op : int_op_type;
    signal e1_pc : addr_type;
    signal e1_r1, e1_r2, e1_imm : word_type;
    signal e1_rsrc1, e1_rsrc2, e1_rdst : reg_id_type;
    signal fwd_a, fwd_b : fwd_sel_type;
    signal r1_fwd, r2_fwd, alu_b, alu_result, e1_result : word_type;
    signal alu_z, alu_n, alu_c, ex1_valid : std_logic;
    signal e1_rdst_eff : reg_id_type;
    signal ccr_z, ccr_n, ccr_c : std_logic;

    signal e2_v, e2_reg_write, e2_mem_to_reg, e2_mem_read, e2_mem_write : std_logic;
    signal e2_out_en, e2_load_pc, e2_is_ret, e2_is_rti, e2_hlt : std_logic;
    signal e2_br_c, e2_st_op, e2_push_call_int, e2_is_call, e2_pred : std_logic;
    signal e2_jump_sel : jump_sel_type;
    signal e2_addr_sel : maddr_sel_type;
    signal e2_data_sel : mdata_sel_type;
    signal e2_int_op : int_op_type;
    signal e2_pc : addr_type;
    signal e2_r1, e2_r2, e2_alu_out : word_type;
    signal e2_rdst : reg_id_type;
    signal e2_sum : word_type;
    signal e2_addr, ex2_target, pc_add, sp_addr : addr_type;
    signal ex2_m_address : addr_type;
    signal ex2_m_data, sp_value : word_type;
    signal branch_taken, update_en, mispredict : std_logic;
    signal clr_z, clr_n, clr_c : std_logic;
    signal int_vec_addr : addr_type;

    signal mem_v, mem_reg_write, mem_mem_to_reg, mem_read_resp : std_logic;
    signal mem_out_en, mem_load_pc, mem_is_ret, mem_is_rti, mem_hlt : std_logic;
    signal mem_alu_out : word_type;
    signal mem_rdst : reg_id_type;
    signal load_pc_valid, rti_valid : std_logic;
    signal wb_v, wb_reg_write, wb_mem_to_reg, wb_hlt, wb_we : std_logic;
    signal wb_read_data, wb_alu_out, wb_data : word_type;
    signal wb_rdst : reg_id_type;
begin
    -- Fetch response at edge E+1: the registered PC names the word on q.
    pc_inst : entity work.pc_reg
        port map (clk => clk, rst => rst, global_en => global_en,
                  next_pc => next_pc, data_req => data_req,
                  pc_out => pc_curr, fetch_granted => fetch_granted,
                  boot_st => boot_st);
    pc_mux_inst : entity work.pc_mux
        generic map (DYNAMIC_PREDICT => DYNAMIC_PREDICT)
        port map (rst => rst, boot_st => boot_st, pc_curr => pc_curr,
                  pc_en => pc_en, ram_q_pc => ram_q(ADDR_W-1 downto 0),
                  load_pc_mem_valid => load_pc_valid, ex2_redirect => mispredict,
                  ex2_target => ex2_target, dyn_id_redirect => dyn_id_redirect,
                  next_pc => next_pc);
    -- HW drain suppresses new Word 1 only, not the already-fetched Word 2.
    if_take_valid <= fetch_granted and (not hw_draining) and
                     (not (if_v and w_2word)) when boot_st = BOOT_RUN else '0';
    if_id_inst : entity work.if_id_reg
        port map (clk => clk, rst => rst, global_en => global_en,
                  if_id_en => if_id_en, flush_id => flush_id,
                  if_take_valid => if_take_valid, instr_in => ram_q,
                  pc_in => pc_curr, instr_out => if_instr,
                  pc_out => if_pc, v_out => if_v);

    opcode <= if_instr(OPCODE_HI downto OPCODE_LO);
    funct <= if_instr(FUNCT_HI downto FUNCT_LO);
    id_ra <= if_instr(RA_HI downto RA_LO);
    id_rb <= if_instr(RB_HI downto RB_LO);
    id_rdst <= if_instr(RDST_HI downto RDST_LO);
    id_int_idx <= if_instr(INT_IDX_BIT);
    -- The current IF/ID instruction is issued on either SWAP/INT phase.
    -- A two-word instruction issues only with its full q Cargo available.
    id_issue_v <= if_v or inject_uop1 or inject_uop2;
    id_pc <= pc_curr when hw_uop1 = '1' else if_pc;

    decode_inst : entity work.control_unit
        port map (
            id_valid => if_v, opcode => opcode, funct => funct,
            int_idx => id_int_idx, swap_phase => swap_phase,
            int_inject_uop1 => inject_uop1, int_inject_uop2 => inject_uop2,
            int_op_override => int_override,
            alu_op => id_alu_op, ccr_en => id_ccr_en, in_en => id_in_en,
            alu_src_b => id_alu_src_b, is_swap => id_is_swap,
            jump_sel => id_jump_sel, br_c => id_br_c,
            mem_addr_sel => id_addr_sel, mem_data_sel => id_data_sel,
            st_op => id_st_op, push_call_int => id_push_call_int,
            is_call => id_is_call, mem_read => id_mem_read,
            mem_write => id_mem_write, out_en => id_out_en,
            load_pc_mem => id_load_pc, is_ret => id_is_ret,
            is_rti => id_is_rti, reg_write => id_reg_write,
            mem_to_reg => id_mem_to_reg, is_hlt => id_hlt,
            int_op_out => id_int_op, w_2word => w_2word,
            is_sw_int => is_sw_int, is_ret_rti => is_ret_rti,
            reads_ra => reads_ra, reads_rb => reads_rb);

    hdu_inst : entity work.hazard_detection_unit
        port map (
            clk => clk, rst => rst, global_en => global_en, boot_st => boot_st,
            fetch_granted => fetch_granted, if_id_v => if_v,
            id_rsrc1 => id_ra, id_rsrc2 => id_rb, id_reads_ra => reads_ra,
            id_reads_rb => reads_rb, id_w_2word => w_2word,
            id_is_swap => id_is_swap, id_is_sw_int => is_sw_int,
            id_is_ret_rti => is_ret_rti, id_is_hlt => id_hlt,
            id_int_idx => id_int_idx,
            id_ex1_v => e1_v, id_ex1_rdst => e1_rdst,
            id_ex1_mem_to_reg => e1_mem_to_reg, id_ex1_is_swap => e1_is_swap,
            id_ex1_swap_phase => e1_swap_phase,
            id_ex1_load_pc => e1_load_pc, id_ex1_is_hlt => e1_hlt,
            ex1_ex2_v => e2_v, ex1_ex2_rdst => e2_rdst,
            ex1_ex2_mem_to_reg => e2_mem_to_reg,
            ex1_ex2_load_pc => e2_load_pc, ex1_ex2_is_hlt => e2_hlt,
            ex2_mem_v => mem_v, ex2_mem_load_pc => mem_load_pc,
            ex2_mem_is_hlt => mem_hlt, ex2_mispredict => mispredict,
            load_pc_mem_valid => load_pc_valid,
            mem_wb_v => wb_v, mem_wb_is_hlt => wb_hlt, hwint_in => hwint_in,
            pc_en => pc_en, if_id_en => if_id_en, flush_id => flush_id,
            flush_e1 => flush_e1, flush_e2 => flush_e2, bubble_e1 => bubble_e1,
            swap_phase => swap_phase, swap_fwd_inhibit => swap_fwd_inhibit,
            hw_draining => hw_draining, int_inject_hw_uop1 => hw_uop1,
            int_inject_uop1 => inject_uop1, int_inject_uop2 => inject_uop2,
            int_op_override => int_override, hw_state_dbg => open);

    predictor_inst : entity work.dynamic_predictor
        generic map (DYNAMIC_PREDICT => DYNAMIC_PREDICT)
        port map (clk => clk, rst => rst, global_en => global_en,
                  id_valid => if_v, id_opcode => opcode,
                  fetch_granted => fetch_granted, if_id_en => if_id_en,
                  flush_id => flush_id, hw_draining => hw_draining,
                  ex2_update_en => update_en, ex2_branch_taken => branch_taken,
                  pred_taken_id => pred_taken_id,
                  dyn_id_redirect => dyn_id_redirect);

    rf_inst : entity work.register_file
        port map (clk => clk, rst => rst, global_en => global_en,
                  rsrc1_addr => id_ra, rsrc2_addr => id_rb,
                  wb_we => wb_we, wb_addr => wb_rdst, wb_data => wb_data,
                  r1_data => id_r1, r2_data => id_r2,
                  r0_dbg => r0_dbg, r1_dbg => r1_dbg,
                  r2_dbg => r2_dbg, r3_dbg => r3_dbg,
                  r4_dbg => r4_dbg, r5_dbg => r5_dbg,
                  r6_dbg => r6_dbg, r7_dbg => r7_dbg);

    id_ex1_inst : entity work.id_ex1_reg
        generic map (DYNAMIC_PREDICT => DYNAMIC_PREDICT)
        port map (
            clk => clk, rst => rst, global_en => global_en,
            flush_e1 => flush_e1, bubble_e1 => bubble_e1,
            reg_write_in => id_reg_write, mem_to_reg_in => id_mem_to_reg,
            reg_write_out => e1_reg_write, mem_to_reg_out => e1_mem_to_reg,
            mem_read_in => id_mem_read, mem_write_in => id_mem_write,
            out_en_in => id_out_en, load_pc_mem_in => id_load_pc,
            is_ret_in => id_is_ret, is_rti_in => id_is_rti,
            mem_read_out => e1_mem_read, mem_write_out => e1_mem_write,
            out_en_out => e1_out_en, load_pc_mem_out => e1_load_pc,
            is_ret_out => e1_is_ret, is_rti_out => e1_is_rti,
            jump_sel_in => id_jump_sel, br_c_in => id_br_c,
            mem_addr_sel_in => id_addr_sel, mem_data_sel_in => id_data_sel,
            st_op_in => id_st_op, push_call_int_in => id_push_call_int,
            is_call_in => id_is_call, jump_sel_out => e1_jump_sel,
            br_c_out => e1_br_c, mem_addr_sel_out => e1_addr_sel,
            mem_data_sel_out => e1_data_sel, st_op_out => e1_st_op,
            push_call_int_out => e1_push_call_int, is_call_out => e1_is_call,
            alu_op_in => id_alu_op, ccr_en_in => id_ccr_en, in_en_in => id_in_en,
            alu_src_b_in => id_alu_src_b, swap_phase_in => swap_phase,
            is_swap_in => id_is_swap, alu_op_out => e1_alu_op,
            ccr_en_out => e1_ccr_en, in_en_out => e1_in_en,
            alu_src_b_out => e1_alu_src_b, swap_phase_out => e1_swap_phase,
            is_swap_out => e1_is_swap, is_hlt_in => id_hlt,
            pc_in => id_pc, r1_in => id_r1, r2_in => id_r2,
            imm_in => ram_q, rsrc1_in => id_ra, rsrc2_in => id_rb,
            rdst_in => id_rdst, int_op_in => id_int_op, v_in => id_issue_v,
            is_hlt_out => e1_hlt, pc_out => e1_pc, r1_out => e1_r1,
            r2_out => e1_r2, imm_out => e1_imm, rsrc1_out => e1_rsrc1,
            rsrc2_out => e1_rsrc2, rdst_out => e1_rdst, int_op_out => e1_int_op,
            v_out => e1_v, pred_taken_in => pred_taken_id,
            pred_taken_out => e1_pred);

    fwd_inst : entity work.forwarding_unit
        port map (
            ex1_rsrc1 => e1_rsrc1, ex1_rsrc2 => e1_rsrc2,
            swap_fwd_inhibit => swap_fwd_inhibit,
            ex1_ex2_v => e2_v, ex1_ex2_reg_write => e2_reg_write,
            ex1_ex2_mem_to_reg => e2_mem_to_reg, ex1_ex2_rdst => e2_rdst,
            ex2_mem_v => mem_v, ex2_mem_reg_write => mem_reg_write,
            ex2_mem_mem_to_reg => mem_mem_to_reg, ex2_mem_rdst => mem_rdst,
            mem_wb_v => wb_v, mem_wb_reg_write => wb_reg_write,
            mem_wb_rdst => wb_rdst, fwd_a => fwd_a, fwd_b => fwd_b);
    with fwd_a select r1_fwd <=
        e2_alu_out when FWD_EX1_EX2,
        mem_alu_out when FWD_EX2_MEM,
        wb_data when FWD_MEM_WB,
        e1_r1 when others;
    with fwd_b select r2_fwd <=
        e2_alu_out when FWD_EX1_EX2,
        mem_alu_out when FWD_EX2_MEM,
        wb_data when FWD_MEM_WB,
        e1_r2 when others;
    alu_b <= e1_imm when e1_alu_src_b = '1' else r2_fwd;
    alu_inst : entity work.alu
        port map (alu_op => e1_alu_op, a => r1_fwd, b => alu_b,
                  result => alu_result, z_out => alu_z,
                  n_out => alu_n, c_out => alu_c);
    e1_result <= in_port when e1_in_en = '1' else alu_result;
    e1_rdst_eff <= e1_rsrc2 when e1_is_swap = '1' and
                                 e1_swap_phase = '1' else e1_rdst;
    ex1_valid <= e1_v and (not flush_e1);
    ccr_inst : entity work.ccr
        port map (clk => clk, rst => rst, global_en => global_en,
                  ex1_valid => ex1_valid, ccr_en => e1_ccr_en,
                  alu_z => alu_z, alu_n => alu_n, alu_c => alu_c,
                  ex2_clr_z => clr_z, ex2_clr_n => clr_n, ex2_clr_c => clr_c,
                  rti_valid => rti_valid, rti_flags => ram_q(31 downto 29),
                  z_out => ccr_z, n_out => ccr_n, c_out => ccr_c);
    ex1_ex2_inst : entity work.ex1_ex2_reg
        generic map (DYNAMIC_PREDICT => DYNAMIC_PREDICT)
        port map (
            clk => clk, rst => rst, global_en => global_en, flush_e2 => flush_e2,
            reg_write_in => e1_reg_write, mem_to_reg_in => e1_mem_to_reg,
            reg_write_out => e2_reg_write, mem_to_reg_out => e2_mem_to_reg,
            mem_read_in => e1_mem_read, mem_write_in => e1_mem_write,
            out_en_in => e1_out_en, load_pc_mem_in => e1_load_pc,
            is_ret_in => e1_is_ret, is_rti_in => e1_is_rti,
            mem_read_out => e2_mem_read, mem_write_out => e2_mem_write,
            out_en_out => e2_out_en, load_pc_mem_out => e2_load_pc,
            is_ret_out => e2_is_ret, is_rti_out => e2_is_rti,
            jump_sel_in => e1_jump_sel, br_c_in => e1_br_c,
            mem_addr_sel_in => e1_addr_sel, mem_data_sel_in => e1_data_sel,
            st_op_in => e1_st_op, push_call_int_in => e1_push_call_int,
            is_call_in => e1_is_call, jump_sel_out => e2_jump_sel,
            br_c_out => e2_br_c, mem_addr_sel_out => e2_addr_sel,
            mem_data_sel_out => e2_data_sel, st_op_out => e2_st_op,
            push_call_int_out => e2_push_call_int, is_call_out => e2_is_call,
            is_hlt_in => e1_hlt, pc_in => e1_pc,
            r1_fwd_in => r1_fwd, r2_fwd_in => r2_fwd,
            alu_out_in => e1_result, int_op_in => e1_int_op,
            rdst_in => e1_rdst_eff, v_in => e1_v,
            is_hlt_out => e2_hlt, pc_out => e2_pc,
            r1_fwd_out => e2_r1, r2_fwd_out => e2_r2,
            alu_out_out => e2_alu_out, int_op_out => e2_int_op,
            rdst_out => e2_rdst, v_out => e2_v,
            pred_taken_in => e1_pred, pred_taken_out => e2_pred);

    target_inst : entity work.target_adder
        port map (r1_fwd => e2_r1, alu_out => e2_alu_out, br_c => e2_br_c,
                  e2_add_full => e2_sum, e2_add_addr => e2_addr);
    branch_inst : entity work.branch_unit
        generic map (DYNAMIC_PREDICT => DYNAMIC_PREDICT)
        port map (ex2_v => e2_v, br_c => e2_br_c, jump_sel => e2_jump_sel,
                  ccr_z => ccr_z, ccr_n => ccr_n, ccr_c => ccr_c,
                  ex2_pred_taken => e2_pred, ex2_pc => e2_pc,
                  ex2_int_op => e2_int_op, br_dst => e2_addr,
                  branch_taken => branch_taken, update_en => update_en,
                  mispredict => mispredict, ex2_target => ex2_target,
                  pc_add => pc_add, ex2_clr_z => clr_z,
                  ex2_clr_n => clr_n, ex2_clr_c => clr_c);
    stack_inst : entity work.stack_pointer
        port map (clk => clk, rst => rst, global_en => global_en,
                  ex2_v => e2_v, st_op => e2_st_op,
                  push_call_int => e2_push_call_int,
                  sp_out => sp_value, sp_mem_addr => sp_addr);
    with e2_int_op select int_vec_addr <=
        VEC_HW_INT when INT_HW, VEC_SW_INT0 when INT_SW0,
        VEC_SW_INT1 when INT_SW1, VEC_RESET when others;
    with e2_addr_sel select ex2_m_address <=
        e2_addr when MADDR_ALU, sp_addr when MADDR_SP,
        int_vec_addr when others;
    with e2_data_sel select ex2_m_data <=
        e2_r2 when MDATA_R2,
        (31 downto ADDR_W => '0') & pc_add when MDATA_PC2,
        ccr_z & ccr_n & ccr_c & (16 downto 0 => '0') & pc_add when others;
    -- synthesis translate_off
    address_check : process (clk)
        -- All two-word instructions select the immediate in EX1. Delay
        -- this bit with EX1/EX2; e2_v discards bubbles and flushed work.
        variable words_v : natural range 1 to 2 := 1;
        variable pc_v : natural;
    begin
        if rising_edge(clk) and rst = '0' and global_en = '1' then
            if boot_st = BOOT_WAIT_Q or load_pc_valid = '1' then
                if load_pc_valid = '1' and mem_is_rti = '1' then
                    assert ram_q(28 downto ADDR_W) = (28 downto ADDR_W => '0')
                        report "RTI reserved PC bits are nonzero" severity failure;
                else
                    assert ram_q(31 downto ADDR_W) = (31 downto ADDR_W => '0')
                        report "RET or vector PC outside 0..4095" severity failure;
                end if;
            end if;

            if e2_v = '1' then
                if e2_br_c = '1' or (e2_addr_sel = MADDR_ALU and
                   (e2_mem_read = '1' or e2_mem_write = '1')) then
                    assert e2_sum(31 downto ADDR_W) = (31 downto ADDR_W => '0')
                        report "EX2 computed address outside 0..4095" severity failure;
                end if;
                if e2_st_op = '1' then
                    if e2_push_call_int = '1' then
                        assert unsigned(sp_value) > 0 and unsigned(sp_value) < RAM_DEPTH
                            report "Stack overflow on push" severity failure;
                    else
                        assert unsigned(sp_value) < RAM_DEPTH - 1
                            report "Stack underflow on pop" severity failure;
                    end if;
                end if;

                -- Resolve the architectural successor, not the speculative
                -- fetch PC. CALL and SW INT also need a valid saved PC.
                pc_v := to_integer(unsigned(e2_pc));
                assert pc_v + words_v <= RAM_DEPTH
                    report "Instruction payload outside 0..4095" severity failure;
                if e2_hlt = '0' and e2_load_pc = '0' and e2_int_op /= INT_HW and
                   (branch_taken = '0' or e2_is_call = '1') then
                    assert pc_v + words_v < RAM_DEPTH
                        report "Sequential PC outside 0..4095" severity failure;
                end if;
            end if;
            if e1_alu_src_b = '1' then
                words_v := 2;
            else
                words_v := 1;
            end if;
        end if;
    end process address_check;
    -- synthesis translate_on

    ex2_mem_inst : entity work.ex2_mem_reg
        port map (
            clk => clk, rst => rst, global_en => global_en,
            reg_write_in => e2_reg_write, mem_to_reg_in => e2_mem_to_reg,
            mem_read_in => e2_mem_read, out_en_in => e2_out_en,
            load_pc_mem_in => e2_load_pc, is_ret_in => e2_is_ret,
            is_rti_in => e2_is_rti, is_hlt_in => e2_hlt,
            alu_out_in => e2_alu_out, rdst_in => e2_rdst, v_in => e2_v,
            reg_write_out => mem_reg_write, mem_to_reg_out => mem_mem_to_reg,
            mem_read_out => mem_read_resp, out_en_out => mem_out_en,
            load_pc_mem_out => mem_load_pc, is_ret_out => mem_is_ret,
            is_rti_out => mem_is_rti, is_hlt_out => mem_hlt,
            alu_out_out => mem_alu_out, rdst_out => mem_rdst, v_out => mem_v);
    memory_inst : entity work.memory_stage
        generic map (INIT_FILE => INIT_FILE)
        port map (
            clk => clk, rst => rst, global_en => global_en, boot_st => boot_st,
            if_next_pc => next_pc, ex2_v => e2_v,
            ex2_mem_read => e2_mem_read, ex2_mem_write => e2_mem_write,
            ex2_m_address => ex2_m_address, ex2_m_data => ex2_m_data,
            mem_v => mem_v, mem_read_resp => mem_read_resp,
            mem_load_pc => mem_load_pc, mem_is_rti => mem_is_rti,
            mem_out_en => mem_out_en, mem_alu_out => mem_alu_out,
            data_req => data_req, ram_q => ram_q,
            load_pc_mem_valid => load_pc_valid, rti_valid => rti_valid,
            out_port => out_port);
    mem_wb_inst : entity work.mem_wb_reg
        port map (clk => clk, rst => rst, global_en => global_en,
                  reg_write_in => mem_reg_write, mem_to_reg_in => mem_mem_to_reg,
                  is_hlt_in => mem_hlt, read_data_in => ram_q,
                  alu_out_in => mem_alu_out, rdst_in => mem_rdst,
                  v_in => mem_v, reg_write_out => wb_reg_write,
                  mem_to_reg_out => wb_mem_to_reg, is_hlt_out => wb_hlt,
                  read_data_out => wb_read_data, alu_out_out => wb_alu_out,
                  rdst_out => wb_rdst, v_out => wb_v);
    wb_inst : entity work.writeback_mux
        port map (clk => clk, rst => rst, mem_wb_v => wb_v,
                  reg_write => wb_reg_write, mem_to_reg => wb_mem_to_reg,
                  is_hlt => wb_hlt, read_data => wb_read_data,
                  alu_out => wb_alu_out, wb_data => wb_data,
                  wb_we => wb_we, global_en => global_en);
    pc_dbg <= (31 downto ADDR_W => '0') & pc_curr;
    sp_dbg <= sp_value;
    ccr_dbg <= '0' & ccr_c & ccr_n & ccr_z;
end architecture rtl;
