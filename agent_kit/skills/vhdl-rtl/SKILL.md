---
name: vhdl-rtl
description: Implement or review synthesizable VHDL for a contracted unit using the active project's language, reset, naming and build policies.
---

# VHDL RTL implementation and review

Read the active [project profile](../../project-config/PROJECT_CONFIG.md), naming policy and affected approved unit contract. Use configured language/reset/library rules; do not assume a particular processor width, instruction set, pipeline, device or memory organization. System composition belongs to `processor-integration`.

## Implement the contract

Map ports and shared types/encodings before editing. Separate encoded fields from numeric interpretation; use explicit signedness/conversions and extend operands before arithmetic when carry/overflow must be retained. Preserve width/range rules at boundaries and do not convert unchecked wide addresses to host integers.

Combinational outputs need complete assignment coverage and the sensitivity behavior required by the selected language. Defaults plus conditional overrides are valid; an `else` is not compulsory on every nested branch. Registered holds are intentional storage, not inferred combinational latches. Signal updates and variable updates have different simulation semantics; document intentional old-state use.

Give each state object one intended owner. Preserve accepted reset, enable and kill priorities; invalid payload may remain unspecified only when its validity suppresses all effects. Do not apply a CPU reset template to a RAM array if the configured inference/initialization contract forbids it. Avoid adding latency through convenience registers.

For handshakes or multi-step instructions, check actual issue/commit qualification, captured operand lifetime and pending response ownership. Held work must not repeat an irreversible effect; killed work must not produce one. Use contract-specific phase behavior, not a hardcoded rule in this skill.

Use existing project packages and named associations. Add only justified reusable parameters; parameterization must not quietly change fixed ISA semantics. Vendor IP requires compatible configuration, simulation support and documented portability impact.

## Verification and handoff

Compile in dependency order under the configured profile and run affected self-checking tests. Compile/elaboration, simulation and synthesis are separate evidence. Treat an executable startup/license/environment failure as such, not an HDL bug. Review inferred storage and RAM behavior when the change can affect them.

Deliver code with updated consumers/tests for interface changes, commands/configuration, observed results and unresolved contract questions. Use `vhdl-verify` or `quartus-build` for substantial testing/build work; do not invent PASS results or silently modify architecture to pass compilation.

## Project application

Use VHDL-93, active-high reset, rising-edge ordinary state/RAM and falling-edge RF. Follow adopted four-bit ALU, normal R0 and master SWAP order. Reset assertion timing and packed/shared-type changes require the affected reviewed contract.
