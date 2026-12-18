library ieee;
use ieee.std_logic_1164.all;
use work.isa_pkg.all;

entity tb_ex2_units is
end entity tb_ex2_units;

architecture sim of tb_ex2_units is
    signal clk, rst, global_en, ex2_v, st_op, push_call_int : std_logic := '0';
    signal br_c, pred_taken, z, n, c : std_logic := '0';
    signal jump_sel, int_op : std_logic_vector(1 downto 0) := "00";
    signal r1_fwd, alu_out : std_logic_vector(31 downto 0) := (others => '0');
    signal pc, br_dst : std_logic_vector(11 downto 0) := (others => '0');
    signal sum_full, sp : std_logic_vector(31 downto 0);
    signal addr, sp_addr, pc_add_s, target_s, pc_add_d, target_d : std_logic_vector(11 downto 0);
    signal taken_s, update_s, miss_s, clear_z_s, clear_n_s, clear_c_s : std_logic;
    signal taken_d, update_d, miss_d, clear_z_d, clear_n_d, clear_c_d : std_logic;
    signal rw_in, mr_in, read_in, out_in, load_pc_in : std_logic := '0';
    signal rti_in, hlt_in, valid_in : std_logic := '0';
    signal rw_out, mr_out, read_out, out_out, load_pc_out : std_logic;
    signal rti_out, hlt_out, valid_out : std_logic;
    signal result_in : std_logic_vector(31 downto 0) := (others => '0');
    signal result_out : std_logic_vector(31 downto 0);
    signal dest_in : std_logic_vector(2 downto 0) := (others => '0');
    signal dest_out : std_logic_vector(2 downto 0);
begin
    adder_inst : entity work.target_adder
        port map (r1_fwd => r1_fwd, alu_out => alu_out, br_c => br_c,
                  e2_add_full => sum_full, e2_add_addr => addr);

    static_inst : entity work.branch_unit
        generic map (DYNAMIC_PREDICT => false)
        port map (ex2_v => ex2_v, br_c => br_c, jump_sel => jump_sel,
                  ccr_z => z, ccr_n => n, ccr_c => c,
                  ex2_pred_taken => pred_taken, ex2_pc => pc,
                  ex2_int_op => int_op, br_dst => br_dst,
                  branch_taken => taken_s, update_en => update_s,
                  mispredict => miss_s, ex2_target => target_s,
                  pc_add => pc_add_s, ex2_clr_z => clear_z_s,
                  ex2_clr_n => clear_n_s, ex2_clr_c => clear_c_s);

    dynamic_inst : entity work.branch_unit
        generic map (DYNAMIC_PREDICT => true)
        port map (ex2_v => ex2_v, br_c => br_c, jump_sel => jump_sel,
                  ccr_z => z, ccr_n => n, ccr_c => c,
                  ex2_pred_taken => pred_taken, ex2_pc => pc,
                  ex2_int_op => int_op, br_dst => br_dst,
                  branch_taken => taken_d, update_en => update_d,
                  mispredict => miss_d, ex2_target => target_d,
                  pc_add => pc_add_d, ex2_clr_z => clear_z_d,
                  ex2_clr_n => clear_n_d, ex2_clr_c => clear_c_d);

    stack_inst : entity work.stack_pointer
        port map (clk => clk, rst => rst, global_en => global_en,
                  ex2_v => ex2_v, st_op => st_op,
                  push_call_int => push_call_int,
                  sp_out => sp, sp_mem_addr => sp_addr);

    pipeline_inst : entity work.ex2_mem_reg
        port map (
            clk => clk, rst => rst, global_en => global_en,
            reg_write_in => rw_in, mem_to_reg_in => mr_in,
            mem_read_in => read_in, out_en_in => out_in,
            load_pc_mem_in => load_pc_in,
            is_rti_in => rti_in, is_hlt_in => hlt_in,
            alu_out_in => result_in, rdst_in => dest_in, v_in => valid_in,
            reg_write_out => rw_out, mem_to_reg_out => mr_out,
            mem_read_out => read_out, out_en_out => out_out,
            load_pc_mem_out => load_pc_out,
            is_rti_out => rti_out, is_hlt_out => hlt_out,
            alu_out_out => result_out, rdst_out => dest_out,
            v_out => valid_out);

    stimulus_proc : process
    begin
        rst <= '1';
        wait for 2 ns;
        assert sp = x"00000FFF" and valid_out = '0' and rw_out = '0'
            report "asynchronous reset failed" severity failure;
        rst <= '0';
        global_en <= '1';

        r1_fwd <= x"00000100"; alu_out <= x"00000004";
        wait for 1 ns;
        assert sum_full = x"00000104" and addr = x"104"
            report "data base plus offset failed" severity failure;
        alu_out <= x"FFFFFFFC";
        wait for 1 ns;
        assert sum_full = x"000000FC" and addr = x"0FC"
            report "signed negative offset failed" severity failure;
        alu_out <= x"00000004";
        br_c <= '1';
        wait for 1 ns;
        assert sum_full = x"00000004" and addr = x"004"
            report "absolute target used register base" severity failure;

        ex2_v <= '1'; z <= '1'; jump_sel <= JMP_Z;
        br_dst <= x"004"; pc <= x"020"; int_op <= INT_NONE;
        wait for 1 ns;
        assert miss_s = '1' and update_s = '1' and clear_z_s = '1'
            and clear_n_s = '0' and target_s = x"004" and pc_add_s = x"022"
            report "static taken JZ failed" severity failure;
        pred_taken <= '1';
        wait for 1 ns;
        assert miss_d = '0' and taken_d = '1'
            report "correct dynamic taken prediction failed" severity failure;
        z <= '0';
        wait for 1 ns;
        assert miss_s = '0' and miss_d = '1' and target_d = x"022"
            and clear_z_d = '0' report "dynamic not-taken recovery failed" severity failure;
        jump_sel <= JMP_UNCOND;
        wait for 1 ns;
        assert miss_s = '1' and miss_d = '0' and update_s = '0'
            report "JMP prediction/training failed" severity failure;
        jump_sel <= JMP_N; n <= '1'; pred_taken <= '0';
        wait for 1 ns;
        assert clear_n_s = '1' and clear_z_s = '0' and clear_c_s = '0'
            report "taken JN cleared wrong flag" severity failure;
        jump_sel <= JMP_C; n <= '0'; c <= '1';
        wait for 1 ns;
        assert clear_c_s = '1' and clear_n_s = '0'
            report "taken JC cleared wrong flag" severity failure;
        ex2_v <= '0';
        wait for 1 ns;
        assert miss_s = '0' and miss_d = '0' and update_s = '0'
            and clear_z_s = '0' report "invalid branch side effect" severity failure;
        int_op <= INT_HW;
        wait for 1 ns;
        assert pc_add_s = x"020" report "HW interrupt PC+0 failed" severity failure;
        int_op <= INT_SW1;
        wait for 1 ns;
        assert pc_add_s = x"021" report "SW interrupt PC+1 failed" severity failure;

        ex2_v <= '1'; st_op <= '1'; push_call_int <= '1';
        rw_in <= '1'; read_in <= '1'; valid_in <= '1';
        result_in <= x"12345678"; dest_in <= "101";
        wait for 1 ns;
        assert sp_addr = x"FFF" report "push did not address old SP" severity failure;
        clk <= '1'; wait for 1 ns;
        assert sp = x"00000FFE" and sp_addr = x"FFE"
            report "push did not decrement SP once" severity failure;
        assert rw_out = '1' and read_out = '1' and valid_out = '1'
            and result_out = x"12345678" and dest_out = "101"
            report "EX2/MEM response controls not aligned" severity failure;
        clk <= '0'; wait for 1 ns;
        global_en <= '0'; valid_in <= '0'; ex2_v <= '0';
        clk <= '1'; wait for 1 ns;
        assert sp = x"00000FFE" and valid_out = '1'
            report "halt enable failed to hold state" severity failure;
        clk <= '0'; wait for 1 ns;
        rst <= '1'; wait for 1 ns;
        assert sp = x"00000FFF" and valid_out = '0' and read_out = '0'
            report "reset while halted failed" severity failure;
        rst <= '0'; global_en <= '1'; ex2_v <= '0'; st_op <= '1';
        push_call_int <= '0'; wait for 1 ns;
        assert sp_addr = x"000" report "pop address not SP+1" severity failure;
        clk <= '1'; wait for 1 ns;
        assert sp = x"00000FFF" and valid_out = '0'
            report "invalid instruction changed stack or valid bit" severity failure;
        clk <= '0'; wait for 1 ns;
        ex2_v <= '1'; push_call_int <= '1';
        wait for 1 ns; -- Set up the direction and combinational SP input before the edge.
        assert sp_addr = x"FFF" report "wrong stack address before push" severity failure;
        clk <= '1'; wait for 1 ns;
        assert sp = x"00000FFE" report "push did not commit before pop" severity failure;
        clk <= '0'; push_call_int <= '0'; wait for 1 ns;
        assert sp_addr = x"FFF" report "pop did not read saved word" severity failure;
        clk <= '1'; wait for 1 ns;
        assert sp = x"00000FFF" report "pop did not restore SP" severity failure;

        report "PASS tb_ex2_units" severity note;
        wait;
    end process stimulus_proc;
end architecture sim;
