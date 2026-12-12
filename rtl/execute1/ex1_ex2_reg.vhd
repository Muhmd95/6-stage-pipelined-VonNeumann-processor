--=============================================================================
-- File   : rtl/execute1/ex1_ex2_reg.vhd
-- Owner  : Agent 3 (EX1).  Unit brief: docs/units/06_Execute1_Stage_EX1.md
--
-- EX1/EX2 pipeline register, 133 bits, flat word.
--
-- Cleared (whole word to '0') by rst or flush_e2, which clears v AND every
-- side-effect control in one assignment.  It never holds and never stalls.
--
-- Field map, frozen.  d_in / q are (132 downto 0).
--
--   bit(s)   field             w    note
--   ------------------------------------------------------------------------
--   132      v                 1    valid
--   131:130  int_op            2    00 none, 01 HW, 10 SW0, 11 SW1
--   129:127  rdst              3    post-SWAP destination (rdst_eff)
--   126:95   alu_out          32    post-IN-mux ex1_result
--   94:63    r2_fwd           32    FORWARDED operand 2 (store data)
--   62:31    r1_fwd           32    FORWARDED operand 1 (base register)
--   30:19    pc               12    PC of this instruction
--   18       is_hlt            1
--   17:16    jump_sel          2
--   15       br_c              1
--   14:13    mem_addr_sel      2
--   12:11    mem_data_sel      2
--   10       st_op             1
--   9        push_call_int     1
--   8        is_call           1
--   7        is_ret            1
--   6        is_rti            1
--   5        mem_read          1
--   4        mem_write         1
--   3        out_en            1
--   2        load_pc_mem       1
--   1        mem_to_reg        1
--   0        reg_write         1    raw RegWrite from ID/EX1 (R0 is a normal GP register)
--
-- r1_fwd / r2_fwd, not the raw ID/EX1 operands, are what must be latched here:
-- that is what makes "ADD R1,... ; STD R1,0(R2)" store the new R1 and what
-- gives PUSH / STD / OUT full forwarding with no memory-to-memory path.
--
-- bit 0 is the raw RegWrite out of ID/EX1.  R0 is a normal read/write GP
-- register (Unit 03, master plan section 1), so there is no R0 gate anywhere
-- in this path: a write aimed at R0 proceeds and forwards like any other.
--
-- Self-checking testbench: sim/tb_agent3/tb_ex1_ex2_reg.vhd
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;

entity ex1_ex2_reg is
    generic (
        WIDTH : integer := 133
    );
    port (
        clk       : in  std_logic;
        rst       : in  std_logic;
        global_en : in  std_logic;
        flush_e2  : in  std_logic;
        d_in      : in  std_logic_vector(WIDTH - 1 downto 0);
        q         : out std_logic_vector(WIDTH - 1 downto 0)
    );
end entity ex1_ex2_reg;

architecture rtl of ex1_ex2_reg is

    -- slice constants, kept identical to the header map
    constant F_VALID       : integer := 132;
    constant F_INT_OP_HI   : integer := 131;
    constant F_INT_OP_LO   : integer := 130;
    constant F_RDST_HI     : integer := 129;
    constant F_RDST_LO     : integer := 127;
    constant F_ALU_HI      : integer := 126;
    constant F_ALU_LO      : integer := 95;
    constant F_R2_HI       : integer := 94;
    constant F_R2_LO       : integer := 63;
    constant F_R1_HI       : integer := 62;
    constant F_R1_LO       : integer := 31;
    constant F_PC_HI       : integer := 30;
    constant F_PC_LO       : integer := 19;
    constant F_IS_HLT      : integer := 18;
    constant F_JUMP_HI     : integer := 17;
    constant F_JUMP_LO     : integer := 16;
    constant F_BR_C       : integer := 15;
    constant F_MADDR_HI    : integer := 14;
    constant F_MADDR_LO    : integer := 13;
    constant F_MDATA_HI    : integer := 12;
    constant F_MDATA_LO    : integer := 11;
    constant F_ST_OP       : integer := 10;
    constant F_PUSH_CALL   : integer := 9;
    constant F_IS_CALL     : integer := 8;
    constant F_IS_RET      : integer := 7;
    constant F_IS_RTI      : integer := 6;
    constant F_MEM_READ    : integer := 5;
    constant F_MEM_WRITE   : integer := 4;
    constant F_OUT_EN      : integer := 3;
    constant F_LOAD_PC_MEM : integer := 2;
    constant F_MEM_TO_REG  : integer := 1;
    constant F_REG_WRITE   : integer := 0;

    signal q_s : std_logic_vector(WIDTH - 1 downto 0);

begin

    p_reg : process (clk)
    begin
        if rising_edge(clk) then
            -- rst before global_en: a reset after HLT must clear the pipeline
            -- register even though global_en is '0' (see Unit 06).
            if rst = '1' then
                q_s <= (others => '0');
            elsif global_en = '1' then
                if flush_e2 = '1' then
                    q_s <= (others => '0');
                else
                    q_s <= d_in;
                end if;
            end if;
        end if;
    end process p_reg;

    q <= q_s;

end architecture rtl;
