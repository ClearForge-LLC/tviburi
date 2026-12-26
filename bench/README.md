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

## The bench

- **Board:** NUCLEO-H753ZI with its ST-LINK V3 (`0483:374e`), connected by USB.
- **Software:** probe-rs 0.32.0. The chip is `STM32H753ZITx`, the default; set `PROBE_RS_CHIP` to change it.
- **For group 2:** a scope (one channel; two for I2), a frequency counter (or the scope's frequency readout) for G3, R11 and R14, and two 4.7 kOhm pull-ups to 3V3 for I2.
- **For group 3:** the ST-LINK's virtual COM port (USART3) on the bench machine, `/dev/ttyACM0` by default; set `BENCH_TTY` to change it. D3 and R12 use it.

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
- **P2, P5 and P6 are skipped and listed:** they need a power cycle.
- **F2 and F3 are skipped:** they erase flash and run only with `--allow-erase`, in every mode, named or not.

Run P2, P5 and P6 by hand afterwards, as described below.

`./run.sh --group 2` needs someone at the scope; `--unattended` skips every group 2 row. `./run.sh --group 3 --unattended` runs P3 and D3. F1, P4 and R12 run the chip out of its envelope and need a power cycle after, so they never run unattended; nor does P1 (ten power cycles). Attended, each of F1, P4 and R12 is asked y/n first, and the run stops after it unless a power cycle is confirmed. The sitting with hands at the board is `SITTING.md`.

`./run.sh --list` lists every row, its group and its ELF. `./run.sh R1 B6` runs several rows in one go.

## What `run.sh` does for each step of a row

1. Checks the ELF's sha256 against `rows.tsv`. If it differs, the ELF is refused and never flashed.
2. Runs `probe-rs download --verify` with the ELF.
3. Zeroes the done-marker word and the firmware's capture words in DTCM, with `probe-rs write`.
4. For a scope row: prints where to probe and how to set the scope, and waits for Enter. The core is halted by then, so the last firmware's clock has stopped.
5. For a serial row: starts listening on the VCP.
6. Runs `probe-rs reset`. An echo row (R12) then sends 20 lines. A step with a power cycle has no reset: steps 3 and 6 are replaced by zeroing the words and clearing RCC_RSR's reset flags (RMVF) with the core halted, so the marker and PORRSTF it reads can only come from that power-on. A power cycle confirmed but not done leaves the marker 0, and the row is unclear.
7. Asks for the step's power cycle or RESET press, if the step has one.
8. Waits the step's settle time.
9. For a scope row: asks what the scope showed, y or n. The answers go into the read-back with the registers.
10. Reads the marker first, then the step's addresses, with `probe-rs read`.

**One run, two rows:** a step identical to one already run in the same command (the same ELF, actions, reads and questions) reuses its read-back. `./run.sh R1 B6` flashes once and asks once; so does `--group 2`.

**The marker:** every ELF ends by writing `0xAF7E0002` to `0x20000104`. A run that never wrote it never reached its end, and its row is `unclear`.

**The bench ELFs (`bench-*.elf`):**
- Their waits are bounded.
- A wait that runs out writes `0xAF7E00EE`, with `STAGE` (`0x20000100`) naming the wait.
- Values the row needs at a particular moment are captured by the firmware into DTCM. Examples: a register read before a later write, or one whose probe read would change it.

**The verdict:**
- `unclear` if a step's requirement fails. The requirement is the marker, and for P2, P5 and P6 the reset that should have happened, read from `RCC_RSR`.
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
- **P5** and **P6** write `PWR_CR3 = 0x03`, an invalid supply configuration, from power-on; P6 then writes `0x01000002` (USB33DEN), which a lock ignores. Power-cycle the board after each. If probe-rs then cannot attach, set `PROBE_RS_CONNECT_UNDER_RESET=true` for the next flash.
- **Run P5, P6 and P2 last.** Every other ELF writes the supply configuration (`PWR_CR3 = 0x02`), which stays locked until a power-on.
- **F4 expects a bus fault.** Its ELF installs a fault handler that records the fault and carries on.
- **X1 is a diagnostic, not a `bench-checks.tsv` row.** It tells whether SPI1 takes register writes before its kernel clock runs (the reason B1-B3 read 0 on kit 242c7b3).
- **Group 2's pins** (UM2407 Rev 6; each row prints its own): SPI1 SCK is PA5, Zio D13, CN7 pin 10. MCO1 is PA8, CN12 pin 23 or TP4. MCO2 is PC9, CN12 pin 1. USART1 TX is PB6, CN12 pin 17 (PA9 is USB VBUS on this board). I2C1 is PB8 (SCL, Zio D15, CN7 pin 2) and PB9 (SDA, Zio D14, CN7 pin 4).
- **F1, P4 and R12 run the chip out of its envelope** (0 wait states at 200 MHz; 400 MHz at Scale 3; APB1 at 200 MHz at Scale 3). `run.sh` warns first. Power-cycle the board after each.
- **P1 needs ten power cycles,** one per step, and asks for each.

## The twin self-test (Furnace and CI)

`bench/selftest.sh` runs in the pinned image, with no silicon. It:
1. Builds every ELF and checks its sha256 against `rows.tsv`.
2. Boots each step with a twin entry in `rows.tsv` on the guarded twin with every guard in recorded mode. It checks that the twin's first would-refuse is the row's rule (or none, where the row says the guard passes), that the marker is written, and that every address is readable. Where the twin's first rule is not the row's (D2, R1, R2, R11, R14) `rows.tsv` says so and the self-test prints a FLAG.
3. Runs `run.sh` itself through a probe-rs stand-in that serves the twin's read-back.

The twin's read-back is recorded, not judged. In recorded mode a refused write passes on, so on the twin most rows read as `refutes`.

`bench/build.sh OUT` builds the ELFs alone.
