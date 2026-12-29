# TVI-WO-2101 FEEDBACK: Tviburi v0.4.0, DShot under the guards and the corrected citations

**Builder:** tvi1312. **Branch:** `wo/tvi-2101-release-0.4.0`, from main `4dc8464`, at `4f5ef02` (#152), then «MERGE» (main after #154).

## Step 0 and the ruling

- **Posted 2026-12-29T17:57Z:**
  - what v0.4.0 carries over v0.3.0, by work order and PR;
  - every guard behaviour change a consumer sees;
  - the release job's pins against Aethelgard's tools image `b8420021`.
- **One stop, hit as worded:** Aethelgard's reader holds the `MANIFEST`'s first line to `tviburi-release-manifest 3`, in `container/check-tviburi.sh:50` and `aethelgard-twin`'s `tviburi::FORMAT`, and main writes 4 (#149, `TVI-WO-1316` R2).
- **Everything else in its readers accepts this release unchanged:**
  - records: no new kind, key or mode; the 10 new rule ids; the clock-off read `acknowledged` records;
  - the ledger: schema 3, with the same row kinds;
  - the `MANIFEST`: lines read by kind, so the `image` line is ignored.
- **Ruled 18:25Z, (a):** "v0.4.0 goes ahead at format 4." Aethelgard's pin work order moves both of its exact matches to 4.
- **The release commit is main after #154** (posted 18:24Z). #154 changes `cites.rs` and `pages.rs`, both `source` lines, so the hash moves when it lands.

## What was built

- **`docs/releases/v0.4.0.md`**, the notes.
  - Led by DShot, the corrected citations and the format.
  - "What changed for a consumer" holds step 0's section 2 in the architect's groups: can now refuse, relaxed, newly observable, records.
  - It shows the DShot wiring line, and the clock-off read record with no ledger row.
  - It gives `tviburi-check`'s stricter `end`, the known limits, and the bench: the first silicon evidence.
  - "How to verify" names `ci/release.sh consumer` (1312-F13): `consumer-verify.sh` is retired.
- **`spike/2101/armed.sh`** (with `armed-inner.sh`): the armed run from the tarball alone, every guard enforcing.
  - **The capture:** TVI-WO-1305's capture of Aethelgard 4400h `s03-arm-s` (`~/.cache/tvi-1305/armed`, ELF `dbf598d8…`).
  - **The harness:** `tests/1301/replay-1301.sh`, patched in the container only, as 1100a's `inner.sh` patches it.
  - **Judged by** `tviburi-check --expect`: each instance's live items and guard class from the `MANIFEST`, as `ci-enforcing.sh` holds them. The arm is read from the console (`spike/1100a/reader/mav.py`).
- **`spike/2101/dshot.sh`:** the DShot board guarded whole, from the tarball alone.
  - **The run:** 1315-F2's and 1318-P3's replay of Aethelgard 4417's r5 capture of Sentinel-03's HSE ELF (`ffec68c5…`), through tvi1300d's corrected kit (`replay-br.sh` `cc42325b…`), with `RETYPE=drop`, every guard enforcing.
  - **Added:** TIM1's access log, so the bursts are counted.
  - **The kit's tree holds only:** the tarball's restatements, `tools/`, and `witnessed.sh`.
- **The version bump is the notes file and the tag,** as v0.3.0's was (#106 added only `docs/releases/v0.3.0.md`). No file in the repository carries a version string.

## Measured

«FINAL: the release, `ci/release.sh all` on the release commit; the rehearsal on its tarball; the gate.»

**Shakedown, on main `4dc8464` / `4f5ef02`** (release `sha256:36cb9df9…1a85`, from `ci/release.sh tree`; the same sources):
- **`ci/release.sh consumer <tarball> <hash> image`:** VERIFY PASS, against the image's `Renode.dll`, `Infrastructure.dll` and three stock files.
- **`tests/1301/ci-enforcing.sh`** (18:22-18:25Z, load 7.0): ENFORCING PASS.
  - **hsi:** CHECK PASS, 34 instances, 320 acknowledged (v0.3.0: 319).
  - **hse:** CHECK PASS, 34 instances, 492 acknowledged (v0.3.0: 481).
  - **plant:** refused in three guards, naming each.
  - Of the +1 and +11, the clock-off reads are #117's.
- **The armed run** (18:28-18:30Z, load 12.5):
  - CHECK PASS, 34 instances, 0 problems, 444 acknowledged;
  - COMMAND_ACK 400 result 0 at 9.001 s, and armed (HEARTBEAT base_mode & 0x80) from 9.331 s;
  - port B's witness carries `"external":"PB6:up PB7:up"`.
- **The DShot run** (18:30-18:39Z, 543 s wall, load 11.5 → 5.3, peak RSS 737,060 KiB):
  - CHECK PASS and VERIFY PASS;
  - 34 enforcing witnesses, 34 ends, 506 acknowledged, **0 refusals**;
  - the guards on timer1, timer8, dma1, dma2 and dmamux1 are their `MANIFEST` classes.
  - **The bursts moved:** 556,624 DMAR accesses and 7,324 DCR writes, which is 76 × 7,324 exactly. Every frame's 19 bursts of 4 moved whole (1315-F2: 76 × 7,323).
  - **DMA2 stream 3** was enabled and acknowledged: FCR's FTH and DMDIS, and CR.EN among them.

## Findings

- **F1 · CI's enforcing HSI boot runs without the board's pull-ups it declares** · `tests/1301/replay-1301.sh:65` · fails safe · backlog.
  - **What happens:** the gate for `ACCEPT_EXTERNAL` greps `/repo/model/GuardedSTM32_GPIOPort.cs`. `ci-enforcing.sh` runs from a tarball-only tree, which holds no guard source, so the grep fails and `PB6:up PB7:up` is dropped without a word.
  - **Measured:** the shakedown's hsi console has port B's witness `"external":"none"`. The boot still passes with the pins on PUPDR's pull.
  - **Here:** `armed-inner.sh` points the gate at the tarball's `Tviburi.cs`, and the armed run's witness carries the levels.
  - **The fix:** a one-line change to `replay-1301.sh`, which is a release `source`, so it moves the hash. It is out of this work order's fence: "no checker change", and Scotty's 12-29 ruling sends fail-safe checker gaps to the backlog.
  - **Ruled 12-29T23:55Z:** a backlog row. It fails safe, per Scotty's ruling on checker gaps.
- **F2 · CI's enforcing HSE boot is not a DShot run** · `tests/1301/fixtures/aet-14357f4a-sentinel-03` · limit.
  - The fixture's argv runs 5.0 s of virtual time, and its boot records no DMA2 stream 3 field, so ArduPilot has not started DShot by then.
  - The DShot rehearsal here is the r5 replay, about 12 s of virtual time.
  - **Nothing in CI runs DShot guarded on the real ELF.** The DShot cases in `tests/` run planted firmware (`dshot-elf`).
  - A longer fixture, or this run in CI, would cost about 9 min of wall per run.
  - Decision: the architect (backlog).
- **F3 · The DShot rehearsal depends on files outside the repository** · `/scratch/forge/tvi-kit/kit` · limit.
  - `replay-br.sh` (`cc42325b…`) and the r5 capture with its ELF (`ffec68c5…`) are tvi1300d's kit, on Furnace's scratch disk, which is never backed up.
  - `dshot.sh` takes the kit as an argument and records both hashes.
  - Committing the capture (6.3 MB) and the kit would make it reproducible off Furnace. Aethelgard's own pin work order may supersede it.
  - Decision: the architect.
- **F4 · The WO's "zero records" for the rehearsal predates the `acknowledged` kind** (v0.3.0).
  - **Read as:** enforcing, CHECK PASS, zero refusals, the acknowledged records counted, and the arm.
  - **Each run's acknowledged count:** «armed», «hsi», «hse», «dshot».

## Vault

Not searched: the work order, the bus and the code answered each item.

## Reduction pass

«after the final head»
