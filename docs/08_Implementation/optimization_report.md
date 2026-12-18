# Cyclone V optimization report — 2026-12-16

**Static: 729 → 642 ALMs (−87, −11.9%)**, with eight more fitted registers. Six of ten experiments improved the static ranking. Best measured result on `optimization` from `1cb672b` (includes `7437720`), `de1soc_top`, Cyclone V `5CSEMA5F31C6`, Quartus Prime Lite 20.1.1 Build 720. Defaults: Balanced, Auto Fit, seed 1, 20 ns clock. No repository Quartus settings changed.

## Results

Deltas compare each build with the supplied static baseline. Fmax is Slow 1100 mV 85°C in MHz; setup and hold are worst analyzed slacks across four corners in ns.

| Build | ALMs | Δ | Registers | Δ | M10K bits | Latches | Fmax | Setup | Hold | `.sof` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|:---:|
| Baseline static | 729 | — | 734 | — | 131,072 | 0 | 84.24 | +4.981 | +0.128 | Yes |
| **Final static** | **642** | **−87** | **742** | **+8** | **131,072** | **0** | **84.50** | **+4.928** | **+0.121** | **Yes** |
| Final dynamic | 658 | −71 | 742 | +8 | 131,072 | 0 | 85.13 | +4.885 | +0.167 | Yes |

## Experiment log

Each delta is relative to the last **kept** static build. Every completed row passed 85 assembler checks and 96 ModelSim checks, fitted 16 M10Ks (131,072 bits) with zero latches, and produced a 6,690,354-byte `.sof`. Each Map/Fit/STA/Assembler exit code was `0`. The final static source matches row 9 byte-for-byte.

| # | Target | Decision | ALMs | Δ | Registers | Δ | Fmax | Setup / hold | Notes |
|---|---|---|---:|---:|---:|---:|---:|---|---|
| 1 | ALU | KEPT | 690 | −39 | 741 | +7 | 80.98 | +5.461 / +0.121 | One 33-bit add chain and reversible left shifter |
| 2 | Shift amount | KEPT | 687 | −3 | 740 | −1 | 68.74 | +4.119 / +0.170 | Direct ID/EX1 immediate bits 4:0 |
| 3 | Pipeline | KEPT | 684 | −3 | 738 | −2 | 76.72 | +4.854 / +0.172 | Drop redundant CALL/RET tags; flush controls and valid, ignore invalid payload |
| 4 | MEM/WB | REVERTED | 685 | +1 | 749 | +11 | 75.99 | +5.175 / +0.170 | Early mux met RAM→WB setup (+15.650 ns); worse overall fit despite smaller WB |
| 5 | RF one-hot reads | REVERTED | 706 | +22 | 741 | +3 | 76.37 | +4.491 / +0.166 | Decode and OR increased area |
| 6 | RF explicit `case` | REVERTED | 684 | 0 | 738 | 0 | 76.72 | +4.854 / +0.172 | No benefit over indexing |
| 7 | SP | KEPT | 678 | −6 | 733 | −5 | 81.11 | +5.152 / +0.163 | Single ±1 adder; pop uses next SP |
| 8 | ALU result selection | KEPT | 660 | −18 | 739 | +6 | 73.18 | +4.865 / +0.169 | Logic/pass results sum with zero; only sum or shift selected |
| 9 | Shifter | KEPT | 642 | −18 | 742 | +3 | 84.50 | +4.928 / +0.121 | Separate 16-bit step before shifting by 0–15 |
| 10 | One-hot PC mux | REVERTED | 644 | +2 | 748 | +6 | 83.01 | +5.051 / +0.167 | Smaller local mux, larger CPU |

Row 7 initially exposed a testbench race: `tb_ex2_units` drove push direction on the sampling edge. The bench now provides setup time and checks both the pre-edge address and committed SP. The full regression passed before fitting. The baseline RF's three extra FFs were fitter routing duplicates. Logical pipeline widths and fitted totals differ because Quartus merges, prunes and duplicates registers.

## Final fitter breakdown

`F26_Processor.fit.rpt` → Resource Utilization by Entity, exclusive **ALMs needed** and dedicated registers. Parent rows exclude children; fractional attributions are rounded. Flow Summary determines ranking.

| Entity | Static ALMs | Static FFs | Dynamic ALMs | Dynamic FFs |
|---|---:|---:|---:|---:|
| `register_file` | 163.8 | 257 | 167.1 | 259 |
| `alu` | 126.0 | 0 | 128.9 | 0 |
| `processor_top` glue | 64.5 | 0 | 66.9 | 0 |
| `id_ex1_reg` | 57.2 | 115 | 57.7 | 120 |
| `ex1_ex2_reg` | 38.0 | 115 | 38.1 | 113 |
| `memory_stage` | 29.7 | 32 | 27.3 | 32 |
| `hazard_detection_unit` | 25.1 | 10 | 24.9 | 10 |
| `mem_wb_reg` | 20.9 | 81 | 21.1 | 78 |
| `pc_mux` | 18.5 | 0 | 26.3 | 0 |
| `ccr` | 17.5 | 4 | 16.2 | 4 |
| `if_id_reg` | 13.2 | 42 | 12.8 | 36 |
| `stack_pointer` | 12.0 | 13 | 11.2 | 15 |
| `ex2_mem_reg` | 11.7 | 56 | 12.6 | 57 |
| `writeback_mux` | 10.3 | 1 | 9.9 | 1 |
| `control_unit` | 10.2 | 0 | 9.4 | 0 |
| `forwarding_unit` | 5.9 | 0 | 6.4 | 0 |
| `target_adder` | 5.2 | 0 | 6.0 | 0 |
| `pc_reg` | 4.3 | 16 | 4.3 | 15 |
| `branch_unit` | 3.7 | 0 | 6.3 | 0 |
| `de1soc_top` glue | 0.5 | 0 | 0.5 | 0 |
| `dynamic_predictor` | 0.0 | 0 | 2.5 | 2 |
| `m10k_wrapper` including RAM | 0.0 | 0 | 0.0 | 0 |

The single logical CPU port maps to a single-clock `altsyncram` in simple dual-port mode, 4096 × 32, initialized by `program.mif`. No RAM wrapper bypass logic or extra latency. Static prediction eliminates the predictor; dynamic uses two counter FFs.

## Verification and reproduction

Python 3.14.4 and ModelSim Intel FPGA 2020.1. From the repository root:

```sh
python3 scripts/test_assemble.py
python3 scripts/run_modelsim.py
```

Per candidate: **85/85** assembler checks; `vcom -93` compiled 54 VHDL files with **0 errors, 0 warnings**. Static then dynamic: each mode passed 18 unit, 3 boundary, 8 CPU and 4 valid board runs with zero errors/warnings, plus 15 negative probes with exactly the requested failure and zero warnings. **96/96** per candidate. ALU checks include all 32 shift distances in both directions with a conflicting B input.

Additional scratch comparison (`python3 -B /tmp/opencode/equiv.py`): compiled `1cb672b` and optimized RTL into separate libraries. Compared PC, SP, CCR, R0–R7 and OUT after each rising and falling edge. **41,600/41,600 identical samples**: per mode 600 per directed program × 8, plus 16,000 for a seeded mixed instruction stream (`0x7437720`, checked end sentinel). These are directed and differential simulation results, not exhaustive formal equivalence.

For each fit use a fresh temporary project containing the tracked `quartus/` inputs and sibling `board/` and `rtl/`. For dynamic only, append `set_parameter -name DYNAMIC_PREDICT true` to the scratch QSF. In that scratch `quartus/` directory run the discovered executables:

```sh
quartus_map F26_Processor -c F26_Processor
quartus_fit F26_Processor -c F26_Processor
quartus_sta F26_Processor -c F26_Processor
quartus_asm F26_Processor -c F26_Processor
quartus_sta -t ../audit.tcl
```

The run-local `audit.tcl` opens the fitted project, calls `create_timing_netlist -model slow`, `read_sdc`, `update_timing_netlist`, counts `get_register_info -is_latch` over `get_registers *`, and queries `get_timing_paths -setup -npaths 1` and `-hold` after updating each available operating condition. Both final builds: **0/0/0/0** stage exits and 0 audit exit. Each had eight Quartus warnings: processor count, simulation-only `e2_sum`, LogicLock availability and I/O assignments. All 67 pin locations and external I/O timing remain unspecified. Positive slack applies to analyzed paths. **Quartus Lite 16.1.0.196 remains unverified.**

## Changed files

- RTL: `rtl/decode/{control_unit,id_ex1_reg}.vhd`, `rtl/execute1/{alu,ex1_ex2_reg}.vhd`, `rtl/execute2/{ex2_mem_reg,stack_pointer}.vhd`, `rtl/top/processor_top.vhd`.
- Tests: `sim/tb/{tb_ex2_mem_wb,tb_ex2_units,tb_id_ex1_ex2}.vhd`, `sim/tb_agent1/{tb_control_unit,tb_id_ex1_reg}.vhd`, `sim/tb_agent3/{tb_alu,tb_ex1_ex2_reg,tb_ex2_edge_cases}.vhd`.
- Contracts: `AGENTS.md`, `agent_kit/project-config/DECISIONS.md`, `docs/plans/Master_Processor_Architecture.md`, `docs/units/{03_Decode_Stage_ID,06_Execute1_Stage_EX1,07_Execute2_Stage_EX2,10_Top_Level_Verification_and_Quartus}.md` and this report.
