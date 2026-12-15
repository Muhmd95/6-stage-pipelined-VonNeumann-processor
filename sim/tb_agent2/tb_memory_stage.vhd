-- Focused checks with the real RAM wrapper, independent expected words.
library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.config_pkg.all;

entity tb_memory_stage is
end entity tb_memory_stage;

architecture sim of tb_memory_stage is
    signal clk : std_logic := '0';
    signal rst : std_logic := '1';
    signal global_en : std_logic := '1';
    signal boot_st : boot_st_type := BOOT_ADDR;
    signal if_next_pc : addr_type := VEC_RESET;
    signal ex2_v, ex2_mem_read, ex2_mem_write : std_logic := '0';
    signal ex2_m_address : addr_type := x"050";
    signal ex2_m_data : word_type := (others => '0');
    signal mem_v, mem_read_resp, mem_load_pc, mem_is_rti, mem_out_en : std_logic := '0';
    signal mem_alu_out : word_type := (others => '0');
    signal data_req, load_pc_mem_valid, rti_valid : std_logic;
    signal ram_q, out_port : word_type;
    signal capture_en : std_logic := '0';
    signal captured_q : word_type;
    signal done : boolean := false;
begin
    dut_inst : entity work.memory_stage
        port map (
            clk => clk, rst => rst, global_en => global_en,
            boot_st => boot_st, if_next_pc => if_next_pc,
            ex2_v => ex2_v, ex2_mem_read => ex2_mem_read,
            ex2_mem_write => ex2_mem_write, ex2_m_address => ex2_m_address,
            ex2_m_data => ex2_m_data, mem_v => mem_v,
            mem_read_resp => mem_read_resp, mem_load_pc => mem_load_pc,
            mem_is_rti => mem_is_rti, mem_out_en => mem_out_en,
            mem_alu_out => mem_alu_out, data_req => data_req,
            ram_q => ram_q, load_pc_mem_valid => load_pc_mem_valid,
            rti_valid => rti_valid, out_port => out_port
        );
    clock_proc : process
    begin
        while not done loop
            wait for 5 ns;
            clk <= not clk;
        end loop;
        wait;
    end process clock_proc;
    consumer_proc : process(clk)
    begin
        if rising_edge(clk) then
            if capture_en = '1' then
                captured_q <= ram_q;
            end if;
        end if;
    end process consumer_proc;

    stimulus_proc : process
        variable checks_v : natural := 0;
        variable bits_v : std_logic_vector(3 downto 0);
        variable expected_out_v : word_type := (others => '0');
        procedure check(constant condition : boolean; constant scenario : string) is
        begin
            checks_v := checks_v + 1;
            assert condition report scenario severity failure;
        end procedure;
        procedure edge is
        begin
            wait until rising_edge(clk);
            wait for 1 ns;
        end procedure;
        procedure store(constant address_value : addr_type; constant value : word_type) is
        begin
            wait until falling_edge(clk);
            ex2_v <= '1'; ex2_mem_write <= '1'; ex2_mem_read <= '0';
            ex2_m_address <= address_value; ex2_m_data <= value;
            edge;
        end procedure;
        procedure fetch(constant address_value : addr_type; constant value : word_type) is
        begin
            wait until falling_edge(clk);
            ex2_v <= '0'; ex2_mem_write <= '0'; ex2_mem_read <= '0';
            if_next_pc <= address_value;
            edge;
            check(ram_q = value, "IF read/address selection");
        end procedure;
    begin
        wait for 1 ns;
        check(out_port = x"00000000", "initial asynchronous OUT reset");
        wait until falling_edge(clk);
        rst <= '0';

        -- All binary request combinations in each documented boot state.
        -- No read-data assertions on uninitialized RAM locations.
        for state_index in 0 to 2 loop
            for request_index in 0 to 7 loop
                wait until falling_edge(clk);
                case state_index is
                    when 0 => boot_st <= BOOT_ADDR;
                    when 1 => boot_st <= BOOT_WAIT_Q;
                    when others => boot_st <= BOOT_RUN;
                end case;
                bits_v := std_logic_vector(to_unsigned(request_index, 4));
                ex2_v <= bits_v(2); ex2_mem_read <= bits_v(1);
                ex2_mem_write <= bits_v(0);
                wait for 1 ns;
                if state_index = 2 and request_index >= 5 then
                    check(data_req = '1', "valid RUN data request");
                else
                    check(data_req = '0', "invalid/boot/idle request suppressed");
                end if;
            end loop;
        end loop;

        -- Qualifiers depend only on response-side controls, including when
        -- current EX2 traffic differs. They must never issue another access.
        for combination in 0 to 15 loop
            wait until falling_edge(clk);
            ex2_v <= '0'; ex2_mem_read <= '0'; ex2_mem_write <= '0';
            bits_v := std_logic_vector(to_unsigned(combination, 4));
            mem_v <= bits_v(3); mem_read_resp <= bits_v(2);
            mem_load_pc <= bits_v(1); mem_is_rti <= bits_v(0);
            wait for 1 ns;
            check(load_pc_mem_valid = (bits_v(3) and bits_v(2) and bits_v(1)),
                  "LOAD_PC response validity");
            check(rti_valid = (bits_v(3) and bits_v(2) and bits_v(0)),
                  "RTI response validity");
            check(data_req = '0', "MEM response cannot replay RAM request");
        end loop;
        mem_v <= '0'; mem_read_resp <= '0'; mem_load_pc <= '0'; mem_is_rti <= '0';

        store(x"050", x"DEADBEEF");
        store(x"051", x"12345678");
        store(VEC_RESET, x"00000064");
        fetch(x"051", x"12345678");
        -- Data read wins while IF simultaneously asks for the other address.
        wait until falling_edge(clk);
        ex2_v <= '1'; ex2_mem_read <= '1'; ex2_m_address <= x"050";
        capture_en <= '1';
        edge;
        check(data_req = '1' and ram_q = x"DEADBEEF", "EX2 read beats IF");
        check(captured_q = x"12345678", "consumer sees preceding response at E");
        wait until falling_edge(clk);
        ex2_v <= '0'; ex2_mem_read <= '0';
        mem_v <= '1'; mem_read_resp <= '1'; mem_load_pc <= '1';
        edge;
        check(captured_q = x"DEADBEEF", "data response captured at E+1");
        check(ram_q = x"12345678", "next IF request runs during MEM response");
        check(load_pc_mem_valid = '1' and data_req = '0', "independent response/request");
        capture_en <= '0';

        -- A completed store must not be replayed from stale response fields.
        store(x"050", x"CAFEBABE");
        wait until falling_edge(clk);
        ex2_v <= '0'; ex2_m_data <= x"BAD0BAD0";
        mem_v <= '1'; mem_read_resp <= '0';
        edge;
        check(data_req = '0', "stale EX2 write control is invalid");
        fetch(x"050", x"CAFEBABE");

        -- Reset blocks writes even with stale valid RUN requests.
        wait until falling_edge(clk);
        rst <= '1'; ex2_v <= '1'; ex2_mem_write <= '1';
        ex2_m_address <= x"050"; ex2_m_data <= x"BAD0BAD0";
        edge;
        wait until falling_edge(clk);
        rst <= '0'; ex2_v <= '0'; ex2_mem_write <= '0';
        fetch(x"050", x"CAFEBABE");
        for state_index in 0 to 1 loop
            wait until falling_edge(clk);
            if state_index = 0 then boot_st <= BOOT_ADDR;
            else boot_st <= BOOT_WAIT_Q; end if;
            ex2_v <= '1'; ex2_mem_write <= '1';
            ex2_m_data <= x"BAD0BAD0"; if_next_pc <= VEC_RESET;
            edge;
            check(ram_q = x"00000064" and data_req = '0', "boot owns RAM; store suppressed");
        end loop;
        wait until falling_edge(clk);
        boot_st <= BOOT_RUN; ex2_v <= '0'; ex2_mem_write <= '0';
        fetch(x"050", x"CAFEBABE");

        wait until falling_edge(clk);
        global_en <= '0'; ex2_v <= '1'; ex2_mem_write <= '1';
        ex2_m_address <= x"051"; ex2_m_data <= x"BAD0BAD0";
        edge;
        check(ram_q = x"CAFEBABE", "HLT freezes RAM address/output");
        edge;
        check(ram_q = x"CAFEBABE", "HLT remains frozen");
        wait until falling_edge(clk);
        global_en <= '1'; ex2_v <= '0'; ex2_mem_write <= '0';
        fetch(x"051", x"12345678");

        -- Repeat after a nonzero OUT value so a broken hold/clear also fails.
        for pass_index in 0 to 1 loop
          for combination in 0 to 7 loop
            wait until falling_edge(clk);
            bits_v := std_logic_vector(to_unsigned(combination, 4));
            global_en <= bits_v(2); mem_v <= bits_v(1); mem_out_en <= bits_v(0);
            mem_alu_out <= std_logic_vector(to_unsigned(combination + 16#100# + pass_index * 16, DATA_W));
            edge;
            if combination = 7 then
                expected_out_v := std_logic_vector(to_unsigned(16#107# + pass_index * 16, DATA_W));
            end if;
            check(out_port = expected_out_v, "OUT valid/enable/global qualification");
          end loop;
        end loop;
        wait until falling_edge(clk);
        mem_v <= '0'; mem_alu_out <= x"BAD0BAD0";
        edge;
        check(out_port = x"00000117", "invalid OUT cannot change output");
        wait until falling_edge(clk);
        global_en <= '0'; rst <= '1';
        wait for 1 ns;
        check(out_port = x"00000000", "async reset overrides HLT before edge");
        wait until falling_edge(clk);
        rst <= '0'; global_en <= '1'; mem_out_en <= '0';
        fetch(x"050", x"CAFEBABE");
        check(out_port = x"00000000", "OUT stays reset without valid update");
        report "tb_memory_stage: PASS (" & natural'image(checks_v) & " checks)" severity note;
        done <= true;
        wait;
    end process stimulus_proc;
    timeout_proc : process
    begin
        wait until done for 5 us;
        assert done report "tb_memory_stage: TIMEOUT" severity failure;
        wait;
    end process timeout_proc;
end architecture sim;
