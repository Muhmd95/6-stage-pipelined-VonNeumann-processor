--=============================================================================
-- File    : rtl/pkg/config_pkg.vhd
-- Owner   : Member 1 (Units 01 + 03). Contract: docs/units/01_Packages_and_ISA.md
-- Standard: VHDL-93 (Quartus Prime Lite 16.1 / 20.1.1 & ModelSim -93)
--
-- Shared machine configuration constants, boot-state encodings, and fixed
-- reset/interrupt vector addresses. All five pipeline registers use explicit
-- named ports consistently across the processor.
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;

package config_pkg is

    ---------------------------------------------------------------------------
    -- 1. Core Architectural Widths & Memory Geometry
    ---------------------------------------------------------------------------
    constant DATA_W                  : integer := 32;
    constant ADDR_W                  : integer := 12;
    constant RAM_DEPTH               : integer := 4096;
    constant REG_ID_W                : integer := 3;
    constant NUM_REGS                : integer := 8;
    constant ALU_OP_W                : integer := 4;
    constant CCR_W                   : integer := 3;
    constant DYNAMIC_PREDICT_DEFAULT : boolean := false;

    ---------------------------------------------------------------------------
    -- 2. Shared Convenience Subtypes (assignment-compatible with std_logic_vector)
    ---------------------------------------------------------------------------
    subtype word_type    is std_logic_vector(DATA_W - 1 downto 0);
    subtype addr_type    is std_logic_vector(ADDR_W - 1 downto 0);
    subtype reg_id_type  is std_logic_vector(REG_ID_W - 1 downto 0);
    subtype alu_op_type  is std_logic_vector(ALU_OP_W - 1 downto 0);
    subtype ccr_type     is std_logic_vector(CCR_W - 1 downto 0);
    subtype boot_st_type is std_logic_vector(1 downto 0);

    ---------------------------------------------------------------------------
    -- 3. Architectural Initial Values & Fixed Memory Vector Addresses
    ---------------------------------------------------------------------------
    constant SP_INIT     : word_type := x"00000FFF"; -- 2^12 - 1 = 4095
    constant VEC_RESET   : addr_type := x"000";      -- M[0]: boot entry PC
    constant VEC_HW_INT  : addr_type := x"001";      -- M[1]: HW interrupt ISR
    constant VEC_SW_INT0 : addr_type := x"002";      -- M[2]: SW INT 0 ISR
    constant VEC_SW_INT1 : addr_type := x"003";      -- M[3]: SW INT 1 ISR

    ---------------------------------------------------------------------------
    -- 4. Boot Sequencer States (boot_st[1:0])
    --    Shared across pc_reg, pc_mux, if_id_reg, memory_stage, and HDU.
    ---------------------------------------------------------------------------
    constant BOOT_RUN    : boot_st_type := "00"; -- Normal execution
    constant BOOT_ADDR   : boot_st_type := "01"; -- Reset entry: sample M[0]
    constant BOOT_WAIT_Q : boot_st_type := "10"; -- Load PC <- q[11:0] (M[0])

end package config_pkg;
