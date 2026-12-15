library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.config_pkg.all;
-- synthesis translate_off
use std.textio.all;
-- synthesis translate_on

entity m10k_wrapper is
    generic (
        INIT_FILE : string := ""
    );
    port (
        clk   : in  std_logic;
        clken : in  std_logic;
        addr  : in  addr_type;
        wdata : in  word_type;
        wren  : in  std_logic;
        q     : out word_type
    );
end entity m10k_wrapper;

architecture rtl of m10k_wrapper is
    type ram_type is array (0 to RAM_DEPTH - 1) of word_type;

    -- File I/O is simulation-only. Quartus uses ram_init_file below instead.
    -- No file means unspecified initial contents, not a CPU-reset clear.
    -- synthesis translate_off
    impure function initialize_memory(image_path : string) return ram_type is
        file image_file       : text;
        variable status_v     : file_open_status;
        variable line_v       : line;
        variable memory_v     : ram_type := (others => (others => 'U'));
        variable digit_v      : natural range 0 to 15;
    begin
        if image_path'length = 0 then
            return memory_v;
        end if;
        file_open(status_v, image_file, image_path, read_mode);
        assert status_v = open_ok
            report "m10k_wrapper: cannot open simulation INIT_FILE: " & image_path
            severity failure;
        if status_v /= open_ok then
            return memory_v;
        end if;

        for word_index in 0 to RAM_DEPTH - 1 loop
            if endfile(image_file) then
                assert false report "m10k_wrapper: INIT_FILE has too few words" severity failure;
                file_close(image_file);
                return memory_v;
            end if;
            readline(image_file, line_v);
            if line_v.all'length /= DATA_W / 4 then
                assert false report "m10k_wrapper: INIT_FILE requires 8 hex digits per line"
                    severity failure;
                file_close(image_file);
                return memory_v;
            end if;
            for digit_index in 0 to DATA_W / 4 - 1 loop
                case line_v.all(line_v.all'low + digit_index) is
                    when '0' => digit_v := 0;
                    when '1' => digit_v := 1;
                    when '2' => digit_v := 2;
                    when '3' => digit_v := 3;
                    when '4' => digit_v := 4;
                    when '5' => digit_v := 5;
                    when '6' => digit_v := 6;
                    when '7' => digit_v := 7;
                    when '8' => digit_v := 8;
                    when '9' => digit_v := 9;
                    when 'A' | 'a' => digit_v := 10;
                    when 'B' | 'b' => digit_v := 11;
                    when 'C' | 'c' => digit_v := 12;
                    when 'D' | 'd' => digit_v := 13;
                    when 'E' | 'e' => digit_v := 14;
                    when 'F' | 'f' => digit_v := 15;
                    when others =>
                        assert false report "m10k_wrapper: INIT_FILE contains a non-hex digit"
                            severity failure;
                        file_close(image_file);
                        return memory_v;
                end case;
                memory_v(word_index)(DATA_W - 1 - 4 * digit_index downto
                                     DATA_W - 4 - 4 * digit_index) :=
                    std_logic_vector(to_unsigned(digit_v, 4));
            end loop;
        end loop;
        assert endfile(image_file)
            report "m10k_wrapper: INIT_FILE has too many words" severity failure;
        file_close(image_file);
        return memory_v;
    end function initialize_memory;
    -- synthesis translate_on

    signal ram : ram_type
    -- synthesis translate_off
        := initialize_memory(INIT_FILE)
    -- synthesis translate_on
        ;
    signal addr_reg : addr_type;

    attribute ramstyle : string;
    attribute ramstyle of ram : signal is "M10K";
    attribute ram_init_file : string;
    attribute ram_init_file of ram : signal is INIT_FILE;
begin
    memory_proc : process(clk)
    begin
        if rising_edge(clk) then
            if clken = '1' then
                -- synthesis translate_off
                assert not is_x(addr)
                    report "m10k_wrapper: unknown address on an enabled access" severity failure;
                assert wren = '0' or wren = '1'
                    report "m10k_wrapper: unknown write enable on an enabled access" severity failure;
                -- synthesis translate_on
                if wren = '1' then
                    ram(to_integer(unsigned(addr))) <= wdata;
                end if;
                addr_reg <= addr;
            end if;
        end if;
    end process memory_proc;

    -- Request accepted at E -> q after E -> downstream capture at E+1.
    -- Before the first enabled edge, addr_reg/q are not yet valid.
    -- q during a write is not consumed as a valid read response by the CPU.
    q <=
    -- synthesis translate_off
        (others => 'U') when is_x(addr_reg) else
    -- synthesis translate_on
        ram(to_integer(unsigned(addr_reg)));
end architecture rtl;
