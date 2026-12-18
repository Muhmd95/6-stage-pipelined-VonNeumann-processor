.ORG 0
10
.ORG 10
# Program 09: conditional/unconditional control hazards, dynamic predictor,
# CALL/RET, SWAP phase FSM, forwarding inhibit and load-use on both SWAP operands.
# R7 is a wrong-path/HLT trap sentinel.

LDM R7, 0

# --- Taken JZ clears only Z; C survives to the following JC ---
LDM R1, FFFFFFFF
LDM R2, 1
ADD R3, R1, R2
JZ jz_taken
LDM R7, DEAD
OUT R7
HLT
jz_taken:
JC jz_c_kept
JMP jz_c_done
jz_c_kept:
LDM R5, 1
jz_c_done:
LDM R6, B01
OUT R6

# --- Taken JN clears only N; C survives ---
LDM R1, 1
LDM R2, 2
SUB R3, R1, R2
JN jn_taken
LDM R7, DEAD
OUT R7
HLT
jn_taken:
JC jn_c_kept
JMP jn_c_done
jn_c_kept:
LDM R5, 2
jn_c_done:
LDM R6, B02
OUT R6

# --- Taken JC clears only C; N survives ---
LDM R1, 1
LDM R2, 2
SUB R3, R1, R2
JC jc_taken
LDM R7, DEAD
OUT R7
HLT
jc_taken:
JN jc_n_kept
JMP jc_n_done
jc_n_kept:
LDM R5, 3
jc_n_done:
LDM R6, B03
OUT R6

# --- Not-taken JZ preserves C ---
LDM R1, 1
LDM R2, 2
SUB R3, R1, R2
JZ jz_shadow_nt
JC jz_nt_c_kept
JMP jz_nt_done
jz_nt_c_kept:
LDM R5, 4
jz_nt_done:
LDM R6, B04
OUT R6
JMP jz_nt_after
jz_shadow_nt:
LDM R7, DEAD
OUT R7
HLT

# --- Not-taken JN preserves Z ---
jz_nt_after:
LDM R1, FFFFFFFF
LDM R2, 1
ADD R3, R1, R2
JN jn_shadow_nt
JZ jn_nt_z_kept
JMP jn_nt_done
jn_nt_z_kept:
LDM R5, 5
jn_nt_done:
LDM R6, B05
OUT R6
JMP jn_nt_after
jn_shadow_nt:
LDM R7, DEAD
OUT R7
HLT

# --- JMP preserves all flags and flushes its shadow ---
jn_nt_after:
LDM R1, 1
LDM R2, 2
SUB R3, R1, R2
JMP jmp_taken
LDM R7, DEAD
OUT R7
HLT
jmp_taken:
JC jmp_c_kept
JMP jmp_c_done
jmp_c_kept:
LDM R5, 6
jmp_c_done:
LDM R6, B06
OUT R6

# --- Dynamic predictor: five taken iterations, one final not-taken ---
LDM R1, 5
LDM R5, 0
loop:
IADD R1, R1, FFFF
JC loop
INC R5
LDM R6, B07
OUT R6

# --- Not-taken conditional stream after a strongly-taken loop ---
LDM R1, 1
LDM R2, 2
CMP R1, R2
JZ nt_shadow
LDM R6, B08
OUT R6
JMP nt_after
nt_shadow:
LDM R7, DEAD
OUT R7
HLT

# --- Nested CALL/RET: return PC is CALL+2, SP restored ---
nt_after:
LDM R6, B09
OUT R6
LDM R2, 10
LDM R3, 20
LDM R4, 30
CALL sub1
LDM R6, B0A
OUT R6

# --- SWAP phase 0/1 with both producers in flight ---
LDM R1, 11
LDM R2, 22
SWAP R1, R2
MOV R3, R1
MOV R4, R2
LDM R6, B0B
OUT R6

ADD R1, R3, R4
ADD R2, R3, R3
SWAP R1, R2
MOV R5, R1
MOV R6, R2
LDM R6, B0C
OUT R6

# --- One producer: phase 1 must skip only the EX1/EX2 tap ---
ADD R1, R5, R5
SWAP R1, R2
MOV R5, R1
LDM R6, B0D
OUT R6

SWAP R1, R2
LDM R6, B0E
OUT R6

# --- Self-SWAP and SWAP through R0 (R0 is a normal GP register) ---
SWAP R1, R1
LDM R6, B0F
OUT R6

LDM R0, 5A
LDM R5, A5
SWAP R0, R5
LDM R6, B10
OUT R6

# --- Back-to-back SWAPs ---
SWAP R1, R2
SWAP R1, R2
LDM R6, B11
OUT R6

# --- Load-use stall before SWAP phase 0: loaded Ra ---
LDM R4, 200
LDM R1, 77
STD R1, 0(R4)
LDM R2, 88
LDD R2, 0(R4)
SWAP R1, R2
LDM R6, B12
OUT R6

# --- Load-use stall before SWAP phase 0: loaded Rb ---
LDD R1, 0(R4)
LDM R2, 99
SWAP R1, R2
LDM R6, B13
OUT R6

# --- POP load-use on Rb of SWAP ---
LDM R2, AA
PUSH R2
POP R2
SWAP R1, R2
LDM R6, B14
OUT R6

# --- Taken branch over a speculative SWAP/INT shadow ---
SETC
JC swap_skip
SWAP R1, R2
LDM R7, DEAD
OUT R7
HLT
swap_skip:
LDM R3, 1
LDM R4, 2
SWAP R3, R4
LDM R6, B15
OUT R6

# --- HLT: older OUT commits and every younger instruction is suppressed ---
LDM R6, B16
OUT R6
HLT
LDM R7, DEAD
OUT R7
STD R7, 0(R4)
PUSH R7
SWAP R1, R2
INT 0
HLT

.ORG 1C0
sub1:
INC R2
CALL sub2
INC R3
RET
LDM R7, DEAD
OUT R7
HLT

.ORG 1E0
sub2:
INC R4
RET
LDM R7, DEAD
OUT R7
HLT
