# Six-stage project configuration

Read project.json, naming.md and DECISIONS.md. JSON document/implementation paths resolve from the repository root, including agent_kit/ where applicable. Markdown links resolve from the containing file.

The approved architecture is docs/plans/Master_Processor_Architecture.md plus docs/units/. UNIT_INDEX.md binds the ten documents. WORKPLAN.md controls the four-owner split and exact file ownership. The recorded Git revision identifies the snapshot read, not a claim of immutable approval for future revisions. Revalidate sources before each task.

Use VHDL-93, Quartus Lite 20.1.1 Build 720 (final course submission gate: Quartus 16.1.0.196), **asynchronous active-high reset** across all clocked CPU state, ordinary rising-edge state/RAM and falling-edge RF writes. CPU reset does not clear RAM contents (M10K RAM array has no reset). All five pipeline registers use explicit named ports. Existing documented ISA/widths/flags come from their owning sources, not generic skills.

Target device is 5CSEMA5F31C6. Physical board pins and reset conditioning must be verified. Course Quartus 16.1 requirements are historical/submission provenance, distinct from actual selected current tools.

tool_paths.local.json contains machine-local paths and previously recorded version evidence; it is ignored by version control. Validate availability and versions before use. ModelSim sandbox startup DLL failures are environment failures, not HDL failures. Paths alone do not establish successful builds.

Implementation/report paths are destinations, not proof files exist. Preserve existing sim/tb_agent3 and other sources/evidence; use existing build entry points when available rather than inventing duplicate ones. No HDL tools run during kit installation.
