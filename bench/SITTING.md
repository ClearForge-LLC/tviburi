# The sitting: every row that needs hands, in run order

The run order is the owner's (2026-12-24, 20:35Z): P2, P5, P1, Group 2, then F1, P4 and R12.

Run each command in `~/bench-kit/` on the bench machine, with the Nucleo on its ST-LINK USB cable and nothing else attached unless a step says so.
- `run.sh` prints what to do before each step and waits for Enter.
- **Never guess an answer.** Type `skip` instead: the row is then recorded as unclear.
- Every result goes to `results-<date>.tsv`.

**Before you start:** `(cd elf && sha256sum -c SHA256SUMS)` must print OK for every ELF. `run.sh` refuses any ELF whose sha256 differs from `rows.tsv`.

## 1. P2: power path first (3 steps, 2 power cycles, 1 RESET)

`./run.sh P2`. P2 goes first because the power-cycle path (USB re-enumeration, then probe-rs attaching again) has never run on this board. If it fails here, stop the sitting and report it: P1, next but one, is ten of those.
- **Power cycle:** when asked, unplug the Nucleo's USB cable, wait 5 s, plug it back in, then press Enter.
- **RESET:** when asked, press the black RESET button once.

## 2. P5 (1 power cycle)

`./run.sh P5`. It locks PWR_CR3 until the next power cycle. **Power-cycle the board after it, before the next row.**

## 3. P1 (10 power cycles)

`./run.sh P1`. Ten power-ons, each its own run: unplug, wait 5 s, replug, Enter, ten times. No step reuses another's read-back.

## 4. Group 2: the scope (15 rows)

`./run.sh --group 2`. Ground the probe on any GND pin. Each row prints its own pin and settings before the reset. The table is the plan. Answer only `y`, `n` or `skip`.

| Rows | Probe on | Scope settings | What to read |
|---|---|---|---|
| R1 and B6 (one run), R2 and B7 (one run), G1 | PA5 = SPI1 SCK: Zio D13, CN7 pin 10 (or CN12 pin 11) | single shot, rising edge, about 1.6 V, 1 V/div, 5 µs/div, armed before Enter | Did it trigger at all after the reset? |
| R4, R5, R6, R7, R8 | PA5, as above | roll mode (or 500 ms/div with auto trigger), 1 V/div | Did SCK toggle in the first 3 s, and is it toggling now? |
| U3 | PB6 = USART1 TX: CN12 pin 17 | single shot, falling edge, 1 V/div, 20 µs/div | One frame: a burst of edges about 90 µs long. A single lone edge is not a frame. |
| I2 | PB8 = I2C1 SCL (Zio D15, CN7 pin 2) and PB9 = SDA (Zio D14, CN7 pin 4), two channels | **Fit a 4.7 kΩ pull-up to 3V3 on each first.** Single shot, falling edge of SDA, 10 µs/div | Any edge on SCL or SDA after the reset? |
| G3, steps 1 and 2 | PA8 = MCO1: CN12 pin 23, or TP4 | frequency counter (or the scope's frequency readout, 20 ns/div) | Step 1: a clock, and is it about 64 MHz? Step 2: about 16 MHz, or quiet? |
| R11, steps 1 and 2 | PC9 = MCO2: CN12 pin 1, or CN8 pin 4 | frequency counter | 18.000 MHz, within the HSI's tolerance? |
| R14 | PC9, as above | frequency counter, watched from the reset | About 12.9 MHz for about 10 s, then about 25.8 MHz? |

Take the pull-ups off PB8 and PB9 after I2.

## 5. Out of envelope: F1, P4, R12 (approved)

**Approved by Scotty, about 20:33Z on 2026-12-24: "Yes to the envelope rows".** run.sh records that approval in the results file beside each row's result. They come last, so that any odd state they leave cannot touch the rows before them.

run.sh asks y/n before each, and after it asks for the power cycle; with no power cycle confirmed, it stops.

They run the chip outside its rating:
- **F1:** 0 flash wait states at 200 MHz.
- **P4:** 400 MHz at Scale 3.
- **R12:** APB1 at 200 MHz at Scale 3.

`run.sh` prints a warning before each. **Power-cycle the board after each one**, before anything else runs. If probe-rs then cannot attach, power-cycle again.
- `./run.sh F1`, then power-cycle.
- `./run.sh P4` (about 15 s), then power-cycle.
- `./run.sh R12` (about 10 s; it echoes 20 lines on the ST-LINK's serial port, `/dev/ttyACM0` unless `BENCH_TTY` says otherwise; close any terminal on it first), then power-cycle.

## Not in this sitting

- **U1 and U2:** they cannot be run as written with this bench (see the work order's FEEDBACK).
- **Group 4:** not built.
