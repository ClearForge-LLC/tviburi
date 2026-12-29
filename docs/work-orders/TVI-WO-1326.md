# TVI-WO-1326: repin the tools image to Aethelgard's `b8420021`

**Repo:** `ClearForge-LLC/tviburi` · **Base:** live `main` (from `dfa97e0`).
**Branch:** `wo/tvi-1326-repin`.
**Author:** Claude (architect) · **Builder:** `tvi1309`, standard tier.
**Cadence:** one PR, which merges before #152.

**Why.** Aethelgard #572 (`4138aa1`, `AET-WO-5108` PR 2) moved Aethelgard's `container/IMAGE` from `8fa6db49…` to `b8420021…`, the image that ships ST's `STM32F405.svd` (Apache-2.0) inside Renode's platform tree.
- Tviburi's one pin, `tests/spike.sh`'s `IMAGE=` line, must be Aethelgard's (`tests/ci/image-pin.sh`, TVI-WO-1312 F26), so `compare` is now red on every Tviburi PR (#152, run 52470065551).
- **The architect merged #572 without checking Tviburi's pin. That's the architect's miss,** not a builder's.

**The image difference,** per `AET-WO-5108`'s step 0 and #569's review:
- two files added under `/opt/renode/platforms/cpus/`: `STM32F405.svd` and its licence;
- the Renode set is now 1972 files, from 1970;
- no other tool changes.
- No Tviburi run loads an F405 file, so every result should be unchanged. That is what the gate shows.

> **What this is.**
> 1. Set `tests/spike.sh`'s `IMAGE=` to `ghcr.io/clearforge-llc/aethelgard-tools@sha256:b84200217b00c7f9b230a7b4c159c62a05f9e9e685805c96abf7961b1d49a057`, the one line. Change nothing else, unless a check names the image and fails. If one does, stop and post it.
> 2. **The full gate** (`AGENTS.md`'s, as for 1324) under the new image, under the suite lock once it is free:
>    - route, shard 1 1, test-budget, ci-memory, release plus enforcing, pages-check;
>    - every result must equal the last gate's on main, case for case and mutant for mutant.
>    - Say which baseline you compare against, and name any difference.
> 3. `tests/ci/image-pin.sh` against Aethelgard main's `container/IMAGE`: `image-pin: one pin, Aethelgard's`.
>
> It is NOT any other change, and it does not merge #152's work.

## Acceptance

- The gate passes with no difference from main's last gate.
- `compare` is green on the PR.
- CI is green.
- FEEDBACK is one short section in `docs/work-orders/TVI-WO-1326.FEEDBACK.md`.

## Flag and stop

- Any case, mutant, budget or memory figure differs from main's last gate: stop and post it.
