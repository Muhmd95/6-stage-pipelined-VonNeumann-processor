library ieee;
use ieee.std_logic_1164.all;
use ieee.numeric_std.all;

entity target_adder is
    port (
        r1_fwd      : in  std_logic_vector(31 downto 0);
        alu_out     : in  std_logic_vector(31 downto 0);
        br_c        : in  std_logic;
        e2_add_full : out std_logic_vector(31 downto 0);
        e2_add_addr : out std_logic_vector(11 downto 0)
    );
end entity target_adder;

architecture rtl of target_adder is
    signal base_op : std_logic_vector(31 downto 0);
    signal sum_w   : std_logic_vector(31 downto 0);
begin
    -- Absolute branch targets do not depend on any general-purpose register.
    base_op <= (others => '0') when br_c = '1' else r1_fwd;
    sum_w <= std_logic_vector(unsigned(base_op) + unsigned(alu_out));
    e2_add_full <= sum_w;
    e2_add_addr <= sum_w(11 downto 0);
    -- The top-level must assert sum_w(31 downto 12) = 0 for a valid
    -- branch or ALU-addressed memory request before using the 12-bit address.
end architecture rtl;
