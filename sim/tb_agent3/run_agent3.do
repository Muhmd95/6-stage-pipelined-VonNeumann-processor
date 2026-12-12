#=============================================================================
# File   : sim/tb_agent3/run_agent3.do
# Owner  : Agent 3.
#
# Focused self-checking regression for Units 04 / 05 / 06.
# Run from this directory:
#
#     vsim -c -do run_agent3.do
#
# Each suite ends with one line, either
#     <suite>: PASS (n checks)
# or
#     <suite>: FAIL (k/n)
# Save the transcript under logs/ as the recorded evidence for the unit.
#
# The two package compiles are skipped while Agent 1 has not published them;
# every unit under test is self-contained against local constants.
#=============================================================================

vlib work

if {[file exists ../../rtl/pkg/config_pkg.vhd]} {
    vcom -93 -work work ../../rtl/pkg/config_pkg.vhd
}
if {[file exists ../../rtl/pkg/isa_pkg.vhd]} {
    vcom -93 -work work ../../rtl/pkg/isa_pkg.vhd
}

vcom -93 -work work tb_pkg.vhd

vcom -93 -work work ../../rtl/execute1/alu.vhd
vcom -93 -work work ../../rtl/execute1/ccr.vhd
vcom -93 -work work ../../rtl/execute1/ex1_ex2_reg.vhd
vcom -93 -work work ../../rtl/decode/forwarding_unit.vhd
vcom -93 -work work ../../rtl/decode/hazard_detection_unit.vhd

set suites {tb_alu tb_ccr tb_forwarding_unit tb_ex1_ex2_reg tb_hazard_detection_unit}

foreach tb $suites {
    vsim -c -do "run -all; quit -f" $tb
}
