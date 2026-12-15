--=============================================================================
-- File   : rtl/execute1/ccr.vhd
-- Owner  : Agent 3 (EX1).  Unit brief: docs/units/06_Execute1_Stage_EX1.md
--
-- 3-bit condition code register, exactly {Z, N, C}.
--
-- Priority (highest first):
--   1. rst                 -> all three bits cleared
--   2. rti_valid           -> restore packed flags from the interrupt word
--                             rti_flags(2)=Z <- word bit 31
--                             rti_flags(1)=N <- word bit 30
--                             rti_flags(0)=C <- word bit 29
--   3. ex1_valid & ccr_en  -> per-bit write from the EX1 ALU
--   4. ex2_clr_*           -> per-bit clear issued from the memory stage
--   5. hold
--
-- ccr_en encoding:  "00" hold, "01" C only (SETC), "10" Z and N, "11" all three.
-- ex1_valid is supplied by the top level as (id_ex1_v and not flush_e1): an
-- instruction killed in EX1 must never move a flag.
--
-- The per-bit if/elsif structure makes "EX1 write beats EX2 clear on the same
-- bit" structural rather than incidental.
--
-- Self-checking testbench: sim/tb_agent3/tb_ccr.vhd
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;
use work.isa_pkg.all;

entity ccr is
    port (
        clk        : in  std_logic;
        rst        : in  std_logic;
        global_en  : in  std_logic;

        ex1_valid  : in  std_logic;
        ccr_en     : in  ccr_en_type;
        alu_z      : in  std_logic;
        alu_n      : in  std_logic;
        alu_c      : in  std_logic;

        ex2_clr_z  : in  std_logic;
        ex2_clr_n  : in  std_logic;
        ex2_clr_c  : in  std_logic;

        rti_valid  : in  std_logic;
        rti_flags  : in  ccr_type;

        z_out      : out std_logic;
        n_out      : out std_logic;
        c_out      : out std_logic
    );
end entity ccr;

architecture rtl of ccr is

    signal z_q : std_logic;
    signal n_q : std_logic;
    signal c_q : std_logic;

begin

    p_ccr : process (clk, rst)
    begin
        -- Asynchronous active-high rst (wakes HLT immediately regardless of global_en).
        if rst = '1' then
            z_q <= '0';
            n_q <= '0';
            c_q <= '0';

        elsif rising_edge(clk) then
            if global_en = '1' then

                if rti_valid = '1' then
                    z_q <= rti_flags(2);
                    n_q <= rti_flags(1);
                    c_q <= rti_flags(0);

                else
                    if (ex1_valid = '1') and (ccr_en(1) = '1') then
                        z_q <= alu_z;
                    elsif ex2_clr_z = '1' then
                        z_q <= '0';
                    end if;

                    if (ex1_valid = '1') and (ccr_en(1) = '1') then
                        n_q <= alu_n;
                    elsif ex2_clr_n = '1' then
                        n_q <= '0';
                    end if;

                    if (ex1_valid = '1') and (ccr_en(0) = '1') then
                        c_q <= alu_c;
                    elsif ex2_clr_c = '1' then
                        c_q <= '0';
                    end if;
                end if;

            end if;
        end if;
    end process p_ccr;

    z_out <= z_q;
    n_out <= n_q;
    c_out <= c_q;

end architecture rtl;
