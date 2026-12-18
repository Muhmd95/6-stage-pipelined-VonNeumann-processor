set case_name TwoOperand
set dynamic false
set inputs {00000200 00000006 00000201 00000020}
set expected_regs {00000000 00000000 001E0000 00000000 0000F328 0000FFFE 00000003 00000000}
set expected_outputs {001E0000}
set expected_sp 00000FFF
set expected_ccr 4
set expected_memory {}
do common.do
