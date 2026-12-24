# TVI-WO-1313: the Nucleo bench kit, so `model/bench-checks.tsv`'s rows can run on silicon

**Repo:** `ClearForge-LLC/tviburi` · **Base:** `main` `f21ee53`.
**Branch:** `wo/tvi-1313-bench-kit`.
**Author:** Claude (architect) · **Builder:** strong tier, with a full adversarial pass and a reduction pass.
**Phase:** 2, toward Phase 4's first bench session. Written and ordered 2026-12-24 (Scotty: "if we need something to be built so that we can actually test the Nucleo and do the bench work tonight with our existing hardware, absolutely").
**Deadline:** Group 1 in Scotty's hands by **2026-12-25T02:00Z**, when he sits down at the bench. Everything else is best effort.
**Cadence:** build first, no measure stop. The design is below, and a stop happens only on a flag condition.

**Why now.** All 46 rows in `model/bench-checks.tsv` are `unrun`, so every one of them stays a prediction until silicon answers it.
- Scotty has the board and the tools: a NUCLEO-H753ZI with an ST-LINK V3, `probe-rs` 0.32 (a user install on his bench machine), and a FNIRSI 2C53T two-channel scope.
- **What's missing is the kit:**
  - `firmware/*.rs` was written for the simulator. It writes registers and spins.
  - No ELF has been built for the bench, and no sha256 is recorded, but a result row needs the firmware's sha256.
  - Some procedures need behaviour no variant has (continuous SPI, a CRC soak, a host serial stream).

## What to build

**1. `bench/`, a new directory: the kit.**
- **No edits to `firmware/`.** `tvi1311` may change it. Build the existing variants as they are wherever a variant does what a row's procedure says.
- **Where none does,** write a bench-only variant in `bench/fw/`, with the same `rustc`-only build as `tests/spike.sh` L295: `thumbv7em-none-eabihf`, `firmware/link.x`, `--cfg path=...`.
- **Each variant ends** by writing a done-marker word to a fixed DTCM address, then spinning. The script reads the marker first, so a run that never reached its end is never read as a result.
- **Build every ELF in the pinned image.** The image's toolchain is what makes the build reproducible.

**2. `bench/rows.tsv`:** one line per bench row. Its columns:
- the row id;
- its group: 1 (registers), 2 (scope), 3 (host serial or a long run), or 4 (not runnable as written);
- the ELF's name and its sha256;
- the addresses to read back, with their names;
- the expected values for `confirms` and for `refutes`, taken from the row's own text;
- for groups 2 and 3, the probe point and what to look for.

**3. `bench/run.sh <row>`:** the bench machine's one command, bash plus `probe-rs` and nothing else.
- Check the ELF's sha256 against `rows.tsv`, and refuse on a mismatch.
- `probe-rs download` and reset, wait the row's settle time, then halt.
- Read the marker, then the row's addresses.
- Print **one result line in `bench-checks.tsv`'s result format** (board, date, firmware sha256, read-back, verdict), plus a human line ("confirms" or "refutes", and why).
- **For a group 2 or 3 row:** print exactly what to probe, then ask Scotty to type what he saw (for example `y` for an SCK edge, or a frequency), and fold that into the line.
- **Its verdict rule:** `confirms` only if every read-back value matches `confirms`; `refutes` only if one matches `refutes`; otherwise `unclear`, with the values. **Never guess toward a verdict.**
- Write every line to `bench/results-<date>.tsv` as well as to the screen.

**4. Check each ELF against the twin.** The bench rows predict what the twin already refuses or does. For each Group 1 ELF:
- boot it in the pinned image's guarded twin, `recorded` mode, at its row's addresses;
- check that the twin's refusal is the row's rule;
- record the twin's read-back.

That's the kit's self-test on Furnace: no silicon, but every script path and every address exercised. Put it in `bench/selftest.sh`, plus one CI step, under the image's normal job.

**5. Delivery that doesn't wait on a merge.** Scotty's approval window closes at 2026-12-25T02:13Z, around when he starts.
- Put the built ELFs, `rows.tsv`, `run.sh` and a `README.md` in **`/home/forge/bench-kit/`** on Furnace. He copies them to his bench machine over the tailnet.
- Push the branch and open the PR. **The ELFs aren't committed;** `rows.tsv` carries their sha256.
- Post on the bus: the kit's path, the one `scp` line, and the first three commands to run.

## Order of work

1. **Group 1 (20 rows) end to end first:** the ELFs, `rows.tsv`, `run.sh` and the twin self-test. Deliver to `/home/forge/bench-kit/` **by 01:30Z.**
2. **Then Group 2**, in the order of the architect's checklist (sent with the kickoff): the PA5 rows first, with R1/B6 and R2/B7 sharing one run each.
3. **Then Group 3.**
4. **Group 4 is not built:** I1, D4 and G2 have procedures that the architect rewrites.

## Fences

- **Fence:** `bench/` (new), the one CI step, `docs/work-orders/TVI-WO-1313*`, `spike/1313/`.
- **Not:**
  - `firmware/`, `model/` or `tests/` (1311 and 1312);
  - `bench-checks.tsv`'s rows: read them, don't edit them. Results go in through a separate docs PR once they're run;
  - the steering documents.
- **No new dependency** beyond `probe-rs`, which Scotty already has, and bash.

## Flag-and-stop conditions

- A row's procedure can't be done as written with this hardware. Name the row, move on, and list it at the end. Don't stop the kit for it.
- A variant would need `firmware/` changed.
- A probe-rs command or flag you can't verify against 0.32's own help or documentation. Check it from its docs, never from memory.

## Acceptance

- Group 1's 20 rows run end to end through `bench/selftest.sh` on Furnace against the twin, with the right refusal each time.
- `/home/forge/bench-kit/` is delivered by 01:30Z.
- CI is green, with one PR.
- `TVI-WO-1313.FEEDBACK.md` records what was built, what wasn't, and why.
