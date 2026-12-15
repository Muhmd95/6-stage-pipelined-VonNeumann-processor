-- Focused combinational contract checks. This test does not instantiate a
-- predictor, RAM or CPU. Static/dynamic generic variants share the stimuli.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.config_pkg.all;

entity tb_pc_mux is
end entity tb_pc_mux;

architecture sim of tb_pc_mux is
    signal rst               : std_logic := '0';
    signal boot_st           : boot_st_type := BOOT_RUN;
    signal pc_curr           : addr_type := x"064";
    signal pc_en             : std_logic := '0';
    signal ram_q_pc          : addr_type := x"200";
    signal load_pc_mem_valid : std_logic := '0';
    signal ex2_redirect      : std_logic := '0';
    signal ex2_target        : addr_type := x"300";
    signal dyn_id_redirect   : std_logic := '0';
    signal next_pc_static    : addr_type;
    signal next_pc_dynamic   : addr_type;
    signal done              : boolean := false;
begin
    static_mux_inst : entity work.pc_mux
        generic map (DYNAMIC_PREDICT => false)
        port map (
            rst => rst, boot_st => boot_st, pc_curr => pc_curr,
            pc_en => pc_en, ram_q_pc => ram_q_pc,
            load_pc_mem_valid => load_pc_mem_valid,
            ex2_redirect => ex2_redirect, ex2_target => ex2_target,
            dyn_id_redirect => dyn_id_redirect, next_pc => next_pc_static
        );

    dynamic_mux_inst : entity work.pc_mux
        generic map (DYNAMIC_PREDICT => true)
        port map (
            rst => rst, boot_st => boot_st, pc_curr => pc_curr,
            pc_en => pc_en, ram_q_pc => ram_q_pc,
            load_pc_mem_valid => load_pc_mem_valid,
            ex2_redirect => ex2_redirect, ex2_target => ex2_target,
            dyn_id_redirect => dyn_id_redirect, next_pc => next_pc_dynamic
        );

    stimulus_proc : process
        variable checks_v   : natural := 0;
        variable failures_v : natural := 0;

        procedure check_outputs(
            constant expected_static  : in addr_type;
            constant expected_dynamic : in addr_type;
            constant scenario         : in string
        ) is
        begin
            wait for 1 ns; -- settle combinational delta cycles; no clock required
            checks_v := checks_v + 2;
            if next_pc_static /= expected_static then
                failures_v := failures_v + 1;
                report scenario & ": static mismatch" severity error;
            end if;
            if next_pc_dynamic /= expected_dynamic then
                failures_v := failures_v + 1;
                report scenario & ": dynamic mismatch" severity error;
            end if;
        end procedure check_outputs;

        -- Explicit expected outcomes keep priority expectations independent
        -- of the DUT's selector implementation.
        procedure apply_controls(
            constant reset_value   : in std_logic;
            constant boot_value    : in boot_st_type;
            constant enable_value  : in std_logic;
            constant mem_value     : in std_logic;
            constant ex2_value     : in std_logic;
            constant dynamic_value : in std_logic;
            constant expected_static  : in addr_type;
            constant expected_dynamic : in addr_type;
            constant scenario      : in string
        ) is
        begin
            rst <= reset_value;
            boot_st <= boot_value;
            pc_en <= enable_value;
            load_pc_mem_valid <= mem_value;
            ex2_redirect <= ex2_value;
            dyn_id_redirect <= dynamic_value;
            check_outputs(expected_static, expected_dynamic, scenario);
        end procedure apply_controls;
    begin
        -- reset, boot, enable, memory-load, EX2-redirect, dynamic-redirect
        apply_controls('0', BOOT_RUN, '0', '0', '0', '0', x"064", x"064", "hold");
        apply_controls('0', BOOT_RUN, '1', '0', '0', '0', x"065", x"065", "advance");
        apply_controls('0', BOOT_RUN, '1', '0', '0', '1', x"065", x"200", "optional redirect");
        apply_controls('0', BOOT_RUN, '0', '0', '0', '1', x"064", x"200", "dynamic redirect beats hold");
        apply_controls('0', BOOT_RUN, '0', '0', '1', '0', x"300", x"300", "EX2 beats hold");
        apply_controls('0', BOOT_RUN, '1', '0', '1', '0', x"300", x"300", "EX2 beats advance");
        apply_controls('0', BOOT_RUN, '1', '0', '1', '1', x"300", x"300", "EX2 beats dynamic");
        apply_controls('0', BOOT_RUN, '0', '1', '0', '0', x"200", x"200", "memory PC load beats hold");
        apply_controls('0', BOOT_RUN, '1', '1', '1', '1', x"200", x"200", "memory PC load beats redirects");
        apply_controls('0', BOOT_WAIT_Q, '1', '0', '1', '1', x"200", x"200", "boot vector beats redirects");
        apply_controls('0', BOOT_ADDR, '1', '1', '1', '1', VEC_RESET, VEC_RESET, "boot address beats all requests");
        apply_controls('1', BOOT_RUN, '1', '1', '1', '1', VEC_RESET, VEC_RESET, "reset beats all requests");
        apply_controls('1', BOOT_WAIT_Q, '1', '1', '1', '1', VEC_RESET, VEC_RESET, "reset beats boot vector");
        apply_controls('0', BOOT_RUN, '1', '0', '0', '0', x"065", x"065", "reset release restores selection");

        -- Change only a data input: a combinational mux must react without
        -- another control transition or clock edge.
        pc_curr <= x"0FF";
        check_outputs(x"100", x"100", "sequential carry across byte boundary");
        pc_en <= '0';
        check_outputs(x"0FF", x"0FF", "pc_en change immediately holds address");

        pc_curr <= VEC_RESET;
        check_outputs(VEC_RESET, VEC_RESET, "hold at zero");
        pc_en <= '1';
        check_outputs(x"001", x"001", "advance from zero");
        pc_curr <= x"FFE";
        check_outputs(x"FFF", x"FFF", "advance to highest legal address");
        pc_en <= '0';
        pc_curr <= x"FFF";
        check_outputs(x"FFF", x"FFF", "hold at highest legal address");
        -- Do not give an architectural verdict on FFF+1: out-of-range
        -- execution is invalid program behavior under the Master contract.

        ex2_redirect <= '1';
        check_outputs(x"300", x"300", "EX2 from boundary hold");
        ex2_target <= x"3AB";
        check_outputs(x"3AB", x"3AB", "selected EX2 data changes");
        ram_q_pc <= x"456";
        check_outputs(x"3AB", x"3AB", "unselected RAM data ignored");

        load_pc_mem_valid <= '1';
        check_outputs(x"456", x"456", "memory response takes priority immediately");
        ram_q_pc <= x"789";
        check_outputs(x"789", x"789", "selected RAM data changes");
        ex2_target <= x"ABC";
        check_outputs(x"789", x"789", "unselected EX2 data ignored");

        boot_st <= BOOT_ADDR;
        check_outputs(VEC_RESET, VEC_RESET, "boot address reassertion");
        boot_st <= BOOT_WAIT_Q;
        load_pc_mem_valid <= '0';
        check_outputs(x"789", x"789", "boot response needs no memory-load flag");
        ram_q_pc <= x"BCD";
        check_outputs(x"BCD", x"BCD", "boot response data changes");
        boot_st <= BOOT_RUN;
        check_outputs(x"ABC", x"ABC", "EX2 restored after boot wait");
        ex2_redirect <= '0';
        dyn_id_redirect <= '1';
        check_outputs(x"FFF", x"BCD", "static ignores optional redirect");
        ram_q_pc <= x"123";
        check_outputs(x"FFF", x"123", "optional redirect follows RAM target");
        dyn_id_redirect <= '0';
        check_outputs(x"FFF", x"FFF", "optional redirect removed");

        if failures_v /= 0 then
            assert false report "tb_pc_mux: FAIL " & natural'image(failures_v)
                & "/" & natural'image(checks_v) severity failure;
        else
            report "tb_pc_mux: PASS (" & natural'image(checks_v) & " checks)" severity note;
        end if;
        done <= true;
        wait;
    end process stimulus_proc;

    timeout_proc : process
    begin
        wait until done for 1 us;
        assert done report "tb_pc_mux: TIMEOUT" severity failure;
        wait;
    end process timeout_proc;
end architecture sim;
