--=============================================================================
-- File    : rtl/decode/register_file.vhd
-- Owner   : Member 1 (Units 01 + 03). Contract: docs/units/03_Decode_Stage_ID.md
-- Standard: VHDL-93 (Quartus Prime Lite 16.1 / 20.1.1 & ModelSim -93)
--
-- 8 x 32-bit General-Purpose Register File (R0..R7, all normal read/write):
--   - Asynchronous active-high reset clears R0..R7 to 0 (overrides global_en).
--   - Synchronous write on falling_edge(clk) when global_en = '1' and wb_we = '1'
--     (first half of cycle), so WB data is visible combinationally to ID in
--     the second half of the same cycle before rising_edge(clk) latches ID/EX1.
--   - Two combinational read ports (r1_data, r2_data) + 8 debug outputs.
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.config_pkg.all;

entity register_file is
    port (
        clk        : in  std_logic;
        rst        : in  std_logic;
        global_en  : in  std_logic;
        rsrc1_addr : in  reg_id_type;
        rsrc2_addr : in  reg_id_type;
        wb_we      : in  std_logic;
        wb_addr    : in  reg_id_type;
        wb_data    : in  word_type;
        r1_data    : out word_type;
        r2_data    : out word_type;
        r0_dbg     : out word_type;
        r1_dbg     : out word_type;
        r2_dbg     : out word_type;
        r3_dbg     : out word_type;
        r4_dbg     : out word_type;
        r5_dbg     : out word_type;
        r6_dbg     : out word_type;
        r7_dbg     : out word_type
    );
end entity register_file;

architecture rtl of register_file is

    type reg_array_type is array (0 to NUM_REGS - 1) of word_type;
    signal regs_q : reg_array_type := (others => (others => '0'));

begin

    rf_write_proc : process (clk, rst)
    begin
        if rst = '1' then
            regs_q <= (others => (others => '0'));
        elsif falling_edge(clk) then
            if global_en = '1' and wb_we = '1' then
                regs_q(to_integer(unsigned(wb_addr))) <= wb_data;
            end if;
        end if;
    end process rf_write_proc;

    -- Combinational read ports (second half of cycle sees newly written WB data)
    r1_data <=
        -- synthesis translate_off
        (others => 'X') when now = 0 ns and is_x(rsrc1_addr) else
        -- synthesis translate_on
        regs_q(to_integer(unsigned(rsrc1_addr)));
    r2_data <=
        -- synthesis translate_off
        (others => 'X') when now = 0 ns and is_x(rsrc2_addr) else
        -- synthesis translate_on
        regs_q(to_integer(unsigned(rsrc2_addr)));

    -- Direct debug visibility for ModelSim waveform (left open in de1soc_top)
    r0_dbg <= regs_q(0);
    r1_dbg <= regs_q(1);
    r2_dbg <= regs_q(2);
    r3_dbg <= regs_q(3);
    r4_dbg <= regs_q(4);
    r5_dbg <= regs_q(5);
    r6_dbg <= regs_q(6);
    r7_dbg <= regs_q(7);

end architecture rtl;
