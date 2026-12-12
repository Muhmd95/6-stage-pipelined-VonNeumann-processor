--=============================================================================
-- File   : sim/tb_agent3/tb_forwarding_unit.vhd
-- Owner  : Agent 3.  Covers docs/units/05_Forwarding_Unit.md (V3).
--
-- Three taps, nearest-producer priority, load suppression of taps 1 and 2,
-- swap_fwd_inhibit on tap 1 only, and the two "must still forward" proofs:
--   * a producer with reg_write = '0' never forwards;
--   * a producer with rdst = "000" and reg_write = '1' DOES forward, which is
--     what proves no R0 guard leaked into this file (R0 is a normal GP
--     register; Unit 05 rule 1: no R0 suppression).
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;
use work.tb_pkg.all;

entity tb_forwarding_unit is
end entity tb_forwarding_unit;

architecture sim of tb_forwarding_unit is

    signal ex1_rsrc1        : std_logic_vector(2 downto 0) := "001";
    signal ex1_rsrc2        : std_logic_vector(2 downto 0) := "010";
    signal swap_fwd_inhibit : std_logic := '0';

    signal ex1_ex2_v          : std_logic := '0';
    signal ex1_ex2_reg_write  : std_logic := '0';
    signal ex1_ex2_mem_to_reg : std_logic := '0';
    signal ex1_ex2_rdst       : std_logic_vector(2 downto 0) := "000";

    signal ex2_mem_v          : std_logic := '0';
    signal ex2_mem_reg_write  : std_logic := '0';
    signal ex2_mem_mem_to_reg : std_logic := '0';
    signal ex2_mem_rdst       : std_logic_vector(2 downto 0) := "000";

    signal mem_wb_v           : std_logic := '0';
    signal mem_wb_reg_write   : std_logic := '0';
    signal mem_wb_rdst        : std_logic_vector(2 downto 0) := "000";

    signal fwd_a : std_logic_vector(1 downto 0);
    signal fwd_b : std_logic_vector(1 downto 0);

begin

    dut : entity work.forwarding_unit
        port map (
            ex1_rsrc1          => ex1_rsrc1,
            ex1_rsrc2          => ex1_rsrc2,
            swap_fwd_inhibit   => swap_fwd_inhibit,
            ex1_ex2_v          => ex1_ex2_v,
            ex1_ex2_reg_write  => ex1_ex2_reg_write,
            ex1_ex2_mem_to_reg => ex1_ex2_mem_to_reg,
            ex1_ex2_rdst       => ex1_ex2_rdst,
            ex2_mem_v          => ex2_mem_v,
            ex2_mem_reg_write  => ex2_mem_reg_write,
            ex2_mem_mem_to_reg => ex2_mem_mem_to_reg,
            ex2_mem_rdst       => ex2_mem_rdst,
            mem_wb_v           => mem_wb_v,
            mem_wb_reg_write   => mem_wb_reg_write,
            mem_wb_rdst        => mem_wb_rdst,
            fwd_a              => fwd_a,
            fwd_b              => fwd_b
        );

    stim : process
        -- clears every producer, then applies one scenario
        procedure clear_all is
        begin
            swap_fwd_inhibit   <= '0';
            ex1_ex2_v          <= '0';
            ex1_ex2_reg_write  <= '0';
            ex1_ex2_mem_to_reg <= '0';
            ex1_ex2_rdst       <= "000";
            ex2_mem_v          <= '0';
            ex2_mem_reg_write  <= '0';
            ex2_mem_mem_to_reg <= '0';
            ex2_mem_rdst       <= "000";
            mem_wb_v           <= '0';
            mem_wb_reg_write   <= '0';
            mem_wb_rdst        <= "000";
        end procedure clear_all;
    begin
        -- 1. no producer: both operands come from the register file ---------
        clear_all;
        wait for 1 ns;
        check_slv(fwd_a, "00", "idle fwd_a");
        check_slv(fwd_b, "00", "idle fwd_b");

        -- 2. tap 1 for A only ------------------------------------------------
        clear_all;
        ex1_ex2_v <= '1'; ex1_ex2_reg_write <= '1'; ex1_ex2_rdst <= "001";
        wait for 1 ns;
        check_slv(fwd_a, "01", "tap1 fwd_a");
        check_slv(fwd_b, "00", "tap1 fwd_b untouched");

        -- 3. tap 1 for B only ------------------------------------------------
        clear_all;
        ex1_ex2_v <= '1'; ex1_ex2_reg_write <= '1'; ex1_ex2_rdst <= "010";
        wait for 1 ns;
        check_slv(fwd_a, "00", "tap1 fwd_a untouched");
        check_slv(fwd_b, "01", "tap1 fwd_b");

        -- 4. tap 2 -----------------------------------------------------------
        clear_all;
        ex2_mem_v <= '1'; ex2_mem_reg_write <= '1'; ex2_mem_rdst <= "001";
        wait for 1 ns;
        check_slv(fwd_a, "10", "tap2 fwd_a");

        -- 5. tap 3 -----------------------------------------------------------
        clear_all;
        mem_wb_v <= '1'; mem_wb_reg_write <= '1'; mem_wb_rdst <= "001";
        wait for 1 ns;
        check_slv(fwd_a, "11", "tap3 fwd_a");

        -- 6. nearest producer wins when all three match ----------------------
        clear_all;
        ex1_ex2_v <= '1'; ex1_ex2_reg_write <= '1'; ex1_ex2_rdst <= "001";
        ex2_mem_v <= '1'; ex2_mem_reg_write <= '1'; ex2_mem_rdst <= "001";
        mem_wb_v  <= '1'; mem_wb_reg_write  <= '1'; mem_wb_rdst  <= "001";
        wait for 1 ns;
        check_slv(fwd_a, "01", "priority EX1/EX2 over both");

        -- 7. load in EX1/EX2 suppresses tap 1, falls back to EX2/MEM ---------
        clear_all;
        ex1_ex2_v <= '1'; ex1_ex2_reg_write <= '1'; ex1_ex2_mem_to_reg <= '1';
        ex1_ex2_rdst <= "001";
        ex2_mem_v <= '1'; ex2_mem_reg_write <= '1'; ex2_mem_rdst <= "001";
        wait for 1 ns;
        check_slv(fwd_a, "10", "load blocks tap1");

        -- 8. load in EX2/MEM suppresses tap 2, falls back to MEM/WB ----------
        clear_all;
        ex2_mem_v <= '1'; ex2_mem_reg_write <= '1'; ex2_mem_mem_to_reg <= '1';
        ex2_mem_rdst <= "001";
        mem_wb_v <= '1'; mem_wb_reg_write <= '1'; mem_wb_rdst <= "001";
        wait for 1 ns;
        check_slv(fwd_a, "11", "load blocks tap2");

        -- 9. load in MEM/WB still forwards (wb_data is real data) ------------
        clear_all;
        mem_wb_v <= '1'; mem_wb_reg_write <= '1'; mem_wb_rdst <= "001";
        wait for 1 ns;
        check_slv(fwd_a, "11", "load at WB still forwards");

        -- 10. swap_fwd_inhibit blocks tap 1 only -----------------------------
        clear_all;
        swap_fwd_inhibit <= '1';
        ex1_ex2_v <= '1'; ex1_ex2_reg_write <= '1'; ex1_ex2_rdst <= "001";
        ex2_mem_v <= '1'; ex2_mem_reg_write <= '1'; ex2_mem_rdst <= "001";
        wait for 1 ns;
        check_slv(fwd_a, "10", "swap inhibit blocks tap1 only");

        -- 11. producer with reg_write = 0 never forwards ---------------------
        clear_all;
        ex1_ex2_v <= '1'; ex1_ex2_reg_write <= '0'; ex1_ex2_rdst <= "001";
        ex2_mem_v <= '1'; ex2_mem_reg_write <= '0'; ex2_mem_rdst <= "001";
        mem_wb_v  <= '1'; mem_wb_reg_write  <= '0'; mem_wb_rdst  <= "001";
        wait for 1 ns;
        check_slv(fwd_a, "00", "reg_write=0 does not forward");

        -- 12. R0 producer: reg_write = 1 and rdst = "000" must forward.
        --     R0 is a normal GP register (Unit 05 rule 1); an R0 guard here
        --     would break this check.
        clear_all;
        ex1_rsrc1 <= "000";
        ex1_ex2_v <= '1'; ex1_ex2_reg_write <= '1'; ex1_ex2_rdst <= "000";
        wait for 1 ns;
        check_slv(fwd_a, "01", "rdst=000 forwards (no local R0 guard)");
        check_slv(fwd_b, "00", "rdst=000 does not match rsrc2");
        ex1_rsrc1 <= "001";

        -- 13. no producer valid => no forward even with matching rdst --------
        clear_all;
        ex1_ex2_v <= '0'; ex1_ex2_reg_write <= '1'; ex1_ex2_rdst <= "001";
        wait for 1 ns;
        check_slv(fwd_a, "00", "invalid producer does not forward");

        end_suite("tb_forwarding_unit");
        wait;
    end process stim;

end architecture sim;
