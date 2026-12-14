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
├─ rtl/                             # synthesizable VHDL only
│  ├─ pkg/                          # (planned, Person 1)
│  │  ├─ isa_pkg.vhd                # (planned) opcodes, funct, ALU ops, encodings
│  │  └─ config_pkg.vhd             # (planned) widths, memory depth, feature generics
│  ├─ fetch/                        # IF (planned, Person 2)
│  │  ├─ pc_reg.vhd                 # (planned)
│  │  ├─ pc_mux.vhd                 # (planned) PC_en / PC_sel, next-PC selection
│  │  ├─ if_id_reg.vhd              # (planned)
│  │  └─ dynamic_predictor.vhd      # (planned, optional — only after static build passes)
│  ├─ decode/                       # ID
│  │  ├─ control_unit.vhd           # (planned, Person 1)
│  │  ├─ register_file.vhd          # (planned, Person 1) falling-edge write; R0 is a normal GP register
│  │  ├─ id_ex1_reg.vhd             # (planned, Person 1)
│  │  ├─ hazard_detection_unit.vhd  # Person 3 — implemented
│  │  └─ forwarding_unit.vhd        # Person 3 — implemented (3 taps, no R0 suppression)
│  ├─ execute1/                     # EX1 (Person 3 — implemented)
│  │  ├─ alu.vhd                    # 4-bit Alu_Op; ADD/SUB/AND/NOT/INC/PASS_A/PASS_B/SHL/SHR/SETC; SUB/CMP carry = borrow
│  │  ├─ ccr.vhd                    # exactly {Z,N,C}; async active-high rst; RTI restore; EX2 flag-clear policy
│  │  └─ ex1_ex2_reg.vhd            # 133-bit EX1/EX2 register with explicit named ports (DYNAMIC_PREDICT generic)
│  ├─ execute2/                     # EX2 (planned, Person 4)
│  │  ├─ target_adder.vhd           # (planned)
│  │  ├─ branch_unit.vhd            # (planned)
│  │  ├─ stack_pointer.vhd          # (planned)
│  │  └─ ex2_mem_reg.vhd            # (planned)
│  ├─ memory/                       # MEM (planned, Person 2)
│  │  ├─ m10k_wrapper.vhd           # (planned) single-port 4Kx32 M10K; data access wins over fetch
│  │  ├─ memory_stage.vhd           # (planned)
│  │  └─ mem_wb_reg.vhd             # (planned)
│  ├─ writeback/                    # WB (planned, Person 2)
│  │  └─ writeback_mux.vhd          # (planned) incl. WB halt (HLT) control
│  └─ top/                          # (planned, Person 4 — sole editor of shared top-level wiring)
│     └─ processor_top.vhd          # (planned) incl. EX1 glue muxes (Unit 06 section 4)
│
├─ board/                           # (planned, Person 4)
│  └─ de1soc_top.vhd                # (planned) DE1-SoC board wrapper; debug outputs left open for Quartus
│
├─ sim/                             # simulation only (never synthesized)
│  └─ tb_agent3/                    # Person 3 focused testbenches — implemented/run with GHDL
│     ├─ tb_pkg.vhd
│     ├─ tb_alu.vhd                 # 104 checks
│     ├─ tb_ccr.vhd                 # 37 checks
│     ├─ tb_forwarding_unit.vhd     # 17 checks
│     ├─ tb_ex1_ex2_reg.vhd         # 141 checks
│     ├─ tb_hazard_detection_unit.vhd  # 78 checks
│     ├─ run_agent3.do              # ModelSim script (not yet executed — no ModelSim on this machine)
│     └─ logs/
│        └─ agent3_ghdl_2026-12-12.log   # GHDL transcript incl. mutation checks (377 checks total)
│  # planned incremental integration & whole-CPU tests (no RTL stage wrappers):
│  #   sim/tb/tb_if_id.vhd           (planned, Person 2)
│  #   sim/tb/tb_id_ex1_ex2.vhd      (planned, Person 3)
│  #   sim/tb/tb_ex2_mem_wb.vhd      (planned, Person 4)
│  #   sim/tb/tb_processor_top.vhd   (planned, Person 4)
│  #   sim/wave/processor_top.do     (planned, Person 4)
│  #   sim/programs/{asm,hex}/       (planned, Persons 1 & 4)
│
├─ scripts/                         # (planned)
│  └─ assemble.py                   # (planned, Person 1) assembler -> memory image consumed by Person 4 tests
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
- Current agreed behavior highlights: static prediction first (dynamic is deferred/optional); falling-edge Register File write with `R0`–`R7` all normal GP registers (no zero gate anywhere — see `agent_kit/project-config/DECISIONS.md`); 4-bit `Alu_Op[3:0]`; `SUB`/`CMP` carry is borrow; **asynchronous active-high `rst`** across all clocked CPU state (never on M10K RAM array); **uniform named ports** on all five pipeline registers; **no nested interrupts**; `BOOT_RUN = "00"`.
- Quartus project files, SDC and pin assignments belong in `quartus/` when
  created. Generated artifacts (`build/`, `quartus/output_files/`, GHDL
  `work/`/`*.cf`) are never hand-edited or committed as source.
- Verification status is recorded per unit in its brief and in
  `sim/tb_agent3/logs/`. Anything not run — Quartus synthesis, M10K
  inference, timing, `run_agent3.do`, integrated static regression — is
  marked **unverified**, never claimed as passing.
