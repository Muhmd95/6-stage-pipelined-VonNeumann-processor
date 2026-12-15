--=============================================================================
-- File   : sim/tb_agent3/tb_ex2_edge_cases.vhd
-- Owner  : Agent 3 (independent edge-case review of PR #8, Member 4 EX2).
--          Instantiates Agent 4 RTL from rtl/execute2/ read-only; those files
--          are not in this repo until PR #8 merges, so compile them first
--          (see guarded block at the end of run_agent3.do).
--
-- Contract: docs/units/07_Execute2_Stage_EX2.md + Master SSOT.
--
-- Coverage beyond sim/tb/tb_ex2_units.vhd (PR #8):
--   * target_adder: br_c ignoring extreme R1 values, 0xFFF/0x1000 boundary,
--     over-range truncation (e2_add_full high bits kept visible on purpose).
--   * branch_unit: exhaustive jump_sel x flag x pred_taken loop (static AND
--     dynamic) against Unit 07 reference equations, ex2_v/br_c gating,
--     pc_add wraparound at 0xFFF, branch_taken NOT qualified by ex2_v
--     (Unit 07 literal equation; top-level must qualify it).
--   * stack_pointer: hold conditions, empty-stack pop (reads 0x000 today),
--     push underflow past SP=0 (4095 pushes), async reset while halted.
--   * ex2_mem_reg: 44-bit walking patterns, hold on global_en=0,
--     v_in=0 still latches control bits (MEM must qualify by v_out),
--     async reset while halted.
--   * ccr boundary: branch_unit ex2_clr_* looped into rtl/execute1/ccr.vhd;
--     taken-branch flag clear is self-terminating, EX1 write beats EX2
--     clear (Master CCR priority 3 > 4), RTI restore beats both.
--
-- Expected values below follow Unit 07 / Master literally. Where the RTL
-- behaviour is a documented hazard (SP wrap, address truncation), the bench
-- checks the actual behaviour and the review report flags it.
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.isa_pkg.all;
use work.tb_pkg.all;

entity tb_ex2_edge_cases is
end entity tb_ex2_edge_cases;

architecture sim of tb_ex2_edge_cases is

    signal clk        : std_logic := '0';
    signal rst        : std_logic := '1';
    signal global_en  : std_logic := '0';

    -- target_adder (br_c shared with branch_unit: same EX1/EX2 net in top)
    signal r1_fwd     : std_logic_vector(31 downto 0) := (others => '0');
    signal adder_alu  : std_logic_vector(31 downto 0) := (others => '0');
    signal br_c       : std_logic := '0';
    signal e2_full    : std_logic_vector(31 downto 0);
    signal e2_addr    : std_logic_vector(11 downto 0);

    -- branch_unit x2 (static + dynamic)
    signal ex2_v      : std_logic := '0';
    signal jump_sel   : std_logic_vector(1 downto 0) := "00";
    signal b_z, b_n, b_c : std_logic := '0';
    signal pred_taken : std_logic := '0';
    signal ex2_pc     : std_logic_vector(11 downto 0) := (others => '0');
    signal int_op     : std_logic_vector(1 downto 0) := "00";
    signal br_dst     : std_logic_vector(11 downto 0) := (others => '0');
    signal target_s   : std_logic_vector(11 downto 0);
    signal taken_s1, update_s1, miss_s1, clrz_s, clrn_s, clrc_s : std_logic;
    signal taken_d1, update_d1, miss_d1, clrz_d, clrn_d, clrc_d : std_logic;
    signal pc_add_s, target_d, pc_add_d : std_logic_vector(11 downto 0);

    -- stack_pointer
    signal st_op      : std_logic := '0';
    signal push_call  : std_logic := '0';
    signal sp_out     : std_logic_vector(31 downto 0);
    signal sp_addr    : std_logic_vector(11 downto 0);

    -- ex2_mem_reg
    signal em_rw_i, em_mr_i, em_read_i, em_out_i : std_logic := '0';
    signal em_loadpc_i, em_ret_i, em_rti_i, em_hlt_i : std_logic := '0';
    signal em_alu_i   : std_logic_vector(31 downto 0) := (others => '0');
    signal em_rdst_i  : std_logic_vector(2 downto 0) := "000";
    signal em_v_i     : std_logic := '0';
    signal em_rw_o, em_mr_o, em_read_o, em_out_o : std_logic;
    signal em_loadpc_o, em_ret_o, em_rti_o, em_hlt_o, em_v_o : std_logic;
    signal em_alu_o   : std_logic_vector(31 downto 0);
    signal em_rdst_o  : std_logic_vector(2 downto 0);

    -- ccr boundary loop (branch_loop clr_* -> ccr)
    signal l_v        : std_logic := '0';
    signal l_brc      : std_logic := '0';
    signal l_js       : std_logic_vector(1 downto 0) := "00";
    signal l_taken    : std_logic;
    signal l_update   : std_logic;
    signal l_miss     : std_logic;
    signal l_target   : std_logic_vector(11 downto 0);
    signal l_pcadd    : std_logic_vector(11 downto 0);
    signal l_clrz, l_clrn, l_clrc : std_logic;
    signal ccr_ex1_valid : std_logic := '0';
    signal ccr_en     : std_logic_vector(1 downto 0) := "00";
    signal alu_z, alu_n, alu_c : std_logic := '0';
    signal rti_valid  : std_logic := '0';
    signal rti_flags  : std_logic_vector(2 downto 0) := "000";
    signal z_out, n_out, c_out : std_logic;

    function b2s (b : integer) return std_logic is
    begin
        if b = 1 then return '1'; else return '0'; end if;
    end function b2s;

begin

    adder_inst : entity work.target_adder
        port map (r1_fwd => r1_fwd, alu_out => adder_alu, br_c => br_c,
                  e2_add_full => e2_full, e2_add_addr => e2_addr);

    branch_s : entity work.branch_unit
        generic map (DYNAMIC_PREDICT => false)
        port map (ex2_v => ex2_v, br_c => br_c, jump_sel => jump_sel,
                  ccr_z => b_z, ccr_n => b_n, ccr_c => b_c,
                  ex2_pred_taken => pred_taken, ex2_pc => ex2_pc,
                  ex2_int_op => int_op, br_dst => br_dst,
                  branch_taken => taken_s1, update_en => update_s1,
                  mispredict => miss_s1, ex2_target => target_s,
                  pc_add => pc_add_s,
                  ex2_clr_z => clrz_s, ex2_clr_n => clrn_s, ex2_clr_c => clrc_s);

    branch_d : entity work.branch_unit
        generic map (DYNAMIC_PREDICT => true)
        port map (ex2_v => ex2_v, br_c => br_c, jump_sel => jump_sel,
                  ccr_z => b_z, ccr_n => b_n, ccr_c => b_c,
                  ex2_pred_taken => pred_taken, ex2_pc => ex2_pc,
                  ex2_int_op => int_op, br_dst => br_dst,
                  branch_taken => taken_d1, update_en => update_d1,
                  mispredict => miss_d1, ex2_target => target_d,
                  pc_add => pc_add_d,
                  ex2_clr_z => clrz_d, ex2_clr_n => clrn_d, ex2_clr_c => clrc_d);

    sp_inst : entity work.stack_pointer
        port map (clk => clk, rst => rst, global_en => global_en,
                  ex2_v => ex2_v, st_op => st_op, push_call_int => push_call,
                  sp_out => sp_out, sp_mem_addr => sp_addr);

    em_inst : entity work.ex2_mem_reg
        port map (clk => clk, rst => rst, global_en => global_en,
                  reg_write_in => em_rw_i, mem_to_reg_in => em_mr_i,
                  mem_read_in => em_read_i, out_en_in => em_out_i,
                  load_pc_mem_in => em_loadpc_i, is_ret_in => em_ret_i,
                  is_rti_in => em_rti_i, is_hlt_in => em_hlt_i,
                  alu_out_in => em_alu_i, rdst_in => em_rdst_i, v_in => em_v_i,
                  reg_write_out => em_rw_o, mem_to_reg_out => em_mr_o,
                  mem_read_out => em_read_o, out_en_out => em_out_o,
                  load_pc_mem_out => em_loadpc_o, is_ret_out => em_ret_o,
                  is_rti_out => em_rti_o, is_hlt_out => em_hlt_o,
                  alu_out_out => em_alu_o, rdst_out => em_rdst_o,
                  v_out => em_v_o);

    branch_loop : entity work.branch_unit
        generic map (DYNAMIC_PREDICT => false)
        port map (ex2_v => l_v, br_c => l_brc, jump_sel => l_js,
                  ccr_z => z_out, ccr_n => n_out, ccr_c => c_out,
                  ex2_pred_taken => '0', ex2_pc => x"010",
                  ex2_int_op => "00", br_dst => x"100",
                  branch_taken => l_taken, update_en => l_update,
                  mispredict => l_miss, ex2_target => l_target,
                  pc_add => l_pcadd,
                  ex2_clr_z => l_clrz, ex2_clr_n => l_clrn,
                  ex2_clr_c => l_clrc);

    ccr_inst : entity work.ccr
        port map (clk => clk, rst => rst, global_en => global_en,
                  ex1_valid => ccr_ex1_valid, ccr_en => ccr_en,
                  alu_z => alu_z, alu_n => alu_n, alu_c => alu_c,
                  ex2_clr_z => l_clrz, ex2_clr_n => l_clrn,
                  ex2_clr_c => l_clrc,
                  rti_valid => rti_valid, rti_flags => rti_flags,
                  z_out => z_out, n_out => n_out, c_out => c_out);

    stim : process
        variable js_i, fz, fn, fc, pr, idx, io_i, pc_i : integer;
        variable cond_v, taken_v, upd_v, clr_en_v : std_logic;
        variable clrz_v, clrn_v, clrc_v : std_logic;
        variable exp_pc : integer;
        variable walk : unsigned(31 downto 0);

        procedure tick is
        begin
            clk <= '1'; wait for 5 ns;
            clk <= '0'; wait for 5 ns;
        end procedure tick;
    begin
        wait for 1 ns;

        ------------------------------------------------------------------
        -- A. target_adder (combinational)
        ------------------------------------------------------------------
        br_c <= '0'; r1_fwd <= x"00000100"; adder_alu <= x"00000004";
        wait for 1 ns;
        check_slv(e2_full, x"00000104", "A1 LDD base+off full");
        check_slv(e2_addr, x"104", "A1 addr");

        r1_fwd <= x"00000000"; adder_alu <= x"00000010";
        wait for 1 ns;
        check_slv(e2_addr, x"010", "A2 zero base");

        br_c <= '1'; r1_fwd <= x"FFFFFFFF"; adder_alu <= x"00000004";
        wait for 1 ns;
        check_slv(e2_full, x"00000004", "A3 absolute ignores extreme R1");

        r1_fwd <= x"00000100"; adder_alu <= x"00000FFF";
        wait for 1 ns;
        check_slv(e2_addr, x"FFF", "A4 max branch target");

        br_c <= '0'; r1_fwd <= x"00000100"; adder_alu <= x"FFFFFFFC";
        wait for 1 ns;
        check_slv(e2_full, x"000000FC", "A5 negative offset wraps to FC");

        -- Over-range: full keeps bit12, addr truncates to 0x000. Unit 07
        -- requires an assertion on full(31:12)=0; RTL has only a comment.
        r1_fwd <= x"00001000"; adder_alu <= x"00000000";
        wait for 1 ns;
        check_slv(e2_full, x"00001000", "A6 over-range full bit12 set");
        check_slv(e2_addr, x"000", "A6 over-range addr truncates to 000");

        r1_fwd <= x"00000800"; adder_alu <= x"000007FF";
        wait for 1 ns;
        check_slv(e2_addr, x"FFF", "A7 top of RAM");

        r1_fwd <= x"FFFFF000"; adder_alu <= x"00001000";
        wait for 1 ns;
        check_slv(e2_full, x"00000000", "A8 32-bit sum wraps to zero");
        check_slv(e2_addr, x"000", "A8 addr");

        br_c <= '1'; adder_alu <= x"00001000";
        wait for 1 ns;
        check_slv(e2_full, x"00001000", "A9 absolute target over-range");
        check_slv(e2_addr, x"000", "A9 addr truncates");

        ------------------------------------------------------------------
        -- B. branch_unit exhaustive (Unit 07 reference equations)
        ------------------------------------------------------------------
        ex2_v <= '1'; br_c <= '1';
        ex2_pc <= x"020"; int_op <= INT_NONE; br_dst <= x"123";
        for js_i in 0 to 3 loop
            jump_sel <= std_logic_vector(to_unsigned(js_i, 2));
            for fz in 0 to 1 loop
                for fn in 0 to 1 loop
                    for fc in 0 to 1 loop
                        b_z <= b2s(fz); b_n <= b2s(fn); b_c <= b2s(fc);
                        if js_i = 0 then cond_v := b2s(fz);
                        elsif js_i = 1 then cond_v := b2s(fn);
                        elsif js_i = 2 then cond_v := b2s(fc);
                        else cond_v := '1'; end if;
                        taken_v := cond_v;            -- br_c = ex2_v = '1'
                        if js_i /= 3 then upd_v := '1'; else upd_v := '0'; end if;
                        clr_en_v := upd_v and taken_v;
                        if js_i = 0 then clrz_v := clr_en_v; else clrz_v := '0'; end if;
                        if js_i = 1 then clrn_v := clr_en_v; else clrn_v := '0'; end if;
                        if js_i = 2 then clrc_v := clr_en_v; else clrc_v := '0'; end if;
                        for pr in 0 to 1 loop
                            pred_taken <= b2s(pr);
                            wait for 1 ns;
                            check_sl(taken_s1, taken_v, "B taken_s");
                            check_sl(taken_d1, taken_v, "B taken_d");
                            check_sl(update_s1, upd_v, "B update_s");
                            check_sl(update_d1, upd_v, "B update_d");
                            check_sl(miss_s1, taken_v, "B miss static = taken");
                            check_sl(miss_d1, b2s(pr) xor taken_v, "B miss dyn");
                            check_sl(clrz_s, clrz_v, "B clr_z");
                            check_sl(clrn_s, clrn_v, "B clr_n");
                            check_sl(clrc_s, clrc_v, "B clr_c");
                            check_sl(clrz_d, clrz_v, "B clr_z dyn");
                            check_slv(target_s, x"123", "B target static = dst");
                            if taken_v = '1' then
                                check_slv(target_d, x"123", "B target dyn taken");
                            else
                                check_slv(target_d, x"022", "B target dyn recovery pc+2");
                            end if;
                            check_slv(pc_add_s, x"022", "B pc_add NONE = +2");
                        end loop;
                    end loop;
                end loop;
            end loop;
        end loop;

        -- B2. Gating: ex2_v=0 kills mispredict/update/clr but NOT
        -- branch_taken (Unit 07 literal; predictor consumer must qualify).
        ex2_v <= '0'; br_c <= '1'; jump_sel <= JMP_Z;
        b_z <= '1'; b_n <= '0'; b_c <= '0'; pred_taken <= '0';
        wait for 1 ns;
        check_sl(taken_s1, '1', "B2 branch_taken ungated by v (documented)");
        check_sl(miss_s1, '0', "B2 mispredict gated by v");
        check_sl(update_s1, '0', "B2 update gated by v");
        check_sl(clrz_s, '0', "B2 clr gated by v");

        -- B3. br_c=0: nothing taken, dynamic target falls back to pc_add.
        ex2_v <= '1'; br_c <= '0';
        wait for 1 ns;
        check_sl(taken_s1, '0', "B3 taken 0 when br_c=0");
        check_sl(miss_s1, '0', "B3 miss 0");
        check_sl(update_s1, '0', "B3 update 0");
        check_slv(target_d, x"022", "B3 dyn target = pc_add when not taken");
        check_slv(target_s, x"123", "B3 static target = dst regardless");

        -- B4. pc_add for every int_op and wraparound PCs.
        ex2_v <= '1';
        for idx in 0 to 4 loop
            case idx is
                when 0 => pc_i := 16#FFF#;
                when 1 => pc_i := 16#FFE#;
                when 2 => pc_i := 0;
                when 3 => pc_i := 16#123#;
                when others => pc_i := 1;
            end case;
            ex2_pc <= std_logic_vector(to_unsigned(pc_i, 12));
            for io_i in 0 to 3 loop
                int_op <= std_logic_vector(to_unsigned(io_i, 2));
                if io_i = 1 then exp_pc := pc_i;
                elsif io_i = 2 or io_i = 3 then exp_pc := pc_i + 1;
                else exp_pc := pc_i + 2; end if;
                wait for 1 ns;
                check_slv(pc_add_s,
                          std_logic_vector(to_unsigned(exp_pc mod 4096, 12)),
                          "B4 pc_add int_op/pc wrap");
            end loop;
        end loop;

        ------------------------------------------------------------------
        -- C. stack_pointer (sequential)
        ------------------------------------------------------------------
        rst <= '1'; global_en <= '0';
        push_call <= '1'; st_op <= '1'; ex2_v <= '1';
        wait for 1 ns;
        check_slv(sp_out, x"00000FFF", "C1 reset SP=FFF async");
        check_slv(sp_addr, x"FFF", "C1 push addr = old SP");
        push_call <= '0';
        wait for 1 ns;
        check_slv(sp_addr, x"000", "C1 pop addr at FFF wraps to 000 (documented)");

        rst <= '0'; global_en <= '1';
        push_call <= '1'; st_op <= '1'; ex2_v <= '1';
        wait for 1 ns;
        check_slv(sp_addr, x"FFF", "C2 push1 addr FFF");
        tick;
        check_slv(sp_out, x"00000FFE", "C2 push1 SP=FFE");
        wait for 1 ns;
        check_slv(sp_addr, x"FFE", "C2 push2 addr FFE");
        tick;
        check_slv(sp_out, x"00000FFD", "C2 push2 SP=FFD");

        st_op <= '0';
        tick;
        check_slv(sp_out, x"00000FFD", "C3 st_op=0 holds SP");
        st_op <= '1'; ex2_v <= '0';
        tick;
        check_slv(sp_out, x"00000FFD", "C3 ex2_v=0 holds SP");
        ex2_v <= '1'; global_en <= '0';
        tick;
        check_slv(sp_out, x"00000FFD", "C3 global_en=0 holds SP");
        global_en <= '1';

        push_call <= '0';
        wait for 1 ns;
        check_slv(sp_addr, x"FFE", "C4 pop addr = SP+1 = FFE");
        tick;
        check_slv(sp_out, x"00000FFE", "C4 pop SP=FFE");
        wait for 1 ns;
        check_slv(sp_addr, x"FFF", "C4 pop2 addr FFF");
        tick;
        check_slv(sp_out, x"00000FFF", "C4 pop2 SP=FFF restored");

        -- Empty-stack pop: reads truncated SP+1 = 0x000 (M[0]) and SP
        -- leaves the 12-bit stack region. Behaviour checked, hazard
        -- flagged in the review report (Master defines no empty-stack op).
        wait for 1 ns;
        check_slv(sp_addr, x"000", "C5 empty pop addr 000 (documented)");
        tick;
        check_slv(sp_out, x"00001000", "C5 empty pop SP=0x1000 (documented)");
        push_call <= '1';
        wait for 1 ns;
        check_slv(sp_addr, x"000", "C6 push at 0x1000 addr 000");
        tick;
        check_slv(sp_out, x"00000FFF", "C6 push from 0x1000 wraps to FFF");

        -- Underflow: 4095 pushes from FFF reach SP=0, next wraps to -1.
        rst <= '1'; wait for 1 ns; rst <= '0';
        push_call <= '1'; st_op <= '1'; ex2_v <= '1'; global_en <= '1';
        for idx in 1 to 4095 loop
            tick;
        end loop;
        check_slv(sp_out, x"00000000", "C7 4095 pushes SP=0");
        wait for 1 ns;
        check_slv(sp_addr, x"000", "C7 push at SP=0 addr 000");
        tick;
        check_slv(sp_out, x"FFFFFFFF", "C7 push underflow SP=-1 (documented)");
        wait for 1 ns;
        check_slv(sp_addr, x"FFF", "C7 next push addr wraps to FFF");
        tick;
        check_slv(sp_out, x"FFFFFFFE", "C7 SP=-2");

        global_en <= '0'; rst <= '1';
        wait for 1 ns;
        check_slv(sp_out, x"00000FFF", "C8 async reset while halted SP=FFF");
        rst <= '0'; global_en <= '1';

        ------------------------------------------------------------------
        -- D. ex2_mem_reg (44-bit response register)
        ------------------------------------------------------------------
        rst <= '1';
        wait for 1 ns;
        check_sl(em_v_o, '0', "D1 reset v=0");
        check_sl(em_read_o, '0', "D1 reset mem_read=0");
        check_slv(em_alu_o, x"00000000", "D1 reset alu=0");
        check_slv(em_rdst_o, "000", "D1 reset rdst=0");
        rst <= '0';

        em_rw_i <= '1'; em_mr_i <= '0'; em_read_i <= '1'; em_out_i <= '0';
        em_loadpc_i <= '1'; em_ret_i <= '0'; em_rti_i <= '1'; em_hlt_i <= '0';
        em_v_i <= '1'; em_rdst_i <= "101";
        walk := x"00000001";
        for idx in 0 to 31 loop
            em_alu_i <= std_logic_vector(walk);
            tick;
            check_slv(em_alu_o, std_logic_vector(walk), "D2 alu walking bit");
            check_sl(em_read_o, '1', "D2 mem_read response qualifier held");
            check_sl(em_rw_o, '1', "D2 reg_write held");
            check_slv(em_rdst_o, "101", "D2 rdst held");
            check_sl(em_v_o, '1', "D2 v held");
            walk := walk(30 downto 0) & '0';
        end loop;

        -- Hold on global_en=0: outputs keep the last latched values.
        em_alu_i <= x"DEADBEEF"; em_rw_i <= '0'; em_v_i <= '0';
        global_en <= '0';
        tick;
        check_slv(em_alu_o, x"80000000", "D3 hold alu (last walking bit)");
        check_sl(em_rw_o, '1', "D3 hold reg_write");
        check_sl(em_v_o, '1', "D3 hold v");

        rst <= '1';
        wait for 1 ns;
        check_sl(em_v_o, '0', "D4 async reset while halted v=0");
        check_sl(em_read_o, '0', "D4 reset mem_read=0");
        check_slv(em_alu_o, x"00000000", "D4 reset alu=0");
        rst <= '0'; global_en <= '1';

        -- v_in=0 still latches: MEM stage must qualify by v_out.
        em_rw_i <= '1'; em_alu_i <= x"00000123"; em_v_i <= '0';
        em_rdst_i <= "010";
        tick;
        check_sl(em_rw_o, '1', "D5 v=0 entry still latches reg_write (documented)");
        check_sl(em_v_o, '0', "D5 v_out=0 consumer must qualify");
        check_slv(em_alu_o, x"00000123", "D5 alu latched anyway");

        ------------------------------------------------------------------
        -- E. ccr boundary: branch_loop clr_* into ccr
        ------------------------------------------------------------------
        rst <= '1';
        wait for 1 ns;
        rst <= '0'; global_en <= '1';
        l_v <= '0'; l_brc <= '0';
        ccr_ex1_valid <= '1'; ccr_en <= "11";
        alu_z <= '1'; alu_n <= '1'; alu_c <= '1';
        tick;
        check_sl(z_out, '1', "E1 preset Z");
        check_sl(n_out, '1', "E1 preset N");
        check_sl(c_out, '1', "E1 preset C");
        ccr_ex1_valid <= '0';

        -- Taken JN clears only N, and the clear self-terminates.
        l_js <= JMP_N; l_v <= '1'; l_brc <= '1';
        wait for 1 ns;
        check_sl(l_clrn, '1', "E2 clr_n on taken JN");
        check_sl(l_clrz, '0', "E2 no clr_z");
        check_sl(l_clrc, '0', "E2 no clr_c");
        tick;
        check_sl(n_out, '0', "E2 N cleared");
        check_sl(z_out, '1', "E2 Z kept");
        check_sl(c_out, '1', "E2 C kept");
        wait for 1 ns;
        check_sl(l_clrn, '0', "E2 clr_n self-terminates after clear");

        -- EX1 write to same bit beats EX2 clear (Master priority 3 > 4).
        l_js <= JMP_Z;
        ccr_ex1_valid <= '1'; ccr_en <= "11";
        alu_z <= '1'; alu_n <= '1'; alu_c <= '1';
        tick;
        check_sl(z_out, '1', "E3 preset Z=1 again");
        wait for 1 ns;
        check_sl(l_clrz, '1', "E3 clr_z combinationally active");
        tick;
        check_sl(z_out, '1', "E3 EX1 write beats EX2 clear");
        ccr_ex1_valid <= '0';
        tick;
        check_sl(z_out, '0', "E3 clear lands once EX1 idle");

        -- Not-taken JC (C=0) clears nothing.
        ccr_ex1_valid <= '1'; ccr_en <= "11";
        alu_z <= '1'; alu_n <= '1'; alu_c <= '0';
        tick;
        ccr_ex1_valid <= '0';
        l_js <= JMP_C;
        wait for 1 ns;
        check_sl(l_clrc, '0', "E4 no clr_c when not taken");
        tick;
        check_sl(z_out, '1', "E4 Z untouched");
        check_sl(c_out, '0', "E4 C stays 0");

        -- RTI restore beats EX2 clear: flags "101" = Z=1,N=0,C=1.
        l_js <= JMP_Z;   -- Z=1 so clr_z is active this cycle
        wait for 1 ns;
        check_sl(l_clrz, '1', "E5 clr_z active pre-RTI");
        rti_valid <= '1'; rti_flags <= "101";
        tick;
        check_sl(z_out, '1', "E5 RTI Z=1 beats clear");
        check_sl(n_out, '0', "E5 RTI N=0");
        check_sl(c_out, '1', "E5 RTI C=1");
        rti_valid <= '0'; l_brc <= '0'; l_v <= '0';

        end_suite("tb_ex2_edge_cases");
        wait;
    end process stim;

end architecture sim;
