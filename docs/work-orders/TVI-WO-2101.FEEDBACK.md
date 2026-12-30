# TVI-WO-2101 FEEDBACK: Tviburi v0.4.0, DShot under the guards and the corrected citations

**Builder:** tvi1312. **Branch:** `wo/tvi-2101-release-0.4.0`, from main `4dc8464`, at `4f5ef02` (#152), then merged with main `0166dc9` (#154; the release commit, ruled 23:55Z) at `c8c7a6d`.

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

**The release, `ci/release.sh all 0166dc9a… refs/remotes/origin/main`** (23:51:54-23:52:00Z, then 23:52:59-23:53:05Z, load 0.8): rc 0 both times. Two builds byte-identical, `verify` passed, and the second run's tarball `cmp`-equal to the first's.
- release `sha256:068be6f7363c48cd548bdb775da5edc0e35688bfa695a2a08fd125158e750326`;
- ledger `sha256:bfce8147142e6589dad39727315c73d0ce7447a5388922822ea72fe08fd0f20b`, ledger-rows `sha256:5de9f71e…4144`;
- tarball `sha256:59c6a32698679170ed7be97027d0633dc392117cce4bdb8ea4a78c4a2c9ae2ad`, 2,168,320 bytes.
- **The ledger's 1,974 rows are byte for byte the shakedown's** (`4dc8464`); only the header's release hash differs. #154 moved the hash through its two sources, not a row.
- **The first run's log lost its head:** `all` runs `twice … | tee /dev/stderr`, and with stderr redirected to a file that reopens and truncates it. The release was whole; the rerun went through a pipe. A log-only quirk of a redirect, not a release fault.

**The recorded rehearsal, on that tarball alone** (23:53:15-00:05:48Z, one lock, load 1.2 → 12.5 → 5.1):

| Run | rc | wall | witnesses / ends | refusals | acknowledged | result |
|---|---|---|---|---|---|---|
| `ci-enforcing.sh`, hsi | 0 | 132 s (the job) | 34 / 34 | 0 | 320 | CHECK PASS; port B `"external":"none"` (F1) |
| `ci-enforcing.sh`, hse | 0 | | 34 / 34 | 0 | 492 | CHECK PASS; the plant REFUSED in three guards |
| `armed.sh` | 0 | 81 s | 34 / 34 | 0 | 444 | CHECK PASS; ACK 400 at 9.001 s, armed from 9.331 s; port B `"external":"PB6:up PB7:up"` |
| `dshot.sh` | 0 | 540 s | 34 / 34 | 0 | 506 | CHECK PASS, VERIFY PASS; DMAR 556,624 = 76 × DCR 7,324; DMA2 stream 3 acknowledged |

Each run's figures equal its shakedown's on `36cb9df9`: the same sources but #154's two.

**The gate:** CI's jobs for `class=code`, `budget=no`, on head `d12ad80`, one at a time under the suite lock (12-30 00:07-04:50Z):
- **route:** rc 0 (00:07:47-00:08:08Z, load 4.4); inventory 785 tracked files, 0 failures.
- **`tests/ci/shard.sh 1 1`:** every case and mutant (from 00:08:08Z, load 3.6).
  - The 625 cases ran ALL PASS by 01:14Z.
  - Then 1,065 of the 1,242 mutants were killed before my own 4 h `timeout` stopped the shard (rc 124, 04:08Z). None was alive, stale, wrong or broken.
  - The 177 left, from the plan minus those recorded, ran with `TVIBURI_MUTANTS` (04:18:36-04:50:16Z, load 0.4): ALL MUTANTS KILLED, the set id for id.
  - So all 1,242 are killed; the stop was my timeout, not a verdict.
- **budget** (`tests/1301/ci-memory.sh origin/main HEAD`): PASS (04:08-04:10Z). Medians: main 795,758 KiB, branch 712,888 KiB (−80.9 MiB). This change adds no source, so it shows the run's spread, not a cost.
- **enforcing:** `scripts/build-release` on the head's tree gives release `sha256:068be6f7…0326`, the release commit's, since docs and `spike/` are no source. `ci-enforcing.sh`: ENFORCING PASS. `pages-check`: PAGES PASS (04:10-04:12Z).
- **bench:** `bench/selftest.sh`, 0 failures (04:12-04:17Z, load 8.0).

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
  - **Each run's acknowledged count:** armed 444, hsi 320, hse 492, dshot 506.

## The adversarial pass

A fresh agent read the notes against the code at `0166dc9`, `git diff ddeaad6 0166dc9 -- model/`, the built ledger and the FEEDBACKs. It found no wrong number, hash, request number, name or PR. It found three overstated claims and four unclear ones, each checked against the code before changing the notes:
- **`TVI-TIM-DMAR`'s triggers were in "can now refuse".** At v0.3.0, `TIMx_DIER.UDE`, `TIMx_DCR.DBL` and `DBA` were 0 only, and every DMAR write refused (`ddeaad6:model/GuardedSTM32_Timer.cs`:37, 753, 873, 875). None of the triggers can reach a firmware that passed v0.3.0, including the CPU write and "UDE cleared". They moved to "Relaxed", as the DMA path's own refusals. The agent had kept "UDE cleared"; the code says otherwise.
- **`DMDIS` = 1 at EN was in "can now refuse".** It was 0 only at v0.3.0 (`ddeaad6:model/GuardedSTM32DMA.cs`:1290). It is now in "Relaxed": the refusal moved from the FCR write to EN.
- **"Every guarded class" refuses a clock-off write:** RCC, PWR and Flash have no ENABLE rule, so it now reads "every guarded class behind a bus clock".
- **1317 F1's 45×:** the timer state is needed but not enough, as 1317 says. "Not the guard's" was dropped.
- **Unclear, now said:** UG needs UDIS = 0 as well as URS = 0; the clock-off read record carries `reset` (`none: a read changes no field`); only SPI records a narrow clock-off read.
- **Mine, before the review:** the notes named `tests/1319/pages.sh`, which #154 removed.

## Carried from TVI-WO-1325

- **Read `git diff --stat BASE HEAD` before saying "only X changed"** (my lesson from #154's merge of main). The mutant table is a harness input, so a merge that touches it changes what the suite runs, even with no source changed.
- Here, every "changed" claim names its diff: `0166dc9..HEAD` adds five files, and the ledger's rows were compared by `diff` past the header line.

## Reduction pass

Reduction pass (diff): −2 lines net · 2 duplicates removed · 0 dead paths removed · 0 protected kept · 2 findings below.
- **Removed:** `armed.sh`'s header restated `armed-inner.sh`'s patch, and `dshot.sh` printed the witness modes the kit's own `witness_modes` line gives.
- **After the recorded runs:** both removals came after the runs, so the committed `armed.sh` and `dshot.sh` differ from the scripts that made them: by a header comment, and by one `echo` line. Nothing either run measured changes.
- **Kept, reported:**
  - `armed.sh` builds its `--expect` file as `ci-enforcing.sh`'s `boot()` does. That is a copy of one fact, but `ci-enforcing.sh` is a release source with no callable form, so making it one home moves the hash. Backlog, with F1.
  - `armed.sh` and `dshot.sh` each lay out a tarball-only tree, for two harnesses with different layouts (`replay-1301.sh`'s `/repo`, the kit's `/cache`). One layer for both would add a mechanism, not remove one.
