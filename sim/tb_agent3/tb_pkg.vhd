--=============================================================================
-- File   : sim/tb_agent3/tb_pkg.vhd
-- Owner  : Agent 3.  Reusable by any owner's testbench.
--
-- Minimal self-checking helpers so that a focused test reports exactly one
-- greppable result line, e.g.
--
--     tb_alu: PASS (34 checks)
--     tb_ccr: FAIL (2/18)
--
-- The counters are shared variables inside the package body, so a testbench
-- only has to call the check procedures and then end_suite once at the end.
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;

package tb_pkg is

    procedure check_slv (actual   : in std_logic_vector;
                         expected : in std_logic_vector;
                         name     : in string);

    procedure check_sl  (actual   : in std_logic;
                         expected : in std_logic;
                         name     : in string);

    procedure check_int (actual   : in integer;
                         expected : in integer;
                         name     : in string);

    -- Prints "<suite>: PASS (n checks)" or "<suite>: FAIL (k/n)" and stops
    -- the simulation on any failure.
    procedure end_suite (suite : in string);

end package tb_pkg;

package body tb_pkg is

    -- VHDL-93 has no integer'max attribute
    function imax (l, r : integer) return integer is
    begin
        if l > r then
            return l;
        else
            return r;
        end if;
    end function imax;

    -- Compact hex rendering for failure messages only (not a numeric view:
    -- unknown bits are shown as 0, which is acceptable in a MISMATCH report).
    function to_hex (v : std_logic_vector) return string is
        constant HEX : string    := "0123456789ABCDEF";
        constant N   : integer   := (v'length + 3) / 4;
        variable r   : string(1 to N);
        variable nib : integer;
    begin
        for i in 0 to N - 1 loop
            nib := 0;
            for b in 3 downto 0 loop
                nib := nib * 2;
                if (i * 4 + b) < v'length then
                    if v(v'low + i * 4 + b) = '1' then
                        nib := nib + 1;
                    end if;
                end if;
            end loop;
            r(N - i) := HEX(nib + 1);
        end loop;
        return r;
    end function to_hex;

    shared variable n_checks : integer := 0;
    shared variable n_fails  : integer := 0;

    procedure check_slv (actual   : in std_logic_vector;
                         expected : in std_logic_vector;
                         name     : in string) is
        constant W : integer := imax(actual'length, expected'length);
        variable a : std_logic_vector(W - 1 downto 0);
        variable e : std_logic_vector(W - 1 downto 0);
    begin
        n_checks := n_checks + 1;
        a := (others => '0');
        e := (others => '0');
        a(actual'length   - 1 downto 0) := actual;
        e(expected'length - 1 downto 0) := expected;
        if a /= e then
            n_fails := n_fails + 1;
            report "MISMATCH " & name &
                   " expected 0x" & to_hex(e) &
                   " got 0x" & to_hex(a)
                severity error;
        end if;
    end procedure check_slv;

    procedure check_sl (actual   : in std_logic;
                        expected : in std_logic;
                        name     : in string) is
    begin
        n_checks := n_checks + 1;
        if actual /= expected then
            n_fails := n_fails + 1;
            report "MISMATCH " & name &
                   " expected " & std_logic'image(expected) &
                   " got " & std_logic'image(actual)
                severity error;
        end if;
    end procedure check_sl;

    procedure check_int (actual   : in integer;
                         expected : in integer;
                         name     : in string) is
    begin
        n_checks := n_checks + 1;
        if actual /= expected then
            n_fails := n_fails + 1;
            report "MISMATCH " & name &
                   " expected " & integer'image(expected) &
                   " got " & integer'image(actual)
                severity error;
        end if;
    end procedure check_int;

    procedure end_suite (suite : in string) is
    begin
        if n_fails = 0 then
            report suite & ": PASS (" & integer'image(n_checks) & " checks)"
                severity note;
        else
            report suite & ": FAIL (" & integer'image(n_fails) & "/" &
                   integer'image(n_checks) & ")"
                severity failure;
        end if;
    end procedure end_suite;

end package body tb_pkg;
