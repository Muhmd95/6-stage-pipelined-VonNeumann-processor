set case_name OneOperand
set dynamic false
set inputs {00000203 0000000E 00000204 00000010}
set expected_regs {00000000 0000000F FFFFFFEA 00000005 00000000 00000000 00000000 00000000}
set expected_outputs {0000000F FFFFFFEA}
set expected_sp 00000FFF
set expected_ccr 2
set expected_memory {}
do common.do
