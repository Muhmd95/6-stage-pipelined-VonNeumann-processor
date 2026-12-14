--=============================================================================
-- File    : rtl/execute1/ex1_ex2_reg.vhd
-- Contract: docs/units/06_Execute1_Stage_EX1.md
-- Standard: VHDL-93
--
-- EX1/EX2 pipeline register (133 bits static, 134 bits when DYNAMIC_PREDICT=true)
-- with explicit named ports matching all other pipeline registers.
-- Asynchronous active-high rst immediately clears all fields (even while halted).
-- Never stalls; cleared on rst or flush_e2.
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;

entity ex1_ex2_reg is
    generic (
        DYNAMIC_PREDICT : boolean := false
    );
    port (
        clk               : in  std_logic;
        rst               : in  std_logic;
        global_en         : in  std_logic;
        flush_e2          : in  std_logic;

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
        jump_sel_in       : in  std_logic_vector(1 downto 0);
        br_c_in           : in  std_logic;
        mem_addr_sel_in   : in  std_logic_vector(1 downto 0);
        mem_data_sel_in   : in  std_logic_vector(1 downto 0);
        st_op_in          : in  std_logic;
        push_call_int_in  : in  std_logic;
        is_call_in        : in  std_logic;
        jump_sel_out      : out std_logic_vector(1 downto 0);
        br_c_out          : out std_logic;
        mem_addr_sel_out  : out std_logic_vector(1 downto 0);
        mem_data_sel_out  : out std_logic_vector(1 downto 0);
        st_op_out         : out std_logic;
        push_call_int_out : out std_logic;
        is_call_out       : out std_logic;

        -- HLT, PC, forwarded operands, ALU/IN result, INT_op, Rdst, Valid
        is_hlt_in         : in  std_logic;
        pc_in             : in  std_logic_vector(11 downto 0);
        r1_fwd_in         : in  std_logic_vector(31 downto 0);
        r2_fwd_in         : in  std_logic_vector(31 downto 0);
        alu_out_in        : in  std_logic_vector(31 downto 0);
        int_op_in         : in  std_logic_vector(1 downto 0);
        rdst_in           : in  std_logic_vector(2 downto 0);
        v_in              : in  std_logic;
        is_hlt_out        : out std_logic;
        pc_out            : out std_logic_vector(11 downto 0);
        r1_fwd_out        : out std_logic_vector(31 downto 0);
        r2_fwd_out        : out std_logic_vector(31 downto 0);
        alu_out_out       : out std_logic_vector(31 downto 0);
        int_op_out        : out std_logic_vector(1 downto 0);
        rdst_out          : out std_logic_vector(2 downto 0);
        v_out             : out std_logic;

        -- Optional dynamic prediction (1 bit; hardwired '0' when DYNAMIC_PREDICT=false)
        pred_taken_in     : in  std_logic := '0';
        pred_taken_out    : out std_logic
    );
end entity ex1_ex2_reg;

architecture rtl of ex1_ex2_reg is

    signal reg_write_q      : std_logic;
    signal mem_to_reg_q     : std_logic;
    signal mem_read_q       : std_logic;
    signal mem_write_q      : std_logic;
    signal out_en_q         : std_logic;
    signal load_pc_mem_q    : std_logic;
    signal is_ret_q         : std_logic;
    signal is_rti_q         : std_logic;
    signal jump_sel_q       : std_logic_vector(1 downto 0);
    signal br_c_q           : std_logic;
    signal mem_addr_sel_q   : std_logic_vector(1 downto 0);
    signal mem_data_sel_q   : std_logic_vector(1 downto 0);
    signal st_op_q          : std_logic;
    signal push_call_int_q  : std_logic;
    signal is_call_q        : std_logic;
    signal is_hlt_q         : std_logic;
    signal pc_q             : std_logic_vector(11 downto 0);
    signal r1_fwd_q         : std_logic_vector(31 downto 0);
    signal r2_fwd_q         : std_logic_vector(31 downto 0);
    signal alu_out_q        : std_logic_vector(31 downto 0);
    signal int_op_q         : std_logic_vector(1 downto 0);
    signal rdst_q           : std_logic_vector(2 downto 0);
    signal v_q              : std_logic;
    signal pred_taken_q     : std_logic;

begin

    reg_proc : process (clk, rst)
    begin
        -- Asynchronous active-high rst immediately clears all fields (wakes HLT).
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
            is_hlt_q        <= '0';
            pc_q            <= (others => '0');
            r1_fwd_q        <= (others => '0');
            r2_fwd_q        <= (others => '0');
            alu_out_q       <= (others => '0');
            int_op_q        <= (others => '0');
            rdst_q          <= (others => '0');
            v_q             <= '0';
        elsif rising_edge(clk) then
            if global_en = '1' then
                if flush_e2 = '1' then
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
                    is_hlt_q        <= '0';
                    pc_q            <= (others => '0');
                    r1_fwd_q        <= (others => '0');
                    r2_fwd_q        <= (others => '0');
                    alu_out_q       <= (others => '0');
                    int_op_q        <= (others => '0');
                    rdst_q          <= (others => '0');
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
                    is_hlt_q        <= is_hlt_in;
                    pc_q            <= pc_in;
                    r1_fwd_q        <= r1_fwd_in;
                    r2_fwd_q        <= r2_fwd_in;
                    alu_out_q       <= alu_out_in;
                    int_op_q        <= int_op_in;
                    rdst_q          <= rdst_in;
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
                    if flush_e2 = '1' then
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
    is_hlt_out        <= is_hlt_q;
    pc_out            <= pc_q;
    r1_fwd_out        <= r1_fwd_q;
    r2_fwd_out        <= r2_fwd_q;
    alu_out_out       <= alu_out_q;
    int_op_out        <= int_op_q;
    rdst_out          <= rdst_q;
    v_out             <= v_q;

end architecture rtl;
