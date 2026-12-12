--=============================================================================
-- File   : sim/tb_agent3/tb_ex1_ex2_reg.vhd
-- Owner  : Agent 3.  Covers docs/units/06_Execute1_Stage_EX1.md (V4).
--
-- Walks a single '1' through all 133 bit positions, which proves the field map
-- in one pass, then checks flush_e2, rst and the global_en freeze.
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;
use work.tb_pkg.all;

entity tb_ex1_ex2_reg is
end entity tb_ex1_ex2_reg;

architecture sim of tb_ex1_ex2_reg is

    constant WIDTH : integer := 133;

    signal clk       : std_logic := '0';
    signal sim_run   : std_logic := '1';
    signal rst       : std_logic := '0';
    signal global_en : std_logic := '1';
    signal flush_e2  : std_logic := '0';
    signal d_in      : std_logic_vector(WIDTH - 1 downto 0) := (others => '0');
    signal q         : std_logic_vector(WIDTH - 1 downto 0);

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

    dut : entity work.ex1_ex2_reg
        generic map (WIDTH => WIDTH)
        port map (
            clk       => clk,
            rst       => rst,
            global_en => global_en,
            flush_e2  => flush_e2,
            d_in      => d_in,
            q         => q
        );

    stim : process
        constant ZERO : std_logic_vector(WIDTH - 1 downto 0) := (others => '0');
        constant ONES : std_logic_vector(WIDTH - 1 downto 0) := (others => '1');
        variable exp  : std_logic_vector(WIDTH - 1 downto 0);
    begin
        -- 1. reset clears the whole word -------------------------------------
        wait until falling_edge(clk);
        rst <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        check_slv(q, ZERO, "reset clears word");
        wait until falling_edge(clk);
        rst <= '0';

        -- 2. one-hot walk over all 133 positions -----------------------------
        for i in 0 to WIDTH - 1 loop
            exp := (others => '0');
            exp(i) := '1';
            wait until falling_edge(clk);
            d_in <= exp;
            wait until rising_edge(clk);
            wait for 1 ns;
            check_slv(q, exp, "field map bit " & integer'image(i));
        end loop;

        -- 3. flush_e2 clears v AND every side-effect control in one go ------
        wait until falling_edge(clk);
        d_in <= (others => '1');
        wait until rising_edge(clk);
        wait for 1 ns;
        check_slv(q, (WIDTH - 1 downto 0 => '1'), "all ones latched");
        wait until falling_edge(clk);
        flush_e2 <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        check_slv(q, ZERO, "flush_e2 clears word");
        wait until falling_edge(clk);
        flush_e2 <= '0';

        -- 4. flush_e2 has priority over a valid input on the same edge ------
        d_in <= (others => '1');
        flush_e2 <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        check_slv(q, ZERO, "flush_e2 beats d_in");
        wait until falling_edge(clk);
        flush_e2 <= '0';

        -- 5. global_en = 0 freezes the register ------------------------------
        d_in <= (others => '1');
        global_en <= '0';
        wait until rising_edge(clk);
        wait for 1 ns;
        check_slv(q, ZERO, "global_en=0 holds");
        wait until falling_edge(clk);
        global_en <= '1';

        -- 6. rst beats a valid input on the same edge -------------------------
        rst <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        check_slv(q, ZERO, "rst beats d_in");
        wait until falling_edge(clk);
        rst <= '0';

        -- 7. rst must still clear while global_en = 0 (machine halted) --------
        wait until falling_edge(clk);
        global_en <= '1';
        d_in      <= (others => '1');
        wait until rising_edge(clk);
        wait for 1 ns;
        check_slv(q, ONES, "loaded before halt");
        wait until falling_edge(clk);
        global_en <= '0';
        rst       <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        check_slv(q, ZERO, "rst clears while global_en=0");
        wait until falling_edge(clk);
        rst       <= '0';
        global_en <= '1';

        end_suite("tb_ex1_ex2_reg");
        sim_run <= '0';
        wait;
    end process stim;

end architecture sim;
