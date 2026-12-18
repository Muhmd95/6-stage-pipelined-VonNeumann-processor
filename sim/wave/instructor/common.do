# Run a single instructor program after its HEX image is assembled into work/.
# The caller supplies case_name, inputs, expected_regs, expected_outputs,
# expected_ccr, expected_sp, expected_memory, and dynamic.
vsim -voptargs=+acc -wlf ${case_name}_${dynamic}.wlf -gDYNAMIC_PREDICT=$dynamic -gINIT_FILE=$case_name.hex work.processor_top

set cpu /processor_top
set ram $cpu/memory_inst/ram_inst/ram
catch {view wave}
foreach signal {clk rst hwint_in} { catch {add wave -radix binary $cpu/$signal} }
foreach signal {pc_dbg sp_dbg r0_dbg r1_dbg r2_dbg r3_dbg r4_dbg r5_dbg r6_dbg r7_dbg in_port out_port} {
    catch {add wave -radix hexadecimal $cpu/$signal}
}
catch {add wave -radix binary $cpu/ccr_dbg}
catch {view memory list}
catch {add mem $ram}

force $cpu/clk 0 0ns, 1 5ns -repeat 10ns
force $cpu/rst 1 0ns, 0 12ns
force $cpu/hwint_in 0
force $cpu/in_port 16#00000000
run 12 ns

set observed_outputs {}
set previous_out 00000000
set halted 0
for {set cycle 1} {$cycle <= 1000} {incr cycle} {
    run 10 ns
    scan [examine -radix hex $cpu/e1_pc] %x pc_number
    set ex1_pc [format %08X $pc_number]
    if {[examine $cpu/e1_v] == 1 && [examine $cpu/e1_in_en] == 1} {
        if {![dict exists $inputs $ex1_pc]} {
            error "IN at PC=$ex1_pc has no test input"
        }
        force $cpu/in_port 16#[dict get $inputs $ex1_pc]
    }
    set out [string toupper [examine -radix hex $cpu/out_port]]
    if {$out ne $previous_out} {
        lappend observed_outputs $out
        set previous_out $out
    }
    if {[examine $cpu/global_en] == 0} {
        set halted 1
        break
    }
}
if {!$halted} { error "$case_name timed out before HLT" }
if {$observed_outputs ne $expected_outputs} {
    error "$case_name OUT sequence: got $observed_outputs, expected $expected_outputs"
}
for {set i 0} {$i < 8} {incr i} {
    set got [string toupper [examine -radix hex $cpu/r${i}_dbg]]
    set want [lindex $expected_regs $i]
    if {$got ne $want} { error "$case_name R$i: got $got, expected $want" }
}
set got [string toupper [examine -radix hex $cpu/sp_dbg]]
if {$got ne $expected_sp} { error "$case_name SP: got $got, expected $expected_sp" }
set got [string toupper [examine -radix hex $cpu/ccr_dbg]]
if {$got ne $expected_ccr} { error "$case_name CCR: got $got, expected $expected_ccr" }
dict for {address want} $expected_memory {
    scan $address %x decimal_address
    set got [string toupper [examine -radix hex $ram\($decimal_address\)]]
    if {$got ne $want} { error "$case_name RAM\[$address\]: got $got, expected $want" }
}
echo "PASS instructor $case_name dynamic=$dynamic cycles=$cycle OUT=$observed_outputs"
catch {wave zoom full}
