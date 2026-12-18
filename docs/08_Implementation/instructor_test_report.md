# Instructor TestCases on master — 2026-12-18

Source: `TestCases.rar` supplied by the user. The five assembly files are
preserved under `sim/programs/asm/instructor/`. Tested on local `master`
at `263c8a8` with the new test harness files in this worktree. All source
numbers were interpreted as hexadecimal by `scripts/assemble.py`.

## ModelSim 2020.1, VHDL-93

Command: `python scripts/run_instructor_tests.py` from the repository root.
The script compiled the Quartus-listed RTL and board wrapper with `vcom -93`:
zero errors and zero warnings. It assembled a 4096-word HEX and MIF for each
case, then ran its self-checking ModelSim `.do` file. Each test required HLT,
checked final R0–R7, SP and CCR, and checked OUT transitions. The Memory test
also checked RAM at `650`, `651`, `7F5`, `FFE`, and `FFF` (hex). Detailed logs
and images are in ignored `build/instructor/`.

| Testcase | Result | Cycles until HLT | OUT transitions (hex) |
| --- | --- | ---: | --- |
| OneOperand | PASS, 0 errors/warnings | 21 | `F`, `FFFFFFEA` |
| TwoOperand | PASS, 0 errors/warnings | 34 | `001E0000` |
| Memory | PASS, 0 errors/warnings | 42 | none |
| Branch | PASS, 0 errors/warnings | 75 | `FFFF`, `80` |
| BranchPrediction, static | PASS, 0 errors/warnings | 203 | `4,8,10,20,40,80,100,200,400,800,6,C,18,30,60,C0,180,300,301` |
| BranchPrediction, dynamic | PASS, 0 errors/warnings | 169 | same sequence |

Dynamic command: `python scripts/run_instructor_tests.py --case BranchPrediction
--dynamic`. This is a separate additional run. No processor RTL, Master
architecture, unit contract or ISA edit was needed for these testcases.

The `.do` scripts populate the waveform with clk, rst, hwint_in, PC, SP,
CCR, R0–R7, IN and OUT. They issue `view memory list` and `add mem` for
`/processor_top/memory_inst/ram_inst/ram`. The RAM array was addressable
through ModelSim `examine`, and the Memory testcase's five expected words
passed. In command-line batch mode, ModelSim reports that graphical memory
display is unavailable; the GUI Memory List must be shown in the discussion.

## Quartus Prime Lite 20.1.1 Build 720

Command: `quartus_sh --flow compile F26_Processor` in `quartus/`, device
`5CSEMA5F31C6`, top `de1soc_top`. **Full Compilation successful: 0 errors,
8 warnings.** Fitter: 642 ALMs, 742 registers, 131,072 block memory bits
(16 RAM blocks). The `.sof` was generated at `quartus/F26_Processor.sof`.
Worst-case slow 85°C setup slack is **+4.928 ns** for the 50 MHz clock.

The current board wrapper has incomplete pin assignments: Quartus reports
67 of 67 pins without exact locations. The timing analyzer also reports
setup/hold paths that are not fully constrained. Thus this run verifies
compilation, fitting, RAM inference and the reported clock timing, but it
does not verify physical board pinout or programming behavior. Course
Quartus 16.1 compatibility remains untested with this 20.1.1 run.
