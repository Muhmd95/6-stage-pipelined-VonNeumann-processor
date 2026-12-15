library ieee;
use ieee.std_logic_1164.all;

entity ex2_mem_reg is
    port (
        clk             : in  std_logic;
        rst             : in  std_logic;
        global_en       : in  std_logic;
        reg_write_in    : in  std_logic;
        mem_to_reg_in   : in  std_logic;
        mem_read_in     : in  std_logic;
        out_en_in       : in  std_logic;
        load_pc_mem_in  : in  std_logic;
        is_ret_in       : in  std_logic;
        is_rti_in       : in  std_logic;
        is_hlt_in       : in  std_logic;
        alu_out_in      : in  std_logic_vector(31 downto 0);
        rdst_in         : in  std_logic_vector(2 downto 0);
        v_in            : in  std_logic;
        reg_write_out   : out std_logic;
        mem_to_reg_out  : out std_logic;
        mem_read_out    : out std_logic;
        out_en_out      : out std_logic;
        load_pc_mem_out : out std_logic;
        is_ret_out      : out std_logic;
        is_rti_out      : out std_logic;
        is_hlt_out      : out std_logic;
        alu_out_out     : out std_logic_vector(31 downto 0);
        rdst_out        : out std_logic_vector(2 downto 0);
        v_out           : out std_logic
    );
end entity ex2_mem_reg;

architecture rtl of ex2_mem_reg is
    signal reg_write_q, mem_to_reg_q, mem_read_q, out_en_q : std_logic;
    signal load_pc_mem_q, is_ret_q, is_rti_q, is_hlt_q    : std_logic;
    signal v_q : std_logic;
    signal alu_out_q : std_logic_vector(31 downto 0);
    signal rdst_q : std_logic_vector(2 downto 0);
begin
    reg_proc : process (clk, rst)
    begin
        if rst = '1' then
            reg_write_q <= '0';
            mem_to_reg_q <= '0';
            mem_read_q <= '0';
            out_en_q <= '0';
            load_pc_mem_q <= '0';
            is_ret_q <= '0';
            is_rti_q <= '0';
            is_hlt_q <= '0';
            alu_out_q <= (others => '0');
            rdst_q <= (others => '0');
            v_q <= '0';
        elsif rising_edge(clk) then
            if global_en = '1' then
                reg_write_q <= reg_write_in;
                mem_to_reg_q <= mem_to_reg_in;
                mem_read_q <= mem_read_in;
                out_en_q <= out_en_in;
                load_pc_mem_q <= load_pc_mem_in;
                is_ret_q <= is_ret_in;
                is_rti_q <= is_rti_in;
                is_hlt_q <= is_hlt_in;
                alu_out_q <= alu_out_in;
                rdst_q <= rdst_in;
                v_q <= v_in;
            end if;
        end if;
    end process reg_proc;

    reg_write_out <= reg_write_q;
    mem_to_reg_out <= mem_to_reg_q;
    mem_read_out <= mem_read_q;
    out_en_out <= out_en_q;
    load_pc_mem_out <= load_pc_mem_q;
    is_ret_out <= is_ret_q;
    is_rti_out <= is_rti_q;
    is_hlt_out <= is_hlt_q;
    alu_out_out <= alu_out_q;
    rdst_out <= rdst_q;
    v_out <= v_q;
end architecture rtl;
