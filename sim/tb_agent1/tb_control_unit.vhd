--=============================================================================
-- File    : sim/tb_agent1/tb_control_unit.vhd
-- Owner   : Member 1 (Unit 03). Self-checking testbench for control_unit.vhd
-- Standard: VHDL-93 (ModelSim -93 / GHDL)
--
-- Verifies:
--   1. Every row of the 29-instruction Master truth table (all 22 outputs).
--   2. SWAP Phase 0 (PASS_B=0101) vs Phase 1 (PASS_A=1101).
--   3. IN (mem_to_reg='0'), OUT (PASS_B, alu_src_b='0'), SETC (1001, ccr=01),
--      CMP (reg_write='0'), LDM (reads_ra='0').
--   4. id_valid = '0' forces all stage controls to '0' while keeping HDU
--      raw helpers (w_2word, is_sw_int, is_ret_rti, reads_ra, reads_rb) pure.
--   5. Interrupt overrides int_inject_uop1 and int_inject_uop2 (HW, SW0, SW1)
--      suppress stale HLT/SWAP opcodes even when id_valid = '0' or '1'.
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;
use work.isa_pkg.all;

entity tb_control_unit is
end entity tb_control_unit;

architecture sim of tb_control_unit is

    signal id_valid        : std_logic := '0';
    signal opcode          : opcode_type := (others => '0');
    signal funct           : funct_type := (others => '0');
    signal int_idx         : std_logic := '0';
    signal swap_phase      : std_logic := '0';
    signal int_inject_uop1 : std_logic := '0';
    signal int_inject_uop2 : std_logic := '0';
    signal int_op_override : int_op_type := INT_NONE;

    signal alu_op          : alu_op_type;
    signal ccr_en          : ccr_en_type;
    signal in_en           : std_logic;
    signal alu_src_b       : std_logic;
    signal is_swap         : std_logic;

    signal jump_sel        : jump_sel_type;
    signal br_c            : std_logic;
    signal mem_addr_sel    : maddr_sel_type;
    signal mem_data_sel    : mdata_sel_type;
    signal st_op           : std_logic;
    signal push_call_int   : std_logic;
    signal is_call         : std_logic;

    signal mem_read        : std_logic;
    signal mem_write       : std_logic;
    signal out_en          : std_logic;
    signal load_pc_mem     : std_logic;
    signal is_ret          : std_logic;
    signal is_rti          : std_logic;

    signal reg_write       : std_logic;
    signal mem_to_reg      : std_logic;
    signal is_hlt          : std_logic;
    signal int_op_out      : int_op_type;

    signal w_2word         : std_logic;
    signal is_sw_int       : std_logic;
    signal is_ret_rti      : std_logic;
    signal reads_ra        : std_logic;
    signal reads_rb        : std_logic;

begin

    dut_inst : entity work.control_unit
        port map (
            id_valid        => id_valid,
            opcode          => opcode,
            funct           => funct,
            int_idx         => int_idx,
            swap_phase      => swap_phase,
            int_inject_uop1 => int_inject_uop1,
            int_inject_uop2 => int_inject_uop2,
            int_op_override => int_op_override,
            alu_op          => alu_op,
            ccr_en          => ccr_en,
            in_en           => in_en,
            alu_src_b       => alu_src_b,
            is_swap         => is_swap,
            jump_sel        => jump_sel,
            br_c            => br_c,
            mem_addr_sel    => mem_addr_sel,
            mem_data_sel    => mem_data_sel,
            st_op           => st_op,
            push_call_int   => push_call_int,
            is_call         => is_call,
            mem_read        => mem_read,
            mem_write       => mem_write,
            out_en          => out_en,
            load_pc_mem     => load_pc_mem,
            is_ret          => is_ret,
            is_rti          => is_rti,
            reg_write       => reg_write,
            mem_to_reg      => mem_to_reg,
            is_hlt          => is_hlt,
            int_op_out      => int_op_out,
            w_2word         => w_2word,
            is_sw_int       => is_sw_int,
            is_ret_rti      => is_ret_rti,
            reads_ra        => reads_ra,
            reads_rb        => reads_rb
        );

    stim_proc : process
        variable checks_v : integer := 0;
        variable errors_v : integer := 0;

        procedure check_ctrl(
            label_v         : in string;
            e_alu_op        : in alu_op_type    := ALU_ADD;
            e_ccr_en        : in ccr_en_type    := CCR_NONE;
            e_in_en         : in std_logic      := '0';
            e_alu_src_b     : in std_logic      := '0';
            e_is_swap       : in std_logic      := '0';
            e_jump_sel      : in jump_sel_type  := JMP_Z;
            e_br_c          : in std_logic      := '0';
            e_maddr_sel     : in maddr_sel_type := MADDR_ALU;
            e_mdata_sel     : in mdata_sel_type := MDATA_R2;
            e_st_op         : in std_logic      := '0';
            e_push_call_int : in std_logic      := '0';
            e_is_call       : in std_logic      := '0';
            e_mem_read      : in std_logic      := '0';
            e_mem_write     : in std_logic      := '0';
            e_out_en        : in std_logic      := '0';
            e_load_pc_mem   : in std_logic      := '0';
            e_is_ret        : in std_logic      := '0';
            e_is_rti        : in std_logic      := '0';
            e_reg_write     : in std_logic      := '0';
            e_mem_to_reg    : in std_logic      := '0';
            e_is_hlt        : in std_logic      := '0';
            e_int_op_out    : in int_op_type    := INT_NONE;
            e_w_2word       : in std_logic      := '0';
            e_is_sw_int     : in std_logic      := '0';
            e_is_ret_rti    : in std_logic      := '0';
            e_reads_ra      : in std_logic      := '0';
            e_reads_rb      : in std_logic      := '0'
        ) is
        begin
            checks_v := checks_v + 1;
            if alu_op        /= e_alu_op        or
               ccr_en        /= e_ccr_en        or
               in_en         /= e_in_en         or
               alu_src_b     /= e_alu_src_b     or
               is_swap       /= e_is_swap       or
               jump_sel      /= e_jump_sel      or
               br_c          /= e_br_c          or
               mem_addr_sel  /= e_maddr_sel     or
               mem_data_sel  /= e_mdata_sel     or
               st_op         /= e_st_op         or
               push_call_int /= e_push_call_int or
               is_call       /= e_is_call       or
               mem_read      /= e_mem_read      or
               mem_write     /= e_mem_write     or
               out_en        /= e_out_en        or
               load_pc_mem   /= e_load_pc_mem   or
               is_ret        /= e_is_ret        or
               is_rti        /= e_is_rti        or
               reg_write     /= e_reg_write     or
               mem_to_reg    /= e_mem_to_reg    or
               is_hlt        /= e_is_hlt        or
               int_op_out    /= e_int_op_out    or
               w_2word       /= e_w_2word       or
               is_sw_int     /= e_is_sw_int     or
               is_ret_rti    /= e_is_ret_rti    or
               reads_ra      /= e_reads_ra      or
               reads_rb      /= e_reads_rb      then
                errors_v := errors_v + 1;
                report "FAIL [" & label_v & "]" severity error;
            end if;
        end procedure check_ctrl;

        procedure drive(
            v_valid  : in std_logic;
            v_op     : in opcode_type;
            v_fn     : in funct_type := (others => '0');
            v_iidx   : in std_logic := '0';
            v_sphase : in std_logic := '0';
            v_u1     : in std_logic := '0';
            v_u2     : in std_logic := '0';
            v_iovr   : in int_op_type := INT_NONE
        ) is
        begin
            id_valid        <= v_valid;
            opcode          <= v_op;
            funct           <= v_fn;
            int_idx         <= v_iidx;
            swap_phase      <= v_sphase;
            int_inject_uop1 <= v_u1;
            int_inject_uop2 <= v_u2;
            int_op_override <= v_iovr;
        end procedure drive;

    begin
        -- 1. NOP
        drive('1', OP_NOP); wait for 1 ns;
        check_ctrl("NOP");

        -- 2. SETC
        drive('1', OP_SETC); wait for 1 ns;
        check_ctrl("SETC", e_alu_op => ALU_SETC, e_ccr_en => CCR_C_ONLY);

        -- 3. HLT
        drive('1', OP_HLT); wait for 1 ns;
        check_ctrl("HLT", e_is_hlt => '1');

        -- 4a. SWAP Phase 0 (PASS_B)
        drive('1', OP_SWAP, v_sphase => '0'); wait for 1 ns;
        check_ctrl("SWAP_P0", e_alu_op => ALU_PASS_B, e_is_swap => '1',
                   e_reg_write => '1', e_reads_ra => '1', e_reads_rb => '1');

        -- 4b. SWAP Phase 1 (PASS_A)
        drive('1', OP_SWAP, v_sphase => '1'); wait for 1 ns;
        check_ctrl("SWAP_P1", e_alu_op => ALU_PASS_A, e_is_swap => '1',
                   e_reg_write => '1', e_reads_ra => '1', e_reads_rb => '1');

        -- 5. LDD
        drive('1', OP_LDD); wait for 1 ns;
        check_ctrl("LDD", e_alu_op => ALU_PASS_B, e_alu_src_b => '1',
                   e_mem_read => '1', e_maddr_sel => MADDR_ALU,
                   e_reg_write => '1', e_mem_to_reg => '1',
                   e_w_2word => '1', e_reads_ra => '1');

        -- 6. IN (critical: mem_to_reg = '0')
        drive('1', OP_IN); wait for 1 ns;
        check_ctrl("IN", e_in_en => '1', e_reg_write => '1', e_mem_to_reg => '0');

        -- 7. POP
        drive('1', OP_POP); wait for 1 ns;
        check_ctrl("POP", e_mem_read => '1', e_maddr_sel => MADDR_SP,
                   e_st_op => '1', e_push_call_int => '0',
                   e_reg_write => '1', e_mem_to_reg => '1');

        -- 8. STD
        drive('1', OP_STD); wait for 1 ns;
        check_ctrl("STD", e_alu_op => ALU_PASS_B, e_alu_src_b => '1',
                   e_mem_write => '1', e_maddr_sel => MADDR_ALU,
                   e_mdata_sel => MDATA_R2,
                   e_w_2word => '1', e_reads_ra => '1', e_reads_rb => '1');

        -- 9. OUT (PASS_B on Rb)
        drive('1', OP_OUT); wait for 1 ns;
        check_ctrl("OUT", e_alu_op => ALU_PASS_B, e_alu_src_b => '0',
                   e_out_en => '1', e_reads_rb => '1');

        -- 10. PUSH
        drive('1', OP_PUSH); wait for 1 ns;
        check_ctrl("PUSH", e_mem_write => '1', e_maddr_sel => MADDR_SP,
                   e_mdata_sel => MDATA_R2, e_st_op => '1',
                   e_push_call_int => '1', e_reads_rb => '1');

        -- 11. JZ
        drive('1', OP_JZ); wait for 1 ns;
        check_ctrl("JZ", e_alu_op => ALU_PASS_B, e_alu_src_b => '1',
                   e_br_c => '1', e_jump_sel => JMP_Z, e_w_2word => '1');

        -- 12. JN
        drive('1', OP_JN); wait for 1 ns;
        check_ctrl("JN", e_alu_op => ALU_PASS_B, e_alu_src_b => '1',
                   e_br_c => '1', e_jump_sel => JMP_N, e_w_2word => '1');

        -- 13. JC
        drive('1', OP_JC); wait for 1 ns;
        check_ctrl("JC", e_alu_op => ALU_PASS_B, e_alu_src_b => '1',
                   e_br_c => '1', e_jump_sel => JMP_C, e_w_2word => '1');

        -- 14. JMP
        drive('1', OP_JMP); wait for 1 ns;
        check_ctrl("JMP", e_alu_op => ALU_PASS_B, e_alu_src_b => '1',
                   e_br_c => '1', e_jump_sel => JMP_UNCOND, e_w_2word => '1');

        -- 15. CALL
        drive('1', OP_CALL); wait for 1 ns;
        check_ctrl("CALL", e_alu_op => ALU_PASS_B, e_alu_src_b => '1',
                   e_br_c => '1', e_jump_sel => JMP_UNCOND, e_is_call => '1',
                   e_mem_write => '1', e_maddr_sel => MADDR_SP,
                   e_mdata_sel => MDATA_PC2, e_st_op => '1',
                   e_push_call_int => '1', e_w_2word => '1');

        -- 16. RET
        drive('1', OP_RET); wait for 1 ns;
        check_ctrl("RET", e_mem_read => '1', e_maddr_sel => MADDR_SP,
                   e_st_op => '1', e_push_call_int => '0',
                   e_load_pc_mem => '1', e_is_ret => '1', e_is_ret_rti => '1');

        -- 17. RTI
        drive('1', OP_RTI); wait for 1 ns;
        check_ctrl("RTI", e_mem_read => '1', e_maddr_sel => MADDR_SP,
                   e_st_op => '1', e_push_call_int => '0',
                   e_load_pc_mem => '1', e_is_rti => '1', e_is_ret_rti => '1');

        -- 18. INT 0 / INT 1 (raw opcode without inject)
        drive('1', OP_INT, v_iidx => '0'); wait for 1 ns;
        check_ctrl("INT0_RAW", e_int_op_out => INT_SW0, e_is_sw_int => '1');

        drive('1', OP_INT, v_iidx => '1'); wait for 1 ns;
        check_ctrl("INT1_RAW", e_int_op_out => INT_SW1, e_is_sw_int => '1');

        -- 19. ADD
        drive('1', OP_ALU_R, FN_ADD); wait for 1 ns;
        check_ctrl("ADD", e_alu_op => ALU_ADD, e_ccr_en => CCR_ZNC,
                   e_reg_write => '1', e_reads_ra => '1', e_reads_rb => '1');

        -- 20. SUB
        drive('1', OP_ALU_R, FN_SUB); wait for 1 ns;
        check_ctrl("SUB", e_alu_op => ALU_SUB, e_ccr_en => CCR_ZNC,
                   e_reg_write => '1', e_reads_ra => '1', e_reads_rb => '1');

        -- 21. CMP (reg_write = '0')
        drive('1', OP_ALU_R, FN_CMP); wait for 1 ns;
        check_ctrl("CMP", e_alu_op => ALU_SUB, e_ccr_en => CCR_ZNC,
                   e_reg_write => '0', e_reads_ra => '1', e_reads_rb => '1');

        -- 22. AND
        drive('1', OP_ALU_R, FN_AND); wait for 1 ns;
        check_ctrl("AND", e_alu_op => ALU_AND, e_ccr_en => CCR_ZN,
                   e_reg_write => '1', e_reads_ra => '1', e_reads_rb => '1');

        -- 23. NOT (reads_rb = '0')
        drive('1', OP_ALU_R, FN_NOT); wait for 1 ns;
        check_ctrl("NOT", e_alu_op => ALU_NOT, e_ccr_en => CCR_ZN,
                   e_reg_write => '1', e_reads_ra => '1', e_reads_rb => '0');

        -- 24. INC (reads_rb = '0')
        drive('1', OP_ALU_R, FN_INC); wait for 1 ns;
        check_ctrl("INC", e_alu_op => ALU_INC, e_ccr_en => CCR_ZNC,
                   e_reg_write => '1', e_reads_ra => '1', e_reads_rb => '0');

        -- 25. MOV (PASS_A)
        drive('1', OP_ALU_R, FN_MOV_LDM); wait for 1 ns;
        check_ctrl("MOV", e_alu_op => ALU_PASS_A, e_ccr_en => CCR_NONE,
                   e_reg_write => '1', e_reads_ra => '1', e_reads_rb => '0');

        -- 26. IADD
        drive('1', OP_ALU_I, FN_ADD); wait for 1 ns;
        check_ctrl("IADD", e_alu_op => ALU_ADD, e_alu_src_b => '1',
                   e_ccr_en => CCR_ZNC, e_reg_write => '1',
                   e_w_2word => '1', e_reads_ra => '1');

        -- 27. LDM (reads_ra = '0'!)
        drive('1', OP_ALU_I, FN_MOV_LDM); wait for 1 ns;
        check_ctrl("LDM", e_alu_op => ALU_PASS_B, e_alu_src_b => '1',
                   e_ccr_en => CCR_NONE, e_reg_write => '1',
                   e_w_2word => '1', e_reads_ra => '0');

        -- 28. SHL
        drive('1', OP_ALU_I, FN_SHL); wait for 1 ns;
        check_ctrl("SHL", e_alu_op => ALU_SHL, e_alu_src_b => '1',
                   e_ccr_en => CCR_ZNC, e_reg_write => '1',
                   e_w_2word => '1', e_reads_ra => '1');

        -- 29. SHR (CCR_ZN preserves C)
        drive('1', OP_ALU_I, FN_SHR); wait for 1 ns;
        check_ctrl("SHR", e_alu_op => ALU_SHR, e_alu_src_b => '1',
                   e_ccr_en => CCR_ZN, e_reg_write => '1',
                   e_w_2word => '1', e_reads_ra => '1');

        -- 30. id_valid = '0' forces all controls to '0', helpers stay pure
        drive('0', OP_STD); wait for 1 ns;
        check_ctrl("INVALID_STD", e_w_2word => '1', e_reads_ra => '1', e_reads_rb => '1');

        drive('0', OP_HLT); wait for 1 ns;
        check_ctrl("INVALID_HLT");

        -- 31. Interrupt uop 1 override (HW INT) suppresses stale HLT opcode
        drive('0', OP_HLT, v_u1 => '1', v_iovr => INT_HW); wait for 1 ns;
        check_ctrl("HW_INT_UOP1_OVER_HLT",
                   e_mem_write => '1', e_st_op => '1', e_push_call_int => '1',
                   e_maddr_sel => MADDR_SP, e_mdata_sel => MDATA_INT,
                   e_int_op_out => INT_HW);

        -- 32. Interrupt uop 2 override (HW INT) suppresses stale SWAP opcode
        drive('0', OP_SWAP, v_u2 => '1', v_iovr => INT_HW); wait for 1 ns;
        check_ctrl("HW_INT_UOP2_OVER_SWAP",
                   e_mem_read => '1', e_load_pc_mem => '1',
                   e_maddr_sel => MADDR_INT, e_int_op_out => INT_HW,
                   e_reads_ra => '1', e_reads_rb => '1');

        -- 33. SW INT 0 uop 1 & uop 2 overrides (id_valid = '1', opcode = OP_INT)
        drive('1', OP_INT, v_iidx => '0', v_u1 => '1', v_iovr => INT_SW0); wait for 1 ns;
        check_ctrl("SW_INT0_UOP1",
                   e_mem_write => '1', e_st_op => '1', e_push_call_int => '1',
                   e_maddr_sel => MADDR_SP, e_mdata_sel => MDATA_INT,
                   e_int_op_out => INT_SW0, e_is_sw_int => '1');

        drive('1', OP_INT, v_iidx => '1', v_u2 => '1', v_iovr => INT_SW1); wait for 1 ns;
        check_ctrl("SW_INT1_UOP2",
                   e_mem_read => '1', e_load_pc_mem => '1',
                   e_maddr_sel => MADDR_INT, e_int_op_out => INT_SW1,
                   e_is_sw_int => '1');

        if errors_v = 0 then
            report "PASS: tb_control_unit (" & integer'image(checks_v) & " checks, 0 errors)" severity note;
        else
            report "FAIL: tb_control_unit (" & integer'image(errors_v) & " / " & integer'image(checks_v) & " failed)" severity failure;
        end if;

        wait;
    end process stim_proc;

end architecture sim;
