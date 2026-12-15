library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.isa_pkg.all;

entity branch_unit is
    generic (
        DYNAMIC_PREDICT : boolean := false
    );
    port (
        ex2_v          : in  std_logic;
        br_c           : in  std_logic;
        jump_sel       : in  std_logic_vector(1 downto 0);
        ccr_z          : in  std_logic;
        ccr_n          : in  std_logic;
        ccr_c          : in  std_logic;
        ex2_pred_taken : in  std_logic;
        ex2_pc         : in  std_logic_vector(11 downto 0);
        ex2_int_op     : in  std_logic_vector(1 downto 0);
        br_dst         : in  std_logic_vector(11 downto 0);
        branch_taken   : out std_logic;
        update_en      : out std_logic;
        mispredict     : out std_logic;
        ex2_target     : out std_logic_vector(11 downto 0);
        pc_add         : out std_logic_vector(11 downto 0);
        ex2_clr_z      : out std_logic;
        ex2_clr_n      : out std_logic;
        ex2_clr_c      : out std_logic
    );
end entity branch_unit;

architecture rtl of branch_unit is
    signal cond_met   : std_logic;
    signal taken      : std_logic;
    signal cond_valid : std_logic;
    signal pred_eff   : std_logic;
    signal pc_plus    : std_logic_vector(11 downto 0);
    signal addend     : unsigned(11 downto 0);
begin
    with jump_sel select
        cond_met <= ccr_z when JMP_Z,
                    ccr_n when JMP_N,
                    ccr_c when JMP_C,
                    '1'   when others;

    taken <= br_c and cond_met;
    branch_taken <= taken;
    cond_valid <= ex2_v and br_c when jump_sel /= JMP_UNCOND else '0';
    update_en <= cond_valid;
    pred_eff <= ex2_pred_taken when DYNAMIC_PREDICT else '0';
    mispredict <= ex2_v and br_c and (pred_eff xor taken);
    ex2_clr_z <= cond_valid and taken when jump_sel = JMP_Z else '0';
    ex2_clr_n <= cond_valid and taken when jump_sel = JMP_N else '0';
    ex2_clr_c <= cond_valid and taken when jump_sel = JMP_C else '0';

    with ex2_int_op select
        addend <= to_unsigned(0, 12) when INT_HW,
                  to_unsigned(1, 12) when INT_SW0 | INT_SW1,
                  to_unsigned(2, 12) when others;
    pc_plus <= std_logic_vector(unsigned(ex2_pc) + addend);
    pc_add <= pc_plus;
    ex2_target <= br_dst when (not DYNAMIC_PREDICT) or taken = '1'
                  else pc_plus;
end architecture rtl;
