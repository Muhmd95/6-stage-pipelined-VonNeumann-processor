# Project naming profile

These are the agreed naming choices for this project, separate from generic skills. Architectural sizes and bit encodings belong to the final master/unit documents.

| Object | Convention | Example |
|---|---|---|
| File/entity | Matching lower snake case | `register_file.vhd`, `register_file` |
| RTL architecture | `rtl` | `architecture rtl of register_file is` |
| Testbench/file | `tb_` + DUT | `tb_alu.vhd`, `tb_alu` |
| TB architecture | `sim` | `architecture sim of tb_alu is` |
| Signal/port | Descriptive lower snake case | `register_write_data` |
| Constant/generic | Upper snake case | `DATA_WIDTH` |
| Type/subtype | `_type` | `reg_id_type` |
| Process variable | `_v` | `extended_sum_v` |
| Instance | `_inst` | `alu_inst` |
| Process label | `_proc` | `decode_proc` |
| Generate label | `_gen` | `register_reset_gen` |
| Next-state value | `_next` | `pc_next`, `swap_state_next` |

No mandatory port-direction suffix or q/d prefix. Keep `clk`, active-high `rst`, `pc`, `sp`, `ccr`. Use `rsrc1`, `rsrc2`, `rdst` for decoded register IDs; distinguish raw `register_read_data1`/`register_read_data2` from selected `operand_a`/`operand_b`. Widths come from contracts.

Use stage prefixes only where context is needed. This project's vocabulary is `if_`, `id_`, `ex1_`, `ex2_`, `mem_`, `wb_`; boundary storage is `if_id_reg`, `id_ex1_reg`, `ex1_ex2_reg`, `ex2_mem_reg`, `mem_wb_reg`. These names do not themselves specify timing or instantiate hardware.

Suffixes express meaning: `_en` enables, `_select` chooses a mux source, `_valid` qualifies associated information, `_request` asks, `_grant` accepts, `_pending` waits, `_issue` qualifies an issue edge, `_hold` retains, `_bubble` inserts invalid work, `_flush` kills work. Do not use those interchangeably.

Retain established interface names when required by current contracts, including `swap_fwd_inhibit`. Its phase behavior is defined by the contract, not by naming rules. Active-low new signals may use `_n`; `rst` is active-high in the adopted master/unit contracts.

Maintain old schematic-to-RTL aliases in the relevant unit contract. Do not rename a two-bit control to look like a one-bit enable or rename raw RAM output to imply response validity. Carry owner/lifetime context for saved versus current values. Avoid opaque names such as `data1`, `sel3` or `flag2`.
