# Approved unit index and owner assignment

Assignment authority: repository WORKPLAN.md. Unit 10 section 5 now matches WORKPLAN.md.

Source snapshot read: `c2e72a88d9d4457acfc3aa3c9a9b463afd30fb54`. Revalidate affected source revisions before each task.

| Unit | Document | Owner |
|---|---|---|
| 01 | [01_Packages_and_ISA](../docs/units/01_Packages_and_ISA.md) | 1 |
| 02 | [02_Fetch_Stage_IF](../docs/units/02_Fetch_Stage_IF.md) | 2 |
| 03 | [03_Decode_Stage_ID](../docs/units/03_Decode_Stage_ID.md) | 1 |
| 04 | [04_Hazard_Detection_Unit](../docs/units/04_Hazard_Detection_Unit.md) | 3 |
| 05 | [05_Forwarding_Unit](../docs/units/05_Forwarding_Unit.md) | 3 |
| 06 | [06_Execute1_Stage_EX1](../docs/units/06_Execute1_Stage_EX1.md) | 3 |
| 07 | [07_Execute2_Stage_EX2](../docs/units/07_Execute2_Stage_EX2.md) | 4 |
| 08 | [08_Memory_Stage_MEM](../docs/units/08_Memory_Stage_MEM.md) | 2 |
| 09 | [09_WriteBack_and_Halt_WB](../docs/units/09_WriteBack_and_Halt_WB.md) | 2 |
| 10 | [10_Top_Level_Verification_and_Quartus](../docs/units/10_Top_Level_Verification_and_Quartus.md) | 4 |

Owner 4 owns processor_top, shared integration glue and whole-CPU tests. Each owner supplies focused tests; all owners participate in the final Quartus gate. WORKPLAN.md defines exact implementation boundaries. Read both producers and consumers for cross-unit work.

Skills are methods, not workers. The five roles can be used by any assigned owner within its authorized files.
