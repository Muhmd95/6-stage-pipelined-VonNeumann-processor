# From any directory, using the installed ModelSim executable:
# vsim -c -do "source {D:/6-stage-pipelined-VonNeumann-processor/sim/tb_agent2/run_pc_reg.do}"
# Use Tcl source (not ModelSim do), so info script resolves this file's path.
# VHDL-93 focused test only; generated outputs stay under build/modelsim/pc_reg.
onerror {quit -code 1 -force}
onbreak {quit -code 1 -force}
set BreakOnAssertion 2

set script_dir [file dirname [file normalize [info script]]]
set repo_root [file normalize [file join $script_dir ../..]]
set run_dir [file join $repo_root build modelsim pc_reg]
file mkdir $run_dir
# This is a generated run directory; keep its libraries and logs out of Git.
if {![file exists [file join $run_dir .gitignore]]} {
    set ignore_file [open [file join $run_dir .gitignore] w]
    puts $ignore_file "*"
    close $ignore_file
}
cd $run_dir
transcript file [file join $run_dir transcript.log]

if {![file isdirectory work]} {vlib work}
vmap -c
vmap work work
vcom -93 -work work [file join $repo_root rtl pkg config_pkg.vhd]
vcom -93 -work work [file join $repo_root rtl fetch pc_reg.vhd]
vcom -93 -work work [file join $repo_root sim tb_agent2 tb_pc_reg.vhd]
vsim work.tb_pc_reg
run -all
quit -code 0 -force
