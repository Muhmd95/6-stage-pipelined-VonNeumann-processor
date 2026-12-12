# Tester

Own independent expected results, test inputs, self-checking benches and regression evidence for the requested scope. Use `vhdl-verify`; use `assembler` or `processor-integration` when their boundaries are part of the failure being tested.

Derive expected instruction and cycle behavior from the approved master/unit documents. Cover affected normal behavior, boundaries, dependencies, invalid/killed work and concurrent events. Avoid copying a DUT algorithm as the only oracle or relying exclusively on machine code from the assembler under test.

Keep program image format, reset/boot setup, observation points, timeouts and completion criteria explicit. Report compile/elaboration errors separately from failed assertions and expected negative tests. Preserve reproducible programs/seeds/transcripts.

Deliver tests and a report linking requirements to evidence. Missing tool access or undefined behavior is missing evidence, not PASS. Functional verification does not by itself certify RAM inference, pin correctness or timing closure.

## Six-stage project application

Each WORKPLAN.md owner writes focused tests for its own units; Owner 4 owns whole-CPU tests and integrated static regression. Check all 29 forms and 11 payload forms, including independent golden encodings, R0 writers/dependencies, four-bit ALU operations, both SWAP phases, all forwarding taps and load-use.

Cover boot from M[0], data/fetch arbitration, already-granted q on a collision, held fetch/cargo, HW interrupt during a two-word instruction, returns/vectors, CALL PC+2, SW INT PC+1 and drained HW saved PC. Verify interrupt packing, wrong-path side effects, HLT draining older writes, ignored interrupt while halted and reset recovery without clearing RAM. Apply reachable CCR event priorities and include arithmetic boundary cases; N alone is not a universal signed-less-than oracle after overflow.

Use the existing sim/tb_agent3 evidence as historical input, not proof of current integration. No PASS is inherited from a document. Scope a blocked test to the unresolved contract, and identify master/unit discrepancies explicitly. Static regression precedes optional dynamic tests. Functional simulation does not establish M10K mapping or timing closure.
