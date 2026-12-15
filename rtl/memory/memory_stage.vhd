-- Unit 08: shared RAM arbitration, response qualifiers and OUT register.
-- Master 4.1/4.3 and Unit 08 section 2 define this interface and timing.
library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;

entity memory_stage is
    generic (INIT_FILE : string := "");
    port (
        clk               : in  std_logic;
        rst               : in  std_logic;
        global_en         : in  std_logic;
        boot_st           : in  boot_st_type;
        if_next_pc        : in  addr_type;
        ex2_v             : in  std_logic;
        ex2_mem_read      : in  std_logic;
        ex2_mem_write     : in  std_logic;
        ex2_m_address     : in  addr_type;
        ex2_m_data        : in  word_type;
        mem_v             : in  std_logic;
        mem_read_resp     : in  std_logic;
        mem_load_pc       : in  std_logic;
        mem_is_rti        : in  std_logic;
        mem_out_en        : in  std_logic;
        mem_alu_out       : in  word_type;
        data_req          : out std_logic;
        ram_q             : out word_type;
        load_pc_mem_valid : out std_logic;
        rti_valid         : out std_logic;
        out_port          : out word_type
    );
end entity memory_stage;

architecture rtl of memory_stage is
    signal data_request : std_logic;
    signal ram_addr     : addr_type;
    signal ram_wren     : std_logic;
    signal out_reg      : word_type;
begin
    -- Request side uses live EX2 fields, never EX2/MEM response controls.
    -- The arbiter has no state: EX2 data wins over the IF next-PC address.
    data_request <= ex2_v and (ex2_mem_read or ex2_mem_write)
                    when boot_st = BOOT_RUN else '0';
    data_req <= data_request;
    ram_addr <= ex2_m_address when data_request = '1' else if_next_pc;
    ram_wren <= data_request and ex2_mem_write and global_en and (not rst);

    ram_inst : entity work.m10k_wrapper
        generic map (INIT_FILE => INIT_FILE)
        port map (
            clk => clk, clken => global_en, addr => ram_addr,
            wdata => ex2_m_data, wren => ram_wren, q => ram_q
        );

    -- These qualify the response from the preceding accepted request.
    -- No extra q register, RAM access, or response tag is introduced here.
    load_pc_mem_valid <= mem_v and mem_read_resp and mem_load_pc;
    rti_valid         <= mem_v and mem_read_resp and mem_is_rti;

    output_proc : process(clk, rst)
    begin
        if rst = '1' then
            out_reg <= (others => '0');
        elsif rising_edge(clk) then
            if global_en = '1' and mem_v = '1' and mem_out_en = '1' then
                out_reg <= mem_alu_out;
            end if;
        end if;
    end process output_proc;
    out_port <= out_reg;
end architecture rtl;
