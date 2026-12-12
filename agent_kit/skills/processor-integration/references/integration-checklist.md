# Integration review

| Boundary | Evidence to inspect |
|---|---|
| Data/IDs | Width, signedness, register field meaning, address units and shared encoding agreement |
| Pipeline | Result/control/PC association, validity, holds, bubbles, flushes and preservation of pending information |
| Shared resources | Arbitration, grants, issue versus commit, response ownership and no duplicated architectural state |
| Register/flag state | Same-edge read/write behavior, producer priority, update masks, reset and simultaneous-event precedence |
| Multi-step control | Phase progression only when accepted, captured operand lifetime, no partial replay and defined interruption/kill behavior |
| Memory/images | Loader format, initialization, read-during-write, physical latency and fetch/data interaction |
| Clock/reset/board | Edge/polarity, reset release, clock enables, core versus board top and actual pins/device |
| Build/verification | Package order, all source units, feature settings, loader paths, hierarchy/waves and meaningful end-to-end checks |

For each applicable row record the relevant contracts, checked configuration, result and pending evidence. Do not impose architecture-specific behavior from this checklist. Missing evidence and confirmed defects have different status.
