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
-- One arithmetic chain and two parallel products. Select a 32-bit
-- window of the product for either shift direction, without bit reversal.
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
begin

    -- Explicit sensitivity list (no process(all)); every variable is defaulted
    -- before the case so no path can infer a latch.
    p_alu : process (a, b, alu_op, shift_amount)
        variable shamt : integer range 0 to 15;
        variable r     : word_type;
        variable c_int : std_logic;
        variable wide, shifted : unsigned(32 downto 0);
        variable a_eff, b_eff : word_type;
        variable factor : unsigned(15 downto 0);
        variable product_lo, product_hi : unsigned(31 downto 0);
        variable product : unsigned(47 downto 0);
        variable is_zero : boolean;
        variable use_a, inv_a, and_ab, use_b, sub : std_logic;
        variable cin : unsigned(0 downto 0);
    begin
        c_int := '0';
        -- Decode once, then use the same operand controls across all bits.
        use_a := '0';
        inv_a := '0';
        and_ab := '0';
        use_b := '0';
        sub := '0';
        cin := "0";
        case alu_op is
            when ALU_ADD => use_a := '1'; use_b := '1';
            when ALU_SUB => use_a := '1'; use_b := '1'; sub := '1'; cin := "1";
            when ALU_INC => use_a := '1'; cin := "1";
            when ALU_PASS_A => use_a := '1';
            when ALU_PASS_B => use_b := '1';
            when ALU_NOT => inv_a := '1';
            when ALU_AND => and_ab := '1';
            when others => null;
        end case;
        for i in a'range loop
            a_eff(i) := (a(i) and (use_a or (and_ab and b(i)))) or
                        (inv_a and not a(i));
            b_eff(i) := (b(i) and use_b) xor sub;
        end loop;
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

        -- For SHR by k (0..15), take (a * 2**(15-k)) starting at bit 15.
        -- The upper distance bit moves that window by another 16 positions.
        if alu_op = ALU_SHR then
            shamt := 15 - shamt;
        end if;
        factor := shift_left(to_unsigned(1, 16), shamt);
        product_lo := unsigned(a(15 downto 0)) * factor;
        product_hi := unsigned(a(31 downto 16)) * factor;
        -- The factor is one-hot, so the two contributions cannot overlap.
        product := (x"0000" & product_lo) or (product_hi & x"0000");
        if alu_op = ALU_SHR then
            if shift_amount(4) = '1' then
                shifted := x"0000" & product(47 downto 31);
            else
                shifted := product(47 downto 15);
            end if;
        elsif shift_amount(4) = '1' then
            shifted := product(16 downto 0) & x"0000";
        else
            shifted := product(32 downto 0);
        end if;

        r := std_logic_vector(wide(31 downto 0));
        case alu_op is
            when ALU_ADD | ALU_INC => c_int := wide(32);
            when ALU_SUB => c_int := not wide(32); -- unsigned borrow for SUB/CMP
            when ALU_SHL =>
                r     := std_logic_vector(shifted(31 downto 0));
                c_int := shifted(32);

            when ALU_SHR =>
                r     := std_logic_vector(shifted(31 downto 0));
                c_int := '0';        -- never latched: SHR uses ccr_en = "10"

            when ALU_SETC =>
                c_int := '1';

            when others => null;

        end case;

        result <= r;
        -- Test only bits in the selected result window. Exclude SHL carry.
        if alu_op = ALU_SHL then
            if shift_amount(4) = '1' then
                is_zero := std_logic_vector(product(15 downto 0)) = x"0000";
            else
                is_zero := std_logic_vector(product(31 downto 0)) = x"00000000";
            end if;
        elsif alu_op = ALU_SHR then
            if shift_amount(4) = '1' then
                is_zero := std_logic_vector(product(46 downto 31)) = x"0000";
            else
                is_zero := std_logic_vector(product(46 downto 15)) = x"00000000";
            end if;
        else
            is_zero := std_logic_vector(wide(31 downto 0)) = x"00000000";
        end if;
        if is_zero then
            z_out <= '1';
        else
            z_out <= '0';
        end if;
        n_out <= r(31);
        c_out <= c_int;
    end process p_alu;

end architecture rtl;
