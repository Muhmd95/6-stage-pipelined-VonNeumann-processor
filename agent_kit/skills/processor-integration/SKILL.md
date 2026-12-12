---
name: processor-integration
description: Compose contracted processor units and stages, verify interface and build consistency, and bring up the integrated system through controlled simulation milestones.
---

# Processor integration

Read the [profile](../../project-config/PROJECT_CONFIG.md), approved master, affected unit contracts and existing build/source manifests. Use actual available units; do not assume the folder map proves they exist. Unit implementation changes use `vhdl-rtl`; undefined technical interfaces use `processor-contracts`.

## Audit the boundaries

Match producer/consumer port types, widths, meaning, reset polarity, clock/edge, validity, latency and hold/flush protocol. Same-width buses can still disagree on ID versus value, signedness, byte/word address, control encoding or instruction lifetime. Follow each instruction/result/control association through stalls and redirects.

Establish one owner for architectural state, shared resources and global/local control. Check memory arbitration and request/response latency, operand/metadata survival, interrupt/return sequencing and cancellation at affected boundaries according to the current design. Do not duplicate a memory or controller to work around inconsistent contracts.

Distinguish normal combinational paths from combinational control loops. Never tie an unimplemented handshake/valid input to a convenient constant without documenting a restricted prototype and proving it cannot conceal a required behavior. Preserve unknown/invalid checks at meaningful interfaces.

## Connect and bring up

Use named association and the agreed hierarchy/naming. Update source/package dependency order, top selection, variant/generic configuration, simulation loader paths, waveform references and board boundary as affected. Physical pins and board reset/clock conditioning must match a board contract, not a filename.

Choose incremental milestones suitable for the actual design: reset/boot and response ownership, basic instruction retirement, affected resource paths, hazards/redirects, then multi-step/exception behavior. Use independent observable outcomes rather than a plausible waveform alone. Add targeted cross-boundary tests at the earliest milestone that exercises the change, then run affected regression.

Use the [integration review checklist](references/integration-checklist.md) for system hookup or broad interface changes. Narrow integrations need only the applicable checks.

Deliver updated integration/build wiring plus a report of included/excluded units, active configuration, completed milestones, tests and remaining gaps. Full compilation does not imply functional correctness, and simulation does not establish physical timing closure.

## Project application

Owner 4 owns processor_top/glue and whole-CPU tests. Verify forwarded R1/R2, post-mux WB tap, E/E+1 response association and HW-drain cargo across owners. Static integration precedes optional dynamic prediction.
