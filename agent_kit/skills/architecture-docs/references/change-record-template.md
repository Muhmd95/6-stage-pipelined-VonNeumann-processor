# Architecture change record

For a substantive adopted change, record:

| Field                 | Content                                                        |
| --------------------- | -------------------------------------------------------------- |
| Identity              | Change ID, source decision, status and date                    |
| Baseline              | Previous approved master/unit revisions                        |
| Behavioral delta      | Concrete trigger and previous versus resulting behavior        |
| Invariants            | Global rules affected or explicitly preserved                  |
| Interfaces/state      | Added/removed/changed fields, widths, meanings and lifetimes   |
| Document impact       | Owning master clause and affected unit/index references        |
| Implementation impact | Packages, units, assembler/loader, integration/build variants  |
| Verification impact   | Changed expectations, new regression cases and evidence needed |
| Completion            | Each artifact updated, pending, blocked or not applicable      |

Candidate changes must be labeled as candidates. A new revision number or changed prose is not proof of adopted behavior, implemented RTL or passing regression. Keep the impact status current as evidence arrives.
