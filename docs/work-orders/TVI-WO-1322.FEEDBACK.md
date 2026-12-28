# TVI-WO-1322 FEEDBACK

**The cause, with evidence.**
- Under `set -o pipefail`, `writer | grep -q PATTERN` races: `grep -q` exits at its first match, and a writer that still has output to write takes SIGPIPE (exit 141). `pipefail` then fails the pipeline with the line present, or, under a leading `!`, passes it in exactly the state the check forbids (`set -o pipefail; ! yes | grep -q y` gives 0).
- 1320 F11 named two such sites. Step 0 found 47, and the passes found one more. Four of them failed open (C below).
- With the matched line 1.2 MiB before the end and the pipeline pinned to one CPU, the pipe form failed 200 of 200 through `tr` and through `scripts/monitor-output`. The captured form failed 0 of 200.

## What was built

All on `wo/tvi-1322-pipefail`, as ruled 2026-12-27T11:15Z (1) (Amendment 1).

- **C, the fail-open sites, first:**
  - `tests/spike.sh` t_held: `held_lint` (both halves of the held-pipe lint) and `holders` grep a captured listing.
  - `tests/1300/rcc.sh`: `notswitched` captures othermux's per-mux misses before judging them. This is the fourth site (see "Misses of mine").
- **A:** `tests/1301/ci-enforcing.sh`'s GC-pin loop and `tests/1301/ci-memory.sh`'s GC-pin line capture the console. A missing console still fails the first and reads "unpinned" at the second, as before.
- **B:** `tests/console.sh` is the guard suites' one `console`, `has` (capture, then grep) and `readout`. Every tests/13xx suite, `tests/1311/enable.sh` and `tests/1315/dshot.sh` source it.
  - 39 `console NAME | grep -q…` became `has NAME -q…`.
  - dshot's `passed()` and splitline's `through` check went the same way, so the lint can hold everywhere.
  - 10 copies of `console()`, 10 of `readout()` and enable.sh's spelling of the monitor-output path are gone.
- **Tests, in `tests/spike.sh`:**
  - `pinned N CMD` runs CMD N times, each in a subshell pinned to the first CPU of `Cpus_allowed_list` (never a literal), and writes `pinned: K of N` to the log.
  - Every plant puts its line 1.2 MiB before the end, or the bad line first in a listing over 1.2 MiB, and must pass 50 of 50 pinned:
    - held: `pinnedlint` and `pinnedholders`;
    - the new test `pipes`: `has`, `enforcing`, `memory` and `notswitched`.
  - Each plant runs its site's own text from `$src`: the A sites and `notswitched` by extracting the line or loop, and t_held's and t_pipes' functions by an `eval` of `$src/tests/spike.sh`'s one-line definitions, each checked to be found.
  - The A plants and `notswitched` also have a control, an input without the line or without misses, so none is vacuous.
  - `pipes`' `lint` refuses six bare forms in scripts/, tests/ and bench/: a console, monitor-output, `tr -d`, `starts`, an `ls -l` or a loop piped into `grep -q`. `lintplant` holds each form, and neither a captured read nor the safe readout form.
- **Mutants:** 1322-01 to 08 each restore one pipe (07 drops the lint's console form). Each is killed by its own plant at `pinned: 0 of 50`, while every other plant in the same run stays at 50 of 50.
- **Nothing any check accepts changed.** The held lint's `\$` became `[$]`: the same regex, without the escapes a mutant row would need.

## Step 0 (main 73f4cf2)

Sweep: `git grep -E '\|\s*(grep|rg|ugrep)[^|]*\s-[a-zA-Z]*q'` outside docs. That is 91 lines in 21 files. Then pipelines split across lines, and the workflows (none). `pipefail` is per shell: `tests/ci/image-pin.sh` runs under `sh`, and `spike/1150/release/consumer-check.sh` is standalone, so neither is a site.

**The rule.** A site can race when the stage writing into `grep -q` can still write after grep exits. It cannot when every earlier stage reads to EOF and the last writes once, or when the writer survives a closed pipe.

**Can race:**

| | sites | direction |
|---|---|---|
| A | `ci-enforcing.sh:115`, `ci-memory.sh:174` (`tr -d '\r' <console`) | false red (:174 a false "unpinned") |
| B | 39 `console NAME \| grep -q…` in rcc (12), adc (7), i2c (4), gpio (3), timer (3), usart (3), dmamux (3), dma (2), flash (1), pwr (1) | false red |
| C | `spike.sh:1139` ×2 (`! starts \| grep -q`), `spike.sh:1144` holders(); rcc.sh:197 (found later) | false GREEN |

**Measured:**
- 1314 measured timer-registrations at 16 of 200, unpinned.
- pwr registrations (a 12.8 KB console), `console | grep -q`: 3 of 500 pinned.
- `starts` writes 4170 bytes, one past a 4096-byte block. The planted pipe form passed a `/dev/null` start 50 of 50, and dropped a holder 50 of 50.

**Cannot race (structure):**
- `console X | grep -A1 -x M | tail -n1 | grep -qx V`, about 40 readout and `after` forms: 0 of 500 pinned.
- `| grep -c … | grep -qx N`; `bench/twin.sh:26`; `spike/1320/plants.sh:13`; `tests/1316/harness.sh:25`.
- spike.sh's `rs` (cat of a small file), its tr/paste one-liners and `:1221`.
- `timer.sh:135` and `usart.sh:162`: the upstream grep is held to one line by the check before it.
- `dshot.sh:70`: its match is the console's last line, 0 of 500 pinned. Converted anyway, for the lint.
- `scripts/tviburi-spike:38` (`renode --version | grep -qxF`): in the pinned image, Renode exits 0 into a closed pipe (5 of 5 with `| true`), and 0 of 200 pinned.

No `tests/mutants.tsv` row was anchored on a racing line, so none went STALE.

## Misses of mine

Each was posted on the bus before it was fixed.

- **Four of the seven mutants were ALIVE on 7c03043:** every row in `tests/spike.sh`.
  - `tests/mutants.sh:140` runs the harness's own `$here/tests/spike.sh` on the mutated tree. A mutant inside spike.sh reaches a check only through code spike reads from `$src`, as mutverdict's nested runs do.
  - My hand check had run the mutated copy's own spike.sh.
  - Fixed in 9860f4a: the `eval` of `$src`'s definitions, as above.
- **Step 0 missed a fail-open site, `tests/1300/rcc.sh:197`.** The adversarial pass found it.
  - othermux's check was `! for p in …; do has … || echo "miss $p"; done | grep -q miss`. With two misses or more, grep exits at the first, the loop's next echo takes SIGPIPE, and the `!` passed the check (the pass's repro: 3 of 3).
  - Step 0 classed the line by its inner `console | grep -q`, which it converted, and missed the outer pipe, whose writer is a loop.
  - A sweep for loop and group writers (`done`, `)`, `}` into `grep -q`) finds no other.
  - Fixed in a509cdc: `notswitched`, its plant, 1322-08, and the lint's loop form.

## Findings

- **F1. `| head` and `grep -m1` under `pipefail` share the mechanism.** There are 15 sites in pipefail scripts:
  - `bench/run.sh:349`;
  - `bench/selftest.sh:212, 220, 235, 277`;
  - `tests/1201/test-budget.sh:80, 89, 121, 122`;
  - `tests/1301/ci-memory.sh:150`;
  - `tests/mutants.sh:85, 168, 179, 181, 201`.

  They were counted and not classified (ruled: FEEDBACK). Several sit inside `$( )` with `|| true`, or after a `{ …; } ||`, which may mask the status; each needs reading.
- **F2. `spike.sh`'s `! raw | grep -q .` (splitline's lint, `:886` on this branch) and `! grep -rIlE … | grep -v … | grep -q .` (`:859`) fail open, in the broken state only, at many violations.**
  - Their writers are block-buffered `grep -n` and `grep -l` listings, empty when the tree is clean.
  - Once a broken tree's listing passes one 4096-byte block (about 30 `raw` violations), the second write can take SIGPIPE and the `!` passes.
  - Ruled: FEEDBACK, not fixed here. The fix is the same capture.
- **F3. The lint holds the forms found, not every shape.** It is a one-line regex. It misses:
  - a writer split from its `grep -q` across lines;
  - a filter between them (`console x | sed … | grep -q`);
  - `cat file |`, `printf "$big" |` and `renode … |` writers;
  - a `-q` after the pattern, `--quiet`, `command grep`, `egrep`/`fgrep`/`rg`.

  `starts` is unanchored, so `restarts | grep -q` would be flagged, a harmless false positive today. It does not scan `spike/` or `ci/`, which hold no such site now. A general guard would need a parser; that is a scope question, not this WO's.
- **F4. F11's idle figure was measured through the wrong grep.** The tool shell's `grep` here is a function that runs ugrep, so 1320 F11's "0 of 200 idle" ran on ugrep, not on the GNU grep the scripts use. Re-measured with GNU grep 3.12 on a 16.7 MB synthetic console with the line in its last 8.8 KB: 0 of 200 idle, the same figure.
- **F5. A captured console holds the whole file in memory, and a here-string larger than the pipe buffer goes through `$TMPDIR`.**
  - The largest console measured was 19 MB, with no NUL bytes, and it captures and matches in about 0.3 s.
  - An unwritable `$TMPDIR` would fail the check closed (rc 1, measured by the adversarial pass).
  - A console with NUL bytes would make bash warn `ignored null byte`. The gate's logs are checked for it (Gates).
- **F6. Out of scope, by the reduction pass.** spike.sh:543, 602 and 1282 each capture `monitor-output` into a local named `console`. They are race-safe, but they are a third spelling of console.sh's one line. Using `console` there would make spike.sh source tests/console.sh, a new coupling. The three 1.2 MiB plants (held's two, t_pipes' `plantcon`) differ in shape, so merging them is a design call.

## Adversarial pass

A fresh subagent, read-only, on 73f4cf2..a0a5d3b.
- **Found and fixed:**
  - rcc.sh:197 (the fourth fail-open site, above);
  - `bare`'s own-text guard passed an empty match (a here-string of "" counts one line); it now tests `-n` first.
- **Found and recorded:** the lint's false negatives and the unanchored `starts` (F3); F2's broken-state race.
- **Clean:**
  - `has` keeps the old pipe's exit status, with or without `!`. Every caller uses `-q` or `-qx`. The here-string's newline cannot change a `-x`/`-q` result.
  - No `c` or `has` collision.
  - `Cpus_allowed_list` forms `0-3`, `1,3` and `2` give 0, 1 and 2. A missing `taskset` fails the plants closed.
  - Each plant's non-vacuity guard.
  - All mutant anchors unique after decoding.
  - No self-match.
  - No other racing writer in the tree.

## Gate

The full local pre-push gate ran on a509cdc, under the suite lock, from 11:41Z to 15:23Z (3 h 42 min). Every step exited 0:

| Step | Result | Time |
|---|---|---|
| `tests/ci/route.sh origin/main` | 753 tracked files, 143 documentation, 0 failures | 17 s |
| `tests/ci/shard.sh 1 1` | 623 cases, 1093 mutants; cases exit 0, mutants exit 0; recorded 1716 of 1716 planned | 12840 s |
| `tests/1201/test-budget.sh` | ALL PASS; planted-256-MiB refused by 'budget' (the medians 259282 KiB apart), the plant in 5 of 5 branch boots | 184 s |
| `tests/1301/ci-memory.sh origin/main HEAD` | PASS: main median 764280 KiB, branch 760872 KiB (−3.3 MiB); one branch boot (707576 KiB) fell outside its side's window and was left out of the median, as the check intends | 168 s |
| build-release, then `tests/1301/ci-enforcing.sh` | release sha256:a79e7146…537e74a; ENFORCING PASS; the plant was refused (34 instances, 0 problems), naming RCC MCO1, DMA1 FEIE and GPIOA PA5 AF6 | 121 s |

"ignored null byte" warnings: 0 in each of the shard, ci-memory and enforcing logs (F5).

All eight 1322 rows are among the 1093 mutants, and each was killed again in this run by its own label (held:pinnedlint twice, held:pinnedholders, pipes:enforcing, pipes:memory, pipes:has, pipes:lintplant, pipes:notswitched).

## Reduction pass (diff)

A fresh subagent, read-only, on 73f4cf2..a0a5d3b. Applied in a509cdc: `readout`'s 10 identical copies moved into tests/console.sh, and enable.sh now sources it (its own monitor-output spelling gone). Kept, with reasons:
- the two `own=$(grep …); eval "$own"` lines (different patterns and counts; a shared helper would add a mechanism);
- the `enf` guard (without it, an empty extraction would pass);
- the rationale comments at each site (prose; listed for the owner, not cut).

Reduction pass (diff): −8 net · 11 duplicates removed · 0 dead paths removed · 0 protected kept · 2 findings below (F6)

## For the next release's notes

- No check pipes into `grep -q` a writer that can outlive the match. Under `pipefail` such a check could fail with its line present, or (under `!`) pass in the state it forbids. Four lints and checks that could pass falsely now judge a captured listing.
- The guard suites' `console`, `has` and `readout` are one file, `tests/console.sh`.
