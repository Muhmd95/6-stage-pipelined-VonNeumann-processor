-- Unit 08 section 3: MEM/WB boundary, 71 bits, explicit named ports.
-- Captures every enabled rising edge, including invalid entries.
-- No local stall or flush; consumers qualify side effects with v_out.
library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;

entity mem_wb_reg is
    port (
        clk            : in  std_logic;
        rst            : in  std_logic;
        global_en      : in  std_logic;
        reg_write_in   : in  std_logic;
        mem_to_reg_in  : in  std_logic;
        is_hlt_in      : in  std_logic;
        read_data_in   : in  word_type;
        alu_out_in     : in  word_type;
        rdst_in        : in  reg_id_type;
        v_in           : in  std_logic;
        reg_write_out  : out std_logic;
        mem_to_reg_out : out std_logic;
        is_hlt_out     : out std_logic;
        read_data_out  : out word_type;
        alu_out_out    : out word_type;
        rdst_out       : out reg_id_type;
        v_out          : out std_logic
    );
end entity mem_wb_reg;

architecture rtl of mem_wb_reg is
begin
    state_proc : process(clk, rst)
    begin
        if rst = '1' then
            reg_write_out  <= '0';
            mem_to_reg_out <= '0';
            is_hlt_out     <= '0';
            read_data_out  <= (others => '0');
            alu_out_out    <= (others => '0');
            rdst_out       <= (others => '0');
            v_out          <= '0';
        elsif rising_edge(clk) then
            if global_en = '1' then
                reg_write_out  <= reg_write_in;
                mem_to_reg_out <= mem_to_reg_in;
                is_hlt_out     <= is_hlt_in;
                read_data_out  <= read_data_in;
                alu_out_out    <= alu_out_in;
                rdst_out       <= rdst_in;
                v_out          <= v_in;
            end if;
        end if;
    end process state_proc;
end architecture rtl;
