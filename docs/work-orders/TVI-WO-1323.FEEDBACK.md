# TVI-WO-1323 FEEDBACK

**What this closes.**
- **(A)** The consoles of a failing CI shard were deleted before anyone could read them: `tests/mutants.sh` removes every row's spike outputs right after its verdict. They are now kept, for the failed job's artifact.
- **(B)** 1322's review backlog: the two fail-open listings in `tests/spike.sh`, the lint's unseen spellings, `has`'s negative control, and `has` on an empty console.

Built on `wo/tvi-1323-keep` from `b6c0403`, with main `adbaab8` merged (#136, #146), as ruled on 2026-12-28 at 17:00Z and 17:40Z.

## Step 0

- **The rm.** `tests/mutants.sh:207` is `rm -rf "${work:?}/$id" "$work"/spike.*`. It removes the mutated tree and the row's spike outputs, which hold every `renode.out`. `$work/$id.log` stays.
- **The nested oomrt path on CI** (from run 52098413418, shard 10):
  - top-level spike work: `$RUNNER_TEMP/tviburi/spike.aYs3kv`;
  - mutverdict's nested mutants work: `…/spike.aYs3kv/mutants.42ZMQG` (`spike.sh:987`, `TVIBURI_SCRATCH="$work"`);
  - oomrt's console: under `…/mutants.42ZMQG/spike.*/pwr.*/`, removed by the nested run's own rm right after its verdict.
- **The verdict.** That run printed **`killed oomrt by: pwr-second`**, which is the same as the row's expect column. The accepted rule (keep a row not killed by its label) would have dropped exactly the console wanted. I posted that as a STOP (see "Misses of mine"), and the corrected shape was ruled at 17:00Z.

## What was built

### (A) The keep

- **`tests/mutants.sh` `keep()`:**
  - With `TVIBURI_KEEP=DIR` set, before the rm, a row's `renode.out` files, `*.oom` sign files and its log are copied, gzipped, under `DIR/<basename of its work>/<id>/`.
    - The basename keeps a nested run's ids apart from the top level's.
    - Fixture trees (`*.tree`), nested runs (`mutants.*`) and `src` are pruned.
  - A row not killed is kept always. A killed row is kept only with `TVIBURI_KEEP_KILLED=1`.
  - **`DIR/kept.tsv`** lists each file, `kept` or `skipped`, with its id, path and bytes. A file over 32 MiB, or one that would take the total kept past 256 MiB, is skipped.
  - A failed gzip leaves no partial `.gz`.
  - `keep` runs in a `||` list, followed by `|| true`, so it cannot stop the run.
  - With `TVIBURI_KEEP` unset, nothing changes.
- **`tests/spike.sh` t_mutverdict:** the nested call passes `TVIBURI_KEEP_KILLED=1` only when `TVIBURI_KEEP` is set. Its planted rows, oomrt among them, are always kept on CI.
- **`tests/ci/shard.sh`:** writes `DIR/runner.txt` with `cpu <model>` and `mem <MemTotal>`. Both the job log's cpu line and this file read the CPU through `runner_cpu` (`tests/1201/runner-class.sh`), the repo's one reader.
- **`.github/workflows/shard.yml`** (the only workflow diff):
  - the shard step gets `TVIBURI_KEEP="$RUNNER_TEMP/keep"`;
  - one new step, `if: failure()`, uploads `${{ runner.temp }}/keep`:
    - action `actions/upload-artifact@cf430e0` (v7.0.2, `release.yml`'s pin);
    - name `renode-out-shard-<K>-<run_attempt>` (the suffix approved at 17:40Z: upload-artifact refuses a name that already exists, so "Re-run failed jobs" would lose its evidence);
    - `retention-days: 7`, `if-no-files-found: ignore`.
  - No permission beyond `contents: read`.
- **New test `keep`** (about 25 s): a planted tree with two rows of pwr.sh's planted `quoted` case, which runs no Renode.

  | Check | What it holds |
  |---|---|
  | `kept` | the not-killed row's console, sign file and log are kept; the fixture tree's console is not; the killed row's nothing |
  | `total` | eight 31 MiB (sparse) consoles kept; the ninth skipped at 256 MiB |
  | `killed` | the killed row's console is kept with the flag |
  | `filecap` | a 40 MiB console in the killed row is skipped (only the file cap can skip it) |
  | `unset` | nothing kept anywhere |
  | `runner` | `runner.txt` from shard.sh's own line |

  The two caps sit in separate runs, so neither result depends on `find`'s order.

### (B) 1322's backlog

1. **The fail-open listings.**
   - t_guards' `copies` and t_splitline's `raw` checks capture their listing, then judge it (`nocopies`, `rawnone`).
   - t_pipes plants each from the tree's own text, past the pipe's 64 KiB, pinned to one CPU: refused 50 of 50, each with a clean control.
   - The old form restored (1323-01, 02) gives `pinned: 0 of 50`.
2. **The lint (`bare`) is GNU `grep -P` now.**
   - **Writers:** a console, monitor-output, `tr -d`, `starts`, an `ls -l`, a loop, `raw`, a `grep -r…l` listing.
   - **Then any stages.** A stage that writes one line after reading to its end is exempt: `tail -n1`, `wc`, `grep -c`, `sed -n Np`. `sort` and a longer `tail` are flagged.
   - **Then `grep -q` in any spelling:** `-m 1 -q`, `-e a -q`, `--quiet`/`--silent`, `egrep`/`fgrep`, `|&`.
   - A leading word boundary means `restarts` is not `starts`.
   - **Converted in the tree:**
     - rcc.sh's othermux filter line became `has othermux -q "^Q adc12:.*per_ck's mux…"`; rcc-othermux passes.
     - splitline's one-line positive read became a plain exit status.
   - Its plant holds 16 flagged forms and 6 safe ones.
3. **`has`'s plant** has a negative control: a console without the line fails.
4. **`has` on an empty console** gives grep no line, as the pipe did. That was my call, accepted at 17:40Z. `if [ -n "$c" ]; then grep … <<<"$c"; else grep … </dev/null; fi`, so `-v`, `-c` and `-x ''` answer as before, and nothing is refused. New check: `hasempty`. For a non-empty console the command and its status are unchanged.

### Mutants

- 1323-01 to 19, with 1322-06 and 07 re-anchored on the new text.
- All 21 were killed, each by its own label: pipes:pinnedcopies, pinnedraw, has ×2, hasempty, lintplant ×7, then keep:kept ×4, total, killed, filecap, runner, unset.
- They were run on 2027378 (1323-01 to 18, 1322-06/07) and on eb27edf (1323-11 to 19), and again in the gate's full shard.

## Misses of mine

Each was posted on the bus before it was corrected.

1. **The accepted keep rule would have missed the case it was for.**
   - My proposal said nested rows "differ from their expect column by design, so they are always kept".
   - #136's draw read `killed oomrt by: pwr-second`, which matches. I hadn't checked the real verdict before claiming it.
   - Found at step 0, and ruled at 17:00Z as `TVIBURI_KEEP_KILLED`.
2. **The caps plant expected 9 kept consoles; there were 10.** The planted `quoted` case leaves its own `quoted/renode.out`. The code was right and the expectation was not. The plant now names its files.
3. **1323-11 and 1323-16 read ALIVE.** spike.sh runs `set -euo pipefail`, and two unguarded captures in t_keep aborted the run instead of failing the check:
   - `ka=$(cat …/kept.tsv)`;
   - `rl=$(grep -F … shard.sh)`.

   Fixed in aca1e69 with `|| true` and a `[ -n ]` guard; t_pipes' `lists` capture was guarded the same way.
4. **The lint's exemption list was partly false (the adversarial pass).**
   - It exempted `sort` and any `tail` as "writes once", but `| sort | grep -q` and `| tail -n +2 | grep -q` take SIGPIPE: 141, 3 of 3.
   - No such form was in the tree.
   - Now only one-line stages are exempt, and both forms are planted as flagged.
5. **pinnedcopies killed 1323-01 for the wrong reason (the adversarial pass).**
   - Its tree had no `.github`, so `grep -r` exited 2, and under pipefail the old form passed at any size. With one copy it was rc 0, re-measured.
   - The plant's "listing past a block" mechanism was not what killed the mutant.
   - Both plant trees now have `.github`. 1323-01 reads `pinned: 0 of 50` by SIGPIPE.
6. **The WO's "none when unset" had no check** until eb27edf, found reading the merged WO against the build.
   - I stopped my first gate within two minutes and restarted it after the fix.
   - (My bus post first said "12 minutes in"; the log says 17:42 to about 17:44Z. Corrected there.)
7. **I wrote that mutverdict's nested set has 21 planted rows; the gate kept 23.** All 27 runs kept the same 23 ids. main's merge did not change that table, so I miscounted. I posted it before correcting F2.
   - In the same note I also called t_mutstale's keeps unpredicted. F2 had already predicted them, so I corrected that on the bus too.

## Findings

- **F1. A job timeout uploads nothing.** shard.yml's job has `timeout-minutes: 60`. A timeout is a cancellation, where `failure()` is false, so the upload step does not run. Even with `|| cancelled()`, the row in flight would not be kept, since `keep` runs after a verdict. Known limit, kept as ruled.
- **F2. TVIBURI_KEEP reaches more than mutverdict.**
  - t_mutstale's nested runs inherit it, and its `live-row` is ALIVE by design, so it is kept on every CI shard that runs mutstale.
  - The 26 mutants.tsv rows whose test is `mutverdict` each run the nested set with the flag, keeping its 23 planted rows. (My draft said 21; the gate measured 23. Miss 7, posted.)
  - Measured in the gate: 4.7 MB raw per shard, under 2% of the cap. It is clutter, not a budget risk.
  - A follow-up could add `-u TVIBURI_KEEP` to t_mutstale's two nested calls (`tests/spike.sh:909`, `:921`). It was left as gated: the change would cost another 4 h gate to save 5 KB.
  - The WO's flag-and-stop ("kept files on a green shard exceed the cap", or mutverdict's set not the small planted set) did not trigger: see Gate.
- **F3. The lint still holds forms, not every shape.** Not flagged, and none in the tree:
  - `done <f |` and `{ …; } |`;
  - `command grep` and `LC_ALL=C grep`;
  - `tr -s` and `tr -cd`;
  - a quoted `|` before `-q` (`grep -E 'a|b' -q`);
  - a pipe split across lines.

  A general guard would need a parser, as 1322's F3 said.
- **F4. Pre-existing, not in this diff.**
  - `scripts/tviburi-spike:38` pipes `renode --version` into `grep -qxF` under pipefail. It could race only if Renode wrote the matched line before others, unflushed; that would be a spurious refusal (fail closed). Speculative, not run here.
  - `rawnone` and `nocopies` pass when grep errors with no output, as the old forms did.
- **F5. 1322's F1 is still open.** The 15 `| head` / `grep -m1` sites under pipefail remain counted, not classified.
- **F6. Live acceptance.** #136 merged on 12-28 (`2af141e`, green on AMD EPYC 9V74), so the live acceptance is no longer #136's next draw. It is the next red shard of any PR: its `renode-out-shard-<K>-<attempt>` artifact must hold the failing rows' consoles (oomrt's, if that is the failure) and `runner.txt`. The upload has never run; a passing suite is not evidence it works.

## Adversarial pass

A fresh subagent (Opus), read-only, on b6c0403..aca1e69.

- **No blockers.**
- **Fixed in 2027378:**
  - the lint's exemption list (miss 4);
  - the copies plant's `.github` (miss 5);
  - t_keep never checked a kept `*.oom` or the prune list (1323-17, 18);
  - a `zcat | grep -q` of my own in t_keep, now captured;
  - a partial `.gz` on a failed gzip;
  - the artifact name on a re-run;
  - a loose "no container" comment.
- **Recorded:** F1 to F4.
- **Clean:**
  - `keep` runs after every non-killed verdict (ALIVE, WRONG, BROKEN) and before the rm, never for STALE.
  - It cannot stop mutants.sh, and reads nothing from the outer loop's stdin.
  - Row ids are safe as names.
  - The caps are in bytes, and the cap checks do not depend on find order.
  - The `env -u … ${TVIBURI_KEEP:+…}` form behaves in both states.
  - `has` is unchanged for every caller, and the rcc.sh rewrite has the same meaning.
  - The lint returns 1 on the tree and exactly the planted lines, and each lint mutant changes its output.
  - Every anchor on the changed files is unique.
  - The upload-artifact SHA is tag v7.0.2.
  - The shard step's failure on a mutverdict case does reach the upload step.

## Gate

On eb27edf, which is main `adbaab8` merged, under the suite lock, 17:47 to 21:36Z. The shard step ran with `TVIBURI_KEEP` set, as CI's does.

| Step | Result |
|---|---|
| `tests/ci/route.sh origin/main` | rc 0, 19 s: 762 tracked files, 146 documentation, 0 failures |
| `tests/ci/shard.sh 1 1` | rc 0, 13228 s: 627 cases, 1114 mutants; cases exit 0, mutants exit 0; recorded 1741 of 1741 planned |
| `tests/1201/test-budget.sh` | ALL PASS, 168 s; planted-256-MiB refused by `budget`, medians 271956 KiB apart |
| `tests/1301/ci-memory.sh origin/main HEAD` | PASS, 169 s: medians main 756990 KiB, branch 760580 KiB (+3.5 MiB). One branch boot (794308 KiB) fell outside its side's window and was left out of the median. |
| build-release, `tests/1301/ci-enforcing.sh` | ENFORCING PASS, 134 s: `sha256:d6271e75f4a9c360c4ab6309d5ac7628732d1570bb6bee3d0161c3bb3e05373b`; the plant refused in three guards (34 instances, 0 problems) |

There were 0 null bytes in the shard, ci-memory and enforcing logs.

**The keep, end to end.**
- `runner.txt` holds `cpu Intel(R) Core(TM) Ultra 7 265K` and `mem 63771364 kB`.
- `kept.tsv` lists 1114 kept and 0 skipped: 4,700,472 bytes raw, 710 KiB gzipped on disk by apparent size (12 MiB by blocks).
  - **t_mutverdict:** 27 runs (the 26 rows plus the case), each keeping the same 23 planted ids. That is 1105 files, 4,695,222 bytes.
  - **t_mutstale (F2):** 8 runs keep `live-row`, and one also keeps `stale-row`. That is 9 files, 5,250 bytes.
- No ALIVE row of the real table was kept, because none survived.
- Total: 1.8% of the 256 MiB cap. The largest file is 28,387 bytes.

## Reduction pass (diff)

A fresh subagent, read-only, on b6c0403..aca1e69. All five proposals were applied in 2027378:
- `shard.sh`'s two CPU seds became `runner_cpu`, so the CPU readers went from 3 copies to 1;
- three restating comments went: t_pipes' hasempty, t_keep's spec (it stays in mutants.sh) and shard.yml's shard-step comment;
- "for 7 days" left the step name (`retention-days` says it);
- a dead `env -u TVIBURI_MUTANTS` went.

Reported, not removed:
- t_keep's planted-case `sed` and t_mutverdict's differ in body, so sharing them would need a new helper;
- the six one-line `tar` tree copies.

Reduction pass (diff): −2 net · 5 duplicates removed · 1 dead path removed · 0 protected kept · 2 findings above (reported only)

## Release notes

- A failed CI shard now uploads `renode-out-shard-<K>-<attempt>`, kept 7 days. It holds the Renode consoles, OOM sign files and logs of every mutant row not killed, plus every row of mutverdict's nested run, and the runner's CPU and memory.
- `tests/spike.sh`'s two fail-open listings are captured.
- The pipe lint catches every `grep -q` spelling found so far.
