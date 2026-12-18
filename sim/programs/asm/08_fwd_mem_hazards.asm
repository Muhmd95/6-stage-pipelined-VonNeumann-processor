.ORG 0
10
.ORG 10
# Program 08: data-path forwarding, load-use stalls, memory/word-2 collisions,
# ALU/flags, IN/OUT and HLT commit.  R7 is a wrong-path/HLT trap sentinel.

NOP
LDM R0, 0
LDM R7, 0

# --- ALU/flags: ADD carry, INC carry, SUB borrow, CMP no-write ---
LDM R1, 5
LDM R2, 3
ADD R3, R1, R2
LDM R6, A01
OUT R6

LDM R1, FFFFFFFF
LDM R2, 1
ADD R4, R1, R2
LDM R6, A02
OUT R6

LDM R1, FFFFFFFF
INC R1
LDM R6, A03
OUT R6

LDM R1, 1
LDM R2, 2
SUB R4, R1, R2
LDM R6, A04
OUT R6

LDM R1, 5
LDM R2, 3
SUB R4, R1, R2
LDM R6, A05
OUT R6

LDM R5, 55
LDM R1, 9
LDM R2, 9
CMP R1, R2
OUT R5
LDM R6, A06
OUT R6

LDM R5, 56
LDM R1, 1
LDM R2, 2
CMP R1, R2
OUT R5
LDM R6, A07
OUT R6

LDM R5, 57
LDM R1, 3
LDM R2, 2
CMP R1, R2
OUT R5
LDM R6, A08
OUT R6

# AND/NOT update Z/N only: C set before them survives to JC.
SETC
LDM R1, 0
LDM R2, 0
AND R4, R1, R2
JC and_c_ok
JMP and_c_done
and_c_ok:
LDM R3, 1
and_c_done:
LDM R6, A09
OUT R6

SETC
LDM R1, 0
NOT R1
JC not_c_ok
JMP not_c_done
not_c_ok:
LDM R3, 2
not_c_done:
LDM R6, A0A
OUT R6

# Shifts: amount is the low five bits of the 32-bit payload.
LDM R1, 8001
MOV R4, R1
SHL R4, 0
LDM R6, A0B
OUT R4

LDM R1, 1
MOV R4, R1
SHL R4, 1F
LDM R6, A0C
OUT R4

LDM R1, 1
MOV R4, R1
SHL R4, 10
LDM R6, A0D
OUT R4

LDM R1, 2
MOV R4, R1
SHR R4, 1
LDM R6, A0E
OUT R4

LDM R1, 8000
SHL R1, 10
MOV R4, R1
SHR R4, 10
LDM R6, A0F
OUT R4

LDM R1, 1
SHL R1, 1F
MOV R4, R1
SHR R4, 1F
LDM R6, A10
OUT R4

# MOV/LDM do not clobber flags.
LDM R1, 0
ADD R2, R1, R1
MOV R3, R3
JZ mov_z_ok
JMP mov_z_done
mov_z_ok:
LDM R5, 3
mov_z_done:
LDM R6, A11
OUT R6

SETC
LDM R5, 1234
JC ldm_c_ok
JMP ldm_c_done
ldm_c_ok:
LDM R3, 4
ldm_c_done:
LDM R6, A12
OUT R6

# --- Forwarding tap 1: EX1/EX2, A / B / both ---
LDM R1, 10
LDM R2, 1
ADD R1, R1, R2
ADD R3, R1, R2
LDM R6, A13
OUT R3

LDM R1, 20
LDM R2, 2
ADD R1, R1, R2
ADD R3, R2, R1
LDM R6, A14
OUT R3

LDM R1, 3
LDM R2, 1
ADD R1, R1, R2
ADD R3, R1, R1
LDM R6, A15
OUT R3

# --- Forwarding tap 2: EX2/MEM, A / B / both ---
LDM R1, 30
LDM R2, 1
ADD R1, R1, R2
NOP
ADD R3, R1, R2
LDM R6, A16
OUT R3

LDM R1, 40
LDM R2, 2
ADD R1, R1, R2
NOP
ADD R3, R2, R1
LDM R6, A17
OUT R3

LDM R1, 5
LDM R2, 1
ADD R1, R1, R2
NOP
ADD R3, R1, R1
LDM R6, A18
OUT R3

# --- Forwarding tap 3: MEM/WB, A / B / both ---
LDM R1, 50
LDM R2, 1
ADD R1, R1, R2
NOP
NOP
ADD R3, R1, R2
LDM R6, A19
OUT R3

LDM R1, 60
LDM R2, 2
ADD R1, R1, R2
NOP
NOP
ADD R3, R2, R1
LDM R6, A1A
OUT R3

LDM R1, 7
LDM R2, 1
ADD R1, R1, R2
NOP
NOP
ADD R3, R1, R1
LDM R6, A1B
OUT R3

# --- Register file default path: producer is four instructions older ---
LDM R1, 9
LDM R2, 1
ADD R1, R1, R2
NOP
NOP
NOP
ADD R3, R1, R2
LDM R6, A1C
OUT R3

# --- Nearest-producer priority ---
LDM R2, 1
LDM R1, 100
ADD R1, R2, R2
ADD R1, R2, R1
ADD R3, R1, R0
LDM R6, A1D
OUT R3

LDM R1, 100
ADD R1, R2, R2
ADD R1, R2, R1
NOP
ADD R3, R1, R0
LDM R6, A1E
OUT R3

LDM R1, 100
ADD R1, R2, R0
ADD R1, R2, R2
ADD R1, R2, R1
ADD R3, R1, R0
LDM R6, A1F
OUT R3

# --- R0 is a normal general-purpose register ---
LDM R2, 5
ADD R0, R2, R2
ADD R3, R0, R2
LDM R6, A20
OUT R3
ADD R3, R2, R0
LDM R6, A21
OUT R3
LDM R0, 0

# --- Load-use stalls: LDD/POP into Ra, Rb, both operands and R0 ---
LDM R4, 800
LDM R1, AA
STD R1, 0(R4)
LDD R2, 0(R4)
ADD R3, R2, R0
LDM R6, A22
OUT R3

LDD R2, 0(R4)
ADD R3, R0, R2
LDM R6, A23
OUT R3

LDD R2, 0(R4)
ADD R3, R2, R2
LDM R6, A24
OUT R3

LDD R0, 0(R4)
ADD R3, R0, R1
LDM R6, A25
OUT R3
LDM R0, 0

LDM R1, BB
PUSH R1
POP R2
ADD R3, R2, R0
LDM R6, A26
OUT R3

# One filler: no load-use stall, MEM/WB tap carries loaded data.
LDM R1, CC
STD R1, 4(R4)
LDD R2, 4(R4)
NOP
ADD R3, R2, R0
LDM R6, A27
OUT R3

# --- Loaded data through MEM/WB into STD base/data and PUSH ---
LDM R1, DD
STD R1, 8(R4)
LDD R2, 8(R4)
NOP
STD R2, C(R4)
LDD R3, C(R4)
NOP
LDM R6, A28
OUT R3

LDD R2, 8(R4)
NOP
PUSH R2
POP R3
NOP
LDM R6, A29
OUT R3

# --- Forwarding into STD base, STD data, OUT and PUSH ---
LDM R1, 800
ADD R1, R0, R1
LDM R5, 66
STD R5, 10(R1)
LDD R3, 10(R4)
NOP
LDM R6, A2A
OUT R3

LDM R5, 55
ADD R5, R0, R5
STD R5, 14(R4)
LDD R3, 14(R4)
NOP
LDM R6, A2B
OUT R3

LDM R5, 44
ADD R5, R0, R5
LDM R6, A2C
OUT R6

LDM R5, 33
ADD R5, R0, R5
PUSH R5
POP R3
NOP
LDM R6, A2D
OUT R3

# --- IN: ALU result path, immediate forwarding, no false load-use stall ---
IN R1
ADD R2, R1, R0
OUT R2
LDM R6, A2E
OUT R6
OUT R1
LDM R6, A2F
OUT R6

# --- Two-word payload wait / single RAM port collisions ---
LDM R1, 88
STD R1, 18(R4)
LDM R2, 99
LDM R6, A30
OUT R2

LDM R1, 1111
LDM R2, 2222
ADD R3, R1, R2
LDM R6, A31
OUT R3

LDM R1, EE
STD R1, 1C(R4)
LDD R2, 1C(R4)
NOP
LDM R6, A32
OUT R2

# --- Signed 16-bit IADD/offset and zero-extended LDM/SHL payloads ---
LDM R1, 1
IADD R2, R1, FFFF
LDM R6, A33
OUT R2
IADD R2, R1, 7FFF
LDM R6, A34
OUT R2

LDM R4, 804
LDM R1, 77
STD R1, FFFC(R4)
LDD R2, FFFC(R4)
NOP
LDM R6, A35
OUT R2

# --- HLT drain/commit; all younger trap instructions must be suppressed ---
LDM R1, 5A
INC R1
OUT R1
LDM R6, A36
OUT R6
NOP
NOP
NOP
NOP
HLT
LDM R7, DEAD
OUT R7
STD R7, 0(R4)
PUSH R7
SWAP R1, R2
INT 0
HLT
