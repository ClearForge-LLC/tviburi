# TVI-WO-1310d FEEDBACK (in progress)

Predictions: spike/1310d/PREDICTIONS.md (committed before any instrumented boot). Each is scored here once the draws are in.

## Measured draws

Each row is one draw, judged by the old judge as recorded and by every candidate on the same rows (spike/1310d/judge-as.sh).
- a-X: the kernel's VmHWM after mark X.
- b-X: the sampled tree VmRSS's highest after mark X.
- Marks: P (platform loaded), R (before RunFor), E (after RunFor).

| draw | runner, load | kind | old judge | a-P | a-R | a-E | b-P | b-R | b-E |
|---|---|---|---|---|---|---|---|---|---|
| Furnace f1, 734473e's tree, 07:27-07:42Z | Core Ultra 7 265K, load 15-37 | null | false `budget` +45.7 MiB | `spread` (+114.8) | `spread` (+114.1) | false `budget` +132.6 | `spread` (+114.3) | `spread` (+114.3) | false `budget` +132.8 |
| Furnace f1 | the same | plant | `spread` (+252.9), test pass | `budget` +253.7 | `budget` +254.9 | `budget` +262.4 | `budget` +252.7 | `budget` +252.7 | `budget` +264.5 |
| CI run 51749632734 (734473e), `budget` job 159980807467 | Xeon Platinum 8573C | null | PASS -0.1 MiB | PASS -0.1 | PASS -0.1 | PASS -0.1 | PASS -0.1 | PASS -0.1 | PASS +0.4 |
| the same run, `budget-tests` job 159980807485 | EPYC 9V45 | plant | `budget` +217.1 MiB | `budget` +256.4 | `budget` +256.4 | `budget` +256.7 | `budget` +257.1 | `budget` +257.1 | `budget` +256.3 |
| tvi1312's gate on main, 67c8d4d (no marks; `/scratch/forge/tvi1312-work/gate2/*-67c8d4d.txt`) | Core Ultra 7 265K, load 18-20 (the architect, 07:55Z) | plant | `spread` (+69.5), test FAIL | - | - | - | - | - | - |
| the same gate | the same | null | PASS +10.3 MiB | - | - | - | - | - | - |

**On tvi1312's plant draw:** main's boots peak early (4.3-4.9 s, 787-833 MiB) and settle to 485-555 MiB. The branch's peak at 8-9 s with the plant resident. That is 1310c-F1's mechanism on a class not-judged.txt doesn't list. So whether the spike masks the plant depends on load as well as CPU class, and a class list can't hold it. This is the case 1310d exists for.

**On Furnace f1 (noisy, at load 15-37):** every boot falls from its spike (750-800 MiB, at 4-7 s) to about 600-670 MiB. Most fall again during RunFor, to about 490-510 MiB. Three of the null's branch boots never made the second drop and ended at about 630 MiB.

At E the GC state is the same in all ten boots: committed about 240 MB, heap about 220 MB, gen0 about 295 collections. So that 130 MiB step is outside the GC heap, and an end-of-boot number has a bimodal null on Furnace.

**On CI run 51749632734:** both runners are near-deterministic (main's boots within about 5 MiB at each mark).
- **Xeon 8573C:** the spike (about 709 MiB) tops out at 3 s and falls before P (6.7 s). The RSS then plateaus at 600-623 MiB through RunFor and steps down to about 572 MiB just before E (18.8 s).
- **EPYC 9V45:** main's spike top (about 717 MiB) also comes before P (5.6 s). The RSS is still high at P (652 MiB) and falls at about 9 s, mid-RunFor, to about 550.
- On the 9V45 the old judge's +217.1 against every late candidate's +256-257 is the masking (about 40 MiB) the spike's top caused.
- gen0 collections by E: 64 on the 8573C, 278 on the 9V45. At E, committed is about 315 MB on the 8573C and about 245 MB on the 9V45.

## Findings for elsewhere

- **tests/ci/times.tsv** (outside this WO's fence) has no weights for #116's T10-11 to T10-37 or for `budgetlisted`. Those run at their kind's median weight. Re-weighing is for the next times.tsv change (the architect, 07:55Z).
