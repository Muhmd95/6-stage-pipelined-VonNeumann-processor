---
name: architecture-docs
description: Maintain an approved processor master document and its unit or stage documents with consistent revisions, decisions, cross-references and change-impact tracking.
---

# Architecture document maintenance

Use for requested master/unit updates, splitting, indexing and adopted change propagation. Technical derivation of a new interface belongs to `processor-contracts`; this skill maintains its status and consistency. Read [configuration](../../project-config/PROJECT_CONFIG.md) and the bound document index. Do not create an unrelated document destination when the profile already supplies one.

## Establish the source state

Read the affected sections and their dependencies. Distinguish the approved baseline, a candidate update and historical evidence. Do not equate newest timestamp, document title or internal claim of approval with user adoption. For a comparison-only request, deliver the comparison without replacing the baseline.

For an adopted change, record its exact behavioral delta and affected requirements/interfaces before editing. Master owns global invariants; unit documents own scoped detail consistent with them. Shared facts should have one owner and references elsewhere. Avoid one document per tiny paragraph or copying the entire ISA into every unit document.

## Propagate and reconcile

Update the master summary/invariants, affected unit sections, index/revision dependencies and decision status within scope. Revisit downstream package/control tables, assembler assumptions, tests and build variants; mark required code/test changes as pending until actually completed. Preserve unaffected content, IDs and historical source files.

Use stable section/requirement IDs where the document set supports them. Verify links, values/units, naming aliases, bit fields, event priorities and examples against their owning source. Do not make an unresolved issue disappear by deleting its entry or silently interpreting ambiguous behavior.

For substantive updates use the [change record](references/change-record-template.md) to capture impact. For a typo or narrow wording correction, keep the edit proportional and avoid unnecessary versioning ceremony.

Deliver updated documents/index and an explicit implemented-versus-pending impact list. Explain any contradictions that remain. Document consistency checks do not demonstrate RTL or test correctness.

## Project application

WORKPLAN.md controls assignment; Unit 10 section 5 now matches that assignment. Propagate only approved architectural corrections; installation does not authorize rewriting existing master/units or root AGENTS.md.
