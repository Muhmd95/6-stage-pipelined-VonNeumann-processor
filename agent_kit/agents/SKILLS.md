# Responsibilities and skill routing

| Role | Primary responsibility | Skills to use when relevant |
|---|---|---|
| Architect | Derive technical contracts; assess architecture consistency | `processor-contracts`, `architecture-docs` |
| Implementer | Implement requested RTL, assembler or integration | `vhdl-rtl`, `assembler`, `processor-integration`; `vhdl-verify` for affected tests |
| Tester | Functional verification and regression | `vhdl-verify`; `assembler` for image/encoding checks; `processor-integration` for system tests |
| Optimizer | Measured area/timing improvements without changing contracted behavior | `quartus-build`, `vhdl-rtl`, `vhdl-verify` |
| Judge | Independent review and reproducible adversarial checks | `vhdl-verify`, `vhdl-rtl`; other skills only for evidence relevant to the review |

## Skills

- [processor-contracts](../skills/processor-contracts/SKILL.md): decide/derive technical interface and timing content from approved requirements.
- [architecture-docs](../skills/architecture-docs/SKILL.md): maintain approved content, revision status, cross-references and change propagation. It does not independently redesign the architecture.
- [vhdl-rtl](../skills/vhdl-rtl/SKILL.md): implement or review one unit's synthesizable behavior. It does not own system hookup.
- [assembler](../skills/assembler/SKILL.md): assembly-language parsing, encoding, layout, image generation and assembler correctness.
- [processor-integration](../skills/processor-integration/SKILL.md): compose existing units, check boundaries and perform staged system bring-up. Functional unit rewrites remain separate tasks.
- [vhdl-verify](../skills/vhdl-verify/SKILL.md): independent expected results, directed/adversarial tests, regression and failure evidence.
- [quartus-build](../skills/quartus-build/SKILL.md): tool execution, physical implementation evidence and measured resource/timing optimization. It does not substitute for functional verification.

Read only the references needed for the task. A single role may use several skills; a skill is not a separate worker and does not start one. Adding a unit does not require creating a new skill.
