# The Nucleo bench kit

This kit runs the rows of `model/bench-checks.tsv` on a NUCLEO-H753ZI. Each row is one predicted-fault refusal of Tviburi's twin, and only silicon can confirm or refute it. Work order TVI-WO-1313 built it.

## What is in the kit

On Furnace the kit is in `/home/forge/bench-kit/`:

| File | What it is |
|---|---|
| `run.sh` | The one command. It needs bash, coreutils and probe-rs 0.32. |
| `rows.tsv` | One line per step of a row: its ELF, sha256, addresses, and what confirms or refutes it. |
| `elf/*.elf` | The firmware, built in the pinned tools image. The ELFs are not committed; `rows.tsv` carries their sha256. |
| `elf/SHA256SUMS` | The same hashes, for `sha256sum -c`. |
| `README.md` | This file. |

## The bench

- **Board:** NUCLEO-H753ZI with its ST-LINK V3 (`0483:374e`), connected by USB.
- **Software:** probe-rs 0.32.0. The chip is `STM32H753ZITx`, the default; set `PROBE_RS_CHIP` to change it.
- **For group 2:** the scope.

## Copy it and start

On the bench machine:

```
scp -r furnace:bench-kit ~/ && cd ~/bench-kit
(cd elf && sha256sum -c SHA256SUMS)
./run.sh B1
```

Then run all of group 1:

```
./run.sh --group 1 --unattended
```

This runs every group 1 row with nobody at the bench:
- **P2 and P5 are skipped and listed:** they need a power cycle.
- **F2 and F3 are skipped:** they erase flash and run only with `--allow-erase`.

Run P2 and P5 by hand afterwards, as described below.

## What `run.sh` does for each step of a row

1. Checks the ELF's sha256 against `rows.tsv`. If it differs, the ELF is refused and never flashed.
2. Runs `probe-rs download --verify` with the ELF.
3. Zeroes the done-marker word and the firmware's capture words in DTCM, with `probe-rs write`.
4. Runs `probe-rs reset`.
5. Asks for the step's power cycle or RESET press, if the step has one.
6. Waits the step's settle time.
7. Reads the marker first, then the step's addresses, with `probe-rs read`.

**The marker:** every ELF ends by writing `0xAF7E0002` to `0x20000104`. A run that never wrote it never reached its end, and its row is `unclear`.

**The bench ELFs (`bench-*.elf`):**
- Their waits are bounded.
- A wait that runs out writes `0xAF7E00EE`, with `STAGE` (`0x20000100`) naming the wait.
- Values the row needs at a particular moment are captured by the firmware into DTCM. Examples: a register read before a later write, or one whose probe read would change it.

**The verdict:**
- `unclear` if a step's requirement fails. The requirement is the marker, and for P2 and P5 the reset that should have happened, read from `RCC_RSR`.
- `unclear` if both confirms and refutes hold.
- Otherwise `refutes` if any step's refutes holds.
- `confirms` if every step's confirms holds.
- `unclear` otherwise.

Nothing is guessed toward a verdict.

**Output:**
- Each row gives one result line, tab-separated, in `bench-checks.tsv`'s result format: id, board, date, firmware sha256, read-back, verdict.
- Each row also gives a `#` line saying why.
- Both go to the screen and to `results-<date>.tsv`.
- The board column carries `DBGMCU_IDC` (`0x5C001000`) and the probe-rs version.

## Rows that need care

- **F2 and F3** erase bank 2, sector 7 (`0x081E0000`–`0x081FFFFF`), and program one flash word there. The kit's ELFs live in bank 1. `run.sh` prints a warning before each.
- **P2** has three steps:
  1. Flash, then a power cycle (unplug the USB cable, wait 5 s, plug it back in).
  2. Flash, then press RESET (the black button, B2).
  3. A power cycle.

  `run.sh P2` asks for each one. Answer `skip` to any question, or close stdin, and the row is `unclear`.
- **P5** writes `PWR_CR3 = 0x03`, an invalid supply configuration, from power-on. Power-cycle the board after P5. If probe-rs then cannot attach, set `PROBE_RS_CONNECT_UNDER_RESET=true` for the next flash.
- **Run P5 and P2 last.** Every other ELF writes the supply configuration (`PWR_CR3 = 0x02`), which stays locked until a power-on.
- **F4 expects a bus fault.** Its ELF installs a fault handler that records the fault and carries on.

## The twin self-test (Furnace and CI)

`bench/selftest.sh` runs in the pinned image, with no silicon. It:
1. Builds every ELF and checks its sha256 against `rows.tsv`.
2. Boots each group 1 step on the guarded twin with every guard in recorded mode. It checks that the twin's first would-refuse is the row's rule (or none, where the row says the guard passes), that the marker is written, and that every address is readable.
3. Runs `run.sh` itself through a probe-rs stand-in that serves the twin's read-back.

The twin's read-back is recorded, not judged. In recorded mode a refused write passes on, so on the twin most rows read as `refutes`.

`bench/build.sh OUT` builds the ELFs alone.
