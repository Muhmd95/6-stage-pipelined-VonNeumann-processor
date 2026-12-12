---
name: vhdl-verify
description: Design and run independent self-checking VHDL unit, integration and adversarial regressions with reproducible inputs and trustworthy completion or failure evidence.
---

# VHDL verification

Read the [project profile](../../project-config/PROJECT_CONFIG.md), approved requirements and affected unit contracts. Use their language, reset, timing and image conventions; do not assume particular instructions, widths, stage counts or phase rules.

## Build an independent oracle

Map each requested requirement to stimulus, observable expected result and checker. Choose unit, instruction/program and cross-boundary tests according to the defect risk. Distinguish architectural end state from cycle-specific obligations such as accepted requests, suppressed writes or bounded stalls.

Compute expected behavior independently of the DUT logic. Add known hand-encoded programs when assembler/decoder consistency is under test. For arithmetic/flags, explicitly derive width, signedness, carry/borrow and preserved-bit rules from the contract. Random tests supplement directed boundary/event cases; retain seeds and shrink failures to a reproducible sequence when practical.

Test relevant interactions: adjacent/overlapping producers, both operand paths, unavailable data, local holds, shared-resource collisions, reset/redirect during pending work and multi-step value survival. Expected behavior comes from current documents. Unspecified cases expose missing requirements, not automatic DUT failures.

## Make the harness trustworthy

Use explicit setup, initialized driven inputs, reset/release protocol, safe stimulus timing, observation after relevant delta-cycle updates, bounded timeout and a real completion condition. Check data only when the contract makes it valid. Do not require arbitrary values on invalid payloads or unused memory.

Propagate compile/elaboration/assertion/timeout failures to the test result; final PASS requires all checks completed without errors. Avoid unconditional PASS after a continuing assertion. Expected negative tests must check the intended diagnostic rather than accepting any crash or nonzero exit. Avoid integer formatting that overflows on a legal wide vector.

Use configured executables and existing shared scripts when available; isolate generated libraries/logs by run or configuration. Keep clean demonstration waves separate from detailed debug waves. Record source/build identity, document revision, input/seed, command/tool version and evidence path.

Deliver tests and a requirement-to-evidence report with PASS/FAIL/INCOMPLETE status. Distinguish confirmed bugs, hypotheses, missing contracts and environmental failures. Use synthesis/fit/timing evidence separately when physical implementation is part of acceptance.

## Project application

Cover 29 forms, 11 payload forms, normal R0, master SWAP order, RF falling-edge visibility, E/E+1 memory, cargo/HW drain and HLT/reset. Do not inherit historical PASS results. Each owner tests locally; Owner 4 owns whole-CPU regression.
