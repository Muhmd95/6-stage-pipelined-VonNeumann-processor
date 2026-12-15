# Launch after loading work.tb_processor_top in ModelSim.
quietly WaveActivateNextPane {} 0
add wave -radix binary /tb_processor_top/clk
add wave -radix binary /tb_processor_top/rst
add wave -radix binary /tb_processor_top/hwint_in
add wave -radix hexadecimal /tb_processor_top/pc_dbg
add wave -radix hexadecimal /tb_processor_top/sp_dbg
add wave -radix binary /tb_processor_top/ccr_dbg
add wave -radix hexadecimal /tb_processor_top/r0
add wave -radix hexadecimal /tb_processor_top/r1
add wave -radix hexadecimal /tb_processor_top/r2
add wave -radix hexadecimal /tb_processor_top/r3
add wave -radix hexadecimal /tb_processor_top/r4
add wave -radix hexadecimal /tb_processor_top/r5
add wave -radix hexadecimal /tb_processor_top/r6
add wave -radix hexadecimal /tb_processor_top/r7
add wave -radix hexadecimal /tb_processor_top/in_port
add wave -radix hexadecimal /tb_processor_top/out_port
