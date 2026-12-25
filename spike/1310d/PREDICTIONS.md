# TVI-WO-1310d (1): predictions, committed before any instrumented boot

Written 2026-12-25, after the harness was built (tests/1301/replay-1301.sh's marks, ci-memory.sh's columns) and before it ran.
One standalone Renode check came before this, and it measured no boot: in the pinned image, `5` written to
/proc/self/clear_refs from Renode's Python dropped VmHWM from 531,968 to 273,124 KiB after a freed 256 MiB block.

**Marks** (in each boot's own monitor sequence, both sides alike). Each prints its window's kernel VmHWM, then resets it:
- P: after the platform loads; the guards, and so the plant, exist.
- R: just before `emulation RunFor`.
- E: just after RunFor.
- Z: at the end.

**Candidates scored on the same boots:**
- (a-X): the kernel's VmHWM after mark X, the largest window's after X.
- (b-X): the sampled tree VmRSS's highest after X.
- The old judge, max(peak, VmHWM over the whole boot), runs on the same rows.

| # | prediction | scored by |
|---|---|---|
| P1 | The marks print in every boot on every class, and `clear_refs` works in CI's containers as on Furnace. | each boot's mark line |
| P2 | The marks cost under 1% of wall time, and main's old-judge numbers stay within main's own spread of an uninstrumented control on Furnace. | Furnace control against instrumented |
| P3 | P and R are within 1 s of each other, and (a-P) and (a-R) are within 2 MiB in every boot. | t_p, t_r; the windows |
| P4 | On the 6975P-C, the start-up spike falls before P. (a-P) catches the plant at +230 MiB or more: the masking is gone. | a 6975P-C plant draw |
| P5 | On Furnace and every EPYC class, P lands before the fall (Furnace about 8 s, EPYC 10-16 s). (a-P) reads the plant as the old judge does (+205 to +260 MiB), and the masking of post-P growth stays there (about 62 MiB on the 9V45). | the per-second series against t_p |
| P6 | E lands after the fall on every class. (a-E) catches the plant at +240 MiB or more everywhere. | t_e against the series; the plant draws |
| P7 | Under (a-E), main's spread (its window's span) is smaller than under the old judge on every class, under 16 MiB. | the null draws |
| P8 | No candidate gives a false `budget` on a null draw that the old judge doesn't. | each null draw, judged both ways |
| P9 | (b-X) reads 0 to 31 MiB under (a-X) in the same window: the sampler's miss, as in 1310. | the same boots |
| P10 | On the 6975P-C at P, the GC holds committed within 40 MB of its heap: it has already returned the start-up heap. That is 1310c's reading (a). On the others the gap is 120-240 MB. | the mark line's heap and committed |
| P11 | The start-up growth a late number lets through, the ceiling minus main's judged spike, is about 740 MiB on the 6975P-C and 700-790 MiB elsewhere. | main's whole-boot VmHWM |

Each is scored in docs/work-orders/TVI-WO-1310d.FEEDBACK.md.
