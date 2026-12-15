-- Unit 02 / Master 6.5: one global 2-bit saturating direction predictor.
-- Counter reset 01 is recorded in DECISIONS.md (2026-12-15).
-- No target table: pc_mux uses the already-fetched Word-2 q[11:0].
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.config_pkg.all;
use work.isa_pkg.all;

entity dynamic_predictor is
    generic (DYNAMIC_PREDICT : boolean := DYNAMIC_PREDICT_DEFAULT);
    port (
        clk              : in  std_logic;
        rst              : in  std_logic;
        global_en        : in  std_logic;
        id_valid         : in  std_logic;
        id_opcode        : in  opcode_type;
        fetch_granted    : in  std_logic;
        if_id_en         : in  std_logic;
        flush_id         : in  std_logic;
        hw_draining      : in  std_logic;
        ex2_update_en    : in  std_logic;
        ex2_branch_taken : in  std_logic;
        pred_taken_id    : out std_logic;
        dyn_id_redirect  : out std_logic
    );
end entity dynamic_predictor;

architecture rtl of dynamic_predictor is
begin
    static_gen : if not DYNAMIC_PREDICT generate
        pred_taken_id   <= '0';
        dyn_id_redirect <= '0';
    end generate static_gen;

    dynamic_gen : if DYNAMIC_PREDICT generate
        constant COUNTER_RESET : unsigned(1 downto 0) := "01";
        constant COUNTER_MIN   : unsigned(1 downto 0) := "00";
        constant COUNTER_MAX   : unsigned(1 downto 0) := "11";
        signal counter         : unsigned(1 downto 0);
        signal pred_intent     : std_logic;
        signal redirect_valid  : std_logic;
    begin
        -- EX2 update enable already qualifies a valid CONDITIONAL branch.
        -- ID stalls/flushes/drain must not cancel an older EX2 training event.
        counter_proc : process(clk, rst)
        begin
            if rst = '1' then
                counter <= COUNTER_RESET;
            elsif rising_edge(clk) then
                if global_en = '1' and ex2_update_en = '1' then
                    if ex2_branch_taken = '1' then
                        if counter /= COUNTER_MAX then
                            counter <= counter + 1;
                        end if;
                    elsif ex2_branch_taken = '0' then
                        if counter /= COUNTER_MIN then
                            counter <= counter - 1;
                        end if;
                    end if;
                end if;
            end if;
        end process counter_proc;

        pred_intent <= '1' when id_opcode = OP_JMP or id_opcode = OP_CALL else
                       counter(1) when id_opcode = OP_JZ or id_opcode = OP_JN or
                                       id_opcode = OP_JC else '0';
        redirect_valid <= id_valid and fetch_granted and if_id_en and
                          (not flush_id) and (not hw_draining) and pred_intent;
        -- Carry the accepted redirect, not just an intention, to EX2.
        dyn_id_redirect <= redirect_valid;
        pred_taken_id   <= redirect_valid;
    end generate dynamic_gen;
end architecture rtl;
