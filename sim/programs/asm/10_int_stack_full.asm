.ORG 0
10
.ORG 1
hw_isr
.ORG 2
sw0_isr
.ORG 3
sw1_isr
.ORG 10
# Program 10: stack/LIFO, CALL/RET, SW INT0/INT1, RTI CCR restore,
# HWINT drain, RAM store/load, wrong-path INT suppression and HLT/reset.
# R7 is a wrong-path/HLT trap sentinel.

LDM R0, 0
LDM R7, 0
LDM R1, 1
LDM R2, 2
ADD R3, R1, R2
LDM R4, 4
OUT R4

LDM R6, C01
OUT R6

# --- Stack LIFO and POP consumers ---
LDM R1, 11
LDM R2, 22
LDM R3, 33
PUSH R1
PUSH R2
PUSH R3
POP R4
POP R5
POP R6
LDM R6, C02
OUT R6

# --- PUSH data forwarded from an ALU producer, POP consumed immediately ---
LDM R1, 44
ADD R1, R1, R0
PUSH R1
POP R2
LDM R6, C03
OUT R6

# --- STD/LDD same address, load-use into both ALU operands ---
LDM R4, 200
LDM R1, AA
STD R1, 0(R4)
LDD R3, 0(R4)
ADD R5, R3, R3
LDM R6, C04
OUT R6

# --- CALL/RET nested with data pushed around the return stack ---
PUSH R5
CALL sub1
POP R6
LDM R6, C05
OUT R6

# --- SW INT 0: Z restored by RTI ---
CMP R1, R1
INT 0
JZ sw0_z_ok
LDM R7, DEAD
OUT R7
HLT
sw0_z_ok:
LDM R6, C06
OUT R6

# --- SW INT 1: C restored by RTI ---
LDM R1, 1
LDM R2, 2
CMP R1, R2
INT 1
JC sw1_c_ok
LDM R7, DEAD
OUT R7
HLT
sw1_c_ok:
LDM R6, C07
OUT R6

# --- SW INT 1: N restored by RTI ---
LDM R1, 1
LDM R2, 2
SUB R1, R1, R2
INT 1
JN sw1_n_ok
LDM R7, DEAD
OUT R7
HLT
sw1_n_ok:
LDM R6, C08
OUT R6

# --- Speculative SW INT in a taken-branch shadow must not push/vector ---
SETC
JC int_skip
INT 0
LDM R7, DEAD
OUT R7
HLT
int_skip:
LDM R6, C09
OUT R6

# --- Memory op before a two-word op, then load data consumed after one gap ---
LDM R1, EE
STD R1, FFFC(R4)
LDD R2, FFFC(R4)
NOP
LDM R6, C0A
OUT R6
ADD R5, R2, R0

# --- Final older OUT commits; younger trap block must not execute ---
LDM R6, 5B
OUT R6
HLT
LDM R7, DEAD
OUT R7
STD R7, 0(R4)
PUSH R7
SWAP R1, R2
INT 0
HLT

.ORG 100
hw_isr:
LDM R5, 5
SETC
RTI
LDM R7, DEAD
OUT R7
HLT

.ORG 110
sw0_isr:
LDM R1, A0
LDM R2, A1
SETC
RTI
LDM R7, DEAD
OUT R7
HLT

.ORG 120
sw1_isr:
LDM R3, B1
LDM R5, 0
CMP R5, R5
RTI
LDM R7, DEAD
OUT R7
HLT

.ORG 1C0
sub1:
INC R5
CALL sub2
INC R1
RET
LDM R7, DEAD
OUT R7
HLT

.ORG 1E0
sub2:
INC R2
RET
LDM R7, DEAD
OUT R7
HLT
