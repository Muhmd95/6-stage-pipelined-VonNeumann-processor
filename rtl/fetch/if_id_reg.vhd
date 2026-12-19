library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;

entity if_id_reg is
    port (
        clk           : in  std_logic;
        rst           : in  std_logic; -- 1 = asynchronous reset
        global_en     : in  std_logic;
        if_id_en      : in  std_logic;
        flush_id      : in  std_logic;
        if_take_valid : in  std_logic;
        instr_in      : in  word_type;
        pc_in         : in  addr_type;
        instr_out     : out word_type := (others => '0');
        pc_out        : out addr_type := VEC_RESET;
        v_out         : out std_logic := '0'
    );
end entity if_id_reg;

architecture rtl of if_id_reg is
    signal instruction       : word_type := (others => '0');
    signal instruction_pc    : addr_type := VEC_RESET;
    signal instruction_valid : std_logic := '0';
begin
    state_proc : process(clk, rst)
    begin
        if rst = '1' then
            instruction       <= (others => '0');
            instruction_pc    <= VEC_RESET;
            instruction_valid <= '0';
        elsif rising_edge(clk) then
            if global_en = '1' then
                if flush_id = '1' then
                    -- Flush overrides a local hold, but HLT freezes updates.
                    instruction       <= (others => '0');
                    instruction_valid <= '0';
                elsif if_id_en = '1' then
                    if if_take_valid = '1' then
                        instruction       <= instr_in;
                        instruction_pc    <= pc_in;
                        instruction_valid <= '1';
                    else
                        instruction       <= (others => '0');
                        instruction_valid <= '0';
                    end if;
                end if;
                -- No local enable means hold all fields. On a bubble/flush,
                -- the old PC is retained but must be ignored while v_out=0.
            end if;
        end if;
    end process state_proc;

    instr_out <= instruction;
    pc_out    <= instruction_pc;
    v_out     <= instruction_valid;
end architecture rtl;
