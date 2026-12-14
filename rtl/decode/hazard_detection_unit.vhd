--=============================================================================
-- File   : rtl/decode/hazard_detection_unit.vhd
-- Owner  : Agent 3 (EX1 / dependency control).
-- Unit brief: docs/units/04_Hazard_Detection_Unit.md
--
-- Produces every stall, bubble, flush and PC-enable decision, plus the SWAP
-- phase bit, the SWAP tap inhibit, the software-interrupt micro-sequence and
-- the hardware-interrupt drain/push/load/return FSM.
--
-- This file is the SINGLE DRIVER of pc_en (decision D6).  Unit 02's shorter
-- equation for the same signal is withdrawn.
--
-- Two classes of "protected instruction" term are used, deliberately:
--   *_in_pipe    includes ID/EX1.  Drives flush_id and pc_en, so no younger
--                instruction is fetched or admitted past a HLT / RET / RTI /
--                synthetic interrupt return.
--   *_past_entry EX1/EX2 onwards only.  Drives bubble_e1.
-- If bubble_e1 also used the ID/EX1 term it would clear the very register that
-- holds the protected HLT / RET / RTI / INT-uop2 one cycle after it entered,
-- so the instruction would never reach MEM/WB: HLT would never halt and RET
-- would load no PC, both silently.
--
-- Self-checking testbench: sim/tb_agent3/tb_hazard_detection_unit.vhd
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;

entity hazard_detection_unit is
    port (
        clk                   : in  std_logic;
        rst                   : in  std_logic;
        global_en             : in  std_logic;   -- '0' while HLT has halted the machine

        boot_st               : in  std_logic_vector(1 downto 0);
        fetch_granted         : in  std_logic;

        -- IF/ID stage and control-unit helper decode
        if_id_v               : in  std_logic;
        id_rsrc1              : in  std_logic_vector(2 downto 0);
        id_rsrc2              : in  std_logic_vector(2 downto 0);
        id_reads_ra           : in  std_logic;
        id_reads_rb           : in  std_logic;
        id_w_2word            : in  std_logic;   -- instruction needs a second fetch word
        id_is_swap            : in  std_logic;
        id_is_sw_int          : in  std_logic;
        id_is_ret_rti         : in  std_logic;
        id_is_hlt             : in  std_logic;
        id_int_idx            : in  std_logic;   -- SW0 / SW1 select

        -- ID/EX1 status
        id_ex1_v              : in  std_logic;
        id_ex1_rdst           : in  std_logic_vector(2 downto 0);
        id_ex1_mem_to_reg     : in  std_logic;
        id_ex1_is_swap        : in  std_logic;
        id_ex1_swap_phase     : in  std_logic;
        id_ex1_load_pc        : in  std_logic;
        id_ex1_is_hlt         : in  std_logic;

        -- EX1/EX2 status
        ex1_ex2_v             : in  std_logic;
        ex1_ex2_rdst          : in  std_logic_vector(2 downto 0);
        ex1_ex2_mem_to_reg    : in  std_logic;
        ex1_ex2_load_pc       : in  std_logic;
        ex1_ex2_is_hlt        : in  std_logic;

        -- EX2/MEM and MEM/WB status
        ex2_mem_v             : in  std_logic;
        ex2_mem_load_pc       : in  std_logic;
        ex2_mem_is_hlt        : in  std_logic;
        ex2_mispredict        : in  std_logic;
        load_pc_mem_valid     : in  std_logic;   -- EX2/MEM.V & MemRead & LOAD_PC_MEM

        mem_wb_v              : in  std_logic;
        mem_wb_is_hlt         : in  std_logic;

        hwint_in              : in  std_logic;

        -- controls out
        pc_en                 : out std_logic;
        if_id_en              : out std_logic;
        flush_id              : out std_logic;
        flush_e1              : out std_logic;
        flush_e2              : out std_logic;
        bubble_e1             : out std_logic;

        swap_phase            : out std_logic;
        swap_fwd_inhibit      : out std_logic;

        hw_draining           : out std_logic;
        int_inject_hw_uop1    : out std_logic;
        int_inject_uop1       : out std_logic;
        int_inject_uop2       : out std_logic;
        int_op_override       : out std_logic_vector(1 downto 0);

        hw_state_dbg          : out std_logic_vector(2 downto 0)
    );
end entity hazard_detection_unit;

architecture rtl of hazard_detection_unit is

    -- Local encodings (matches Unit 01/02 config_pkg: BOOT_RUN="00", BOOT_ADDR="01", BOOT_WAIT_Q="10").
    -- Import directly from work.config_pkg once Owner 1 publishes rtl/pkg/config_pkg.vhd.
    constant BOOT_RUN  : std_logic_vector(1 downto 0) := "00";

    constant INT_NONE  : std_logic_vector(1 downto 0) := "00";
    constant INT_HW    : std_logic_vector(1 downto 0) := "01";

    constant HW_IDLE     : std_logic_vector(2 downto 0) := "000";
    constant HW_DRAIN    : std_logic_vector(2 downto 0) := "001";
    constant HW_PUSH     : std_logic_vector(2 downto 0) := "010";
    constant HW_LOAD     : std_logic_vector(2 downto 0) := "011";
    constant HW_WAIT_MEM : std_logic_vector(2 downto 0) := "100";

    -- FSM / state
    signal swap_phase_q  : std_logic;
    signal sw_int_step_q : std_logic;
    signal hwint_prev_q  : std_logic;
    signal intr_pending_q : std_logic;
    signal hw_state_q    : std_logic_vector(2 downto 0);

    -- combinational
    signal load_v_e1         : std_logic;
    signal load_v_e2         : std_logic;
    signal match_e1          : std_logic;
    signal match_e2          : std_logic;
    signal load_use_stall    : std_logic;
    signal word2_wait_stall  : std_logic;
    signal id_stall          : std_logic;

    signal load_pc_in_pipe   : std_logic;
    signal hlt_in_pipe       : std_logic;
    signal load_pc_past_entry : std_logic;
    signal hlt_past_entry    : std_logic;

    signal all_pipe_empty    : std_logic;
    signal hw_active         : std_logic;
    signal hw_draining_i     : std_logic;
    signal id_blocks_younger : std_logic;
    signal swap_hold         : std_logic;
    signal sw_int_active     : std_logic;
    signal sw_int_hold       : std_logic;
    signal drain_consume_w2  : std_logic;
    signal boot_running      : std_logic;
    signal wait_mem          : std_logic;
    signal hw_uop1_i         : std_logic;
    signal if_id_en_i        : std_logic;
    signal flush_id_i        : std_logic;

    -- VHDL-93 has no implicit boolean -> std_logic conversion, and an
    -- expression such as (a and (x = y)) mixes the two types.  b2s keeps the
    -- comparisons readable in a concurrent assignment.
    function b2s (b : boolean) return std_logic is
    begin
        if b then
            return '1';
        else
            return '0';
        end if;
    end function b2s;

begin

    -- ---------------------------------------------------------------------
    -- Load-use interlock.  R0 is a normal GP register (Units 03/05/07/10 +
    -- master plan), so there is deliberately NO rdst /= "000" qualifier: a
    -- load into R0 stalls its consumer exactly like a load into any register.
    -- ---------------------------------------------------------------------
    load_v_e1 <= id_ex1_v and id_ex1_mem_to_reg;
    load_v_e2 <= ex1_ex2_v and ex1_ex2_mem_to_reg;

    match_e1 <= (id_reads_ra and b2s(id_rsrc1 = id_ex1_rdst)) or
                (id_reads_rb and b2s(id_rsrc2 = id_ex1_rdst));

    match_e2 <= (id_reads_ra and b2s(id_rsrc1 = ex1_ex2_rdst)) or
                (id_reads_rb and b2s(id_rsrc2 = ex1_ex2_rdst));

    load_use_stall <= if_id_v and (not hw_active) and
                      ((load_v_e1 and match_e1) or (load_v_e2 and match_e2));

    word2_wait_stall <= if_id_v and id_w_2word and (not fetch_granted) and
                        (not hw_active);

    id_stall <= load_use_stall or word2_wait_stall;

    -- ---------------------------------------------------------------------
    -- PC-load / HLT / interrupt-return protection, in two flavours.
    -- ---------------------------------------------------------------------
    load_pc_in_pipe <= (id_ex1_v  and id_ex1_load_pc)  or
                       (ex1_ex2_v and ex1_ex2_load_pc) or
                       (ex2_mem_v and ex2_mem_load_pc);

    hlt_in_pipe     <= (id_ex1_v  and id_ex1_is_hlt)  or
                       (ex1_ex2_v and ex1_ex2_is_hlt) or
                       (ex2_mem_v and ex2_mem_is_hlt) or
                       (mem_wb_v  and mem_wb_is_hlt);

    load_pc_past_entry <= (ex1_ex2_v and ex1_ex2_load_pc) or
                          (ex2_mem_v and ex2_mem_load_pc);

    hlt_past_entry     <= (ex1_ex2_v and ex1_ex2_is_hlt) or
                          (ex2_mem_v and ex2_mem_is_hlt) or
                          (mem_wb_v  and mem_wb_is_hlt);

    -- ---------------------------------------------------------------------
    -- Hardware-interrupt FSM helpers
    -- ---------------------------------------------------------------------
    boot_running <= '1' when boot_st = BOOT_RUN else '0';
    wait_mem     <= '1' when hw_state_q = HW_WAIT_MEM else '0';

    all_pipe_empty <= (not if_id_v) and (not id_ex1_v) and (not ex1_ex2_v) and
                      (not ex2_mem_v) and (not mem_wb_v) and boot_running;

    hw_active    <= '1' when (hw_state_q = HW_PUSH) or
                             (hw_state_q = HW_LOAD) or
                             (hw_state_q = HW_WAIT_MEM) else '0';
    hw_draining_i <= '1' when hw_state_q = HW_DRAIN else '0';
    hw_draining <= hw_draining_i;

    -- ---------------------------------------------------------------------
    -- Flushes.  Full "in pipe" terms: they suppress fetch and clear IF/ID so
    -- neither a younger instruction nor a stale second word gets past a
    -- HLT / RET / RTI / interrupt return.
    -- ---------------------------------------------------------------------
    id_blocks_younger <= if_id_v and
                         (id_is_ret_rti or id_is_hlt or
                          (sw_int_active and sw_int_step_q)) and
                         (not id_stall);

    flush_e2 <= ex2_mispredict;
    flush_e1 <= ex2_mispredict;

    flush_id_i <= ex2_mispredict or load_pc_in_pipe or hlt_in_pipe or
                  hw_active or id_blocks_younger;
    flush_id   <= flush_id_i;

    -- ---------------------------------------------------------------------
    -- Bubbles refuse NEWCOMERS only; never the instruction already in ID/EX1.
    -- ---------------------------------------------------------------------
    bubble_e1 <= id_stall or
                 (hw_draining_i and (not if_id_v)) or
                 load_pc_past_entry or
                 hlt_past_entry or
                 wait_mem;

    if_id_en_i <= not (id_stall or swap_hold or sw_int_hold);
    if_id_en   <= if_id_en_i;

    -- ---------------------------------------------------------------------
    -- SWAP: two issues, one cycle apart (decision D2).
    -- Phase 0: PASS_B, rdst = Ra, writes Ra <- old Rb, IF/ID held.
    -- Phase 1: PASS_A, rdst = Rb, writes Rb <- old Ra, EX1/EX2 tap inhibited.
    -- swap_fwd_inhibit uses the LATCHED ID/EX1 phase bit, never swap_phase_q:
    -- using the live FSM bit would inhibit phase 0's own result instead.
    -- ---------------------------------------------------------------------
    swap_hold <= if_id_v and id_is_swap and (not swap_phase_q) and
                 (not hw_active) and (not load_pc_in_pipe) and (not hlt_in_pipe);

    swap_phase <= swap_phase_q;

    swap_fwd_inhibit <= id_ex1_v and id_ex1_is_swap and id_ex1_swap_phase;

    -- ---------------------------------------------------------------------
    -- Software interrupt micro-sequence (two injected uops, one cycle apart).
    -- Deliberately NOT gated off by hw_draining_i: if a SW INT is already in
    -- IF/ID (or just finished uop1) when HW_DRAIN begins, it must complete both
    -- micro-ops so uop1's stack push is never orphaned and SW INT is never dropped.
    sw_int_active <= if_id_v and id_is_sw_int and (not hw_active) and
                     (not load_pc_in_pipe) and (not hlt_in_pipe) and
                     (not ex2_mispredict);

    sw_int_hold <= sw_int_active and (not sw_int_step_q);

    hw_uop1_i <= '1' when hw_state_q = HW_PUSH else '0';

    int_inject_hw_uop1 <= hw_uop1_i;
    int_inject_uop1    <= hw_uop1_i or (sw_int_active and (not sw_int_step_q));
    int_inject_uop2    <= '1' when hw_state_q = HW_LOAD else
                          sw_int_active and sw_int_step_q;

    int_op_override <= INT_HW         when (hw_state_q = HW_PUSH) or
                                          (hw_state_q = HW_LOAD) else
                       ("1" & id_int_idx) when sw_int_active = '1' else
                       INT_NONE;

    -- ---------------------------------------------------------------------
    -- PC enable: the only driver of this signal.
    --
    -- Deliberately NOT the short master/Unit 02 form
    -- (boot & fetch_granted & if_id_en & ~hw_draining).  Three extra terms are
    -- needed and each covers a real event:
    --   ~hw_active        the injected uop owns the RAM port and the PC
    --   ~load_pc_in_pipe  PC must not move while RET/RTI/INT-uop2 loads it
    --   ~hlt_in_pipe      no fetch may slip in behind a retiring HLT
    -- drain_consume_w2 is the fourth: during DRAIN the PC advances exactly
    -- once so a 2-word instruction in IF/ID can take its Word 2 and leave
    -- PC_save = PC_reg pointing at the next un-executed instruction.
    --
    -- That fix has a partner outside this file: the Word-2 capture in
    -- id_ex1_reg must NOT be qualified by hw_draining, otherwise the cargo is
    -- never latched, PC has advanced for nothing and RTI resumes on the
    -- immediate word.  See docs/units/04_Hazard_Detection_Unit.md §8.
    -- ---------------------------------------------------------------------
    drain_consume_w2 <= hw_draining_i and if_id_v and id_w_2word;

    pc_en <= boot_running and fetch_granted and if_id_en_i and
             ((not hw_draining_i) or drain_consume_w2) and
             (not hw_active) and (not load_pc_in_pipe) and (not hlt_in_pipe);

    hw_state_dbg <= hw_state_q;

    -- ---------------------------------------------------------------------
    -- Clocked state.  Seven logical flip-flops (1+1+1+1+3).
    -- ---------------------------------------------------------------------
    p_state : process (clk)
    begin
        if rising_edge(clk) then
            -- rst before global_en: HLT drops global_en, so a reset pressed
            -- after HLT would never clear the SWAP phase or the bare FSM
            -- leftover of an interrupt sequence.  (See Unit 04 §2.)
            if rst = '1' then
                swap_phase_q   <= '0';
                sw_int_step_q  <= '0';
                hwint_prev_q   <= '0';
                intr_pending_q <= '0';
                hw_state_q     <= HW_IDLE;

            elsif global_en = '1' then

                -- edge detector inside global_en: a HWINT edge that arrives
                    -- while the machine is halted is genuinely ignored, matching
                    -- the gating of intr_pending_q.
                    hwint_prev_q <= hwint_in;

                    if (hw_state_q = HW_WAIT_MEM) and (load_pc_mem_valid = '1') then
                        intr_pending_q <= '0';
                    elsif (hwint_in = '1') and (hwint_prev_q = '0') and
                          (hw_state_q = HW_IDLE) then
                        intr_pending_q <= '1';
                    end if;

                    if ex2_mispredict = '1' then
                        swap_phase_q  <= '0';
                        sw_int_step_q <= '0';

                    elsif flush_id_i = '1' then
                        -- Master §6.3: "cleared on Rst or FlushID; held on any
                        -- ID stall".  A SWAP is one word, so its own issue never
                        -- raises flush_id (id_blocks_younger covers only
                        -- RET/RTI/HLT/SW-INT-step-1).  A flush can therefore only
                        -- arrive from an older redirect / RET / HLT, and the
                        -- half-finished SWAP must restart at phase 0.
                        -- The SW interrupt's step-1 cycle DOES raise flush_id by
                        -- design; clearing there is the intended end of the
                        -- micro-sequence, so the step bit still toggles 1 -> 0.
                        swap_phase_q <= '0';
                        if (sw_int_active = '1') and (id_stall = '0') then
                            sw_int_step_q <= not sw_int_step_q;
                        end if;

                    elsif (if_id_v = '1') and (id_is_swap = '1') and
                          (id_stall = '0') and (hw_active = '0') and
                          (load_pc_in_pipe = '0') and (hlt_in_pipe = '0') then
                        -- one toggle per SWAP issue: phase 0 -> 1, phase 1 -> 0
                        swap_phase_q <= not swap_phase_q;

                    elsif (sw_int_active = '1') and (id_stall = '0') then
                        sw_int_step_q <= not sw_int_step_q;
                    end if;

                    case hw_state_q is
                        when HW_IDLE =>
                            if (intr_pending_q = '1') and (boot_st = BOOT_RUN) and
                               (hlt_in_pipe = '0') then
                                hw_state_q <= HW_DRAIN;
                            end if;
                        when HW_DRAIN =>
                            if all_pipe_empty = '1' then
                                hw_state_q <= HW_PUSH;
                            end if;
                        when HW_PUSH =>
                            hw_state_q <= HW_LOAD;
                        when HW_LOAD =>
                            hw_state_q <= HW_WAIT_MEM;
                        when HW_WAIT_MEM =>
                            if load_pc_mem_valid = '1' then
                                hw_state_q <= HW_IDLE;
                            end if;
                        when others =>
                            hw_state_q <= HW_IDLE;
                    end case;

            end if;   -- rst / global_en
        end if;
    end process p_state;

end architecture rtl;
