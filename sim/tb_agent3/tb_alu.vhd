--=============================================================================
-- File   : sim/tb_agent3/tb_alu.vhd
-- Owner  : Agent 3.  Covers docs/units/06_Execute1_Stage_EX1.md (V1).
--
-- Combinational testbench: every used operation code, plus the carry edges
-- (ADD carry-out, SUB borrow at a<b / a=b / a>b, SHL carry at shamt 0/1/31).
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.tb_pkg.all;

entity tb_alu is
end entity tb_alu;

architecture sim of tb_alu is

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

    signal a      : std_logic_vector(31 downto 0) := (others => '0');
    signal b      : std_logic_vector(31 downto 0) := (others => '0');
    signal shift_amount : std_logic_vector(4 downto 0) := (others => '0');
    signal alu_op : std_logic_vector(3 downto 0)  := (others => '0');
    signal result : std_logic_vector(31 downto 0);
    signal z_out  : std_logic;
    signal n_out  : std_logic;
    signal c_out  : std_logic;

begin

    dut : entity work.alu
        port map (
            alu_op => alu_op,
            a      => a,
            b      => b,
            shift_amount => shift_amount,
            result => result,
            z_out  => z_out,
            n_out  => n_out,
            c_out  => c_out
        );

    stim : process
        constant pattern : unsigned(31 downto 0) := x"951D0CA7";
        variable one_hot_v : unsigned(31 downto 0);
        procedure apply (constant aa, bb   : in std_logic_vector(31 downto 0);
                         constant op       : in std_logic_vector(3 downto 0);
                         constant er       : in std_logic_vector(31 downto 0);
                         constant ez, en, ec : in std_logic;
                         constant nm       : in string) is
        begin
            a      <= aa;
            shift_amount <= bb(4 downto 0);
            if op = ALU_SHL or op = ALU_SHR then
                b <= not bb; -- A shift must ignore the operand mux.
            else
                b <= bb;
            end if;
            alu_op <= op;
            wait for 1 ns;
            check_slv(result, er, nm & " result");
            check_sl(z_out, ez, nm & " Z");
            check_sl(n_out, en, nm & " N");
            check_sl(c_out, ec, nm & " C");
        end procedure apply;

        function zero_flag(value : unsigned) return std_logic is
        begin
            if value = 0 then
                return '1';
            end if;
            return '0';
        end function;

        -- Repeated single-bit shifts give a reference independent of the
        -- multiplier split, including bit 32 (SHL carry) and zero results.
        procedure sweep_shifts(value : in unsigned(31 downto 0)) is
            variable left_v, right_v : unsigned(31 downto 0) := value;
            variable carry_v : std_logic := '0';
            variable amount_v : std_logic_vector(31 downto 0);
        begin
            for i in 0 to 31 loop
                amount_v := std_logic_vector(to_unsigned(i, 32));
                apply(std_logic_vector(value), amount_v, ALU_SHL,
                      std_logic_vector(left_v), zero_flag(left_v), left_v(31),
                      carry_v, "SHL by" & integer'image(i));
                apply(std_logic_vector(value), amount_v, ALU_SHR,
                      std_logic_vector(right_v), zero_flag(right_v), right_v(31),
                      '0', "SHR by" & integer'image(i));
                carry_v := left_v(31);
                left_v := left_v(30 downto 0) & '0';
                right_v := '0' & right_v(31 downto 1);
            end loop;
        end procedure;
    begin
        -- ADD -----------------------------------------------------------------
        apply(x"00000001", x"FFFFFFFF", ALU_ADD, x"00000000", '1', '0', '1', "ADD 1+(-1)");
        apply(x"7FFFFFFF", x"00000001", ALU_ADD, x"80000000", '0', '1', '0', "ADD 7FFFFFFF+1");
        apply(x"00000000", x"00000000", ALU_ADD, x"00000000", '1', '0', '0', "ADD 0+0");
        apply(x"12345678", x"11111111", ALU_ADD, x"23456789", '0', '0', '0', "ADD plain");

        -- SUB (C = borrow: '1' iff a < b unsigned) ----------------------------
        apply(x"00000005", x"00000003", ALU_SUB, x"00000002", '0', '0', '0', "SUB a>b");
        apply(x"00000003", x"00000005", ALU_SUB, x"FFFFFFFE", '0', '1', '1', "SUB a<b");
        apply(x"00000005", x"00000005", ALU_SUB, x"00000000", '1', '0', '0', "SUB a=b");
        apply(x"00000000", x"00000001", ALU_SUB, x"FFFFFFFF", '0', '1', '1', "SUB 0-1");

        -- CMP has no opcode of its own: Unit 03 decodes it as ALU_SUB with
        -- RegWrite=0 and ccr_en="11", so CMP inherits exactly this borrow.
        -- JZ uses Z, JN uses N, JC uses C='1' -> "a < b unsigned".
        apply(x"00000005", x"00000005", ALU_SUB, x"00000000", '1', '0', '0', "CMP equal");
        apply(x"00000003", x"00000005", ALU_SUB, x"FFFFFFFE", '0', '1', '1', "CMP less (JC taken)");

        -- Unsigned and signed disagree here: 7FFFFFFF < 80000000 unsigned
        -- (borrow = 1) although signed 7FFFFFFF > 80000000.  A borrow taken
        -- from the sign bit instead of a 33-bit chain would return '0'.
        apply(x"7FFFFFFF", x"80000000", ALU_SUB, x"FFFFFFFF", '0', '1', '1', "SUB unsigned borrow");
        apply(x"FFFFFFFF", x"00000000", ALU_SUB, x"FFFFFFFF", '0', '1', '0', "SUB max - 0");

        -- Logic ---------------------------------------------------------------
        apply(x"F0F0F0F0", x"FF00FF00", ALU_AND, x"F000F000", '0', '1', '0', "AND");
        apply(x"0F0F0F0F", x"00000000", ALU_NOT, x"F0F0F0F0", '0', '1', '0', "NOT");

        -- INC -----------------------------------------------------------------
        apply(x"FFFFFFFF", x"00000000", ALU_INC, x"00000000", '1', '0', '1', "INC FFFFFFFF");
        apply(x"00000001", x"00000000", ALU_INC, x"00000002", '0', '0', '0', "INC 1");
        apply(x"FFFFFFFF", x"DEADBEEF", ALU_INC, x"00000000", '1', '0', '1', "INC ignores B");

        -- Pass-through --------------------------------------------------------
        apply(x"11111111", x"22222222", ALU_PASS_A, x"11111111", '0', '0', '0', "PASS_A");
        apply(x"11111111", x"22222222", ALU_PASS_B, x"22222222", '0', '0', '0', "PASS_B");
        apply(x"11111111", x"00000000", ALU_PASS_B, x"00000000", '1', '0', '0', "PASS_B of zero");

        -- SHL: carry is the last bit shifted out = a(32-shamt) ----------------
        apply(x"80000001", x"00000001", ALU_SHL, x"00000002", '0', '0', '1', "SHL by 1");
        apply(x"80000001", x"00000000", ALU_SHL, x"80000001", '0', '1', '0', "SHL by 0");
        apply(x"FFFFFFFE", x"0000001F", ALU_SHL, x"00000000", '1', '0', '1', "SHL by 31");

        -- SHR: logical, carry never latched because ccr_en = "10" -------------
        apply(x"80000000", x"0000001F", ALU_SHR, x"00000001", '0', '0', '0', "SHR by 31");
        apply(x"FFFFFFFF", x"00000004", ALU_SHR, x"0FFFFFFF", '0', '0', '0', "SHR by 4");

        sweep_shifts(pattern);
        -- Dense bits on both sides of the multiplier split, including
        -- right-shift windows that discard all nonzero bits.
        sweep_shifts(x"FFFFFFFF");
        sweep_shifts(x"0001FFFF");
        sweep_shifts(x"FFFF8000");
        for bit_index in 0 to 31 loop
            one_hot_v := (others => '0');
            one_hot_v(bit_index) := '1';
            sweep_shifts(one_hot_v);
        end loop;

        -- SETC ----------------------------------------------------------------
        apply(x"12345678", x"87654321", ALU_SETC, x"00000000", '1', '0', '1', "SETC");

        -- Reserved opcodes cannot leak a previous shift or SETC result.
        for op in 8 to 15 loop
            if op /= 9 and op /= 13 then
                apply(x"FFFFFFFF", x"FFFFFFFF", std_logic_vector(to_unsigned(op, 4)),
                      x"00000000", '1', '0', '0', "unused op" & integer'image(op));
            end if;
        end loop;

        end_suite("tb_alu");
        wait;
    end process stim;

end architecture sim;
