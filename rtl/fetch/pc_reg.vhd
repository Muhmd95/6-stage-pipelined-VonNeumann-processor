-- Member 2, Unit 02: PC, registered fetch grant and boot sequencer.
-- Contract: docs/units/02_Fetch_Stage_IF.md, section 1; Master section 4.
-- next_pc drives both this register and the shared RAM arbiter. Only a
-- fetch_granted response associates pc_out with an instruction/cargo on q.
library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;

entity pc_reg is
    port (
        clk           : in  std_logic;
        rst           : in  std_logic; -- 1 = asynchronous reset
        global_en     : in  std_logic; -- 0 = freeze PC and boot sequencer(HLT) and reset still works 
        next_pc       : in  addr_type; 
        data_req      : in  std_logic;-- 1 means mem needed by ex2 so fetch_granted =0
        pc_out        : out addr_type;
        fetch_granted : out std_logic; 
        boot_st       : out boot_st_type
    );
end entity pc_reg;

architecture rtl of pc_reg is
    signal pc                 : addr_type; -- holds the current pc value
    signal fetch_response_valid : std_logic;
    signal boot_state         : boot_st_type;
begin
    state_proc : process(clk, rst)
    begin
        if rst = '1' then
            pc                   <= VEC_RESET;
            fetch_response_valid <= '0';
            boot_state           <= BOOT_ADDR;
        elsif rising_edge(clk) then
            if global_en = '1' then
                -- Local PC holds/redirects are already selected in pc_mux.
                -- A data access invalidates the fetch response, not this update.
                pc <= next_pc;
                if boot_state /= BOOT_ADDR and data_req = '0' then
                    fetch_response_valid <= '1';
                else
                    fetch_response_valid <= '0';
                end if;
                case boot_state is
                    when BOOT_ADDR =>-- read M[0]
                        boot_state <= BOOT_WAIT_Q;
                    when BOOT_WAIT_Q =>-- use m[0] value as the next fetch address
                        boot_state <= BOOT_RUN;
                    when others =>
                        boot_state <= BOOT_RUN;
                end case;
            end if;
        end if;
    end process state_proc;

    pc_out        <= pc;
    fetch_granted <= fetch_response_valid;
    boot_st       <= boot_state;
end architecture rtl;
