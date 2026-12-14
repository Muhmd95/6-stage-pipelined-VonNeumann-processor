--=============================================================================
-- File   : sim/tb_agent3/tb_hazard_detection_unit.vhd
-- Owner  : Agent 3.  Covers docs/units/04_Hazard_Detection_Unit.md (V5).
--
-- Order matters: scenario 2 is the P1 regression.  It asserts that a HLT or a
-- PC-loading instruction sitting in ID/EX1 raises flush_id but NOT bubble_e1.
-- With the original single-flavour equation bubble_e1 would be '1' here, the
-- instruction would be cleared one cycle after entering ID/EX1, and neither
-- HLT nor RET would ever reach MEM/WB.
--
-- Scenario 6b pins "FlushID clears the SWAP phase" (master §6.3) and scenario
-- 7c pins the DRAIN half of the 2-word contract: the op in IF/ID must not be
-- flushed or bubbled, and PC must advance exactly once (drain_consume_w2).
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;
use work.tb_pkg.all;

entity tb_hazard_detection_unit is
end entity tb_hazard_detection_unit;

architecture sim of tb_hazard_detection_unit is

    constant BOOT_RUN  : std_logic_vector(1 downto 0) := "00";
    constant BOOT_ADDR : std_logic_vector(1 downto 0) := "01";
    constant HW_IDLE   : std_logic_vector(2 downto 0) := "000";
    constant HW_DRAIN  : std_logic_vector(2 downto 0) := "001";
    constant HW_PUSH   : std_logic_vector(2 downto 0) := "010";
    constant HW_LOAD   : std_logic_vector(2 downto 0) := "011";
    constant HW_WMEM   : std_logic_vector(2 downto 0) := "100";

    signal clk       : std_logic := '0';
    signal sim_run   : std_logic := '1';
    signal rst       : std_logic := '0';
    signal global_en : std_logic := '1';

    signal boot_st       : std_logic_vector(1 downto 0) := BOOT_RUN;
    signal fetch_granted : std_logic := '1';

    signal if_id_v       : std_logic := '0';
    signal id_rsrc1      : std_logic_vector(2 downto 0) := "000";
    signal id_rsrc2      : std_logic_vector(2 downto 0) := "000";
    signal id_reads_ra   : std_logic := '0';
    signal id_reads_rb   : std_logic := '0';
    signal id_w_2word    : std_logic := '0';
    signal id_is_swap    : std_logic := '0';
    signal id_is_sw_int  : std_logic := '0';
    signal id_is_ret_rti : std_logic := '0';
    signal id_is_hlt     : std_logic := '0';
    signal id_int_idx    : std_logic := '0';

    signal id_ex1_v           : std_logic := '0';
    signal id_ex1_rdst        : std_logic_vector(2 downto 0) := "000";
    signal id_ex1_mem_to_reg  : std_logic := '0';
    signal id_ex1_is_swap     : std_logic := '0';
    signal id_ex1_swap_phase  : std_logic := '0';
    signal id_ex1_load_pc     : std_logic := '0';
    signal id_ex1_is_hlt      : std_logic := '0';

    signal ex1_ex2_v          : std_logic := '0';
    signal ex1_ex2_rdst       : std_logic_vector(2 downto 0) := "000";
    signal ex1_ex2_mem_to_reg : std_logic := '0';
    signal ex1_ex2_load_pc    : std_logic := '0';
    signal ex1_ex2_is_hlt     : std_logic := '0';

    signal ex2_mem_v          : std_logic := '0';
    signal ex2_mem_load_pc    : std_logic := '0';
    signal ex2_mem_is_hlt     : std_logic := '0';
    signal ex2_mispredict     : std_logic := '0';
    signal load_pc_mem_valid  : std_logic := '0';

    signal mem_wb_v           : std_logic := '0';
    signal mem_wb_is_hlt      : std_logic := '0';

    signal hwint_in          : std_logic := '0';

    signal pc_en              : std_logic;
    signal if_id_en           : std_logic;
    signal flush_id           : std_logic;
    signal flush_e1           : std_logic;
    signal flush_e2           : std_logic;
    signal bubble_e1          : std_logic;
    signal swap_phase         : std_logic;
    signal swap_fwd_inhibit   : std_logic;
    signal hw_draining        : std_logic;
    signal int_inject_hw_uop1 : std_logic;
    signal int_inject_uop1    : std_logic;
    signal int_inject_uop2    : std_logic;
    signal int_op_override    : std_logic_vector(1 downto 0);
    signal hw_state_dbg       : std_logic_vector(2 downto 0);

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

    dut : entity work.hazard_detection_unit
        port map (
            clk                  => clk,
            rst                  => rst,
            global_en            => global_en,
            boot_st              => boot_st,
            fetch_granted        => fetch_granted,
            if_id_v              => if_id_v,
            id_rsrc1             => id_rsrc1,
            id_rsrc2             => id_rsrc2,
            id_reads_ra          => id_reads_ra,
            id_reads_rb          => id_reads_rb,
            id_w_2word           => id_w_2word,
            id_is_swap           => id_is_swap,
            id_is_sw_int         => id_is_sw_int,
            id_is_ret_rti        => id_is_ret_rti,
            id_is_hlt            => id_is_hlt,
            id_int_idx           => id_int_idx,
            id_ex1_v             => id_ex1_v,
            id_ex1_rdst          => id_ex1_rdst,
            id_ex1_mem_to_reg    => id_ex1_mem_to_reg,
            id_ex1_is_swap       => id_ex1_is_swap,
            id_ex1_swap_phase    => id_ex1_swap_phase,
            id_ex1_load_pc       => id_ex1_load_pc,
            id_ex1_is_hlt        => id_ex1_is_hlt,
            ex1_ex2_v            => ex1_ex2_v,
            ex1_ex2_rdst         => ex1_ex2_rdst,
            ex1_ex2_mem_to_reg   => ex1_ex2_mem_to_reg,
            ex1_ex2_load_pc      => ex1_ex2_load_pc,
            ex1_ex2_is_hlt       => ex1_ex2_is_hlt,
            ex2_mem_v            => ex2_mem_v,
            ex2_mem_load_pc      => ex2_mem_load_pc,
            ex2_mem_is_hlt       => ex2_mem_is_hlt,
            ex2_mispredict       => ex2_mispredict,
            load_pc_mem_valid    => load_pc_mem_valid,
            mem_wb_v             => mem_wb_v,
            mem_wb_is_hlt        => mem_wb_is_hlt,
            hwint_in             => hwint_in,
            pc_en                => pc_en,
            if_id_en             => if_id_en,
            flush_id             => flush_id,
            flush_e1             => flush_e1,
            flush_e2             => flush_e2,
            bubble_e1            => bubble_e1,
            swap_phase           => swap_phase,
            swap_fwd_inhibit     => swap_fwd_inhibit,
            hw_draining          => hw_draining,
            int_inject_hw_uop1   => int_inject_hw_uop1,
            int_inject_uop1      => int_inject_uop1,
            int_inject_uop2      => int_inject_uop2,
            int_op_override      => int_op_override,
            hw_state_dbg         => hw_state_dbg
        );

    stim : process
        procedure clear_all is
        begin
            boot_st          <= BOOT_RUN;
            fetch_granted    <= '1';
            if_id_v          <= '0';
            id_rsrc1         <= "000";
            id_rsrc2         <= "000";
            id_reads_ra      <= '0';
            id_reads_rb      <= '0';
            id_w_2word       <= '0';
            id_is_swap       <= '0';
            id_is_sw_int     <= '0';
            id_is_ret_rti    <= '0';
            id_is_hlt        <= '0';
            id_int_idx       <= '0';
            id_ex1_v           <= '0';
            id_ex1_rdst        <= "000";
            id_ex1_mem_to_reg  <= '0';
            id_ex1_is_swap     <= '0';
            id_ex1_swap_phase  <= '0';
            id_ex1_load_pc     <= '0';
            id_ex1_is_hlt      <= '0';
            ex1_ex2_v          <= '0';
            ex1_ex2_rdst       <= "000";
            ex1_ex2_mem_to_reg <= '0';
            ex1_ex2_load_pc    <= '0';
            ex1_ex2_is_hlt     <= '0';
            ex2_mem_v          <= '0';
            ex2_mem_load_pc    <= '0';
            ex2_mem_is_hlt     <= '0';
            ex2_mispredict     <= '0';
            load_pc_mem_valid  <= '0';
            mem_wb_v           <= '0';
            mem_wb_is_hlt      <= '0';
            hwint_in           <= '0';
        end procedure clear_all;
    begin
        -- 1. reset, then idle baseline ---------------------------------------
        clear_all;
        rst <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        check_slv(hw_state_dbg, HW_IDLE, "reset -> HW_IDLE");
        check_sl(swap_phase, '0', "reset -> swap phase 0");
        wait until falling_edge(clk);
        rst <= '0';
        wait for 1 ns;
        check_sl(pc_en, '1', "idle pc_en");
        check_sl(if_id_en, '1', "idle if_id_en");
        check_sl(flush_id, '0', "idle flush_id");
        check_sl(bubble_e1, '0', "idle bubble_e1");

        -- boot still loading: no fetch ---------------------------------------
        wait until falling_edge(clk);
        boot_st <= BOOT_ADDR;
        wait for 1 ns;
        check_sl(pc_en, '0', "boot not running pc_en=0");
        wait until falling_edge(clk);
        boot_st <= BOOT_RUN;

        -- 2. P1 REGRESSION ---------------------------------------------------
        -- HLT sitting in ID/EX1: it must raise flush_id (younger work killed)
        -- but must NOT raise bubble_e1 (that would delete the HLT itself).
        clear_all;
        id_ex1_v     <= '1';
        id_ex1_is_hlt <= '1';
        wait for 1 ns;
        check_sl(flush_id, '1', "P1 HLT in ID/EX1 raises flush_id");
        check_sl(bubble_e1, '0', "P1 HLT in ID/EX1 must NOT bubble");
        check_sl(pc_en, '0', "P1 HLT in ID/EX1 stops fetch");

        -- 2b. same for a PC-loading instruction (RET / RTI / INT uop2)
        clear_all;
        id_ex1_v       <= '1';
        id_ex1_load_pc <= '1';
        wait for 1 ns;
        check_sl(flush_id, '1', "P1 RET in ID/EX1 raises flush_id");
        check_sl(bubble_e1, '0', "P1 RET in ID/EX1 must NOT bubble");

        -- 2c. once it has left ID/EX1, the bubble is correct
        clear_all;
        ex1_ex2_v       <= '1';
        ex1_ex2_load_pc <= '1';
        wait for 1 ns;
        check_sl(bubble_e1, '1', "P1 RET past entry bubbles");

        -- 3. load-use --------------------------------------------------------
        clear_all;
        if_id_v     <= '1';
        id_reads_ra <= '1';
        id_rsrc1    <= "011";
        id_ex1_v    <= '1';
        id_ex1_mem_to_reg <= '1';
        id_ex1_rdst <= "011";
        wait for 1 ns;
        check_sl(if_id_en, '0', "load-use holds IF/ID");
        check_sl(pc_en, '0', "load-use stops fetch");
        check_sl(bubble_e1, '1', "load-use bubbles EX1");

        -- 3b. R0 is a normal GP register: a load into R0 stalls its consumer
        --     exactly like a load into any other register (old Unit 04).
        clear_all;
        if_id_v     <= '1';
        id_reads_ra <= '1';
        id_rsrc1    <= "000";
        id_ex1_v    <= '1';
        id_ex1_mem_to_reg <= '1';
        id_ex1_rdst <= "000";
        wait for 1 ns;
        check_sl(if_id_en, '0', "load into R0 stalls like any register");
        check_sl(bubble_e1, '1', "load into R0 bubbles EX1");

        -- 3c. load-use detected one stage later
        clear_all;
        if_id_v     <= '1';
        id_reads_rb <= '1';
        id_rsrc2    <= "101";
        ex1_ex2_v   <= '1';
        ex1_ex2_mem_to_reg <= '1';
        ex1_ex2_rdst <= "101";
        wait for 1 ns;
        check_sl(if_id_en, '0', "load-use from EX1/EX2 holds");

        -- 3d. a register the instruction does not read must not stall
        clear_all;
        if_id_v     <= '1';
        id_reads_ra <= '1';
        id_rsrc1    <= "001";
        id_ex1_v    <= '1';
        id_ex1_mem_to_reg <= '1';
        id_ex1_rdst <= "010";
        wait for 1 ns;
        check_sl(if_id_en, '1', "unrelated load does not stall");

        -- 4. word-2 wait ------------------------------------------------------
        clear_all;
        if_id_v       <= '1';
        id_w_2word    <= '1';
        fetch_granted <= '0';
        wait for 1 ns;
        check_sl(if_id_en, '0', "word2 waits for fetch grant");
        check_sl(pc_en, '0', "word2 holds PC");
        wait until falling_edge(clk);
        fetch_granted <= '1';
        wait for 1 ns;
        check_sl(if_id_en, '1', "word2 releases on grant");

        -- 5. SWAP two-phase sequence ------------------------------------------
        clear_all;
        if_id_v    <= '1';
        id_is_swap <= '1';
        wait for 1 ns;
        check_sl(swap_phase, '0', "SWAP phase 0");
        check_sl(if_id_en, '0', "SWAP phase 0 holds IF/ID");
        wait until rising_edge(clk);
        wait for 1 ns;
        check_sl(swap_phase, '1', "SWAP toggles to phase 1");
        check_sl(if_id_en, '1', "SWAP phase 1 releases IF/ID");
        wait until rising_edge(clk);
        wait for 1 ns;
        check_sl(swap_phase, '0', "SWAP returns to phase 0");
        wait until falling_edge(clk);

        -- 5b. swap_fwd_inhibit uses the latched ID/EX1 phase bit
        clear_all;
        id_ex1_v          <= '1';
        id_ex1_is_swap    <= '1';
        id_ex1_swap_phase <= '1';
        wait for 1 ns;
        check_sl(swap_fwd_inhibit, '1', "phase 1 inhibits EX1/EX2 tap");
        wait until falling_edge(clk);
        id_ex1_swap_phase <= '0';
        wait for 1 ns;
        check_sl(swap_fwd_inhibit, '0', "phase 0 does not inhibit");
        wait until falling_edge(clk);
        id_ex1_v <= '0';
        id_ex1_swap_phase <= '1';
        wait for 1 ns;
        check_sl(swap_fwd_inhibit, '0', "bubble does not inhibit");

        -- 6. mispredict flushes and clears the SWAP phase ---------------------
        clear_all;
        if_id_v <= '1';
        id_is_swap <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        check_sl(swap_phase, '1', "phase set before mispredict");
        wait until falling_edge(clk);
        ex2_mispredict <= '1';
        wait for 1 ns;
        check_sl(flush_id, '1', "mispredict flushes ID");
        check_sl(flush_e1, '1', "mispredict flushes EX1");
        check_sl(flush_e2, '1', "mispredict flushes EX2");
        wait until rising_edge(clk);
        wait for 1 ns;
        check_sl(swap_phase, '0', "mispredict clears SWAP phase");
        wait until falling_edge(clk);
        ex2_mispredict <= '0';

        -- 6b. any FlushID (not just a mispredict) clears the SWAP phase -------
        -- A RET / RTI / HLT / older redirect raises flush_id without
        -- ex2_mispredict.  A half-finished SWAP must restart at phase 0,
        -- otherwise the next SWAP would execute phase 1 first.
        clear_all;
        if_id_v    <= '1';
        id_is_swap <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        check_sl(swap_phase, '1', "phase set before RET flush");
        wait until falling_edge(clk);
        if_id_v        <= '0';
        id_is_swap     <= '0';
        id_ex1_v       <= '1';
        id_ex1_load_pc <= '1';
        wait for 1 ns;
        check_sl(flush_id, '1', "RET in ID/EX1 flushes ID");
        wait until rising_edge(clk);
        wait for 1 ns;
        check_sl(swap_phase, '0', "flush_id clears SWAP phase");
        wait until falling_edge(clk);

        -- 7. hardware interrupt: DRAIN, PUSH, LOAD, WAIT_MEM, IDLE ------------
        clear_all;
        wait until falling_edge(clk);
        hwint_in <= '1';
        wait until rising_edge(clk);          -- pending latched
        wait for 1 ns;
        check_slv(hw_state_dbg, HW_IDLE, "HWINT pending, still IDLE");
        wait until falling_edge(clk);
        hwint_in <= '0';
        wait until rising_edge(clk);          -- IDLE -> DRAIN
        wait for 1 ns;
        check_slv(hw_state_dbg, HW_DRAIN, "HWINT drains");
        check_sl(hw_draining, '1', "hw_draining asserted");
        check_sl(pc_en, '0', "no fetch while draining");
        wait until rising_edge(clk);          -- empty -> PUSH
        wait for 1 ns;
        check_slv(hw_state_dbg, HW_PUSH, "HWINT push uop1");
        check_sl(int_inject_hw_uop1, '1', "push injects uop1");
        check_sl(int_inject_uop1, '1', "uop1 active");
        wait until rising_edge(clk);          -- -> LOAD
        wait for 1 ns;
        check_slv(hw_state_dbg, HW_LOAD, "HWINT load uop2");
        check_sl(int_inject_uop2, '1', "load injects uop2");
        check_slv(int_op_override, "01", "HW vector selected");
        wait until rising_edge(clk);          -- -> WAIT_MEM
        wait for 1 ns;
        check_slv(hw_state_dbg, HW_WMEM, "HWINT waits for vector read");
        check_sl(pc_en, '0', "no fetch in WAIT_MEM");
        wait until falling_edge(clk);
        load_pc_mem_valid <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        check_slv(hw_state_dbg, HW_IDLE, "HWINT returns to IDLE");
        wait until falling_edge(clk);
        load_pc_mem_valid <= '0';

        -- 7b. a HWINT edge while halted is ignored ---------------------------
        clear_all;
        wait until falling_edge(clk);
        global_en <= '0';
        hwint_in  <= '1';
        wait until rising_edge(clk);
        wait until rising_edge(clk);
        wait for 1 ns;
        check_slv(hw_state_dbg, HW_IDLE, "HWINT ignored while halted");
        wait until falling_edge(clk);
        hwint_in  <= '0';
        global_en <= '1';

        -- 7c. HW interrupt while a 2-word op is still in IF/ID ----------------
        -- The op must be allowed to finish: no flush, no bubble, and exactly
        -- one PC advance (drain_consume_w2) so PC_save lands past Word 2
        -- instead of on the immediate word.
        clear_all;
        if_id_v       <= '1';
        id_w_2word    <= '1';
        fetch_granted <= '1';
        wait until falling_edge(clk);
        hwint_in <= '1';
        wait until rising_edge(clk);          -- pending latched
        wait until falling_edge(clk);
        hwint_in <= '0';
        wait until rising_edge(clk);          -- IDLE -> DRAIN
        wait for 1 ns;
        check_slv(hw_state_dbg, HW_DRAIN, "drain entered, 2-word op in ID");
        check_sl(flush_id, '0', "drain does not flush the 2-word op");
        check_sl(bubble_e1, '0', "drain lets the 2-word op issue");
        check_sl(if_id_en, '1', "drain does not hold the 2-word op");
        check_sl(pc_en, '1', "drain consumes Word 2: one PC advance");
        wait until rising_edge(clk);          -- IF/ID still occupied
        wait for 1 ns;
        check_slv(hw_state_dbg, HW_DRAIN, "drain waits for ID to empty");
        wait until falling_edge(clk);
        if_id_v    <= '0';
        id_w_2word <= '0';
        wait for 1 ns;
        check_sl(bubble_e1, '1', "empty ID bubbles EX1 while draining");
        check_sl(pc_en, '0', "PC held once the 2-word op is gone");
        check_sl(flush_id, '0', "drain relies on if_take_valid, not flush");
        wait until rising_edge(clk);
        wait for 1 ns;
        check_slv(hw_state_dbg, HW_PUSH, "drain -> push once ID is empty");

        -- 7c cont.: walk the FSM back to IDLE so later scenarios start clean
        wait until rising_edge(clk);          -- PUSH -> LOAD
        wait until rising_edge(clk);          -- LOAD -> WAIT_MEM
        wait until falling_edge(clk);
        load_pc_mem_valid <= '1';
        wait until rising_edge(clk);          -- WAIT_MEM -> IDLE
        wait for 1 ns;
        check_slv(hw_state_dbg, HW_IDLE, "2-word drain recovery complete");
        wait until falling_edge(clk);
        load_pc_mem_valid <= '0';

        -- 8. software interrupt micro-sequence -------------------------------
        clear_all;
        if_id_v      <= '1';
        id_is_sw_int <= '1';
        id_int_idx   <= '1';
        wait for 1 ns;
        check_slv(int_op_override, "11", "SW1 vector selected");
        check_sl(int_inject_uop1, '1', "SWINT uop1");
        check_sl(int_inject_uop2, '0', "SWINT uop2 not yet");
        check_sl(if_id_en, '0', "SWINT holds IF/ID for uop1");
        wait until rising_edge(clk);
        wait for 1 ns;
        check_sl(int_inject_uop1, '0', "SWINT uop1 done");
        check_sl(int_inject_uop2, '1', "SWINT uop2 next");
        check_sl(if_id_en, '1', "SWINT releases after uop2");
        wait until rising_edge(clk);          -- complete uop2 so sw_int_step_q returns to '0'
        wait until falling_edge(clk);

        -- 8b. SW INT uop2 must still complete when HW_DRAIN is active ---------
        clear_all;
        wait until falling_edge(clk);
        hwint_in <= '1';
        wait until rising_edge(clk);          -- intr_pending_q <= '1' (still HW_IDLE)
        wait until falling_edge(clk);
        hwint_in     <= '0';
        if_id_v      <= '1';
        id_is_sw_int <= '1';
        id_int_idx   <= '0';
        wait until rising_edge(clk);          -- SW uop1 issues (step->1) AND HW IDLE->DRAIN
        wait for 1 ns;
        check_sl(hw_draining, '1', "8b HW_DRAIN active mid-SWINT");
        check_sl(int_inject_uop2, '1', "8b SWINT uop2 completes during HW_DRAIN");
        wait until rising_edge(clk);          -- SW uop2 issues (step->0)
        wait until falling_edge(clk);
        if_id_v      <= '0';
        id_is_sw_int <= '0';
        -- return HW FSM cleanly to IDLE before scenario 9
        wait until rising_edge(clk);          -- DRAIN -> PUSH
        wait until rising_edge(clk);          -- PUSH -> LOAD
        wait until rising_edge(clk);          -- LOAD -> WAIT_MEM
        wait until falling_edge(clk);
        load_pc_mem_valid <= '1';
        wait until rising_edge(clk);          -- WAIT_MEM -> IDLE
        wait until falling_edge(clk);
        load_pc_mem_valid <= '0';

        -- 9. no phantom vector when no interrupt is active -------------------
        clear_all;
        wait for 1 ns;
        check_slv(int_op_override, "00", "no interrupt -> no vector");
        check_sl(int_inject_uop1, '0', "idle inject uop1 low");
        check_sl(int_inject_uop2, '0', "idle inject uop2 low");
        check_sl(int_inject_hw_uop1, '0', "idle hw uop1 low");

        -- 10. reset must work while HALTED (global_en = '0') ------------------
        -- Same defect class as the CCR: HLT drops global_en, so a reset that is
        -- hidden behind the global_en gate leaves a half-finished SWAP phase and
        -- a stale interrupt FSM behind.  rst has priority over global_en.
        clear_all;
        if_id_v    <= '1';
        id_is_swap <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        check_sl(swap_phase, '1', "phase set before halt");
        wait until falling_edge(clk);
        if_id_v    <= '0';
        id_is_swap <= '0';
        global_en  <= '0';
        rst        <= '1';
        wait until rising_edge(clk);
        wait for 1 ns;
        check_sl(swap_phase, '0', "reset while halted clears swap phase");
        check_slv(hw_state_dbg, "000", "reset while halted -> HW_IDLE");
        wait until falling_edge(clk);
        rst       <= '0';
        global_en <= '1';

        end_suite("tb_hazard_detection_unit");
        sim_run <= '0';
        wait;
    end process stim;

end architecture sim;
