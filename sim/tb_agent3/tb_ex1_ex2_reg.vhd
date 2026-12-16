--=============================================================================
-- File   : sim/tb_agent3/tb_ex1_ex2_reg.vhd
-- Covers : rtl/execute1/ex1_ex2_reg.vhd (named ports, async rst, 131 static bits)
--
-- Walks a single '1' through all 131 bit positions mapped across every named
-- port, then checks flush_e2, async rst, global_en freeze, and async rst while
-- halted (without waiting for a clock edge).
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;
use work.tb_pkg.all;

entity tb_ex1_ex2_reg is
    generic (DYNAMIC_PREDICT : boolean := DYNAMIC_PREDICT_DEFAULT);
end entity tb_ex1_ex2_reg;

architecture sim of tb_ex1_ex2_reg is

    constant WIDTH : integer := 131;

    signal clk       : std_logic := '0';
    signal sim_run   : std_logic := '1';
    signal rst       : std_logic := '0';
    signal global_en : std_logic := '1';
    signal flush_e2  : std_logic := '0';

    signal d_in      : std_logic_vector(WIDTH - 1 downto 0) := (others => '0');
    signal q         : std_logic_vector(WIDTH - 1 downto 0);
    signal pred_out  : std_logic;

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
        generic map (DYNAMIC_PREDICT => DYNAMIC_PREDICT)
        port map (
            clk               => clk,
            rst               => rst,
            global_en         => global_en,
            flush_e2          => flush_e2,
            reg_write_in      => d_in(0),
            mem_to_reg_in     => d_in(1),
            load_pc_mem_in    => d_in(2),
            out_en_in         => d_in(3),
            mem_write_in      => d_in(4),
            mem_read_in       => d_in(5),
            is_rti_in         => d_in(6),
            push_call_int_in  => d_in(7),
            st_op_in          => d_in(8),
            mem_data_sel_in   => d_in(10 downto 9),
            mem_addr_sel_in   => d_in(12 downto 11),
            br_c_in           => d_in(13),
            jump_sel_in       => d_in(15 downto 14),
            is_hlt_in         => d_in(16),
            pc_in             => d_in(28 downto 17),
            r1_fwd_in         => d_in(60 downto 29),
            r2_fwd_in         => d_in(92 downto 61),
            alu_out_in        => d_in(124 downto 93),
            rdst_in           => d_in(127 downto 125),
            int_op_in         => d_in(129 downto 128),
            v_in              => d_in(130),
            pred_taken_in     => '1',

            reg_write_out     => q(0),
            mem_to_reg_out    => q(1),
            load_pc_mem_out   => q(2),
            out_en_out        => q(3),
            mem_write_out     => q(4),
            mem_read_out      => q(5),
            is_rti_out        => q(6),
            push_call_int_out => q(7),
            st_op_out         => q(8),
            mem_data_sel_out  => q(10 downto 9),
            mem_addr_sel_out  => q(12 downto 11),
            br_c_out          => q(13),
            jump_sel_out      => q(15 downto 14),
            is_hlt_out        => q(16),
            pc_out            => q(28 downto 17),
            r1_fwd_out        => q(60 downto 29),
            r2_fwd_out        => q(92 downto 61),
            alu_out_out       => q(124 downto 93),
            rdst_out          => q(127 downto 125),
            int_op_out        => q(129 downto 128),
            v_out             => q(130),
            pred_taken_out    => pred_out
        );

    stim : process
        constant ZERO : std_logic_vector(WIDTH - 1 downto 0) := (others => '0');
        constant ONES : std_logic_vector(WIDTH - 1 downto 0) := (others => '1');
        variable exp  : std_logic_vector(WIDTH - 1 downto 0);
    begin
        -- 1. async reset clears every named port immediately -----------------
        wait until falling_edge(clk);
        rst <= '1';
        wait for 1 ns;
        check_slv(q, ZERO, "async reset clears all ports");
        check_sl(pred_out, '0', "reset clears prediction");
        wait until rising_edge(clk);
        wait until falling_edge(clk);
        rst <= '0';

        -- 2. one-hot walk over all 131 positions -----------------------------
        for i in 0 to WIDTH - 1 loop
            exp := (others => '0');
            exp(i) := '1';
            wait until falling_edge(clk);
            d_in <= exp;
            wait until rising_edge(clk);
            wait for 1 ns;
            check_slv(q, exp, "named port bit " & integer'image(i));
        end loop;

        -- 3. flush_e2 clears v AND every side-effect control -----------------
        wait until falling_edge(clk);
        d_in <= ONES;
        wait until rising_edge(clk);
        wait for 1 ns;
        check_slv(q, ONES, "all ones latched");
        if DYNAMIC_PREDICT then
            check_sl(pred_out, '1', "dynamic prediction captured");
        else
            check_sl(pred_out, '0', "static prediction tied low");
        end if;
        wait until falling_edge(clk);
        flush_e2 <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        -- Payload bits 17..129 may advance on flush.
        check_sl(q(130), '0', "flush clears valid");
        check_slv(q(16 downto 0), ZERO(16 downto 0), "flush clears controls");
        check_sl(pred_out, '0', "flush clears prediction");
        wait until falling_edge(clk);
        flush_e2 <= '0';

        -- 4. flush_e2 beats valid inputs on same edge ------------------------
        d_in     <= ONES;
        flush_e2 <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        check_sl(q(130), '0', "flush beats valid input");
        check_slv(q(16 downto 0), ZERO(16 downto 0), "flush beats controls");
        exp := q;
        wait until falling_edge(clk);
        flush_e2 <= '0';

        -- 5. global_en = 0 freezes all ports ---------------------------------
        d_in      <= not exp;
        global_en <= '0';
        wait until rising_edge(clk);
        wait for 1 ns;
        check_slv(q, exp, "global_en=0 holds");
        wait until falling_edge(clk);
        global_en <= '1';

        -- 6. rst beats valid inputs on same edge -----------------------------
        d_in <= ONES;
        rst <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        check_slv(q, ZERO, "rst beats inputs");
        wait until falling_edge(clk);
        rst <= '0';

        -- 7. async rst clears immediately even while global_en = 0 (halted) --
        wait until falling_edge(clk);
        global_en <= '1';
        d_in      <= ONES;
        wait until rising_edge(clk);
        wait for 1 ns;
        check_slv(q, ONES, "loaded before halt");
        wait until falling_edge(clk);
        global_en <= '0';
        rst       <= '1';
        wait for 1 ns;
        check_slv(q, ZERO, "async rst clears immediately while global_en=0");
        wait until rising_edge(clk);
        wait until falling_edge(clk);
        rst       <= '0';
        global_en <= '1';

        end_suite("tb_ex1_ex2_reg");
        sim_run <= '0';
        wait;
    end process stim;

end architecture sim;
