# Branch.asm (Static - change false to true for Dynamic)
catch {quit -sim}
vsim -gDYNAMIC_PREDICT=false work.processor_top
mem load -i "sim/programs/hex/instructor/Branch.hex" -format hex /processor_top/memory_inst/ram_inst/ram

# Top I/O & Architectural State
add wave -radix binary /processor_top/clk /processor_top/rst /processor_top/global_en /processor_top/hwint_in
add wave -radix hex    /processor_top/pc_dbg /processor_top/sp_dbg /processor_top/in_port /processor_top/out_port
add wave -radix binary /processor_top/ccr_dbg

# Registers (R0..R7)
add wave -group "Registers" -radix hex /processor_top/r0_dbg /processor_top/r1_dbg /processor_top/r2_dbg /processor_top/r3_dbg /processor_top/r4_dbg /processor_top/r5_dbg /processor_top/r6_dbg /processor_top/r7_dbg

# Fetch & RAM Arbiter (Data vs Fetch priority)
add wave -group "Fetch & RAM" -radix binary /processor_top/boot_st /processor_top/data_req /processor_top/fetch_granted /processor_top/pc_en /processor_top/if_take_valid
add wave -group "Fetch & RAM" -radix hex    /processor_top/pc_curr /processor_top/next_pc /processor_top/ram_q

# Pipeline Flow (IF -> ID -> EX1 -> EX2 -> MEM -> WB)
add wave -group "Pipeline Flow" -radix binary /processor_top/if_v /processor_top/e1_v /processor_top/e1_in_en /processor_top/e2_v /processor_top/mem_v /processor_top/mem_out_en /processor_top/wb_v /processor_top/wb_we
add wave -group "Pipeline Flow" -radix hex    /processor_top/if_pc /processor_top/if_instr /processor_top/e1_pc /processor_top/e2_pc /processor_top/wb_rdst /processor_top/wb_data

# Hazards, Stalls, Flushes & Forwarding
add wave -group "Hazards & Fwd" -radix binary /processor_top/if_id_en /processor_top/bubble_e1 /processor_top/flush_id /processor_top/flush_e1 /processor_top/flush_e2 /processor_top/fwd_a /processor_top/fwd_b /processor_top/swap_phase /processor_top/swap_fwd_inhibit

# Branches, Memory & Interrupts
add wave -group "Branch & Mem" -radix binary /processor_top/branch_taken /processor_top/mispredict /processor_top/pred_taken_id /processor_top/dyn_id_redirect /processor_top/e2_mem_read /processor_top/e2_mem_write /processor_top/load_pc_valid /processor_top/rti_valid /processor_top/inject_uop1 /processor_top/inject_uop2
add wave -group "Branch & Mem" -radix hex    /processor_top/ex2_target /processor_top/ex2_m_address /processor_top/ex2_m_data

force clk 0 0ns, 1 5ns -repeat 10ns
force rst 1 0ns, 0 12ns
force hwint_in 0
force in_port 16#00000000 0ns, 16#00000030 50ns, 16#00000050 60ns, 16#00000100 70ns, 16#00000300 80ns, 16#0000FFFF 90ns, 16#0000FFFF 100ns, 16#00000400 110ns

run 850ns
catch {wave zoom full}
