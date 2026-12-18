library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.config_pkg.all;
use work.isa_pkg.all;

entity pc_mux is
    generic (
        DYNAMIC_PREDICT : boolean := DYNAMIC_PREDICT_DEFAULT
    );
    port (
        rst               : in  std_logic;
        boot_st           : in  boot_st_type;
        pc_curr           : in  addr_type;
        pc_en             : in  std_logic;
        ram_q_pc          : in  addr_type;
        load_pc_mem_valid : in  std_logic;
        ex2_redirect      : in  std_logic;
        ex2_target        : in  addr_type;
        dyn_id_redirect   : in  std_logic;
        next_pc           : out addr_type
    );
end entity pc_mux;

architecture rtl of pc_mux is
    signal pc_step   : unsigned(ADDR_W - 1 downto 0);
    signal pc_seq    : addr_type;
    signal pc_select : pc_sel_type;
begin
    -- Add zero to hold or one to advance. This block has no stored state.
    pc_step <= (0 => pc_en, others => '0');
    pc_seq  <= std_logic_vector(unsigned(pc_curr) + pc_step);

    select_proc : process(rst, boot_st, load_pc_mem_valid,
                          ex2_redirect, dyn_id_redirect)
    begin
        if rst = '1' or boot_st = BOOT_ADDR then
            pc_select <= PCSEL_ZERO;
        elsif boot_st = BOOT_WAIT_Q or load_pc_mem_valid = '1' then
            pc_select <= PCSEL_Q;
        elsif ex2_redirect = '1' then
            pc_select <= PCSEL_EX2;
        elsif DYNAMIC_PREDICT and dyn_id_redirect = '1' then
            pc_select <= PCSEL_Q;
        else
            pc_select <= PCSEL_SEQ;
        end if;
    end process select_proc;

    with pc_select select
        next_pc <= VEC_RESET  when PCSEL_ZERO, -- 00
                   ram_q_pc   when PCSEL_Q, -- ret / rti
                   ex2_target when PCSEL_EX2, -- jmp / pc + 2
                   pc_seq     when others; -- seq
end architecture rtl;
