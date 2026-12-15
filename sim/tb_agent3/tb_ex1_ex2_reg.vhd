--=============================================================================
-- File   : sim/tb_agent3/tb_ex1_ex2_reg.vhd
-- Covers : rtl/execute1/ex1_ex2_reg.vhd (named ports, async rst, 133 static bits)
--
-- Walks a single '1' through all 133 bit positions mapped across every named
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

    constant WIDTH : integer := 133;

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
            is_ret_in         => d_in(7),
            is_call_in        => d_in(8),
            push_call_int_in  => d_in(9),
            st_op_in          => d_in(10),
            mem_data_sel_in   => d_in(12 downto 11),
            mem_addr_sel_in   => d_in(14 downto 13),
            br_c_in           => d_in(15),
            jump_sel_in       => d_in(17 downto 16),
            is_hlt_in         => d_in(18),
            pc_in             => d_in(30 downto 19),
            r1_fwd_in         => d_in(62 downto 31),
            r2_fwd_in         => d_in(94 downto 63),
            alu_out_in        => d_in(126 downto 95),
            rdst_in           => d_in(129 downto 127),
            int_op_in         => d_in(131 downto 130),
            v_in              => d_in(132),
            pred_taken_in     => '1',

            reg_write_out     => q(0),
            mem_to_reg_out    => q(1),
            load_pc_mem_out   => q(2),
            out_en_out        => q(3),
            mem_write_out     => q(4),
            mem_read_out      => q(5),
            is_rti_out        => q(6),
            is_ret_out        => q(7),
            is_call_out       => q(8),
            push_call_int_out => q(9),
            st_op_out         => q(10),
            mem_data_sel_out  => q(12 downto 11),
            mem_addr_sel_out  => q(14 downto 13),
            br_c_out          => q(15),
            jump_sel_out      => q(17 downto 16),
            is_hlt_out        => q(18),
            pc_out            => q(30 downto 19),
            r1_fwd_out        => q(62 downto 31),
            r2_fwd_out        => q(94 downto 63),
            alu_out_out       => q(126 downto 95),
            rdst_out          => q(129 downto 127),
            int_op_out        => q(131 downto 130),
            v_out             => q(132),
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

        -- 2. one-hot walk over all 133 positions -----------------------------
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
        check_slv(q, ZERO, "flush_e2 clears all ports");
        check_sl(pred_out, '0', "flush clears prediction");
        wait until falling_edge(clk);
        flush_e2 <= '0';

        -- 4. flush_e2 beats valid inputs on same edge ------------------------
        d_in     <= ONES;
        flush_e2 <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        check_slv(q, ZERO, "flush_e2 beats inputs");
        wait until falling_edge(clk);
        flush_e2 <= '0';

        -- 5. global_en = 0 freezes all ports ---------------------------------
        d_in      <= ONES;
        global_en <= '0';
        wait until rising_edge(clk);
        wait for 1 ns;
        check_slv(q, ZERO, "global_en=0 holds");
        wait until falling_edge(clk);
        global_en <= '1';

        -- 6. rst beats valid inputs on same edge -----------------------------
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
