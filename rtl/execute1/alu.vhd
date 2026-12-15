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
use work.config_pkg.all;
use work.isa_pkg.all;

entity alu is
    port (
        alu_op : in  alu_op_type;
        a      : in  word_type;
        b      : in  word_type;
        result : out word_type;
        z_out  : out std_logic;
        n_out  : out std_logic;
        c_out  : out std_logic
    );
end entity alu;

architecture rtl of alu is

begin

    -- Explicit sensitivity list (no process(all)); every variable is defaulted
    -- before the case so no path can infer a latch.
    p_alu : process (a, b, alu_op)
        variable shamt : integer range 0 to 31;
        variable r     : word_type;
        variable c_int : std_logic;
        variable wide  : unsigned(32 downto 0);
    begin
        r     := (others => '0');
        c_int := '0';
        wide  := (others => '0');
        -- Allow reset to settle; keep numeric_std diagnostics after startup.
        -- synthesis translate_off
        if now = 0 ns and is_x(b(4 downto 0)) then
            shamt := 0;
        else
        -- synthesis translate_on
            shamt := to_integer(unsigned(b(4 downto 0)));
        -- synthesis translate_off
        end if;
        -- synthesis translate_on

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
