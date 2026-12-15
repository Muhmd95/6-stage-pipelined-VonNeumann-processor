.ORG 0
10
.ORG 10
NOP
LDM R0, 0
CMP R0, R0
JZ zero_path
LDM R7, 1
zero_path:
JMP done
LDM R7, 2
done:
LDM R6, 6
OUT R6
HLT
