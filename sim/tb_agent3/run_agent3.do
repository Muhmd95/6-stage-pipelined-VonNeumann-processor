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
# The two shared package compiles run when Agent 1's rtl/pkg files are present;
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

vcom -93 -work work tb_alu.vhd
vcom -93 -work work tb_ccr.vhd
vcom -93 -work work tb_forwarding_unit.vhd
vcom -93 -work work tb_ex1_ex2_reg.vhd
vcom -93 -work work tb_hazard_detection_unit.vhd

set suites {tb_alu tb_ccr tb_forwarding_unit tb_ex1_ex2_reg tb_hazard_detection_unit}

# PR #8 edge-case review bench (Member 4 EX2 units). Those RTL files land in
# rtl/execute2/ only when PR #8 merges, so compile/run only when present.
if {[file exists ../../rtl/execute2/branch_unit.vhd]} {
    vcom -93 -work work ../../rtl/execute2/target_adder.vhd
    vcom -93 -work work ../../rtl/execute2/branch_unit.vhd
    vcom -93 -work work ../../rtl/execute2/stack_pointer.vhd
    vcom -93 -work work ../../rtl/execute2/ex2_mem_reg.vhd
    vcom -93 -work work tb_ex2_edge_cases.vhd
    lappend suites tb_ex2_edge_cases
}

foreach tb $suites {
    vsim $tb
    run -all
}

quit -f
