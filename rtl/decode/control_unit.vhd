--=============================================================================
-- File    : rtl/decode/control_unit.vhd
-- Owner   : Member 1 (Units 01 + 03). Contract: docs/units/03_Decode_Stage_ID.md
-- Standard: VHDL-93 (Quartus Prime Lite 16.1 / 20.1.1 & ModelSim -93)
--
-- Combinational 29-instruction main decoder + interrupt micro-op override:
--   - Priority 1: int_inject_uop1 (HW or SW INT push {Z,N,C,0s,PC_save}).
--   - Priority 2: int_inject_uop2 (HW or SW INT load PC from vector M[1..3]).
--   - Priority 3: Normal decode when id_valid = '1'; all controls '0' when '0'.
--   - HDU helper outputs (w_2word, is_sw_int, is_ret_rti, reads_ra, reads_rb)
--     are decoded purely from raw opcode/funct with zero dependence on HDU
--     outputs to prevent any combinational loop.
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;
use work.isa_pkg.all;

entity control_unit is
    port (
        id_valid        : in  std_logic;
        opcode          : in  opcode_type;
        funct           : in  funct_type;
        int_idx         : in  std_logic;
        swap_phase      : in  std_logic;
        int_inject_uop1 : in  std_logic;
        int_inject_uop2 : in  std_logic;
        int_op_override : in  int_op_type;

        -- EX1 controls
        alu_op          : out alu_op_type;
        ccr_en          : out ccr_en_type;
        in_en           : out std_logic;
        alu_src_b       : out std_logic;
        is_swap         : out std_logic;

        -- EX2 controls
        jump_sel        : out jump_sel_type;
        br_c            : out std_logic;
        mem_addr_sel    : out maddr_sel_type;
        mem_data_sel    : out mdata_sel_type;
        st_op           : out std_logic;
        push_call_int   : out std_logic;
        is_call         : out std_logic;

        -- MEM controls
        mem_read        : out std_logic;
        mem_write       : out std_logic;
        out_en          : out std_logic;
        load_pc_mem     : out std_logic;
        is_ret          : out std_logic;
        is_rti          : out std_logic;

        -- WB & Misc
        reg_write       : out std_logic;
        mem_to_reg      : out std_logic;
        is_hlt          : out std_logic;
        int_op_out      : out int_op_type;

        -- HDU decode helpers (purely from raw opcode/funct, zero loop)
        w_2word         : out std_logic;
        is_sw_int       : out std_logic;
        is_ret_rti      : out std_logic;
        reads_ra        : out std_logic;
        reads_rb        : out std_logic
    );
end entity control_unit;

architecture rtl of control_unit is
begin

    ---------------------------------------------------------------------------
    -- HDU Helper Outputs: purely from raw opcode/funct (no HDU feedback loop)
    ---------------------------------------------------------------------------
    hdu_helpers_proc : process (opcode, funct)
    begin
        w_2word    <= '0';
        is_sw_int  <= '0';
        is_ret_rti <= '0';
        reads_ra   <= '0';
        reads_rb   <= '0';

        case opcode is
            when OP_SWAP =>
                reads_ra <= '1';
                reads_rb <= '1';

            when OP_LDD =>
                w_2word  <= '1';
                reads_ra <= '1';

            when OP_STD =>
                w_2word  <= '1';
                reads_ra <= '1';
                reads_rb <= '1';

            when OP_OUT | OP_PUSH =>
                reads_rb <= '1';

            when OP_JZ | OP_JN | OP_JC | OP_JMP | OP_CALL =>
                w_2word <= '1';

            when OP_RET | OP_RTI =>
                is_ret_rti <= '1';

            when OP_INT =>
                is_sw_int <= '1';

            when OP_ALU_R =>
                reads_ra <= '1';
                case funct is
                    when FN_ADD | FN_SUB | FN_CMP | FN_AND =>
                        reads_rb <= '1';
                    when others =>
                        reads_rb <= '0';
                end case;

            when OP_ALU_I =>
                w_2word <= '1';
                if funct /= FN_MOV_LDM then
                    reads_ra <= '1';
                end if;

            when others =>
                null;
        end case;
    end process hdu_helpers_proc;

    ---------------------------------------------------------------------------
    -- Main Combinational Instruction Decoder & Interrupt Override
    ---------------------------------------------------------------------------
    decode_proc : process (
        id_valid, opcode, funct, int_idx, swap_phase,
        int_inject_uop1, int_inject_uop2, int_op_override
    )
    begin
        -- Safe all-zero defaults (prevents inferred latches)
        alu_op        <= ALU_ADD;
        ccr_en        <= CCR_NONE;
        in_en         <= '0';
        alu_src_b     <= '0';
        is_swap       <= '0';

        jump_sel      <= JMP_Z;
        br_c          <= '0';
        mem_addr_sel  <= MADDR_ALU;
        mem_data_sel  <= MDATA_R2;
        st_op         <= '0';
        push_call_int <= '0';
        is_call       <= '0';

        mem_read      <= '0';
        mem_write     <= '0';
        out_en        <= '0';
        load_pc_mem   <= '0';
        is_ret        <= '0';
        is_rti        <= '0';

        reg_write     <= '0';
        mem_to_reg    <= '0';
        is_hlt        <= '0';
        int_op_out    <= INT_NONE;

        if int_inject_uop1 = '1' then
            -- Interrupt uop 1: PUSH {Z, N, C, 17'b0, PC_save[11:0]}
            mem_write     <= '1';
            st_op         <= '1';
            push_call_int <= '1';
            mem_addr_sel  <= MADDR_SP;
            mem_data_sel  <= MDATA_INT;
            int_op_out    <= int_op_override;

        elsif int_inject_uop2 = '1' then
            -- Interrupt uop 2: LOAD_PC from M[1] (HW) or M[2+idx] (SW)
            mem_read      <= '1';
            load_pc_mem   <= '1';
            mem_addr_sel  <= MADDR_INT;
            int_op_out    <= int_op_override;

        elsif id_valid = '1' then
            case opcode is
                when OP_NOP =>
                    null;

                when OP_SETC =>
                    alu_op <= ALU_SETC;
                    ccr_en <= CCR_C_ONLY;

                when OP_HLT =>
                    is_hlt <= '1';

                when OP_SWAP =>
                    is_swap   <= '1';
                    reg_write <= '1';
                    if swap_phase = '1' then
                        alu_op <= ALU_PASS_A; -- Phase 1: Rb <- old Ra
                    else
                        alu_op <= ALU_PASS_B; -- Phase 0: Ra <- old Rb
                    end if;

                when OP_LDD =>
                    alu_op       <= ALU_PASS_B;
                    alu_src_b    <= '1';
                    mem_read     <= '1';
                    mem_addr_sel <= MADDR_ALU;
                    reg_write    <= '1';
                    mem_to_reg   <= '1';

                when OP_IN =>
                    in_en      <= '1';
                    reg_write  <= '1';
                    mem_to_reg <= '0';

                when OP_POP =>
                    mem_read      <= '1';
                    mem_addr_sel  <= MADDR_SP;
                    st_op         <= '1';
                    push_call_int <= '0';
                    reg_write     <= '1';
                    mem_to_reg    <= '1';

                when OP_STD =>
                    alu_op       <= ALU_PASS_B;
                    alu_src_b    <= '1';
                    mem_write    <= '1';
                    mem_addr_sel <= MADDR_ALU;
                    mem_data_sel <= MDATA_R2;

                when OP_OUT =>
                    out_en    <= '1';
                    alu_op    <= ALU_PASS_B;
                    alu_src_b <= '0';

                when OP_PUSH =>
                    mem_write     <= '1';
                    mem_addr_sel  <= MADDR_SP;
                    mem_data_sel  <= MDATA_R2;
                    st_op         <= '1';
                    push_call_int <= '1';

                when OP_JZ =>
                    alu_op    <= ALU_PASS_B;
                    alu_src_b <= '1';
                    br_c      <= '1';
                    jump_sel  <= JMP_Z;

                when OP_JN =>
                    alu_op    <= ALU_PASS_B;
                    alu_src_b <= '1';
                    br_c      <= '1';
                    jump_sel  <= JMP_N;

                when OP_JC =>
                    alu_op    <= ALU_PASS_B;
                    alu_src_b <= '1';
                    br_c      <= '1';
                    jump_sel  <= JMP_C;

                when OP_JMP =>
                    alu_op    <= ALU_PASS_B;
                    alu_src_b <= '1';
                    br_c      <= '1';
                    jump_sel  <= JMP_UNCOND;

                when OP_CALL =>
                    alu_op        <= ALU_PASS_B;
                    alu_src_b     <= '1';
                    br_c          <= '1';
                    jump_sel      <= JMP_UNCOND;
                    is_call       <= '1';
                    mem_write     <= '1';
                    mem_addr_sel  <= MADDR_SP;
                    mem_data_sel  <= MDATA_PC2;
                    st_op         <= '1';
                    push_call_int <= '1';

                when OP_RET =>
                    mem_read      <= '1';
                    mem_addr_sel  <= MADDR_SP;
                    st_op         <= '1';
                    push_call_int <= '0';
                    load_pc_mem   <= '1';
                    is_ret        <= '1';

                when OP_RTI =>
                    mem_read      <= '1';
                    mem_addr_sel  <= MADDR_SP;
                    st_op         <= '1';
                    push_call_int <= '0';
                    load_pc_mem   <= '1';
                    is_rti        <= '1';

                when OP_INT =>
                    -- SW INT micro-ops are driven by HDU via int_inject_uop1/2;
                    -- int_idx is forwarded to HDU and reflected in int_op_override.
                    if int_idx = '1' then
                        int_op_out <= INT_SW1;
                    else
                        int_op_out <= INT_SW0;
                    end if;

                when OP_ALU_R =>
                    case funct is
                        when FN_ADD =>
                            alu_op    <= ALU_ADD;
                            ccr_en    <= CCR_ZNC;
                            reg_write <= '1';

                        when FN_SUB =>
                            alu_op    <= ALU_SUB;
                            ccr_en    <= CCR_ZNC;
                            reg_write <= '1';

                        when FN_CMP =>
                            alu_op    <= ALU_SUB;
                            ccr_en    <= CCR_ZNC;
                            reg_write <= '0';

                        when FN_AND =>
                            alu_op    <= ALU_AND;
                            ccr_en    <= CCR_ZN;
                            reg_write <= '1';

                        when FN_NOT =>
                            alu_op    <= ALU_NOT;
                            ccr_en    <= CCR_ZN;
                            reg_write <= '1';

                        when FN_INC =>
                            alu_op    <= ALU_INC;
                            ccr_en    <= CCR_ZNC;
                            reg_write <= '1';

                        when FN_MOV_LDM =>
                            alu_op    <= ALU_PASS_A;
                            ccr_en    <= CCR_NONE;
                            reg_write <= '1';

                        when others =>
                            null;
                    end case;

                when OP_ALU_I =>
                    alu_src_b <= '1';
                    case funct is
                        when FN_ADD =>
                            alu_op    <= ALU_ADD;
                            ccr_en    <= CCR_ZNC;
                            reg_write <= '1';

                        when FN_MOV_LDM =>
                            alu_op    <= ALU_PASS_B;
                            ccr_en    <= CCR_NONE;
                            reg_write <= '1';

                        when FN_SHL =>
                            alu_op    <= ALU_SHL;
                            ccr_en    <= CCR_ZNC;
                            reg_write <= '1';

                        when FN_SHR =>
                            alu_op    <= ALU_SHR;
                            ccr_en    <= CCR_ZN;
                            reg_write <= '1';

                        when others =>
                            null;
                    end case;

                when others =>
                    null;
            end case;
        end if;
    end process decode_proc;

end architecture rtl;
