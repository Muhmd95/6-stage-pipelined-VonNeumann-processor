# all numbers in hex format
# we always start by reset signal
# this is a commented line
# you should ignore empty lines

.ORG 0  #this is the reset address
200

.ORG 200
IN R2               #R2=10FE19
IN R3               #R3=21FFFF
IN R4               #R4=E5F320
LDM R1, 07F5        #R1=7F5, later used as a data address, must stay below 1000
PUSH R1      	    #SP=FFE, M[FFF] = 7F5
PUSH R2      	    #SP=FFD, M[FFE] = 10FE19
POP R1       	    #SP=FFE, R1 = 10FE19
POP R2       	    #SP=FFF, R2 = 7F5
IN R0           #R0=600
STD R2, 50(R0)    #M[650] = 7F5
STD R1, 51(R0)    #M[651] = 10FE19
LDD R3, 51(R0)    #R3 = 10FE19
LDD R4, 50(R0)    #R4 = 7F5
STD R3, 0(R4)     #M[7F5] = 10FE19
STD R4, 0(R4)     #M[7F5] = 7F5
LDD R5, 0(R4)     #R5 = 7F5
HLT

