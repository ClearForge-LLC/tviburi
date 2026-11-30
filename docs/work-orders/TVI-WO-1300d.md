# TVI-WO-1300d — ArduPilot on an HSE board, guarded: MCO1, USART6 and its DMA, the USART guard with the consumer's DMA, and v0.1.1 with its restatement shipped

**Repo:** `ClearForge-LLC/tviburi` · **Base:** `main`, named in the kickoff.
**Branch:** `wo/tvi-1300d-hse-rows`.
**Author:** Claude (co-architect) · **Builder:** strong tier, with a full adversarial pass and a reduction pass.
**Phase:** 2, the first Tviburi work order from the consumer's integration. Written 2026-11-29. **Cadence:** a measurement and a stop, then the build, then the release.

**Why now.**
- Aethelgard's `AET-WO-4417` (the guarded twin before Sentinel-02, ruled by Scotty 2026-11-29) ran v0.1.0 on its boards.
  - Sentinel-02's generated-firmware runs and its unarmed foreign run pass guarded, and the SPI1 MODF scar is refused where stock passes it.
  - But **every ArduPilot H7 build with an HSE is refused at 0 s.**
- **The source:** ArduPilot's `libraries/AP_HAL_ChibiOS/hwdef/common/stm32h7_mcuconf.h`, in Aethelgard's pinned ArduPilot image, sets `STM32_MCO1SEL` to `HSI_CK` only when `STM32_HSECLK == 0`. Otherwise it is `HSE_CK` (lines 113–121, 300–301).
- So an HSE Sentinel-02 (`AET-WO-4500`) cannot pass guarded until this lands. Aethelgard ruled that a constraint of `4500`.

**Grounds.**
- **Aethelgard `spike/4417/RESULTS.md` §5 and §12** (on Aethelgard `main` at `f831d405`), read in full first:
  1. **`RCC_CFGR.MCO1` = 010 (HSE) is refused** (`TVI-RCC-FIELD`, PC `0x081088B8`). The guard allows 000 only (`GuardedSTM32H7_RCC.cs:1569`, "its reset value (stock tag)").
  2. **`RCC_APB2ENR.USART6EN` is refused** as "a kernel-clocked peripheral the query does not cover" (`GuardedSTM32H7_RCC.cs:2035`, `TVI-WO-1300` (4)). Sentinel-03 carries its WIFI MAVLink port on USART6.
  3. **USART6's DMA requests 71/72 refuse `TVI-DMA-REQUEST`** as "which no model raises".
  4. **The tarball ships no restate files.** Each consumer fetches or emits the ten, bound only by the MANIFEST's `source` lines.
  5. **The restate files are not independent.** The GPIO restatement names `tviburiTimer1`/`8`, the RCC restatement re-registers every stock name, and the DMAMUX restatement names `tviburiDma1`/`2`. A consumer restating a subset must rewrite three of the ten.
  6. **`witnessed.sh` admits no subset; `tviburi-check` does, by name.** The release does not say which is the consumer's contract.
- **Aethelgard `4417`'s open finding:** with Tviburi's USART guard and Aethelgard's own DMA model (`AethelgardSTM32DMA`, used on DShot boards), ArduPilot's MAVLink link is lost. A bisect narrows it to that pair. The cause was not found.
- Northstar invariants 1, 5, 6 and 7; `RUL-09` (b), `RUL-10`, `RUL-12`, `RUL-17`, `RUL-18`. **Every modeled behaviour cites RM0433 by revision and page.**

> **What this is.**
> - **(1) Measure first, predictions committed** in `spike/1300d/PREDICTIONS.md`.
>   - **MCO1 and MCO2 on RM0433 Rev 9** (`RCC_CFGR`: the `MCO1`/`MCO2` select and prescaler fields, by page). What silicon does with each value; what the twin can model (no clock leaves the chip in Renode); what is refused (a source not running, as for any kernel clock).
>   - **USART6:** why the kernel-clock query does not cover it (`D2CCIP2R`'s `USART16SEL`, by page), and which DMA requests USART6 raises on silicon (DMAMUX1's request table, by page).
>   - **The MAVLink loss,** reproduced from Aethelgard's `4417` material (read-only, from Aethelgard `main`): which side is wrong, the USART guard's DMA handshake or the consumer's DMA model. If it is the consumer's, say so for Aethelgard's FEEDBACK, and change nothing here.
>   - **The restatement's packaging:** the ten files in the tarball, bound by the MANIFEST as today; and the subset contract stated in one place: which instances a consumer may leave unrestated, and how a check names them.
>   - **Stop** with the table and your leans.
> - **(2) Build to the ruling.** Each rule comes with a planted firmware, and each test with a mutant it kills.
> - **(3) The release, v0.1.1** (or the version `RUL-14`'s release rule gives), by `TVI-WO-2100`'s path. The two builds are byte-identical, `verify` passes, and the release notes name every consumer-visible change. Aethelgard re-pins in its own work order.
>
> - **(4) Widened by the 2026-11-30 audit** (`docs/reviews/2026-11-30-fable-audit.md`; Scotty ruled it the same day):
>   - **F8, an enforcing ArduPilot boot in CI.** One boot from the built tarball, every guard enforcing, judged by `tviburi-check`. It runs in `ci` and in `release.yml`, once with the HSI fixture and once with the HSE ELF. This replaces the recorded-mode GPIO-only job as the claim behind "arms with 0 records".
>   - **F11, the live-rule set in each witness.** Each witness names the rules that are live in this run: which neighbours are guards, the package, the revision. `tviburi-check` takes the expected set and fails a run that has fewer. This is how the subset contract above becomes checkable, not just stated.
>   - **F14, stdin held on a pipe.** Every harness holds Renode's stdin on a pipe carrying `quit\n`, as Aethelgard's runner does. Re-measure the memory budget, re-plant its self-test, and say whether the consumer's cap can return toward 1 GiB.
>
> It is NOT:
> - the timer guard taking DShot's burst semantics, and the DMA guard acknowledging paced `TIM1_UP` (Aethelgard `4417` option (c)). That is the next Tviburi work order, a roadmap row here;
> - any change to Aethelgard;
> - a softer refusal. A field nobody has modeled stays `unmodeled`, by name.

## 1. Build

1. **(1).** Stop with the table.
2. **(2) and (3), to the ruling.**

## 2. Acceptance

- **ArduPilot's Sentinel-03 HSE ELF** (Aethelgard's `ffec68c5`, from its pinned image) **boots guarded with no `TVI-RCC-FIELD` on MCO1 and none on `USART6EN`.** The refusal records it does raise are each named in the PR.
- **USART6's DMA requests** route as RM0433 says, or are refused by name.
- **The planted cases,** each with a mutant:
  - MCO1 selecting a source that isn't running;
  - USART6 started with no kernel clock;
  - a restate file in the tarball edited by one byte (the binding check fails).
- **The subset contract:** `witnessed.sh` and `tviburi-check` agree on a subset run, as the contract states.
- **Every Phase 1 gate case still passes** (`TVI-WO-1205`'s clauses 1–7).
- **The memory budget holds** (`1201`'s job), re-measured with stdin on a pipe (F14).
- **CI boots ArduPilot enforcing,** HSI and HSE, from the tarball, judged by `tviburi-check` (F8). A planted would-refuse in any guard, not only GPIO, fails the job.
- **Each witness names its live rules,** and a subset run missing one fails `tviburi-check` (F11), with a mutant.
- **The release:** two byte-identical builds; `verify` passes; release notes with every changed hash.
- **CI is green.**

## 3. Fences

- **Fence:**
  - `model/` (the RCC, USART and DMA guards and their restatements);
  - `scripts/build-release` and `tools/`, for the tarball and the contract;
  - `tests/` and `.github/workflows/` (the enforcing boot, F8);
  - `spike/1300d/`;
  - `docs/releases/`;
  - `docs/work-orders/TVI-WO-1300d*`.
- **Not:**
  - the timer guard (the next work order);
  - Aethelgard;
  - the steering documents.

## 5. Adversarial pass, full

- **MCO1 allowed by widening the allow-list** without a page for each value.
- **USART6 covered by a special case** instead of the kernel-clock query every USART uses (`1300c`).
- **The MAVLink loss blamed on the consumer** without a reproduction that shows the consumer's DMA doing what RM0433 forbids.
- **A restate file in the tarball that doesn't match its `source` line,** and a check that still passes.

## 7. Flag-and-stop conditions

- **After (1),** with the table.
- **A fix needs a field or behaviour the manual is silent on.** Name it with a bench row.
- **The MAVLink loss is in the USART guard** and needs more than about 150 lines.
- **Any Phase 1 gate case changes verdict.**
- **A stage exceeds about 600 lines.** Propose a finer split.
- One PR for (1) and (2), left unmerged; the release in its own PR. Write `~/.cache/tvi-1300d/pr-title-body.md`.
