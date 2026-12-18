# Cyclone V optimization report

## 2026-12-18 — EX1 follow-up

**Retained all three changes: 542 → 488 static ALMs (−54, −10.0%) and 72.74 → 77.74 MHz slow-85°C Fmax (+6.9%).** Fitted registers increased from 515 to 528 (+13, +2.5%). Both versions synthesized to 486 registers before fitting. The ALU remains combinational. The fastest variant, AB, reached 81.74 MHz but needed 18 more ALMs and 12 more fitted registers than ABC. The course ranks static ALMs first.

Dynamic mode improved in the same way: 562 → 502 ALMs (−60, −10.7%), 526 → 531 fitted registers (+5, +1.0%) and 75.34 → 81.97 MHz slow-85°C Fmax (+8.8%). Its worst analyzed setup/hold slack is +5.481 / +0.158 ns at 50 MHz, with 2 DSPs, 16 M10Ks, 131,072 block bits, zero latches and a generated `.sof`.

Baseline `19dadea` is the register-file and shifter build below. The previous scratch projects match the tracked RTL, board, constraints and program image; the saved QSFs also contain Quartus version metadata and, for dynamic, the predictor override. All comparisons use Quartus Prime Lite 20.1.1 Build 720, `de1soc_top`, Cyclone V `5CSEMA5F31C6`, default settings, seed 1 and a 20 ns clock.

### Experiments

- **A — Shift windows.** Multiply both 16-bit halves of A by the same power of two and combine the products. For a distance `16h + k`, with `h` either 0 or 1 and `k` in 0–15, SHL uses `A × 2^k` shifted left another `16h` positions. SHR takes 32 bits starting at position `15 + 16h` in `A × 2^(15−k)`, zero-filling above the product. This removes bit reversal. SHL carry is the bit just above the result.
- **B — Zero detection.** Check the contributing product bits independently of the final result selector. Exclude carry and discarded bits. For non-shifts, test the low 32 bits of the adder.
- **C — Operand predecode.** Decode once into shared operand enables, inversion, AND and carry-in controls before the single arithmetic chain.

Fmax columns show both slow corners at 1100 mV. Setup and hold columns are worst analyzed slack across all four corners at 50 MHz.

| Build | ALMs | Registers | Fmax 85°C (MHz) | Fmax 0°C (MHz) | Setup / hold (ns) |
|---|---:|---:|---:|---:|---:|
| Static baseline | 542 | 515 | 72.74 | 72.56 | +5.179 / +0.157 |
| Static A | 518 | 526 | 76.06 | 76.13 | +5.513 / +0.117 |
| Static B | 515 | 528 | 75.09 | 74.31 | +5.418 / +0.157 |
| Static C | 531 | 526 | 75.96 | 75.67 | +5.259 / +0.116 |
| Static AB | 506 | 540 | 81.74 | 82.64 | +5.623 / +0.156 |
| Static AC | 504 | 517 | 74.06 | 74.65 | +4.350 / +0.157 |
| Static BC | 506 | 528 | 70.57 | 70.90 | +5.024 / +0.157 |
| **Static ABC** | **488** | **528** | **77.74** | **78.47** | **+5.711 / +0.127** |
| Dynamic baseline | 562 | 526 | 75.34 | 75.84 | +5.591 / +0.157 |
| **Dynamic ABC** | **502** | **531** | **81.97** | **81.83** | **+5.481 / +0.158** |

Static ABC's worst setup path goes from MEM/WB valid to the RF memory write port. Across corners, `get_timing_paths -setup -to` reported worst slack of +7.849 ns into `EX1/EX2.alu_out_q` and +7.137 ns into `CCR.z_q`, up from +7.086 and +6.219 ns. Quartus attributed 60.4 ALMs to the ALU and 22.3 to the CCR (previously 107.2 and 28.6). Packing and logic attribution also changed outside those blocks, so the table uses whole-CPU Flow Summary counts.

### Cycle comparison

ModelSim 2020.1 ran each candidate alongside `19dadea` in separate VHDL-93 libraries. Each passed **9,344** focused ALU checks, including dense operands, walking bits, both directions at every distance and all reserved opcodes. The scratch comparison (`python3 -B /tmp/opencode/ex1perf.py` with candidate project names) checked PC, SP, CCR, R0–R7 and OUT after both clock edges. All **32,800 edge samples per candidate** matched: 200 per directed program and 16,000 for the mixed stream in each mode. ModelSim reported a capacity warning per multi-CPU run.

| First expected OUT after reset release | Static, all versions | Dynamic, all versions |
|---|---:|---:|
| `02_two_op_and_imm.asm` → 7 | 29 cycles | 29 cycles |
| `07_dynamic_predictor.asm` → 1 | 32 cycles | 30 cycles |
| Seed `0x261218`, 1,450 mixed operation selections with interrupts and two resets → `1234ABCD` | 3,553 cycles | 3,553 cycles |

Count starts at the first rising edge after initial reset release. The mixed stream includes both later resets in its elapsed count. These are cycles to an output marker, not cycles to HLT. At a fixed 50 MHz, the same number of cycles takes the same time; Fmax measures clock headroom.

### Checks and limits

- `python3 -B scripts/test_assemble.py`: **85/85**. Each of the seven RTL variants passed `python3 -B scripts/run_modelsim.py`: **96/96**, static first, including the expected negative diagnostics. The final combined run used the expanded `sim/tb_agent3/tb_alu.vhd` suite.
- The final ABC project for each mode contains RTL byte-identical to the committed `rtl/` and `board/` files. Instead of six full fits per mode, the seven-variant comparison only ran the full fit for static builds; the committed ABC RTL was then fitted in both modes.
- Additional static functional netlist test (`python3 -B /tmp/opencode/ex1gate.py`): `quartus_map`, `quartus_eda --simulation --tool=modelsim --format=verilog --functional=on`, ModelSim with Cyclone V libraries. Checked both shifts at all distances plus branches on carry, zero and sign, including preserved carry after SHR. **74 expected OUT transitions twice** across reset, zero errors and 12 `vsim-3015` generated DSP model port-width warnings.
- For fresh fits use [Verification and reproduction](#verification-and-reproduction) below. The scratch scripts supplement the repository tests; they are local to the experiment. Quartus warnings concerned automatic CPU count, simulation-only `e2_sum`, LogicLock availability and missing I/O assignments. All 67 pin locations and external I/O delays remain unspecified. Slack covers analyzed paths only; physical operation and course-required Quartus Lite 16.1.0.196 remain unverified.

## 2026-12-18 — Register file and shifter

**Static: 642 → 542 ALMs (−100, −15.6%) and 742 → 515 registers (−227, −30.6%).** Both changes improved the fit independently and together. The tradeoff is two DSP blocks, four MLABs and a lower slow-85°C Fmax (84.50 → 72.74 MHz). Both slow corners remain above the 50 MHz target.

Baseline `2eba0d5` has the same tree as `origin/master` `7a32c08`. Measured in fresh projects with Quartus Prime Lite 20.1.1 Build 720, `de1soc_top`, `5CSEMA5F31C6`, default compiler settings, 20 ns `clk`, tracked `program.mif`. Each single-change row starts from the same baseline. Fmax uses Slow 1100 mV 85°C; setup/hold are the worst analyzed slacks across four corners.

| Build | ALMs | Registers | DSPs | MLAB bits | Fmax (MHz) | Setup / hold (ns) |
|---|---:|---:|---:|---:|---:|---:|
| Fresh static baseline | 642 | 742 | 0 | 0 | 84.50 | +4.928 / +0.121 |
| Static, shifter only | 619 | 733 | 2 | 0 | 75.31 | +4.537 / +0.119 |
| Static, register file only | 557 | 524 | 0 | 512 | 80.00 | +5.378 / +0.158 |
| **Static, both** | **542** | **515** | **2** | **512** | **72.74** | **+5.179 / +0.157** |
| Dynamic, both | 562 | 526 | 2 | 512 | 75.34 | +5.591 / +0.157 |

The static fitter attributes 59.9 ALMs (including 40 memory ALMs) and 45 registers to the RF and 107.2 ALMs to the ALU. The worst setup path runs from the falling-edge RF bypass address to the rising-edge ID/EX1 operand register. The other slow corner (0°C) reported 72.56 MHz.

All five builds passed Map/Fit/STA/Assembler, produced a 6,690,354-byte `.sof` and had zero latches in the timing netlist. The shared 4096 × 32 program/data RAM still occupies 16 M10Ks (131,072 block memory bits). The optimized RF uses four MLABs, two per read port, accounted for in ALMs. The dynamic fit includes the predictor's two counter registers. Warnings concerned automatic CPU count, simulation-only `e2_sum`, LogicLock availability and incomplete I/O assignments. All 67 pins lack physical locations and external timing is unspecified. Slack covers analyzed paths only. Physical operation and the course-required Quartus Lite 16.1.0.196 build remain unverified.

### Implementation and checks

- `rtl/execute1/alu.vhd`: after the existing 16-bit step, use two parallel multipliers with the same one-hot factor. The low 16 bits and high 17 bits shift into disjoint positions. The extra upper bit carries the bit shifted out by SHL. Neither product is registered.
- `rtl/decode/register_file.vhd`: two MLAB copies provide independent asynchronous reads. Eight asynchronously cleared valid bits mask stale words. Both ports bypass the most recent committed falling-edge write, so a same-address collision never relies on the memory's mixed-port read-during-write value. Debug outputs mirror commits and reset; the board prunes them. Early probes with direct debug taps inferred dual-clock RAM with undefined collision behavior; another inferred 520 RF registers. Both were rejected before fit completion.
- `python3 -B scripts/test_assemble.py`: **85/85**. `python3 -B scripts/run_modelsim.py` (ModelSim Intel FPGA Starter 2020.1, VHDL-93): **96/96** on the baseline, each isolated retained candidate and the combined RTL. Each mode ran 18 unit, 3 boundary, 8 CPU and 19 board cases, including 15 matching negative diagnostics. The final combined run passed **8,556 ALU checks** and **104 RF checks** per mode. Shift tests cover every bit and distance in both directions. RF tests read actual ports independently of debug, check disabled writes, displace the bypass, reset between edges and refill a single word.
- Additional scratch comparison (`python3 -B /tmp/opencode/f26equiv.py`, seed `0x261218`): baseline and combined RTL in separate libraries, 1,450 random operation selections with reset pulses, interrupts and varying IN. **32,000 matched edge samples** across both modes for R0–R7, PC, SP, CCR and OUT, plus the expected completion marker and restored SP. One simulator capacity warning per run.
- Additional static functional netlist check (`python3 -B /tmp/opencode/f26gate.py`): scratch program, `quartus_map`, `quartus_eda --simulation --tool=modelsim --format=verilog --functional=on`, ModelSim with Cyclone V libraries. **67 expected OUT transitions twice** across reset, exercising register reads and every shift distance. Zero errors; 14 `vsim-3015` port-width warnings in generated DSP model connections (12 on constant inputs, two inside protected models). This checks synthesis behavior, not physical timing.

The scratch checks supplement the tracked regressions. Use the Quartus commands and timing audit under [Verification and reproduction](#verification-and-reproduction) below. No project setting changes are required. The local `quartus/` directory can contain older generated reports; rebuild from source for submission.

## 2026-12-16 — First optimization pass

**Static: 729 → 642 ALMs (−87, −11.9%)**, with eight more fitted registers. Six of ten experiments improved the static ranking. Best measured result on `optimization` from `1cb672b` (includes `7437720`), `de1soc_top`, Cyclone V `5CSEMA5F31C6`, Quartus Prime Lite 20.1.1 Build 720. Defaults: Balanced, Auto Fit, seed 1, 20 ns clock. No repository Quartus settings changed.

### Results

Deltas compare each build with the supplied static baseline. Fmax is Slow 1100 mV 85°C in MHz; setup and hold are worst analyzed slacks across four corners in ns.

| Build | ALMs | Δ | Registers | Δ | M10K bits | Latches | Fmax | Setup | Hold | `.sof` |
|---|---:|---:|---:|---:|---:|---:|---:|---:|---:|:---:|
| Baseline static | 729 | — | 734 | — | 131,072 | 0 | 84.24 | +4.981 | +0.128 | Yes |
| **Final static** | **642** | **−87** | **742** | **+8** | **131,072** | **0** | **84.50** | **+4.928** | **+0.121** | **Yes** |
| Final dynamic | 658 | −71 | 742 | +8 | 131,072 | 0 | 85.13 | +4.885 | +0.167 | Yes |

### Experiment log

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

### First-pass fitter breakdown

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

### First-pass changed files

- RTL: `rtl/decode/{control_unit,id_ex1_reg}.vhd`, `rtl/execute1/{alu,ex1_ex2_reg}.vhd`, `rtl/execute2/{ex2_mem_reg,stack_pointer}.vhd`, `rtl/top/processor_top.vhd`.
- Tests: `sim/tb/{tb_ex2_mem_wb,tb_ex2_units,tb_id_ex1_ex2}.vhd`, `sim/tb_agent1/{tb_control_unit,tb_id_ex1_reg}.vhd`, `sim/tb_agent3/{tb_alu,tb_ex1_ex2_reg,tb_ex2_edge_cases}.vhd`.
- Contracts: `AGENTS.md`, `agent_kit/project-config/DECISIONS.md`, `docs/plans/Master_Processor_Architecture.md`, `docs/units/{03_Decode_Stage_ID,06_Execute1_Stage_EX1,07_Execute2_Stage_EX2,10_Top_Level_Verification_and_Quartus}.md` and this report.
