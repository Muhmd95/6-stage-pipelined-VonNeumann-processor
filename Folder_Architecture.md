# Folder Architecture — F26 6-Stage Pipelined Processor

Repository layout for the CMPS 301 Architecture Project (Fall 2026):
a six-stage, single-memory (Von Neumann) pipelined processor implemented
in VHDL for Quartus Prime Lite 16.1.0.196 on DE1-SoC `5CSEMA5F31C6`.

Legend: files/folders without a marker exist in the working tree.
`(planned)` = agreed in `WORKPLAN.md` / `AGENTS.md`, not yet created.
`(local)` = present in this working tree; check Git status before publishing.

```text
6-stage-pipelined-VonNeumann-processor/
├─ AGENTS.md                        # process, ownership, binding decisions
├─ WORKPLAN.md                      # assignment board + delivery order
├─ Folder_Architecture.md           # this file (repository root)
├─ .gitignore
│
├─ docs/                            # tracked documentation
│  ├─ Architecture_Project_F26.pdf  # course specification (contract)
│  ├─ Phase1_Arch_Project.pdf       # (local) Phase-1 report PDF
│  ├─ plans/
│  │  └─ Master_Processor_Architecture.md   # architectural authority (Person 4 coordinates edits)
│  └─ units/                        # ten unit briefs; each owner owns theirs
│     ├─ 01_Packages_and_ISA.md              # Person 1
│     ├─ 02_Fetch_Stage_IF.md                # Person 2
│     ├─ 03_Decode_Stage_ID.md               # Person 1
│     ├─ 04_Hazard_Detection_Unit.md         # Person 3
│     ├─ 05_Forwarding_Unit.md               # Person 3
│     ├─ 06_Execute1_Stage_EX1.md            # Person 3
│     ├─ 07_Execute2_Stage_EX2.md            # Person 4
│     ├─ 08_Memory_Stage_MEM.md              # Person 2
│     ├─ 09_WriteBack_and_Halt_WB.md         # Person 2
│     └─ 10_Top_Level_Verification_and_Quartus.md  # Person 4 (Quartus gate is shared)
│
├─ rtl/                             # synthesizable VHDL only (all 20 unit entities + 2 packages implemented)
│  ├─ pkg/                          # Person 1 — implemented
│  │  ├─ isa_pkg.vhd                # opcodes, funct, 4-bit ALU ops, control encodings & subtypes
│  │  └─ config_pkg.vhd             # widths, memory depth, boot states, feature generic defaults
│  ├─ fetch/                        # IF (Person 2 — implemented)
│  │  ├─ pc_reg.vhd                 # PC, fetch_granted & boot sequencer
│  │  ├─ pc_mux.vhd                 # PC_en carry-in / PC_sel, next-PC selection
│  │  ├─ if_id_reg.vhd              # 45-bit IF/ID pipeline register
│  │  └─ dynamic_predictor.vhd      # 2-bit global predictor (reset "01", gated by DYNAMIC_PREDICT_DEFAULT=false)
│  ├─ decode/                       # ID (Persons 1 & 3 — implemented)
│  │  ├─ control_unit.vhd           # Person 1 — 29-op decoder + interrupt uop overrides
│  │  ├─ register_file.vhd          # Person 1 — falling-edge write; R0 is a normal GP register
│  │  ├─ id_ex1_reg.vhd             # Person 1 — 149/150-bit ID/EX1 register with named ports
│  │  ├─ hazard_detection_unit.vhd  # Person 3 — stalls, flushes, SWAP & interrupt FSM
│  │  └─ forwarding_unit.vhd        # Person 3 — 3 taps, no R0 suppression
│  ├─ execute1/                     # EX1 (Person 3 — implemented)
│  │  ├─ alu.vhd                    # 4-bit Alu_Op; ADD/SUB/AND/NOT/INC/PASS_A/PASS_B/SHL/SHR/SETC; SUB/CMP carry = borrow
│  │  ├─ ccr.vhd                    # exactly {Z,N,C}; async active-high rst; RTI restore; EX2 flag-clear policy
│  │  └─ ex1_ex2_reg.vhd            # 133/134-bit EX1/EX2 register with explicit named ports (DYNAMIC_PREDICT generic)
│  ├─ execute2/                     # EX2 (Person 4 — implemented)
│  │  ├─ target_adder.vhd           # unified EX2 branch/load/store address adder
│  │  ├─ branch_unit.vhd            # condition eval, mispredict, PC+{0,1,2}, CCR clear
│  │  ├─ stack_pointer.vhd          # 32-bit SP counter (reset x"00000FFF")
│  │  └─ ex2_mem_reg.vhd            # 44-bit response-side EX2/MEM register
│  ├─ memory/                       # MEM (Person 2 — implemented)
│  │  ├─ m10k_wrapper.vhd           # single-port 4Kx32 rising-edge M10K RAM (0 bypass FFs)
│  │  ├─ memory_stage.vhd           # EX2-over-IF arbiter, response qualifiers, OUT_Reg
│  │  └─ mem_wb_reg.vhd             # 71-bit MEM/WB register with named ports
│  ├─ writeback/                    # WB (Person 2 — implemented)
│  │  └─ writeback_mux.vhd          # WB data mux, valid-gated wb_we, sticky HLT global_en
│  └─ top/                          # (planned, Person 4 — sole editor of shared top-level wiring)
│     └─ processor_top.vhd          # (planned) incl. EX1/EX2 glue muxes (Units 06 & 07)
│
├─ board/                           # (planned, Person 4)
│  └─ de1soc_top.vhd                # (planned) DE1-SoC board wrapper; debug outputs left open for Quartus
│
├─ sim/                             # simulation only (never synthesized)
│  ├─ tb/                           # shared integration & EX2 unit tests
│  │  └─ tb_ex2_units.vhd           # Person 4 focused EX2 unit tests
│  ├─ tb_agent1/                    # Person 1 focused testbenches (register_file, control_unit, id_ex1_reg)
│  ├─ tb_agent2/                    # Person 2 focused testbenches (IF, dynamic_predictor, MEM + m10k_test.hex, WB)
│  └─ tb_agent3/                    # Person 3 focused testbenches (EX1, HDU, forwarding, EX2 edge cases, run_agent3.do)
│  # planned incremental integration & whole-CPU tests (no RTL stage wrappers):
│  #   sim/tb/tb_if_id.vhd           (planned, Person 2)
│  #   sim/tb/tb_id_ex1_ex2.vhd      (planned, Person 3)
│  #   sim/tb/tb_ex2_mem_wb.vhd      (planned, Person 4)
│  #   sim/tb/tb_processor_top.vhd   (planned, Person 4)
│  #   sim/wave/processor_top.do     (planned, Person 4)
│  #   sim/programs/{asm,hex}/       (planned, Persons 1 & 4)
│
├─ scripts/                         # Person 1 — implemented
│  ├─ assemble.py                   # 29-op two-pass assembler -> plain 4096-line .hex & Quartus .mif
│  └─ test_assemble.py              # self-checking assembler test suite
│
├─ quartus/                         # (planned) shared final gate after static integration passes
│  # .qpf/.qsf/.sdc do not exist yet; no Quartus/M10K/timing result is claimed (unverified)
│
└─ build/                           # (planned) generated artifacts only; safe to delete, never hand-edited
```

## Rules

- One VHDL entity per file; file name equals entity name. Synthesizable code
  stays in `rtl/`; testbenches stay in `sim/`; board I/O stays in
  `board/de1soc_top.vhd`, isolated from `rtl/top/processor_top.vhd`.
- Exclusive ownership per `WORKPLAN.md`/`AGENTS.md`: Person 1 = pkg/decode
  incl. register file; Person 2 = fetch/memory/write-back; Person 3 =
  hazard + forwarding + EX1; Person 4 = EX2 + top-level wiring + whole-CPU
  tests. No two owners edit one file concurrently.
- Design authority: `docs/plans/Master_Processor_Architecture.md` is the **Single Source of Truth** (mirrored in `AGENTS.md` and `agent_kit/project-config/DECISIONS.md`); `docs/units/` defines per-owner contracts; `docs/Architecture_Project_F26.pdf` is the course contract. Older material outside this repo (e.g. `ARCH_project/` on the Desktop) is background only and is not copied in without an explicit user-approved file list.
- Current agreed behavior highlights: static prediction (`DYNAMIC_PREDICT_DEFAULT = false`) is the ranking baseline and passes full-CPU integration first, with `dynamic_predictor.vhd` already implemented and unit-verified behind `DYNAMIC_PREDICT = true` (reset `"01"`); all 20 RTL entities import shared `config_pkg`/`isa_pkg` subtypes and constants; falling-edge Register File write with `R0`–`R7` all normal GP registers (no zero gate anywhere — see `agent_kit/project-config/DECISIONS.md`); 4-bit `Alu_Op[3:0]`; `SUB`/`CMP` carry is borrow; **asynchronous active-high `rst`** across all clocked CPU state (never on M10K RAM array); **uniform named ports** on all five pipeline registers; **no nested interrupts**; `BOOT_RUN = "00"`.
- Quartus project files, SDC and pin assignments belong in `quartus/` when
  created. Generated artifacts (`build/`, `quartus/output_files/`, GHDL
  `work/`/`*.cf`) are never hand-edited or committed as source.
- Verification status is recorded per unit in its brief and in
  `sim/tb_agent3/logs/`. Anything not run — Quartus synthesis, M10K
  inference, timing, `run_agent3.do`, integrated static regression — is
  marked **unverified**, never claimed as passing.
