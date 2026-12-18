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
-- One arithmetic chain and one left shifter with a carry bit. Reversing
-- the input and output of the shifter implements a logical right shift.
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
        shift_amount : in std_logic_vector(4 downto 0);
        result : out word_type;
        z_out  : out std_logic;
        n_out  : out std_logic;
        c_out  : out std_logic
    );
end entity alu;

architecture rtl of alu is
    function reverse_bits(value : word_type) return word_type is
        variable reversed : word_type;
    begin
        for i in value'range loop
            reversed(i) := value(value'high - i);
        end loop;
        return reversed;
    end function;

begin

    -- Explicit sensitivity list (no process(all)); every variable is defaulted
    -- before the case so no path can infer a latch.
    p_alu : process (a, b, alu_op, shift_amount)
        variable shamt : integer range 0 to 15;
        variable r     : word_type;
        variable c_int : std_logic;
        variable wide, shifted : unsigned(32 downto 0);
        variable a_eff, b_eff : word_type;
        variable shift_in : unsigned(32 downto 0);
        variable factor : unsigned(15 downto 0);
        variable product_lo : unsigned(31 downto 0);
        variable product_hi : unsigned(32 downto 0);
        variable cin : unsigned(0 downto 0);
    begin
        c_int := '0';
        -- For logic and pass-through operations one addend is zero. This
        -- leaves only the shifter and the sum to select at the output.
        a_eff := (others => '0');
        b_eff := (others => '0');
        cin := "0";
        case alu_op is
            when ALU_ADD | ALU_SUB | ALU_INC | ALU_PASS_A => a_eff := a;
            when ALU_AND => a_eff := a and b;
            when ALU_NOT => a_eff := not a;
            when others => null;
        end case;
        case alu_op is
            when ALU_ADD | ALU_PASS_B => b_eff := b;
            when ALU_SUB =>
                b_eff := not b;
                cin := "1";
            when ALU_INC => cin := "1";
            when others => null;
        end case;
        wide := ('0' & unsigned(a_eff)) + ('0' & unsigned(b_eff)) + cin;
        -- Unused payloads can be unknown; only shifts consume this field.
        -- synthesis translate_off
        if is_x(shift_amount) and alu_op /= ALU_SHL and alu_op /= ALU_SHR then
            shamt := 0;
        else
        -- synthesis translate_on
            shamt := to_integer(unsigned(shift_amount(3 downto 0)));
        -- synthesis translate_off
        end if;
        -- synthesis translate_on

        -- Combine direction and the 16-bit step before the smaller shifts.
        shift_in := unsigned('0' & a);
        if alu_op = ALU_SHR then
            shift_in := unsigned('0' & reverse_bits(a));
        end if;
        if shift_amount(4) = '1' then
            shift_in := shift_left(shift_in, 16);
        end if;
        -- A power-of-two multiplier shifts each half by 0..15 in parallel.
        -- The partial products never overlap, so OR needs no carry chain.
        -- Include bit 32 in the upper half to retain SHL carry at distance 16.
        factor := shift_left(to_unsigned(1, 16), shamt);
        product_lo := shift_in(15 downto 0) * factor;
        product_hi := shift_in(32 downto 16) * factor;
        shifted := ('0' & product_lo) or (product_hi(16 downto 0) & x"0000");

        r := std_logic_vector(wide(31 downto 0));
        case alu_op is
            when ALU_ADD | ALU_INC => c_int := wide(32);
            when ALU_SUB => c_int := not wide(32); -- unsigned borrow for SUB/CMP
            when ALU_SHL =>
                r     := std_logic_vector(shifted(31 downto 0));
                c_int := shifted(32);

            when ALU_SHR =>
                r     := reverse_bits(std_logic_vector(shifted(31 downto 0)));
                c_int := '0';        -- never latched: SHR uses ccr_en = "10"

            when ALU_SETC =>
                c_int := '1';

            when others => null;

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
