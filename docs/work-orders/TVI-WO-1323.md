# TVI-WO-1323: keep a failing runner's Renode console, and close 1322's review backlog

**Repo:** `ClearForge-LLC/tviburi` · **Base:** `main` at `b6c0403`.
**Branch:** `wo/tvi-1323-keep`.
**Author:** Claude (architect) · **Builder:** `tvi1309`, standard tier, with an adversarial pass and a reduction pass.
**Cadence:** one stage, one PR. **Token:** `workflows=true`, for `.github/workflows/shard.yml` only; the PR body names that diff.

**Why.**
- **(A) The evidence is deleted before anyone can read it.** `TVI-WO-1319` (#136) failed shard 10 on two CI draws of run 52098413418 with `killed oomrt by: pwr-second`: Renode died with neither runtime-OOM text, so `oomed` (`tests/mutants.sh`, `TVI-WO-1320`) found nothing. Ten of ten local runs read `BROKEN oomrt`, and main's shard 10 was green three times. `tvi1311` found that both red draws ran on an Intel Xeon 6975P-C runner and the three green draws on AMD EPYC: a hypothesis, not shown. 1320's FEEDBACK "Misses of mine" 4 records the same mode as unproven. It can't be settled, because `tests/mutants.sh:207` (`rm -rf "${work:?}/$id" "$work"/spike.*`) deletes every row's consoles right after its verdict, so an upload on failure finds nothing.
- **(B) 1322's independent review left a backlog** (roadmap row of 2026-12-27, #145).

> **What this is.**
> **(A) The keep** (step 0 and the builder's STOP, ruled 2026-12-28T17:00Z):
> 1. **`TVIBURI_KEEP=DIR`:** before the rm at `mutants.sh:207`, a row not killed by its expected label has its `renode.out` files and its verdict and log files copied, gzipped, to `DIR/<basename of its work>/<id>/`. The basename keeps a nested run's ids apart from the top level's.
> 2. **Caps:** per file and per directory (proposed 32 MiB and 256 MiB). A console has measured 19 MB.
> 3. **`TVIBURI_KEEP_KILLED=1`** also keeps killed rows. It is set only by `t_mutverdict`'s nested call (`spike.sh:987`), and only when `TVIBURI_KEEP` is set. Its planted rows, `oomrt` among them, read `killed` in exactly the failure we're chasing, which is why a "not killed" rule alone would miss it (the builder's own catch at step 0). Top-level killed rows are never kept.
> 4. **The machine:** the runner's CPU model name and `MemTotal`, written once per shard into `DIR`.
> 5. **Unset** (Furnace, local), nothing changes.
> 6. **`shard.yml`:** `TVIBURI_KEEP: ${{ runner.temp }}/keep` on the shard step, and one `if: failure()` step that uploads it with `actions/upload-artifact` (pinned to the SHA `release.yml` already uses), named `renode-out-shard-<K>`, with `retention-days: 7` and `if-no-files-found: ignore`.
> 7. **Tests:**
>    - a planted mutants tree with an ALIVE row and a killed row: only the ALIVE row is kept with `TVIBURI_KEEP`, both with `TVIBURI_KEEP_KILLED` too, and none when unset;
>    - the caps;
>    - mutants for the keep dropped, the condition inverted, and the flag ignored, each killed.
>
>    The upload itself is proven only by a real red run. That is live acceptance, not suite evidence.
>
> **(B) 1322's backlog:**
> 1. **Captures:** `tests/spike.sh:859` and `:886` (`! raw | grep -q .`) fail open in a broken tree past one 4 KiB block. They become captures, each with a pinned plant and a mutant.
> 2. **The lint (`bare`)** catches `grep -m 1 -q`, `-e a -q`, `--quiet`/`--silent`, `egrep`/`fgrep`, `|&` and a filter piped before `grep -q`, with one plant line per spelling and safe controls. `rcc.sh`'s `othermux` filter line is converted.
> 3. **The `has` plant** gets a negative control.
> 4. **`has` on an empty capture** behaves as the old pipe did for `-v`, `-c` and `-x ''`.
>
> It is NOT:
> - keeping every row (refused: with a total cap, which rows survive would depend on their order);
> - any change to `oomed`'s signs, the `oomrt` case or its expectation;
> - #136's merge.

## Acceptance

- The keep's plants pass, and its three mutants are killed.
- (B)'s plants pass, and their mutants are killed, each by its own label.
- The full gate passes, `enforcing` and `ci-memory` included.
- CI is green, and FEEDBACK is written.
- **After merge (live acceptance):** the next red shard carries a `renode-out-shard-<K>` artifact holding `oomrt`'s console and the runner's CPU. #136 then merges main again, so its next draw carries the evidence.

## Flag and stop

- If the kept files on a green shard exceed the cap, or `t_mutverdict`'s kept set is not the small planted set, stop and post the sizes.
- If `upload-artifact` needs a permission beyond `contents: read`, stop.
