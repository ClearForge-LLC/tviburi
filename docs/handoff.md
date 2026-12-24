# State at handover

Written 2026-12-20 by the outgoing architect (Claude), for whoever drives this repository next. It is a snapshot: `docs/roadmap.md` stays the live record. The process is in `docs/process.md`.

## Where the project is

- **Phase 1** (the refusal contract on the STM32H7): gate met 2026-11-27 (roadmap, Phase 1).
- **Phase 2** (consumer integration) is current. None of its five Aethelgard-side gate clauses has passed yet: no Aethelgard verdict is guarded, and Aethelgard's guarded opt-in (`AET-WO-4417` stage e) waits for `TVI-WO-1309`.
- **Releases:** v0.1.0 (2026-11-28, `53478fa`) and v0.2.0 (2026-12-02, `d9e9c1a`, `TVI-WO-1300d`). Both are on GitHub.

## What is in flight

**`TVI-WO-1309`, a guarded pass that means what it says** (the 2026-11-30 audit, ruled by Scotty that day). It paused on 2026-12-07, when the one builder moved to Aethelgard.
- **Merged:** S1–S5 (S4a #91, S4b #92, S5 #93); S6a (#95), the ledger's moving rows narrowed and a release read-set check; #96, the memory budget's boots with background GC off; and S6b with S8 as one stage (#100, `137bea4`, 2026-12-21), the architect's rulings on its findings quoted in the FEEDBACK.
- **Still to do:**
  - nothing: v0.3.0 was published on 2026-12-24 (tag on `ddeaad6`). `TVI-WO-1309` is complete.

  The plan is in `spike/1309/RESULTS.md`, and the notes' items are in roadmap row `TVI-WO-1309` and `TVI-WO-1309.FEEDBACK.md`.
- **Rulings 1309 relies on** (its staging, Q1–Q6 and every later one) are quoted in its FEEDBACK, under `## Rulings quoted (2026-12-20)` (#98).

## What is next

1. **`1309` is done and v0.3.0 is published** (2026-12-24). Aethelgard's pin of v0.3.0 changes its `"schema":2` literals (1309-F33). The bench rows themselves are the owner's, whenever he runs them; the release does not wait.
2. **The DShot work order** (named, not written): "after `1300d`", which is now done (roadmap Phase 2).
3. **`TVI-WO-1312`, ordered 2026-12-24:** CI and the release made to prove what they claim (the audit's F15, F16, F24, F25, F26; F18 measured, not built). F27, the timer period convention, stays for a coordinated work order with Aethelgard.
4. **The spread judge's sensitivity to one outlier boot** (`1309` FEEDBACK, for the backlog; queued after `1309` on 2026-12-03), and **the out-of-process memory sampler**, first among the measurement items (1309-F22, ruled 2026-12-21). Not written.
5a. **`TVI-WO-1313`, ordered 2026-12-24:** the Nucleo bench kit, Group 1 first, delivered to Furnace's `/home/forge/bench-kit/` for Scotty's bench session.
5. **`TVI-WO-1311`, ordered 2026-12-24:** the clock-off access, ruled once for every guard (`RUL-18` amended that day by Scotty), with the blocked oscillator clear.
6. **`TVI-WO-1310`, ordered 2026-12-24: the budget judge on the kernel's high-water mark**: on #104's first CI run every boot's VmHWM sat within 4.7 MiB on both sides while the sampled peak read up to 31 MiB under it, so the spread check refused the sampler, not the memory. The first item of the next Tviburi work order; a draft is on the builder's local branch `wo/tvi-budget-vmhwm`.
7. **Backlog from S7** (FEEDBACK, "The architect's rulings on S7's findings"): a bench row per branch where one rule has several (F26); the seven `Row` copies merged into one (F27, a reduction).

## What is open, and whose

- **`OQ-04`:** does a cited Tviburi model count as "observed" in Aethelgard? It is Aethelgard's architect's to answer, ratified by the owner, and it blocks Phase 4 (architecture).
- **B4:** do Aethelgard's own sensor models come under the refusal contract? It is decided at Phase 2 (roadmap).
- **The memory cap:** the consumer's is 1 GiB again since 2026-12-01 (Aethelgard `AET-WO-4417`, quoted in `1309`'s FEEDBACK). Whether Tviburi's own CI ceiling (1,572,864 KiB) follows is for the first CI work order after `1309`.
- **The owner's alone:**
  - the bench rows (B1–B4 and Phase 4's);
  - committing the GPL-3 ArduPilot ELF if its build stops reproducing;
  - whether a required status check names `ci`.
- **Audit F21 and F22, owed by the architect.** The roadmap rows were refreshed on 2026-12-20, but root `FEEDBACK.md` is still `TVI-WO-0100`'s.
- **Owed to the steering documents** (`1309` FEEDBACK, "For the steering documents"): the memory budget runs under blocking GC (`DOTNET_gcConcurrent=0`).

## Releases

- **Cut under `RUL-09` (f),** with a standing go. Merge the release commit, dispatch `release.yml` on it, merge `docs/releases/vX.Y.Z.md`, then publish through the owner-approved release tool.
- **The workflow's path and the artifact's name are fixed.** Changing either is a stop.
- **The version follows `RUL-09` (e).** `release.yml` is read-only and never tags.

## Traps specific to this repository

- **Renode is the consumer's patched build, from the image pinned by digest.** Renode exits 0 even when a load fails, so its exit status is never a verdict (architecture).
- **No network.** Containers run one at a time per builder, through the host's capped runner. Other projects' builders may share the host (`docs/process.md` §1), which makes Furnace's budget spread noisier still (1309-F22).
- **`tests/spike.sh` tests `git archive HEAD`,** so commit before you run.
- **The pre-push order is:** route, then `shard.sh 1 1`, then the budget test.
- **Mutant anchors must match exactly once.**
- **`pgrep -f` matches its own command line.**
- **Renode's stdin must be held on a pipe.** `/dev/null` inflates memory.
- **The budget's spread check is noisy across runner CPUs.** `DOTNET_gcConcurrent=0` pins it on CI. On Furnace it can still refuse every run, on main as much as on a branch (1309-F22): one re-run at most, then CI's budget job decides (ruled 2026-12-20T23:51Z).
- **`tests/ci/citations.tsv` must list every document a code file cites.**
- **RM0433 and DS12117 are held on the build host.** Their text never reaches CI, and every modeled behaviour cites them by revision and page.

## First task for a new architect: the audit

Before ordering any work, read the repository and write a dated audit, `docs/reviews/<date>-<auditor>.md`, in the shape of the earlier ones.

**What it covers:**
- where the code and the documents disagree;
- what in the ledger is claimed but not guarded;
- which rulings are cited but not recorded in the repository;
- your view of `1309`'s remaining stages.

**How it is done:** the audit is read-only. It changes nothing. The outgoing architect and the owner answer it beside it.
