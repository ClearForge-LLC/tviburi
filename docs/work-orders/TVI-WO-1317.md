# TVI-WO-1317: a refusing run's wall time: the cost 570e848 added to each enforcing refusal, found, fixed and held by a budget

**Repo:** `ClearForge-LLC/tviburi` · **Base:** `main` after `TVI-WO-1310d`'s #122 merges, named in the kickoff. If `TVI-WO-1315`'s #124 has not merged by then, step 0 starts and the guard edits wait for it (Hot files).
**Branch:** `wo/tvi-1317-refusal-wall`.
**Author:** Claude (architect) · **Builder:** `tvi1309` (session `tvi1300d`), strong tier, with a full adversarial pass and a reduction pass.
**Phase:** 2. Written 2026-12-25. **Cadence:** predictions first, then measure, then post the table on the bus and go straight on to the build (no stop unless a flag-and-stop condition hits), ending in **one PR** (`docs/process.md` §3).

**Why now.** A refusing run became about 30 times slower, and nothing caught it (`TVI-WO-1315.FEEDBACK.md` F1, `spike/1315/RESULTS.md` P1, both on #124's branch `wo/tvi-1315-dshot`):
- **Sentinel-03's HSE replay, enforcing, took 16,638 s on `main` `be7fecf`,** against 615 s on `44afe7d` and r5's 416 s (`spike/1300d/out/acceptance-r5-full.txt:3`).
  - Virtual 0-5.95 s took about 3 minutes. The other 4.5 hours were the 6.1 s of refusing DShot, about 0.9 s of wall per refusal.
  - The refusals are r5's, within 0.1% in count, plus one new one: `TIMx_PSC` = 0x29 at 5.898 s (RESULTS P1's table).
- **Recorded mode, where nothing pauses, took about 519 s over the same stretch** (tvi1311's measurement, 2026-12-25, relayed by the architect; not yet in the repository: step 0 measures it again). So the cost sits on the enforcing path, a refusal's pause and the kit's resume, not in judging the rules, which recorded mode also does.
- **A minimal repro does not reproduce it:** 200 monitor `DMAR` refusals, each followed by a 100 µs `RunFor` as the kit resumes, take 6 s on `be7fecf` (F1, "The method"). The cost depends on the state Sentinel-03's run is in.
- **The bisect** (first-parent over the 41 commits `44afe7d..be7fecf`; each step the replay itself, stopped after 300 wall seconds, judged by the refusals reached; F1's table):
  - **first bad `570e848`** (`TVI-WO-1309` S6a, #95: "the ledger's moving rows …"), 317 refusals, last at virtual 6.005 s;
  - **last good `7c3399c`** (#96, its parent), 9,505 refusals, last at 9.108 s;
  - bad commits reach 299-332 refusals, good ones 9,040-10,681.
  - `44afe7d` is a `TVI-WO-1300d` stage commit that is not on `main`'s history; read it with `gh api repos/ClearForge-LLC/tviburi/commits/44afe7d`.
- **What the table already says:** the refusals' virtual density is about the same on both sides (about 3,000 per virtual second). The bad side runs about 30 times fewer virtual seconds per wall second through the stretch.
- **Why it matters beyond DShot:** a consumer's refusing run is the run that matters most to it (a gate failed by name). #124 removes Sentinel-03's DShot refusals (F2), so this replay stops showing the cost. Nothing then shows it, and nothing guards it.

**Grounds:**
- `RUL-08` (a refusal latches; the halt is best-effort), `RUL-11`, `RUL-17`, `RUL-19` (recorded mode's contract, `model/Refusal.cs:43-59`);
- the refusal's pause: `Records.Refuse`, `model/Refusal.cs:261-262` on `main` (`(cpu as TranslationCPU)?.RequestReturn(); machine.PauseAndRequestEmulationPause(true);`), unchanged since `TVI-WO-0100a` (RESULTS P1);
- `TVI-WO-1309.FEEDBACK.md`, S6a's section (the read sets, Q4 group B, ruled 2026-12-02T11:57Z), and its rulings of 2026-12-06T16:46Z and 20:47Z;
- `TVI-WO-1315.FEEDBACK.md` F1 and F2, `spike/1315/RESULTS.md` P1, on #124;
- the 1300d replay kit: `spike/1300d/out/acceptance-r5-full.txt:1-2` (Aethelgard `spike/4417/sh/replay.sh` at `14357f4a`, `aethelgard-tools@5072d92f`), with RESULTS P1's correction (the DMAMUX restatement loaded first, as `tests/1301/replay-1301.sh:68-75` does).

## What `570e848` changed at run time (the drafter's reading of `git diff 7c3399c 570e848 -- model/`)

The commit's 28 files are mostly tests, generators and the release tool. In what the replay loads (the overlay and the restatements), it changes three things:
- **A new rule step, `Records.Unchanged`** (`model/Refusal.cs:189-197` at `570e848`; `:297-305` on `main`). An audited row now judges a field only when the write changes it. To know that, it calls the register's baseline reader, `a.Twin()`, at each disallowed value of an audited row.
  - Six guards call it, each at its field check: DMA `:560`, I2C `:529`, USART `:449`, RCC `:976`, SPI `:572`, timer `:425` at `570e848` (`:605`, `:581`, `:513`, `:1097`, `:682`, `:565` on `main`).
  - `Twin` is the guard's `Served`: its copy, or the stock model's read (timer: `() => Served(o)`, `GuardedSTM32_Timer.cs:73-74` at `570e848`; DMA: `GuardedSTM32DMA.cs:157-158`, whose `Served`, `:326`, reads `inner.ReadDoubleWord` for CR and the ISRs).
  - The minimal repro's `DMAR` writes never reach it: `RefusedDmar` (`GuardedSTM32_Timer.cs:356`) refuses first, and `RefusedField` returns before the rows for `DMAR` (`:412`). Two of the stretch's three repeating refusals do reach the step that calls it: `DMA_SxFCR.DMDIS` (the DMA's field check) and `TIMx_DCR.DBL` (the timer's).
- **Narrowed allow-lists:** 82 changed rows across six guards (RCC 55, USART 8, timer 8, SPI 5, DMA 3, I2C 3), 27 of them to explicit value sets. Two touch TIM1 on this path:
  - `TIMx_PSC.PSC[15:0]`: `Any` to `{ 0, 0x3f, 0xc7 }` (`GuardedSTM32_Timer.cs:717` at `570e848`; `:889` on `main`). This is the new first refusal, PSC = 0x29. The refused write leaves TIM1 at PSC 0xC7 with ARR then written 7 (F1, "The mechanism is open"). F1 rules out a faster time base: TIM1 runs slower, not faster.
  - `TIMx_EGR.UG`: `Any` to `{ 1 }` (`:662` at `570e848`).
- **A second `R` overload in the RCC guard** (`GuardedSTM32H7_RCC.cs`, the `computedBy` names), read only by the release. It changes nothing at run time.

**Not the cause, already measured:** every guard's start hook unsubscribes at the first start (RESULTS P1; `Records.SnapshotAtStart`, `model/Refusal.cs`; the timer's `CollectAtStart`), so a resume does not re-run them.

None of this is a finding yet. It is where step 0 looks first.

## The architect's rulings (ruled 2026-12-25)

- **(R1) No refusal moves.** The fix changes no refusal's rule, kind, text, citation, register, bit, condition or order, and no allow-list value. Every record of a refusing run on the branch is byte-identical to `main`'s but for `virtual_time` and `seq`, and those differ only if `main`'s own two runs differ.
- **(R2) The measurement uses a stretch that still refuses after #124.** #124 lets PSC = 0x29 through (`GuardedSTM32_Timer.cs` on its branch: `{ 0, 0x29, 0x3f, 0xc7 }`) and moves the DShot burst. So:
  - the bisect's reading is confirmed on a pre-#124 base (`b3b452e`, or `be7fecf`), with the replay kit as 1315's step 0 ran it;
  - the CI budget runs on a planted storm that refuses on the branch's own base.
- **(R3) A CI budget holds the fix.** It counts a planted storm's refusals per wall second, in enforcing mode, and fails under a floor. Step 0 sets the floor:
  - the good side passes with at least three times margin on the slowest runner class (1.53, `docs/roadmap.md:95`);
  - the mutant that puts the slowdown back fails with at least three times margin;
  - with less separation than that, it is a stop.
- **(R4) The storm is a planted ELF in a NEW `firmware/storm.rs`,** unless step 0 shows a monitor-driven storm reproduces the cost. The minimal monitor repro did not.
  - The existing `firmware/` files do not change: a byte change moves the bench ELFs' sha256s (`TVI-WO-1313.FEEDBACK.md:382`).
  - No ArduPilot bytes are committed (`AET-WO-4408` D1 (a)). If the storm needs ArduPilot's state, it uses CI's existing Sentinel-03 HSE fixture (`tests/1301/ci-enforcing.sh:3-5`, ELF `fc09d3d6…`), never a new ELF.
- **(R5) One case's wall is bounded.** The storm case takes at most about 120 s of wall on the good side, on CI's slowest class. A longer case is a stop with its numbers, not a longer shard.

> **What this is.**
> - **(0) Predictions, then measurement.** Commit `spike/1317/PREDICTIONS.md` before you measure. Predict, with a number where one is asked:
>   - the wall per refusal on `7c3399c` and `570e848`, enforcing and recorded, over the stretch, with the replay cut at 300 wall s as the bisect did;
>   - **where the wall goes, per refusal, on both sides.** Split it into:
>     - the guard's evaluation (the field checks and `Unchanged`);
>     - the pause (from `Refuse` to the machine paused);
>     - the kit's resume (its `RunFor` quanta: how many per refusal, and the wall of each);
>     - the guest's work per quantum (instructions, timer events, translation-cache flushes, whichever Renode can count without changing the run).
>   - which of `570e848`'s three changes carries the cost. Test each alone on `7c3399c`:
>     - `Unchanged` called, and nothing narrowed;
>     - PSC narrowed alone;
>     - EGR.UG narrowed alone.
>   - **Diagnostic builds may change a refusal** (a narrowing left out, for example). They live under `spike/1317/` only and never reach the fix (R1).
>   - whether a planted storm reproduces the ratio, and which: one that leaves TIM1 at a refused PSC with a small ARR, as Sentinel-03's does; one that refuses at an audited row's field check over and over; one that does both. Each refusal must be one that still refuses on the base (R2).
>   - the floor (R3), from the numbers.
>   - **Then measure on `b3b452e`, `7c3399c` and `570e848`, and post one table on the bus:** each probe, its prediction, its result, the wall per refusal and its split, and the cause, with its lines. **Then go on.** No stop, unless a flag-and-stop condition hits.
> - **(1) Build, one PR:**
>   - **The fix at the cause** step 0 names, inside the fence, under R1.
>   - **The storm:** `firmware/storm.rs` (R4), and a new sub-suite `tests/1317/storm.sh` with:
>     - a case that runs it enforcing and passes only if its refusals per wall second clear the floor (R3), printing the count, the wall and the floor on failure;
>     - a case that runs it recorded, as the cost's reference, judged by the same count of would-refuses;
>     - a case that checks the storm's records, by rule and count, against a pinned list, so the storm cannot pass by refusing less.
>   - **The mutant:** a row in `tests/mutants.tsv` that puts the slowdown back at its cause, killed by the enforcing case alone. If the cause has more than one line, one row per line.
>   - **The weights:** the new cases' measured weights appended to `tests/ci/times.tsv`.
>
> It is NOT:
> - a change to any refusal, rule, allow-list value or record grammar (R1);
> - a change to the replay kit, Aethelgard or Renode (each is a stop, below);
> - a memory budget (`TVI-WO-1310d`'s);
> - a re-run of 1315's DShot work.

## Amended 2026-12-26T06:35Z (architect, ruling step 0's flag-and-stop)

- **The cause is named, and it is outside the fence.** A refused PSC write is dropped (`RUL-08`), which leaves Renode's stock TIM1 at PSC 0xC7, ARR 7, CEN 1. In that state Renode's guest CPU thread costs about 45× per virtual second, in user time. The guard, the pause after a refusal and `Unchanged` are clear: the guest's bus accesses are the same on both sides (block c), and P2 holds. Evidence: the builder's local commit `7380221`, its blocks c and d.
- **Option (c) is refused:** letting a refused word still reach the stock model (`psc-pass`) measures fast, but it changes what an enforcing refusal is. It hides the refusal rather than fixing anything.
- **Ruled: (b), then (a).**
  - **(b) first, at most 60 minutes, read-only:** a guard-free Renode script (the stock STM32 timer at PSC 0xC7 against 0x29, ARR 7, with a CPU loop), committed with its numbers under `spike/1317/` and written up in FEEDBACK as a draft upstream report. The architect decides whether it goes upstream. If 60 minutes doesn't name the mechanism, say so and go on.
  - **Then (a):** R3 to R6 as written. The good storm leaves the timer cheap, and the mutant leaves it at PSC 0xC7, ARR 7, so the case catches the class: a refusal that leaves a stock model costly. Post step 0's storm numbers on the bus before building, as R3 asks.
- **The exit gate's second line ("on a pre-#124 base with the fix applied … at or below 1.25 times `7c3399c`'s wall") is struck:** the cost isn't this repository's to fix under R1. FEEDBACK and the release notes record the cause, quoting this amendment. The first line (the cause named) is met by step 0.
- **F16 (`c947e11`, built as this work order's first commit by the 2026-12-25 ruling on #122) stays on this branch** and ships with 1317's PR.

## Exit gate

- **The cause is named,** with the lines it is in and the measurement that shows it: on `570e848`, the cause's line put back alone makes the wall per refusal bad, and taken out alone makes it good.
- ~~**On a pre-#124 base with the fix applied,** Sentinel-03's HSE replay, enforcing, runs at or below 1.25 times `7c3399c`'s wall over the stretch, measured back to back. Its records match `main`'s, as R1 says.~~ Struck 2026-12-26T06:35Z (amendment above).
- **The storm's enforcing case passes on the branch and fails with the mutant.** Its recorded case and its records check pass.
- **The enforcing ArduPilot boots (HSI and HSE, `tests/1301/ci-enforcing.sh`) still pass,** with no new record. The armed run's wall, before and after, is in FEEDBACK.
- **Every new check has a killed mutant,** each killed by the check its row names.
- **`docs/work-orders/TVI-WO-1317.FEEDBACK.md`,** with every prediction scored, the table, the cost (lines, CI time), and a "For the next release's notes" list, even if it is empty. The full CI is green.

## Fences

- **Fence:**
  - `model/Refusal.cs`: `Records.Refuse`'s pause path and `Records.Unchanged` only, and only as the cause needs;
  - the six guards' field-check call sites of `Unchanged` and their `Twin` readers (`Acknowledges`' lambdas and `Served`), without changing a row of any `Fields` table;
  - a NEW `firmware/storm.rs`;
  - a NEW `tests/1317/storm.sh`, plus one row in `tests/spike.sh`'s `SUITES` table;
  - `tests/mutants.tsv` and `tests/ci/times.tsv`, append only;
  - `spike/1317/`, `docs/work-orders/TVI-WO-1317.FEEDBACK.md`.
- **Not:**
  - any `Fields` table row, refusal text or rule; `model/bench-checks.tsv`;
  - the existing `firmware/` files, `link.x` included;
  - `tools/`, `.github/`, `tests/ci/` but `times.tsv`, `tests/1301/`;
  - the steering documents, `README.md`, `docs/reviews/`, and Aethelgard.

## Flag-and-stop conditions

- **Step 0 does not reproduce the bisect:** `7c3399c` and `570e848` within three times of each other on wall per refusal.
- **The cause is outside the fence:** in the replay kit, in Renode or the stock models, in Aethelgard, or in a `Fields` row's value. Stop with the evidence and the options. Don't edit them.
- **The only fix that works moves a refusal or an allow-list value** (R1).
- **No planted storm reproduces the cost within R5's wall,** or the separation is under R3's margins.
- A CI ArduPilot boot gains a record or a refusal, or the armed run's wall rises over 10%.
- The bundle would pass ~2,500 changed lines (`docs/process.md` §3.4).

## Hot files

- **`model/GuardedSTM32_Timer.cs` and `model/GuardedSTM32DMA.cs` are #124's.** Edit them only after #124 merges, and merge `main` first.
- **`model/Refusal.cs` is every guard's owner.** No sitting work order holds it once #124 merges. If one does by then, stop and say which.
- **`tests/mutants.tsv`:** append only, ids `1317-01`, `1317-02`, ….
- **`tests/spike.sh`:** one `SUITES` row (`TVI-WO-1316` R1), nothing else.
- **`tests/ci/times.tsv`:** append only.

## Working conditions

- **The owner's direction (Scotty, 2026-12-25):** more builders, larger per-builder chunks ending in one PR, quality not traded. The adversarial pass, the reduction pass, mutants and CI all stand.
- **Furnace:**
  - every container through `~/bin/capped-run`, at nice 10, one at a time;
  - none started while the host has under 16 GiB available;
  - full gates under the suite lock (`flock -o`).
- **Measure wall back to back, on one host, and give the load with each figure.** Furnace's load ran 12-41 through 1315's runs (RESULTS, line 3). A wall ratio taken at different loads is not a result.
- **A bad replay runs for hours.** Cut each run at a fixed wall, as the bisect did, and count what it reached.
- **The bus:** `~/.cache/aet-bus/<session>.md`, with notes for the architect to `architect.md`. The table is a note there. Read the architect's notes; don't only watch GitHub (`docs/process.md` §10).
- **Push:** mint the token, `chmod 0600` it, push with `gh-write`, then revoke it. Never merge.
