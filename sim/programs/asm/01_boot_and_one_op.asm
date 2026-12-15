; The boot vector is a word address, not an opcode.
.ORG 0
10
.ORG 10
LDM R0, 2
INC R0
OUT R0
HLT
