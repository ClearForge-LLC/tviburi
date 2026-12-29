# TVI-WO-1326 FEEDBACK

**What it is.** `tests/spike.sh`'s `IMAGE=` moves to Aethelgard's `b8420021…` (#572). That one line is the whole diff (db5e809, on main `52312d0`). `tests/ci/image-pin.sh` against Aethelgard main's `container/IMAGE` reports `image-pin: one pin, Aethelgard's: …b8420021…`.

## The gate, against main's last gate

**The baseline** is main's own CI run 52477887354 on `52312d0`, 1326's exact base, with every job green.

The full gate ran once on db5e809, under the suite lock, 10:19-14:36Z, on an Intel Core Ultra 7 265K:
- **route:** rc 0; 779 files, 0 failures.
- **`shard.sh 1 1`:** rc 0. 627 cases and 1192 mutants; 1819 of 1819 planned recorded.
  - **Identical to the baseline**, compared as sorted sets: `killed` 1192 = 1192, `RAN` 627 = 627, ok/FAIL lines 820 = 820. Not one line differs.
- **test-budget:** rc 0, ALL PASS. Its planted 256 MiB was refused by `spread`; 1324's gate that morning refused it by `budget`. Both are refusals, which is what the check asks for.
- **enforcing:** PASS, with 34 instances and 0 problems.
- **pages-check:** PASS.
- **Logs and keep:** no log has a bash `ignored null byte` warning. The keep holds 1211 lines, all `kept`.
- **ci-memory:** rc 1, `REFUSE spread`. That stopped the gate; see below.

## ci-memory: a stop, probes, and the ruling

The judge weighs a-R, the larger of each boot's two VmHWM windows after mark R. Every boot's a-R, in KiB, in run order:

| Run (12-29, same host) | Image | main | branch | Judge |
|---|---|---|---|---|
| 1324 gate, about 07:00Z | 8fa6db49 | 790048 757576 790804 759608 752928 | 758928 792028 757172 759716 764984 | PASS +1.7 MiB |
| 1326 gate, 14:33Z | b8420021 | 798436 709708 759968 709860 759736 | 755300 767436 796500 764344 715204 | REFUSE spread |
| rerun, 14:53Z | b8420021 | 793636 680168 678844 794752 759768 | 711732 757764 750568 759304 793128 | REFUSE spread |
| control (1324 tree), 14:55Z | 8fa6db49 | 760276 748972 758708 794496 796164 | 760320 761744 758608 748576 760744 | PASS +1.6 MiB |
| the two added files masked, 10 a side | b8420021 | 788096 768252 676108 709700 754252 747492 769480 792860 790120 799260 | 797976 746688 791872 768744 764040 707848 798204 707440 753684 758656 | REFUSE spread |
| plain, 10 a side | b8420021 | 793708 798792 760908 758020 762272 795276 790568 757452 758588 760332 | 790460 759820 758716 764888 773336 764324 757828 763592 762080 766188 | PASS +4.4 MiB |
| interleaved, same tree on both sides | main 8fa6db49, branch b8420021 | 762968 760984 759912 757284 757528 790816 759624 761376 758488 760036 | 750916 764476 762596 709924 762164 786560 759468 760040 757004 764416 | PASS +1.2 MiB |

- **The levels.** Old and new images share two levels, about 747-773 and 786-799 MiB. Some boots fall on a third level, about 676-716 MiB, one ~48 MiB step below (1310-F7's step).
  - That low level appeared in 0 of 30 boots under 8fa6db49, and in 11 of 70 under b8420021.
  - It came in bursts: 3/10, 3/10, 4/20, 0/20 and 1/10.
- **The images.** Their full file lists, by path and size, differ only in `/SOURCES.md`, `/TOOLS-MANIFEST`, `/etc/hosts` and the two added files. md5 of every file under `/opt`, `/usr/lib` and `/usr/share/dotnet` differs only in the two added files.
- **Masking.** Empty files mounted over the two added files did not remove the low level.
- **My miss.** At 14:57Z I called the low level "an image effect, ONLY under b8420021". That rested on two draws a side, and I tabulated whole-boot peaks where the judge weighs a-R. The probes above weaken it: the cause is not named. I posted both corrections before the ruling.
- **The candidates.** An exact replica of the judge reproduced every real verdict above. I ran it over 13 draw sets (the 7 runs, plus each 10-a-side run split into its halves), each as drawn and again with +33 MiB planted on the branch:
  - **Today's rule** refuses `spread` on 5 of the 13 nulls, and never passes the +33 plant.
  - **Every relaxation tried passes the +33 plant on some draw:** a modal window with no spread test, a spread test that ignores boots below the window, and ties to the higher or per side.
  - The modal window also claims false budgets of +53 and +76 MiB on nulls.
  - The cause is the one the judge's header names: the levels (48 MiB) are wider than the budget (32 MiB).
- **Ruled 15:55Z:**
  - No change to ci-memory or the judge.
  - The memory step for 1326 is carried by the plain 10-a-side run (PASS +4.4 MiB) and the interleaved run (PASS +1.2 MiB), with the shard identical to main's.
  - If CI's `budget` job refuses `spread`, that is the known fail-closed case.

The probes were uncommitted copies of ci-memory.sh on `git archive` trees: one per-side image hook and one mask mount.

## Backlog

- **The low a-R level.** An a-R level about 48 MiB below 760 MiB appears in bursts: on 12-29, 0/30 boots under 8fa6db49 and 11/70 under b8420021. Masking the two added files' content does not remove it. The images are identical under `/opt`, `/usr/lib` and `/usr/share/dotnet`. Neither the cause nor the mechanism is named. The judge fails closed on it (`spread`).

## Passes

- **Adversarial pass:** a one-line pin change, with nothing else to attack. The pin is held by `image-pin.sh`, and every run reads it from that one line.
- Reduction pass (diff): nothing to remove.
