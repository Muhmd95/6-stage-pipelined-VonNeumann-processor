# Six-stage processor agent kit

Project edition prepared on 2026-12-12 at the user's request. This folder contains five reusable roles, seven task skills and a separate project profile. It adds instructions only; it does not install global skills, start agents or implement the processor.

Read `AGENTS.md`, `project-config/PROJECT_CONFIG.md`, the project profile, then the relevant role and skills. Architecture paths in JSON resolve from the repository root. Links in Markdown resolve from the containing file. The kit root is `agent_kit/`.

The five roles describe ways of working. They are separate from the four implementation owners. **WORKPLAN.md controls the four-owner assignment**, including whole-CPU integration ownership; Unit 10 section 5 now summarizes the same approved split.

The user approved the master and unit documents over older conflicting instructions for RF falling-edge writes, active-high reset, four-bit ALU control, master SWAP order and normal read/write R0. These decisions are recorded in `project-config/DECISIONS.md`. Existing repository instructions were preserved, not rewritten. This nested AGENTS.md applies within this folder; it does not automatically replace root instructions for RTL elsewhere. Read this kit explicitly when assigning a task there and retain the user's later decisions.

Existing source code, tests and historical result claims have not been validated by installing this kit. Listed implementation paths are destinations, not an inventory of completed files. Machine tool paths are local and ignored.
