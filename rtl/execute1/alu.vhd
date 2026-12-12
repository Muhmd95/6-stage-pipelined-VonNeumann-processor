--=============================================================================
-- File   : rtl/execute1/alu.vhd
-- Owner  : Agent 3 (EX1).  Unit brief: docs/units/06_Execute1_Stage_EX1.md
--
-- 32-bit combinational ALU with 4-bit operation select.
--
-- Operation codes (frozen, D4):
--   ADD=0000  SUB=0001  AND=0010  NOT=0011  INC=0100
--   PASS_B=0101 (used by LDD/STD/JMP/CALL/OUT/JZ/JN/JC and by SWAP phase 0)
--   SHL=0110  SHR=0111  SETC=1001  PASS_A=1101
--   (1000 and 1010..1100 are unused and return zero with C='0')
--
-- Flags:
--   z_out = '1' when the 32-bit result is zero
--   n_out = result(31)
--   c_out = carry-out for ADD/INC, borrow for SUB ('1' iff a < b unsigned),
--           last bit shifted out for SHL, '0' for SHR.
--
-- 33-bit intermediates are used for ADD/SUB/INC/SHL so that the carry is a
-- single bit of one carry chain, and so that SHL needs no out-of-range index
-- (a(32-shamt) is written as wide(32), which is '0' when shamt = 0).
--
-- Self-checking testbench: sim/tb_agent3/tb_alu.vhd
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity alu is
    port (
        alu_op : in  std_logic_vector(3 downto 0);
        a      : in  std_logic_vector(31 downto 0);
        b      : in  std_logic_vector(31 downto 0);
        result : out std_logic_vector(31 downto 0);
        z_out  : out std_logic;
        n_out  : out std_logic;
        c_out  : out std_logic
    );
end entity alu;

architecture rtl of alu is

    constant ALU_ADD    : std_logic_vector(3 downto 0) := "0000";
    constant ALU_SUB    : std_logic_vector(3 downto 0) := "0001";
    constant ALU_AND    : std_logic_vector(3 downto 0) := "0010";
    constant ALU_NOT    : std_logic_vector(3 downto 0) := "0011";
    constant ALU_INC    : std_logic_vector(3 downto 0) := "0100";
    constant ALU_PASS_B : std_logic_vector(3 downto 0) := "0101";
    constant ALU_SHL    : std_logic_vector(3 downto 0) := "0110";
    constant ALU_SHR    : std_logic_vector(3 downto 0) := "0111";
    constant ALU_SETC   : std_logic_vector(3 downto 0) := "1001";
    constant ALU_PASS_A : std_logic_vector(3 downto 0) := "1101";

begin

    -- Explicit sensitivity list (no process(all)); every variable is defaulted
    -- before the case so no path can infer a latch.
    p_alu : process (a, b, alu_op)
        variable shamt : integer range 0 to 31;
        variable r     : std_logic_vector(31 downto 0);
        variable c_int : std_logic;
        variable wide  : unsigned(32 downto 0);
    begin
        r     := (others => '0');
        c_int := '0';
        wide  := (others => '0');
        shamt := to_integer(unsigned(b(4 downto 0)));

        case alu_op is

            when ALU_ADD =>
                wide  := ('0' & unsigned(a)) + ('0' & unsigned(b));
                r     := std_logic_vector(wide(31 downto 0));
                c_int := wide(32);

            when ALU_SUB =>
                -- C = borrow: '1' when a < b (unsigned).
                -- If the TA wants "carry" as not-borrow, only this line changes.
                wide  := ('0' & unsigned(a)) - ('0' & unsigned(b));
                r     := std_logic_vector(wide(31 downto 0));
                c_int := wide(32);

            when ALU_AND =>
                r := a and b;

            when ALU_NOT =>
                r := not a;

            when ALU_INC =>
                wide  := ('0' & unsigned(a)) + to_unsigned(1, 33);
                r     := std_logic_vector(wide(31 downto 0));
                c_int := wide(32);

            when ALU_PASS_B =>
                r := b;

            when ALU_PASS_A =>
                r := a;

            when ALU_SHL =>
                r     := std_logic_vector(shift_left(unsigned(a), shamt));
                wide  := shift_left(unsigned('0' & a), shamt);
                c_int := wide(32);   -- == a(32-shamt); '0' when shamt = 0

            when ALU_SHR =>
                r     := std_logic_vector(shift_right(unsigned(a), shamt));
                c_int := '0';        -- never latched: SHR uses ccr_en = "10"

            when ALU_SETC =>
                r     := (others => '0');
                c_int := '1';

            when others =>
                r     := (others => '0');
                c_int := '0';

        end case;

        result <= r;
        if r = x"00000000" then
            z_out <= '1';
        else
            z_out <= '0';
        end if;
        n_out <= r(31);
        c_out <= c_int;
    end process p_alu;

end architecture rtl;
