--=============================================================================
-- File   : sim/tb_agent3/tb_ccr.vhd
-- Owner  : Agent 3.  Covers docs/units/06_Execute1_Stage_EX1.md (V2).
--
-- Every ccr_en code, the flush guard, RTI restore priority, EX2 clear, the
-- EX1-write-beats-EX2-clear rule, global_en freeze and reset.
--
-- Stimulus is applied on the falling edge and sampled after the rising edge so
-- there is never a race with the register.
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;
use work.tb_pkg.all;

entity tb_ccr is
end entity tb_ccr;

architecture sim of tb_ccr is

    signal clk       : std_logic := '0';
    signal sim_run   : std_logic := '1';
    signal rst       : std_logic := '0';
    signal global_en : std_logic := '1';

    signal ex1_valid : std_logic := '0';
    signal ccr_en    : std_logic_vector(1 downto 0) := "00";
    signal alu_z     : std_logic := '0';
    signal alu_n     : std_logic := '0';
    signal alu_c     : std_logic := '0';

    signal ex2_clr_z : std_logic := '0';
    signal ex2_clr_n : std_logic := '0';
    signal ex2_clr_c : std_logic := '0';

    signal rti_valid : std_logic := '0';
    signal rti_flags : std_logic_vector(2 downto 0) := "000";

    signal z_out     : std_logic;
    signal n_out     : std_logic;
    signal c_out     : std_logic;

begin

    p_clk : process
    begin
        while sim_run = '1' loop
            clk <= '0';
            wait for 5 ns;
            clk <= '1';
            wait for 5 ns;
        end loop;
        wait;
    end process p_clk;

    dut : entity work.ccr
        port map (
            clk       => clk,
            rst       => rst,
            global_en => global_en,
            ex1_valid => ex1_valid,
            ccr_en    => ccr_en,
            alu_z     => alu_z,
            alu_n     => alu_n,
            alu_c     => alu_c,
            ex2_clr_z => ex2_clr_z,
            ex2_clr_n => ex2_clr_n,
            ex2_clr_c => ex2_clr_c,
            rti_valid => rti_valid,
            rti_flags => rti_flags,
            z_out     => z_out,
            n_out     => n_out,
            c_out     => c_out
        );

    stim : process
    begin
        -- 1. reset clears all three ------------------------------------------
        wait until falling_edge(clk);
        rst <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        check_sl(z_out, '0', "reset Z");
        check_sl(n_out, '0', "reset N");
        check_sl(c_out, '0', "reset C");
        wait until falling_edge(clk);
        rst <= '0';

        -- 2. ccr_en = "11" writes all three ----------------------------------
        ccr_en <= "11"; alu_z <= '1'; alu_n <= '1'; alu_c <= '1'; ex1_valid <= '1';
        wait until rising_edge(clk); wait for 1 ns;
        check_sl(z_out, '1', "en=11 Z");
        check_sl(n_out, '1', "en=11 N");
        check_sl(c_out, '1', "en=11 C");

        -- 3. ccr_en = "01" writes C only (SETC): Z/N must hold ---------------
        wait until falling_edge(clk);
        ccr_en <= "01"; alu_z <= '0'; alu_n <= '0'; alu_c <= '0';
        wait until rising_edge(clk); wait for 1 ns;
        check_sl(z_out, '1', "en=01 holds Z");
        check_sl(n_out, '1', "en=01 holds N");
        check_sl(c_out, '0', "en=01 writes C");

        -- 4. ccr_en = "10" writes Z/N only: C must hold ----------------------
        wait until falling_edge(clk);
        ccr_en <= "10"; alu_z <= '0'; alu_n <= '0'; alu_c <= '1';
        wait until rising_edge(clk); wait for 1 ns;
        check_sl(z_out, '0', "en=10 writes Z");
        check_sl(n_out, '0', "en=10 writes N");
        check_sl(c_out, '0', "en=10 holds C");

        -- 5. ccr_en = "00" holds everything ----------------------------------
        wait until falling_edge(clk);
        ccr_en <= "00"; alu_z <= '1'; alu_n <= '1'; alu_c <= '1';
        wait until rising_edge(clk); wait for 1 ns;
        check_sl(z_out, '0', "en=00 holds Z");
        check_sl(n_out, '0', "en=00 holds N");
        check_sl(c_out, '0', "en=00 holds C");

        -- 6. ex1_valid = 0 blocks a write (instruction killed by flush_e1) ---
        wait until falling_edge(clk);
        ccr_en <= "11"; alu_z <= '1'; alu_n <= '1'; alu_c <= '1'; ex1_valid <= '0';
        wait until rising_edge(clk); wait for 1 ns;
        check_sl(z_out, '0', "invalid EX1 does not write Z");
        check_sl(n_out, '0', "invalid EX1 does not write N");
        check_sl(c_out, '0', "invalid EX1 does not write C");

        -- 7. EX1 write beats EX2 clear on the same bit -----------------------
        wait until falling_edge(clk);
        ex1_valid <= '1'; ccr_en <= "11"; alu_z <= '1'; alu_n <= '1'; alu_c <= '1';
        ex2_clr_z <= '1'; ex2_clr_n <= '1'; ex2_clr_c <= '1';
        wait until rising_edge(clk); wait for 1 ns;
        check_sl(z_out, '1', "EX1 write beats EX2 clear Z");
        check_sl(n_out, '1', "EX1 write beats EX2 clear N");
        check_sl(c_out, '1', "EX1 write beats EX2 clear C");

        -- 8. EX2 clear alone clears the selected bit only ---------------------
        wait until falling_edge(clk);
        ex1_valid <= '0'; ccr_en <= "00";
        ex2_clr_z <= '1'; ex2_clr_n <= '0'; ex2_clr_c <= '0';
        wait until rising_edge(clk); wait for 1 ns;
        check_sl(z_out, '0', "EX2 clr Z");
        check_sl(n_out, '1', "EX2 clr leaves N");
        check_sl(c_out, '1', "EX2 clr leaves C");
        wait until falling_edge(clk);
        ex2_clr_z <= '0';

        -- 9. RTI restore beats an EX1 write ----------------------------------
        wait until falling_edge(clk);
        rti_valid <= '1'; rti_flags <= "011";            -- Z=0, N=1, C=1
        ex1_valid <= '1'; ccr_en <= "11"; alu_z <= '0'; alu_n <= '0'; alu_c <= '0';
        wait until rising_edge(clk); wait for 1 ns;
        check_sl(z_out, '0', "RTI restores Z");
        check_sl(n_out, '1', "RTI restores N");
        check_sl(c_out, '1', "RTI restores C");

        -- 10. global_en = 0 freezes the register -----------------------------
        -- ex1_valid is cleared on the same edge so the intervening rising edge
        -- cannot write Z/N/C with the stale ALU inputs of step 9.
        wait until falling_edge(clk);
        rti_valid <= '0';
        ex1_valid <= '0';
        global_en <= '0';
        alu_z <= '1'; alu_n <= '0'; alu_c <= '0'; ccr_en <= "11";
        wait until rising_edge(clk); wait for 1 ns;
        check_sl(z_out, '0', "global_en=0 holds Z");
        check_sl(n_out, '1', "global_en=0 holds N");
        check_sl(c_out, '1', "global_en=0 holds C");
        wait until falling_edge(clk);
        global_en <= '1';

        -- 11. reset still wins ------------------------------------------------
        wait until falling_edge(clk);
        rst <= '1';
        wait until rising_edge(clk); wait for 1 ns;
        check_sl(z_out, '0', "reset again Z");
        check_sl(n_out, '0', "reset again N");
        check_sl(c_out, '0', "reset again C");

        -- 12. reset must work while the machine is HALTED (global_en = '0') ---
        -- HLT drops global_en.  If rst sits inside the global_en gate, a reset
        -- pressed after HLT never clears the flags: the CPU restarts with the
        -- halted program's Z/N/C.  rst therefore has priority over global_en.
        wait until falling_edge(clk);
        rst       <= '0';
        global_en <= '1';
        ex1_valid <= '1'; ccr_en <= "11"; alu_z <= '1'; alu_n <= '1'; alu_c <= '1';
        wait until rising_edge(clk); wait for 1 ns;
        check_sl(z_out, '1', "pre-halt Z set");
        wait until falling_edge(clk);
        global_en <= '0';
        ex1_valid <= '0';
        rst       <= '1';
        wait until rising_edge(clk); wait for 1 ns;
        check_sl(z_out, '0', "reset while halted Z");
        check_sl(n_out, '0', "reset while halted N");
        check_sl(c_out, '0', "reset while halted C");
        wait until falling_edge(clk);
        rst       <= '0';
        global_en <= '1';

        end_suite("tb_ccr");
        sim_run <= '0';
        wait;
    end process stim;

end architecture sim;
