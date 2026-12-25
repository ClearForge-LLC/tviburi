# TVI-WO-1312 (1): predictions, before measurement

Written 2026-12-24T14:30Z by `tvi1312` on `main` at `1f6dfd4`. These are committed before any of the measurements below are run.

## Seen before these predictions (orientation, not predictions)

These came from reading the code and GitHub's read API while orienting. They are recorded here so that none of them reads as a prediction later.
- The repository is public. `main` is protected by three rulesets:
  - no force-push or deletion;
  - a pull request with one approval;
  - tags only by org admins and `clearforgekey`.
  
  No ruleset requires a status check, so `ci` is not required by GitHub.
- The releases:
  - v0.1.0: `immutable: false`, uploaded by a user account;
  - v0.2.0 and v0.3.0: `immutable: true`, by `clearforgekey[bot]`.
- Aethelgard `main`'s `container/IMAGE` is `aethelgard-tools@sha256:5072d92f…`, set by Aethelgard #442 on 2026-11-30 ("the image carrying Tviburi v0.1.0"). Tviburi pins `1e0ab105…` (`tests/spike.sh:17`, and copies in `spike/2100/consumer-boot.sh:10` and `spike/1300d/out/f14-ab.sh:6`). **F26's drift is live, not latent.** The ArduPilot image pin (`tests/1301/ci-memory.sh`, 1310's file) equals Aethelgard's `container/ARDUPILOT-IMAGE`.
- **F18:** the inventory subagent's report arrived at about 14:28Z, before this file was committed. So F18 has no prediction. Its figures are spot-checked in the results instead.

## Predictions

| # | Finding | What is run | Predicted |
|---|---|---|---|
| P1 | F15 | `tviburi-route classify` built from a copy of `main` whose `is_docs` returns `true` for every path, on a change list that holds `tools/tviburi-route/src/main.rs` | `class=docs`, exit 0. On that class, `ci.yml` requires every shard to be `skipped`. |
| P2 | F16 | GitHub's artifact list for `release.yml` runs | At least one `tviburi-release-<sha>` artifact comes from a `pull_request` run, and its `<sha>` is that PR's base, not its head. |
| P3 | F16 | Each tag rebuilt from `git archive <tag>` in its own pinned image (all three tags pin `1e0ab105…`), by that tag's `scripts/build-release` | The tarball's sha256 equals the published asset's digest for v0.3.0 and v0.2.0. v0.1.0 also matches, with the least confidence (a hand upload). |
| P4 | F16 | GitHub's attestations API for v0.3.0's asset digest | No attestation. |
| P5 | F24 | The `killed <id> by: <first FAIL>` lines of the last green `main` run's shard logs | Every mutant is killed, and 1 to 20 are killed by a `FAIL` from a case outside the row's test list, or by a wrapper's "exited N with no verdict" line. |
| P6 | F24 | A planted sub-suite case that runs no check and exits 0, through its `t_<suite>` wrapper | `spike.sh` exits 0 and prints `RAN <case>`. On `main`, the number of real cases with zero `ok` lines is 0, so the hole is latent. |
| P7 | F24 | `adc-rate2` and `i2c-nackpll` run 10 times each on `main`, with the load average recorded | 0 failures. And by arithmetic: probes one ADC cycle (62 ns at 16.125 MHz) either side of rate2's EOC no longer separate 395.5 cycles from 396, so widening rate2 as the audit worded it loses what the case is for. |
| P8 | F25 | `tviburi-release verify` on `main`'s release directory: (a) with `Evil.cs` added; (b) with the tarball removed | `VERIFY PASS` both times. |
| P9 | F25 | `tviburi-check` on a log whose `end` record names another `model_version`, and on one whose witness `guard` names another guard's class | Both pass. |
| P10 | F26 | `sha256sum` of `Renode.dll`, `Infrastructure.dll` and each `pins.tsv` `stock` file in `5072d92f`, against `pins.tsv` | All equal, because the image moved only to carry Tviburi v0.1.0. A release built in either image would therefore be byte-identical. |
| P11 | F18, the image | `python3 --version` in `1e0ab105` | Present, some Debian 3.11 or later. |
