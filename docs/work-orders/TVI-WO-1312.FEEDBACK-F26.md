# TVI-WO-1312 FEEDBACK: F26, the image pin (its own PR, per ruling Q6)

This file is F26's record. `TVI-WO-1312.FEEDBACK.md` is on #112's branch, not on main, so F26 writes here and that file links here once both have landed (architect 2026-12-24T23:42Z: F26 in its own PR, from main `94a98ad`).

## What was built

- **The re-pin, in its own commit (`2c5705a`).** `tests/spike.sh:17` now names `aethelgard-tools@sha256:5072d92f…ea38`, Aethelgard main's `container/IMAGE` (#442, 2026-11-30). It was `1e0ab105…`. Nothing else is in that commit.
- **One home.** `spike/2100/consumer-boot.sh` held the old digest as a literal. It now reads `tests/spike.sh`'s `IMAGE=`, as every workflow and suite script already does.
  - The digests left in the tree are records of past runs: `docs/`, `spike/1206/data/…`, and `spike/1300d/` (including `out/f14-ab.sh`, which sets `IMAGE` for itself and is called by nothing).
- **The comparison.**
  - `tests/ci/image-pin.sh THEIRS [TREE]` exits 0 if this tree's one pin equals a copy of Aethelgard's file. It exits 1 on drift, naming both pins. It exits 2 if THEIRS cannot be read, or if either side is not exactly one line that is a pin.
  - `.github/workflows/image-pin.yml` runs it weekly (`41 6 * * 1`), on dispatch, and on a PR that touches the pin or the check. It fetches the public file with the job's own token, and runs no container.
- **The plants.** `tests/spike.sh` gains `imagepin`, with nine checks: same, drift, tag, empty, missing, two pins, a second `IMAGE=`, no `IMAGE=`, and Aethelgard's pin with a second line. **The mutants:** IP01 (drift), IP02 (the line count), IP03 (the pin's form), IP04 (an unreadable THEIRS), IP05 (our side unchecked).

## Evidence

- `imagepin`: 9 ok. IP01–IP05: each killed by its intended check:
  - IP01 by `pin-drift`;
  - IP02 and IP05 by `pin-two`;
  - IP03 by `pin-tag`;
  - IP04 by `pin-missing`.
- The live file: `image-pin.sh` on Aethelgard's `container/IMAGE`, fetched 2026-12-24, exits 0.
- **The short steps on Furnace** (outside the suite lock, per the 17:21Z rule): on `e6dcb02` (23:52:58Z to 00:02:00Z, load 13 to 21): route (inventory 0 failures, 651 files, `class=code`); budget-tests ALL PASS (the plant refused by `budget`, +214 MiB); budget PASS (+7.7 MiB); enforcing ENFORCING PASS; and **the release built at this head in both images is byte-identical** (tarball sha256 `90d383b4…`, in `1e0ab105` and in `5072d92f`).
- **The suite on the new image is CI's full run on this PR** (ruling Q6). By the architect's rule, the shard sweep runs only in CI.
- **`budget` does not measure the image.** `tests/1301/ci-memory.sh` boots both main and the branch in the checked-out tree's `IMAGE`, so on this PR both sides boot in `5072d92f`. A pass shows the release is unchanged, not that the image leaves memory unchanged. 1310c (tvi1300d) has been told.

## Overlaps with #112 and #113 (measured with `git merge-tree`)

- **Against #112, `tests/spike.sh`: one hunk is F26's.** F26 changes line 17 (`IMAGE=`) and #112 changes line 18 (`ACCEPTANCE=`); git treats adjacent lines as one conflict. The `imagepin` registration and `t_imagepin` merge clean.
- **`tests/mutants.tsv`:** F26's five rows (five columns, main's format) fall inside a hunk that #112 already conflicts on with main. The second to merge gives them their sixth column: `imagepin:pin-drift`, `:pin-two`, `:pin-tag`, `:pin-missing` and `:pin-two`. That takes a merge commit, not a rewrite.
- **`spike/2100/consumer-boot.sh`:** F26 changes line 10 and #113 a comment on line 22. They merge clean.

## Findings

- **F26-1 · The adversarial pass: a second line read as drift, not as "no comparison"** · `tests/ci/image-pin.sh` · defect, fixed · The reviewer was a fresh agent, given the diff and not my conclusions.
  - A `spike.sh` holding its pin plus a second `IMAGE=`, or Aethelgard's pin plus a comment, exited 1 where it should exit 2. It still failed, but under the wrong name. The line count my own reduction had dropped was load-bearing, and it is back.
  - Our side holding no pin had no plant of its own. It now has three: `pin-other`, `pin-none` and `pin-junk`.
  - **No blocker.** Every input the reviewer tried fails closed: CRLF, trailing spaces, upper-case hex, a JSON error body, a directory, a dangling symlink, and indented, quoted or commented `IMAGE=` lines.
  - Decision: none.
- **F26-2 · A red scheduled run alerts no one, and GitHub disables the schedule after 60 days without activity** · `.github/workflows/image-pin.yml` · limit · Tviburi is public, so the 60-day rule applies, as it does to #113's `release-rebuild.yml` (Stage 2's F18).
  - The PR trigger catches a pin change. The weekly run catches Aethelgard moving.
  - Recommendation: an owner-side notification on failed scheduled runs, or a heartbeat. Decision: the owner.
- **F26-3 · A second Aethelgard pin is not compared** · `tests/1301/ci-memory.sh:23` `AP_IMAGE` (`aethelgard-ardupilot@sha256:e1809b90…`) · limit · F26 was ruled for the tools image, and Aethelgard's file for this image was not checked here.
  - Recommendation: if Aethelgard has one home for it, `image-pin.sh` takes a pair of names and both are compared. Decision: the architect.
- **F26-4 · Two weekly release-side workflows** · `image-pin.yml` and #113's `release-rebuild.yml` · reduction finding · Once #113 merges, the comparison could be a step of `release-rebuild.yml`, which is one schedule. It is not done here, because that file exists only on #113's branch. Decision: none.

**Reduction pass (diff): −1 net · 0 duplicates removed (the one copy, `consumer-boot.sh`'s digest, is the work itself) · 1 dead path removed (`image-pin.sh`'s guard on reading `tests/spike.sh`, which `set -e` already covers) · 0 protected kept · 1 finding (F26-4).**
- My first cut also dropped the line count. The adversarial pass showed it was load-bearing (F26-1), so it was restored.
