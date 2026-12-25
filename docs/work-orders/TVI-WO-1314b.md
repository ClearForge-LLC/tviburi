# TVI-WO-1314b: the next sitting's kit rows, split from TVI-WO-1314 (a stub: its scope is not yet written)

**Repo:** `ClearForge-LLC/tviburi` · **Base:** `main` after `TVI-WO-1314`'s PR merges.
**Author:** Claude (architect) · **Builder:** not named. **Phase:** 2, and Phase 4's round trip. Written 2026-12-25.
**Status: a stub. Not ready to order.**

## Why this is a stub

The architect expects `TVI-WO-1314`'s builder (`tvi1313`) to propose the kit-row split in a scope section of its FEEDBACK. On 2026-12-25 no such section exists anywhere the drafter could read:
- `docs/work-orders/TVI-WO-1314.FEEDBACK.md` is not on `main` (`b3b452e`).
- No remote branch holds it. Every branch's tree was searched for a path naming 1314. Only `docs/work-orders/TVI-WO-1314.md` was found, and no branch holds a `spike/1314/` or `tests/1314/`. The work order's branch, `wo/tvi-1314-sitting`, is not on the remote.

So this file writes no scope. It lists what `TVI-WO-1314.md` itself leaves to the next sitting or to later work, each with its line, so the split can be ruled against it. When 1314's FEEDBACK lands, the architect replaces this section with the scope it proposes, as ruled.

## What TVI-WO-1314.md defers (the candidates, not a scope)

- **Its own "It is NOT"** (`:106-111`): D2's twin (the DMA bundle), guards other than PWR and RCC, `firmware/` and `model/Refusal.cs`, a release, and "the next sitting".
- **The new kit rows, each with a twin self-test entry** (Build item 5, `:210-217`):
  - the six other muxes' never-ran rows, and `SPI123SEL`'s three other targets (R-c, `:50-54`; item 1, `:128-129`). `I2S_CKIN` needs an external clock, or its row is restated (`:129`);
  - R17, `TVI-RCC-CLOCK`'s USART branch, with TX probed on PB6 (R-h, `:73-78`);
  - B9, the `MASTER`-drop row, with its four sequences and a fifth (R-h, `:82-84`);
  - U1 (a)-(c) over the VCP (R-h, `:85`; RULING 3, `:311-315`), and U6, `RXINV` by loopback (RULING 3, `:313`);
  - the new PWR rows: any VOS change other than the measured one (item 2, `:133`), ACTVOSRDY if P1's lines don't show it (`:138`), ACTVOSRDY before any write (item 3, `:157`), and the lock after the illegal pair (`:158`);
  - CSION's and HSEON's rows, if R10 changes (R-d, `:58`; `:216`).
- **The kit's own fixes for the next sitting** (R-g, `:68`; item 5, `:201-209`): P2's terms, the P5 lock row's constraint, G1, F1, and B5's re-run.
- **Rows left `unrun`:** every re-pointed row (R-f, `:67`), the unclear rows P2, G1 and F1 (`:196`), U2 (RULING 4, `:317-319`), and R10 unless RULING 5's file is admitted (R-d, `:55-61`).
- **RULING 5's condition** (`:321` onward): if the 2026-12-24 file is not relayed before 1314's PR opens, its rows stay `unrun`, R10 stays `unmodeled`, and the file is a follow-up.
- **The kit's ELF hashes** (`:270`): whichever PR merges second refreshes `rows.tsv`'s sha256 column.
- **The release** (item 4, `:189`): the new verdict is a value a reader must handle. The version is the architect's to choose.

## What this stub decides

Nothing. It needs:
- 1314's FEEDBACK scope section, or the builder's note quoting it;
- the architect's ruling on which of the candidates above move here, and which stay in 1314;
- a builder, a branch, an exit gate and fences, written then, in the shape of `TVI-WO-1314.md`.
