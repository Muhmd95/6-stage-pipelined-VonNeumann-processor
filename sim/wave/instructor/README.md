# Instructor program demonstrations

The five `.asm` files in `sim/programs/asm/instructor/` are the supplied
`TestCases.rar` programs, unchanged. All their literals are hexadecimal.
`scripts/run_instructor_tests.py` assembles each one into a 4096-word `.hex`
for ModelSim and a `.mif` for Quartus, compiles the current master RTL as
VHDL-93, and runs a self-checking `.do` file for each program. Generated
images, macros and logs are retained in `build/instructor/`.

From the repository root, run:

```powershell
python scripts/run_instructor_tests.py
python scripts/run_instructor_tests.py --case BranchPrediction --dynamic
python scripts/run_instructor_tests.py --case Memory --gui
```

The GUI form opens the Wave window and ModelSim Memory List. The RAM array is
`/processor_top/memory_inst/ram_inst/ram`; double-click it in Memory List to
show its words. Important Memory case addresses are `650`, `651`, `7F5`,
`FFE`, and `FFF` (hex). The waveform includes clock, reset, interrupt, PC,
SP, CCR, all eight registers, IN and OUT. Each case checks for HLT within
1000 cycles and compares final registers, SP, CCR, OUT transitions, and
selected RAM words. Edit the copied `.asm` and expected values in its `.do`
file to demonstrate a changed testcase, then rerun the command above; the
image is reassembled every time. IN stimulus is selected from the instruction
PC at EX1, so it remains correct if stalls change cycle timing.

| Case | IN values in instruction order (hex) | Checked OUT transitions (hex) |
| --- | --- | --- |
| OneOperand | `E`, `10` | `F`, `FFFFFFEA` |
| TwoOperand | `6`, `20` | `001E0000` |
| Memory | `10FE19`, `21FFFF`, `E5F320`, `600` | none |
| Branch | `30`, `50`, `100`, `300`, `FFFF`, `FFFF`, `400` | `FFFF`, `80` |
| BranchPrediction | none | ten loop values `4` through `800`, then nine values `6` through `301` |

For the hardware compilation demonstration, use the existing
`quartus/F26_Processor.qpf` in Quartus Prime Lite 20.1.1 or run from the
`quartus/` directory:

```powershell
& 'C:\intelFPGA_lite\20.1\quartus\bin64\quartus_sh.exe' --flow compile F26_Processor
```

This compiles the board's default `quartus/program.mif`. The instructor
program `.mif` files in `build/instructor/` are available if a particular
program must be selected for a later FPGA image; selecting one requires a
separate reviewed initialization setting. A Quartus compile checks hardware
fit and timing; the ModelSim runs check these program results.
