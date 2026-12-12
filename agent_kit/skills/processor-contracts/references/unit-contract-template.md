# Unit contract template

Use for a new or substantially changed unit. Replace prompts with actual content; do not ship unresolved placeholders as accepted requirements.

- **Identity:** unit name, document ID/revision/status, owning master revision, dependencies and affected consumers.
- **Responsibility:** architectural effect, stage boundary, state owned here, and operations delegated elsewhere.
- **Ports:** name, direction, type/width, interpretation/encoding, source/destination, valid condition and sampling edge.
- **State:** stored value, owner, reset value or invalid-until-valid policy, update/hold/kill conditions and lifetime.
- **Timing:** input acceptance, output availability/consumption, latency/throughput and backpressure. Distinguish pre-edge inputs from post-edge outputs.
- **Control/events:** priority for reachable simultaneous events; valid/kill/issue/commit qualification and cancellation limits after irreversible effects.
- **Instruction/control mapping:** only the subset this unit consumes; reference shared encodings instead of cloning the whole ISA table.
- **Traces:** normal flow and the hazards/multi-step/boundary cases actually relevant to this unit.
- **Verification:** requirement ID, observable expected result, stimuli/edge cases, checker and evidence needed.
- **Open decisions:** question, affected behavior, proposed options, owner/status; distinguish unproven timing from unspecified semantics.
- **Change impact:** interface consumers, packages, assembler/loader, docs, tests, waves and build manifests affected.
