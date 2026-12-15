.ORG 0
10
.ORG 10
LDM R1, 3
again:
IADD R1, R1, -1     ; carry for 3, 2, 1; no carry for 0
JC again            ; PC=014: T, T, T, NT
INC R2              ; PC=016: exit exactly once
OUT R2
HLT
