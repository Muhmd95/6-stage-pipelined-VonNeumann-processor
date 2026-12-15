library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;
use work.config_pkg.all;

entity target_adder is
    port (
        r1_fwd      : in  word_type;
        alu_out     : in  word_type;
        br_c        : in  std_logic;
        e2_add_full : out word_type;
        e2_add_addr : out addr_type
    );
end entity target_adder;

architecture rtl of target_adder is
    signal base_op : word_type;
    signal sum_w   : word_type;
begin
    -- Absolute branch targets do not depend on any general-purpose register.
    base_op <= (others => '0') when br_c = '1' else r1_fwd;
    sum_w <= std_logic_vector(unsigned(base_op) + unsigned(alu_out));
    e2_add_full <= sum_w;
    e2_add_addr <= sum_w(ADDR_W - 1 downto 0);
    -- The top-level must assert sum_w(31 downto 12) = 0 for a valid
    -- branch or ALU-addressed memory request before using the 12-bit address.
end architecture rtl;
