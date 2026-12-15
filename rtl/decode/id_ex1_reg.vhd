--=============================================================================
-- File    : rtl/decode/id_ex1_reg.vhd
-- Owner   : Member 1 (Units 01 + 03). Contract: docs/units/03_Decode_Stage_ID.md
-- Standard: VHDL-93 (Quartus Prime Lite 16.1 / 20.1.1 & ModelSim -93)
--
-- ID/EX1 pipeline register (149 bits static, 150 bits when DYNAMIC_PREDICT=true)
-- with explicit named _in/_out ports consistent across all pipeline registers.
--   - Asynchronous active-high rst immediately clears all fields (wakes HLT).
--   - Never holds on stalls (stalls hold IF/ID and assert bubble_e1).
--   - On flush_e1 = '1' or bubble_e1 = '1' (gated by global_en = '1'), clears
--     v and all control/side-effect fields to '0'.
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;
use work.isa_pkg.all;

entity id_ex1_reg is
    generic (
        DYNAMIC_PREDICT : boolean := DYNAMIC_PREDICT_DEFAULT
    );
    port (
        clk               : in  std_logic;
        rst               : in  std_logic;
        global_en         : in  std_logic;
        flush_e1          : in  std_logic;
        bubble_e1         : in  std_logic;

        -- WB controls (2 bits)
        reg_write_in      : in  std_logic;
        mem_to_reg_in     : in  std_logic;
        reg_write_out     : out std_logic;
        mem_to_reg_out    : out std_logic;

        -- MEM controls (6 bits)
        mem_read_in       : in  std_logic;
        mem_write_in      : in  std_logic;
        out_en_in         : in  std_logic;
        load_pc_mem_in    : in  std_logic;
        is_ret_in         : in  std_logic;
        is_rti_in         : in  std_logic;
        mem_read_out      : out std_logic;
        mem_write_out     : out std_logic;
        out_en_out        : out std_logic;
        load_pc_mem_out   : out std_logic;
        is_ret_out        : out std_logic;
        is_rti_out        : out std_logic;

        -- EX2 controls (10 bits)
        jump_sel_in       : in  jump_sel_type;
        br_c_in           : in  std_logic;
        mem_addr_sel_in   : in  maddr_sel_type;
        mem_data_sel_in   : in  mdata_sel_type;
        st_op_in          : in  std_logic;
        push_call_int_in  : in  std_logic;
        is_call_in        : in  std_logic;
        jump_sel_out      : out jump_sel_type;
        br_c_out          : out std_logic;
        mem_addr_sel_out  : out maddr_sel_type;
        mem_data_sel_out  : out mdata_sel_type;
        st_op_out         : out std_logic;
        push_call_int_out : out std_logic;
        is_call_out       : out std_logic;

        -- EX1 controls (10 bits)
        alu_op_in         : in  alu_op_type;
        ccr_en_in         : in  ccr_en_type;
        in_en_in          : in  std_logic;
        alu_src_b_in      : in  std_logic;
        swap_phase_in     : in  std_logic;
        is_swap_in        : in  std_logic;
        alu_op_out        : out alu_op_type;
        ccr_en_out        : out ccr_en_type;
        in_en_out         : out std_logic;
        alu_src_b_out     : out std_logic;
        swap_phase_out    : out std_logic;
        is_swap_out       : out std_logic;

        -- HLT, PC, Operands, Reg IDs, INT_op, Valid
        is_hlt_in         : in  std_logic;
        pc_in             : in  addr_type;
        r1_in             : in  word_type;
        r2_in             : in  word_type;
        imm_in            : in  word_type;
        rsrc1_in          : in  reg_id_type;
        rsrc2_in          : in  reg_id_type;
        rdst_in           : in  reg_id_type;
        int_op_in         : in  int_op_type;
        v_in              : in  std_logic;
        is_hlt_out        : out std_logic;
        pc_out            : out addr_type;
        r1_out            : out word_type;
        r2_out            : out word_type;
        imm_out           : out word_type;
        rsrc1_out         : out reg_id_type;
        rsrc2_out         : out reg_id_type;
        rdst_out          : out reg_id_type;
        int_op_out        : out int_op_type;
        v_out             : out std_logic;

        -- Optional dynamic prediction (1 bit; hardwired '0' when DYNAMIC_PREDICT=false)
        pred_taken_in     : in  std_logic := '0';
        pred_taken_out    : out std_logic
    );
end entity id_ex1_reg;

architecture rtl of id_ex1_reg is

    signal reg_write_q      : std_logic;
    signal mem_to_reg_q     : std_logic;
    signal mem_read_q       : std_logic;
    signal mem_write_q      : std_logic;
    signal out_en_q         : std_logic;
    signal load_pc_mem_q    : std_logic;
    signal is_ret_q         : std_logic;
    signal is_rti_q         : std_logic;
    signal jump_sel_q       : jump_sel_type;
    signal br_c_q           : std_logic;
    signal mem_addr_sel_q   : maddr_sel_type;
    signal mem_data_sel_q   : mdata_sel_type;
    signal st_op_q          : std_logic;
    signal push_call_int_q  : std_logic;
    signal is_call_q        : std_logic;
    signal alu_op_q         : alu_op_type;
    signal ccr_en_q         : ccr_en_type;
    signal in_en_q          : std_logic;
    signal alu_src_b_q      : std_logic;
    signal swap_phase_q     : std_logic;
    signal is_swap_q        : std_logic;
    signal is_hlt_q         : std_logic;
    signal pc_q             : addr_type;
    signal r1_q             : word_type;
    signal r2_q             : word_type;
    signal imm_q            : word_type;
    signal rsrc1_q          : reg_id_type;
    signal rsrc2_q          : reg_id_type;
    signal rdst_q           : reg_id_type;
    signal int_op_q         : int_op_type;
    signal v_q              : std_logic;
    signal pred_taken_q     : std_logic;

begin

    reg_proc : process (clk, rst)
    begin
        -- Asynchronous active-high rst clears all fields immediately (wakes HLT).
        if rst = '1' then
            reg_write_q     <= '0';
            mem_to_reg_q    <= '0';
            mem_read_q      <= '0';
            mem_write_q     <= '0';
            out_en_q        <= '0';
            load_pc_mem_q   <= '0';
            is_ret_q        <= '0';
            is_rti_q        <= '0';
            jump_sel_q      <= (others => '0');
            br_c_q          <= '0';
            mem_addr_sel_q  <= (others => '0');
            mem_data_sel_q  <= (others => '0');
            st_op_q         <= '0';
            push_call_int_q <= '0';
            is_call_q       <= '0';
            alu_op_q        <= (others => '0');
            ccr_en_q        <= (others => '0');
            in_en_q         <= '0';
            alu_src_b_q     <= '0';
            swap_phase_q    <= '0';
            is_swap_q       <= '0';
            is_hlt_q        <= '0';
            pc_q            <= (others => '0');
            r1_q            <= (others => '0');
            r2_q            <= (others => '0');
            imm_q           <= (others => '0');
            rsrc1_q         <= (others => '0');
            rsrc2_q         <= (others => '0');
            rdst_q          <= (others => '0');
            int_op_q        <= (others => '0');
            v_q             <= '0';
        elsif rising_edge(clk) then
            if global_en = '1' then
                -- Datapath payload latches unconditionally (saves sync-clear muxes;
                -- ignored downstream whenever v_q = '0' and controls = '0').
                pc_q    <= pc_in;
                r1_q    <= r1_in;
                r2_q    <= r2_in;
                imm_q   <= imm_in;
                rsrc1_q <= rsrc1_in;
                rsrc2_q <= rsrc2_in;
                rdst_q  <= rdst_in;

                if flush_e1 = '1' or bubble_e1 = '1' then
                    reg_write_q     <= '0';
                    mem_to_reg_q    <= '0';
                    mem_read_q      <= '0';
                    mem_write_q     <= '0';
                    out_en_q        <= '0';
                    load_pc_mem_q   <= '0';
                    is_ret_q        <= '0';
                    is_rti_q        <= '0';
                    jump_sel_q      <= (others => '0');
                    br_c_q          <= '0';
                    mem_addr_sel_q  <= (others => '0');
                    mem_data_sel_q  <= (others => '0');
                    st_op_q         <= '0';
                    push_call_int_q <= '0';
                    is_call_q       <= '0';
                    alu_op_q        <= (others => '0');
                    ccr_en_q        <= (others => '0');
                    in_en_q         <= '0';
                    alu_src_b_q     <= '0';
                    swap_phase_q    <= '0';
                    is_swap_q       <= '0';
                    is_hlt_q        <= '0';
                    int_op_q        <= (others => '0');
                    v_q             <= '0';
                else
                    reg_write_q     <= reg_write_in;
                    mem_to_reg_q    <= mem_to_reg_in;
                    mem_read_q      <= mem_read_in;
                    mem_write_q     <= mem_write_in;
                    out_en_q        <= out_en_in;
                    load_pc_mem_q   <= load_pc_mem_in;
                    is_ret_q        <= is_ret_in;
                    is_rti_q        <= is_rti_in;
                    jump_sel_q      <= jump_sel_in;
                    br_c_q          <= br_c_in;
                    mem_addr_sel_q  <= mem_addr_sel_in;
                    mem_data_sel_q  <= mem_data_sel_in;
                    st_op_q         <= st_op_in;
                    push_call_int_q <= push_call_int_in;
                    is_call_q       <= is_call_in;
                    alu_op_q        <= alu_op_in;
                    ccr_en_q        <= ccr_en_in;
                    in_en_q         <= in_en_in;
                    alu_src_b_q     <= alu_src_b_in;
                    swap_phase_q    <= swap_phase_in;
                    is_swap_q       <= is_swap_in;
                    is_hlt_q        <= is_hlt_in;
                    int_op_q        <= int_op_in;
                    v_q             <= v_in;
                end if;
            end if;
        end if;
    end process reg_proc;

    dyn_pred_gen : if DYNAMIC_PREDICT generate
        pred_proc : process (clk, rst)
        begin
            if rst = '1' then
                pred_taken_q <= '0';
            elsif rising_edge(clk) then
                if global_en = '1' then
                    if flush_e1 = '1' or bubble_e1 = '1' then
                        pred_taken_q <= '0';
                    else
                        pred_taken_q <= pred_taken_in;
                    end if;
                end if;
            end if;
        end process pred_proc;
        pred_taken_out <= pred_taken_q;
    end generate dyn_pred_gen;

    static_pred_gen : if not DYNAMIC_PREDICT generate
        pred_taken_out <= '0';
    end generate static_pred_gen;

    reg_write_out     <= reg_write_q;
    mem_to_reg_out    <= mem_to_reg_q;
    mem_read_out      <= mem_read_q;
    mem_write_out     <= mem_write_q;
    out_en_out        <= out_en_q;
    load_pc_mem_out   <= load_pc_mem_q;
    is_ret_out        <= is_ret_q;
    is_rti_out        <= is_rti_q;
    jump_sel_out      <= jump_sel_q;
    br_c_out          <= br_c_q;
    mem_addr_sel_out  <= mem_addr_sel_q;
    mem_data_sel_out  <= mem_data_sel_q;
    st_op_out         <= st_op_q;
    push_call_int_out <= push_call_int_q;
    is_call_out       <= is_call_q;
    alu_op_out        <= alu_op_q;
    ccr_en_out        <= ccr_en_q;
    in_en_out         <= in_en_q;
    alu_src_b_out     <= alu_src_b_q;
    swap_phase_out    <= swap_phase_q;
    is_swap_out       <= is_swap_q;
    is_hlt_out        <= is_hlt_q;
    pc_out            <= pc_q;
    r1_out            <= r1_q;
    r2_out            <= r2_q;
    imm_out           <= imm_q;
    rsrc1_out         <= rsrc1_q;
    rsrc2_out         <= rsrc2_q;
    rdst_out          <= rdst_q;
    int_op_out        <= int_op_q;
    v_out             <= v_q;

end architecture rtl;
