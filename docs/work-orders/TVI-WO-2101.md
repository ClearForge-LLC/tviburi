# TVI-WO-2101: Tviburi v0.4.0, carrying DShot under the guards and the corrected citations to Aethelgard

**Repo:** `ClearForge-LLC/tviburi` · **Base:** live `main`, after `TVI-WO-1326` (the image repin) merges.
**Branch:** `wo/tvi-2101-release-0.4.0`.
**Author:** Claude (architect) · **Builder:** `tvi1312`, standard tier.
**Phase:** 2, consumer integration. **Cadence:** one PR, then the release through the release job.

**The ruling (Scotty, 2026-12-29):** after the repin lands, Tviburi's work comes from its roadmap's current phase, not from the tooling backlog. Gaps in Tviburi's own checkers that fail safe go to the backlog, not fix-first.

**Why this is next.** Phase 2's goal is "Aethelgard's verdicts run on the guarded models".
- **Aethelgard pins Tviburi v0.3.0** (2026-12-24, `ddeaad6`; `AET-WO-4420`). v0.3.0 predates:
  - **`TVI-WO-1315`, DShot under the guards** (#124). Its roadmap row: "then Aethelgard's own timer and DMA models retire on guarded boards, and a DShot board is guarded whole. Until then Aethelgard runs DShot boards with the timers, DMA and USARTs unguarded, each named in the verdict";
  - **`TVI-WO-1319`'s corrected guard citation pages** (#136). That is a release-notes item, since the release hash moves with the rows' text (invariant 3);
  - `TVI-WO-1317` and `1318`'s fixes, and the 48 commits since.
- **A release carrying them** is the artifact Aethelgard's next pin takes.

> **What this is.**
> 1. **Step 0, post it:**
>    - the list of what v0.4.0 carries over v0.3.0, by work order and PR;
>    - any merged change that alters a guard's behaviour a consumer would see (a refusal added or removed, a record's grammar), each named;
>    - the release job's pins checked against Aethelgard's current tools image (`b8420021`, after 1326).
>    - **A grammar or contract change Aethelgard's reader doesn't accept is a stop.**
> 2. **The release, as `TVI-WO-2100` defined it:**
>    - the release job builds the artifact twice from one `main` commit in the pinned image, byte-identical, and keeps both hashes;
>    - the tarball-only rehearsal verifies it, then boots ArduPilot's fixture and the armed run with zero records, armed;
>    - **plus DShot:** a DShot board's guarded run with the timers and DMA guarded, zero refusals.
> 3. **Release notes:** what a consumer pins and does, by `TVI-WO-1205.consumer.md`'s items. Lead with DShot and the corrected citations. List every guard behaviour change from step 0.
> 4. **The version bump and the tag,** as v0.3.0 was published (the architect publishes through `s25_create_release` after the PR merges).
>
> It is NOT:
> - Aethelgard's pin (an Aethelgard work order follows, written by the architect);
> - any guard or checker change;
> - the tooling backlog.

## Acceptance

- Step 0 posted, with no stop.
- The release job is green, with two byte-identical builds.
- The rehearsal passes, including DShot guarded.
- The release notes are complete. CI is green and FEEDBACK is written.

## Flag and stop

- A guard behaviour change that breaks Aethelgard's reader.
- The two builds differ.
- A DShot guarded run refuses.
