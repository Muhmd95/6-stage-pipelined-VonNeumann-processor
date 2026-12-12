---
name: processor-contracts
description: Derive or reconcile processor unit interfaces, control behavior and cycle-level contracts from approved architecture requirements before implementation or interface changes.
---

# Processor contracts

Use for technical contract creation and architectural reconciliation. Document propagation uses `architecture-docs`; implementing RTL is separate. Read the active [project profile](../../project-config/PROJECT_CONFIG.md) and its document bindings. Use the approved master and affected producer/consumer documents, not a fixed design assumed by this skill.

## Derive the contract

Identify the unit's externally observable responsibility and its state owner. Trace every input/output to a producer/consumer, with direction, type, width, interpretation, encoding and units. Distinguish architectural values, physical addresses and IDs; do not infer truncation or signedness from matching bus widths.

Define when inputs are sampled and outputs become available, validity, backpressure, acceptance/issue/commit conditions, reset state and local hold/bubble/flush behavior. A request and its response may occur on different edges and belong to different in-flight instructions. State how identity and data survive that interval and how kills affect them.

Where interactions are ambiguous, write an edge-by-edge trace covering ordinary progress plus the relevant stall/redirect/reset collision. Use pre-edge state and post-edge updates explicitly. Derive hazard penalties from the trace; do not assume a stage count proves a cycle penalty. Define priority only for reachable valid events, including how older operations finish while younger work is held or killed.

For a new unit document, adapt the [unit contract template](references/unit-contract-template.md). Omit inapplicable sections rather than manufacturing signals. For a narrow clarification, change only affected clauses and dependencies.

## Decisions and completion

Separate specified facts, derivable consequences, implementation options and missing decisions. Identify conflicting clauses with source revisions; do not silently choose an ISA encoding, flag convention or memory policy. Missing architecture blocks only dependent design work, not unrelated preparation.

Deliver a traceable contract, event/timing tables, affected interfaces and verification obligations. A technically plausible contract still needs implementation/simulation/synthesis evidence; do not label those proofs complete here.

## Project application

Use the bound master/units and WORKPLAN ownership. Reconcile DECISIONS.md cargo/HW-drain and pc_en differences before freezing those interfaces. Adopted R0, four-bit ALU and SWAP order are not open historical choices.
