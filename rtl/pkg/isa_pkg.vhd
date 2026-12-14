--=============================================================================
-- File    : rtl/pkg/isa_pkg.vhd
-- Owner   : Member 1 (Units 01 + 03). Contract: docs/units/01_Packages_and_ISA.md
-- Standard: VHDL-93 (Quartus Prime Lite 16.1 / 20.1.1 & ModelSim -93)
--
-- Shared ISA Word-1 field slices, 20 opcode constants, 9 funct constants,
-- 4-bit ALU opcodes (PASS_B=0101 / PASS_A=1101 differ only in bit 3), and all
-- control-signal encodings for the 6-stage Von-Neumann processor.
--=============================================================================

library ieee;
use ieee.std_logic_1164.all;
use work.config_pkg.all;

package isa_pkg is

    ---------------------------------------------------------------------------
    -- 1. Word-1 Instruction Bit Slices
    ---------------------------------------------------------------------------
    constant OPCODE_HI   : integer := 31;
    constant OPCODE_LO   : integer := 26;
    constant RA_HI       : integer := 23; -- low 3 bits of Ra[25:21]
    constant RA_LO       : integer := 21;
    constant RB_HI       : integer := 18; -- low 3 bits of Rb[20:16]
    constant RB_LO       : integer := 16;
    constant RDST_HI     : integer := 13; -- low 3 bits of Rdst[15:11]
    constant RDST_LO     : integer := 11;
    constant INT_IDX_BIT : integer := 6;  -- SW INT index (0 or 1) in misc[10:6]
    constant FUNCT_HI    : integer := 5;
    constant FUNCT_LO    : integer := 0;

    ---------------------------------------------------------------------------
    -- 2. Shared Subtypes
    ---------------------------------------------------------------------------
    subtype opcode_type    is std_logic_vector(5 downto 0);
    subtype funct_type     is std_logic_vector(5 downto 0);
    subtype ccr_en_type    is std_logic_vector(1 downto 0);
    subtype jump_sel_type  is std_logic_vector(1 downto 0);
    subtype maddr_sel_type is std_logic_vector(1 downto 0);
    subtype mdata_sel_type is std_logic_vector(1 downto 0);
    subtype int_op_type    is std_logic_vector(1 downto 0);
    subtype fwd_sel_type   is std_logic_vector(1 downto 0);
    subtype pc_sel_type    is std_logic_vector(1 downto 0);

    ---------------------------------------------------------------------------
    -- 3. Opcodes (Word 1[31:26])
    ---------------------------------------------------------------------------
    constant OP_NOP   : opcode_type := "000000"; -- 1-word
    constant OP_SETC  : opcode_type := "001000"; -- 1-word
    constant OP_HLT   : opcode_type := "001001"; -- 1-word
    constant OP_SWAP  : opcode_type := "001010"; -- 1-word
    constant OP_LDD   : opcode_type := "010001"; -- 2-word
    constant OP_IN    : opcode_type := "010010"; -- 1-word
    constant OP_POP   : opcode_type := "010101"; -- 1-word
    constant OP_STD   : opcode_type := "011001"; -- 2-word
    constant OP_OUT   : opcode_type := "011010"; -- 1-word
    constant OP_PUSH  : opcode_type := "011101"; -- 1-word
    constant OP_JZ    : opcode_type := "100000"; -- 2-word
    constant OP_JN    : opcode_type := "100001"; -- 2-word
    constant OP_JC    : opcode_type := "100010"; -- 2-word
    constant OP_JMP   : opcode_type := "100011"; -- 2-word
    constant OP_CALL  : opcode_type := "100111"; -- 2-word
    constant OP_RET   : opcode_type := "101000"; -- 1-word
    constant OP_RTI   : opcode_type := "101001"; -- 1-word
    constant OP_INT   : opcode_type := "101010"; -- 1-word
    constant OP_ALU_R : opcode_type := "110000"; -- 1-word Register ALU
    constant OP_ALU_I : opcode_type := "111000"; -- 2-word Immediate ALU

    ---------------------------------------------------------------------------
    -- 4. Funct Codes (Word 1[5:0] for OP_ALU_R and OP_ALU_I)
    ---------------------------------------------------------------------------
    constant FN_ADD     : funct_type := "111000"; -- ADD (110000), IADD (111000)
    constant FN_SUB     : funct_type := "111001"; -- SUB
    constant FN_CMP     : funct_type := "110001"; -- CMP (funct(3)=0 -> no RF write)
    constant FN_AND     : funct_type := "101010"; -- AND
    constant FN_NOT     : funct_type := "101011"; -- NOT
    constant FN_INC     : funct_type := "111100"; -- INC
    constant FN_MOV_LDM : funct_type := "001101"; -- MOV (PASS_A), LDM (PASS_B)
    constant FN_SHL     : funct_type := "111110"; -- SHL
    constant FN_SHR     : funct_type := "101111"; -- SHR

    ---------------------------------------------------------------------------
    -- 5. 4-Bit ALU Operation Codes (Alu_Op[3:0])
    --    PASS_B (0101) and PASS_A (1101) differ ONLY in bit 3.
    ---------------------------------------------------------------------------
    constant ALU_ADD    : alu_op_type := "0000";
    constant ALU_SUB    : alu_op_type := "0001"; -- SUB & CMP (C = borrow)
    constant ALU_AND    : alu_op_type := "0010";
    constant ALU_NOT    : alu_op_type := "0011";
    constant ALU_INC    : alu_op_type := "0100";
    constant ALU_PASS_B : alu_op_type := "0101"; -- LDM, OUT, offsets, SWAP P0
    constant ALU_SHL    : alu_op_type := "0110";
    constant ALU_SHR    : alu_op_type := "0111";
    constant ALU_SETC   : alu_op_type := "1001"; -- C_out <= '1'
    constant ALU_PASS_A : alu_op_type := "1101"; -- MOV, SWAP P1

    ---------------------------------------------------------------------------
    -- 6. CCR Control & Flag Indices
    ---------------------------------------------------------------------------
    constant CCR_NONE   : ccr_en_type := "00"; -- hold flags
    constant CCR_C_ONLY : ccr_en_type := "01"; -- update C only (SETC)
    constant CCR_ZN     : ccr_en_type := "10"; -- update Z, N (AND, NOT, SHR)
    constant CCR_ZNC    : ccr_en_type := "11"; -- update Z, N, C

    constant FLAG_Z : integer := 0;
    constant FLAG_N : integer := 1;
    constant FLAG_C : integer := 2;

    -- Interrupt stack word bit positions: [31:29]={Z,N,C}, [28:12]=0, [11:0]=PC
    constant INT_WORD_Z     : integer := 31;
    constant INT_WORD_N     : integer := 30;
    constant INT_WORD_C     : integer := 29;
    constant INT_WORD_PC_HI : integer := 11;
    constant INT_WORD_PC_LO : integer := 0;

    ---------------------------------------------------------------------------
    -- 7. EX2, MEM, Forwarding & PC Mux Control Encodings
    ---------------------------------------------------------------------------
    constant JMP_Z      : jump_sel_type := "00";
    constant JMP_N      : jump_sel_type := "01";
    constant JMP_C      : jump_sel_type := "10";
    constant JMP_UNCOND : jump_sel_type := "11"; -- JMP, CALL

    constant MADDR_ALU : maddr_sel_type := "00"; -- E2_add (LDD, STD)
    constant MADDR_SP  : maddr_sel_type := "01"; -- SP / SP+1
    constant MADDR_INT : maddr_sel_type := "10"; -- Interrupt vector M[1..3]

    constant MDATA_R2  : mdata_sel_type := "00"; -- R2_fwd (STD, PUSH)
    constant MDATA_PC2 : mdata_sel_type := "01"; -- PC + 2 (CALL)
    constant MDATA_INT : mdata_sel_type := "10"; -- {Z,N,C, 17'b0, PC_save}

    constant INT_NONE : int_op_type := "00";
    constant INT_HW   : int_op_type := "01"; -- M[1], PC+0
    constant INT_SW0  : int_op_type := "10"; -- M[2], PC+1
    constant INT_SW1  : int_op_type := "11"; -- M[3], PC+1

    constant FWD_RF      : fwd_sel_type := "00";
    constant FWD_EX1_EX2 : fwd_sel_type := "01";
    constant FWD_EX2_MEM : fwd_sel_type := "10";
    constant FWD_MEM_WB  : fwd_sel_type := "11";

    constant PCSEL_ZERO : pc_sel_type := "00"; -- 0 (reset / BOOT_ADDR)
    constant PCSEL_Q    : pc_sel_type := "01"; -- q[11:0] (boot / LOAD_PC / IF_BR_DST)
    constant PCSEL_EX2  : pc_sel_type := "10"; -- ex2_target
    constant PCSEL_SEQ  : pc_sel_type := "11"; -- PC_reg + PC_en

end package isa_pkg;
