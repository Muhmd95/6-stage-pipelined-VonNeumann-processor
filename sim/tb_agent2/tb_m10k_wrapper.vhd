-- Focused Unit 08 RAM checks: one synchronous read cycle, writes,
-- clock enable, address/data integrity and plain-hex simulation initialization.
-- Does not verify arbitration, the CPU, physical RAM mapping or timing closure.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.config_pkg.all;

entity tb_m10k_wrapper is
    generic (IMAGE_FILE : string := "sim/tb_agent2/m10k_test.hex");
end entity tb_m10k_wrapper;

architecture sim of tb_m10k_wrapper is
    constant CLOCK_PERIOD : time := 10 ns;
    signal clk         : std_logic := '0';
    signal clken       : std_logic := '0';
    signal addr        : addr_type := VEC_RESET;
    signal wdata       : word_type := (others => '0');
    signal wren        : std_logic := '0';
    signal q           : word_type;
    signal q_image     : word_type;
    signal capture_en  : std_logic := '0';
    signal captured_q  : word_type;
    signal done        : boolean := false;
begin
    clock_proc : process
    begin
        while not done loop
            wait for CLOCK_PERIOD / 2;
            clk <= not clk;
        end loop;
        wait;
    end process clock_proc;

    ram_inst : entity work.m10k_wrapper
        generic map (INIT_FILE => "")
        port map (clk => clk, clken => clken, addr => addr,
                  wdata => wdata, wren => wren, q => q);
    image_ram_inst : entity work.m10k_wrapper
        generic map (INIT_FILE => IMAGE_FILE)
        port map (clk => clk, clken => clken, addr => addr,
                  wdata => wdata, wren => wren, q => q_image);

    -- Independent downstream consumer observes pre-edge q, not the word
    -- being requested on that same edge.
    consumer_proc : process(clk)
    begin
        if rising_edge(clk) then
            if capture_en = '1' then
                captured_q <= q;
            end if;
        end if;
    end process consumer_proc;

    stimulus_proc : process
        variable checks_v   : natural := 0;
        variable failures_v : natural := 0;
        variable pattern_v  : word_type;

        procedure check_word(constant actual : in word_type;
                             constant expected : in word_type;
                             constant scenario : in string) is
        begin
            checks_v := checks_v + 1;
            if actual /= expected then
                failures_v := failures_v + 1;
                report scenario & ": data mismatch" severity error;
            end if;
        end procedure check_word;

        procedure sample_read(constant address_value : in addr_type;
                              constant expected : in word_type;
                              constant scenario : in string;
                              constant image_only : in boolean := false) is
        begin
            wait until falling_edge(clk);
            clken <= '1';
            wren <= '0';
            addr <= address_value;
            wait until rising_edge(clk);
            wait for 1 ns;
            if not image_only then
                check_word(q, expected, scenario & " no-init RAM");
            end if;
            check_word(q_image, expected, scenario & " initialized RAM");
        end procedure sample_read;

        procedure write_word(constant address_value : in addr_type;
                             constant data_value : in word_type) is
        begin
            wait until falling_edge(clk);
            clken <= '1';
            wren <= '1';
            addr <= address_value;
            wdata <= data_value;
            wait until rising_edge(clk);
            wait for 1 ns;
            -- No contract assertion about q on a write cycle.
        end procedure write_word;
    begin
        sample_read(VEC_RESET, x"00000064", "boot image vector", true);
        sample_read(VEC_HW_INT, x"00000200", "HW interrupt image vector", true);
        sample_read(VEC_SW_INT0, x"00000300", "SW0 image vector", true);
        sample_read(VEC_SW_INT1, x"00000400", "SW1 image vector", true);
        sample_read(x"050", x"01234567", "image data word", true);
        sample_read(x"051", x"00000000", "image unused word", true);
        sample_read(x"FFF", x"89ABCDEF", "last image word", true);

        write_word(x"050", x"DEADBEEF");
        sample_read(x"050", x"DEADBEEF", "store then read on next edge");
        write_word(x"051", x"12345678");
        sample_read(x"050", x"DEADBEEF", "previous address retained independently");

        wait until falling_edge(clk);
        addr <= x"051";
        capture_en <= '1';
        wait for 1 ns;
        check_word(q, x"DEADBEEF", "address change before edge does not change q");
        check_word(q_image, x"DEADBEEF", "image RAM also uses registered address");
        wait until rising_edge(clk);
        wait for 1 ns;
        check_word(q, x"12345678", "new q available after requesting edge");
        check_word(q_image, x"12345678", "image RAM no extra output cycle");
        check_word(captured_q, x"DEADBEEF", "consumer captures previous response at E");
        wait until falling_edge(clk);
        addr <= x"050";
        wait until rising_edge(clk);
        wait for 1 ns;
        check_word(q, x"DEADBEEF", "next request response");
        check_word(captured_q, x"12345678", "consumer captures requested response at E+1");
        capture_en <= '0';

        -- A halted RAM must retain its address/output and suppress writes.
        wait until falling_edge(clk);
        clken <= '0';
        wren <= '1';
        addr <= x"051";
        wdata <= x"BAD0BAD0";
        wait for 1 ns;
        check_word(q, x"DEADBEEF", "disabled input changes do not change q");
        for held_edge in 1 to 2 loop
            wait until rising_edge(clk);
            wait for 1 ns;
            check_word(q, x"DEADBEEF", "disabled edge retains output");
            check_word(q_image, x"DEADBEEF", "initialized RAM disabled edge retains output");
        end loop;
        sample_read(x"051", x"12345678", "disabled write never committed");
        sample_read(x"050", x"DEADBEEF", "other stored word survives disabled cycles");

        -- Merely presenting wren/data between rising edges cannot write.
        wait until falling_edge(clk);
        wren <= '1';
        wdata <= x"87654321";
        wait for 1 ns;
        check_word(q, x"DEADBEEF", "write input change is not an asynchronous write");
        check_word(q_image, x"DEADBEEF", "initialized RAM waits for write edge");
        wait until rising_edge(clk);
        wait for 1 ns;
        sample_read(x"050", x"87654321", "enabled rising-edge write committed");

        write_word(VEC_RESET, x"13579BDF");
        write_word(x"FFF", x"2468ACE0");
        sample_read(VEC_RESET, x"13579BDF", "address zero does not alias highest address");
        sample_read(x"FFF", x"2468ACE0", "highest address does not alias zero");

        for bit_index in 0 to DATA_W - 1 loop
            pattern_v := std_logic_vector(shift_left(to_unsigned(1, DATA_W), bit_index));
            write_word(x"080", pattern_v);
            sample_read(x"080", pattern_v, "data bit " & integer'image(bit_index));
        end loop;

        -- Write distinct words at every one-hot address, then revisit them;
        -- later writes must not alias any earlier address bit.
        for bit_index in 0 to ADDR_W - 1 loop
            write_word(std_logic_vector(shift_left(to_unsigned(1, ADDR_W), bit_index)),
                       std_logic_vector(to_unsigned(16#A000# + bit_index, DATA_W)));
        end loop;
        for bit_index in 0 to ADDR_W - 1 loop
            sample_read(std_logic_vector(shift_left(to_unsigned(1, ADDR_W), bit_index)),
                        std_logic_vector(to_unsigned(16#A000# + bit_index, DATA_W)),
                        "address bit " & integer'image(bit_index));
        end loop;

        if failures_v /= 0 then
            assert false report "tb_m10k_wrapper: FAIL " & natural'image(failures_v)
                & "/" & natural'image(checks_v) severity failure;
        else
            report "tb_m10k_wrapper: PASS (" & natural'image(checks_v) & " checks)" severity note;
        end if;
        done <= true;
        wait;
    end process stimulus_proc;

    timeout_proc : process
    begin
        wait until done for 5 us;
        assert done report "tb_m10k_wrapper: TIMEOUT" severity failure;
        wait;
    end process timeout_proc;
end architecture sim;
