# Response to the 2026-11-30 audit

**Read with:** `2026-11-30-fable-audit.md`. **Ruled:** Scotty, 2026-11-30, who agreed with every recommendation below.

## Verdicts on the high findings

Each was checked against `main` `cc65a4c` where that was cheap. **Confirmed** means the code shows it; **plausible** means the auditor's evidence holds and it wasn't re-run here. None is disputed. "high*" is the auditor's mark: critical once a consumer gates on a guarded pass.

| # | Finding | Verdict | Where it goes |
|---|---|---|---|
| F1 | No consumer enforces the records contract yet | **Confirmed** at audit time. Since then Aethelgard has merged its records reader (`AET-WO-4417` d1) and has the judges in review (d2a). | Aethelgard `4417`; the README now says no Aethelgard verdict is guarded yet |
| F2 (high*) | No bus start checks its pins: `WhichSignal` has no caller outside tests | **Confirmed** (its only callers are `tests/1301/gpio.sh:196`, `:237`) | `TVI-WO-1309` |
| F3 (high*) | A PLL outside RM0433's ranges counts as running | **Confirmed** (`GuardedSTM32H7_RCC.cs:1083`: on, enabled and with a source; no range) | `TVI-WO-1309` |
| F4 (high*) | Without a PWR guard the voltage-scale rules are off, and Tviburi's own board has none | **Confirmed** (no `pwr` in `model/tviburi-nucleo-h753zi.repl` or `scripts/guards`) | `TVI-WO-1309`, with the board's firmware fixed rather than the guard left off |
| F5 (high*) | Gate clause 1 says "refuses by name" while 1,583 of 1,982 fields are read only | Plausible (the recount is the auditor's) | **Done in this PR:** the README states the split. `TVI-WO-1309` adds the record that makes it visible |
| F6 (high*) | 143 `stock-wrong` rows pass silently, and 129 accept any value | Plausible | `TVI-WO-1309` |
| F7 (high*) | "Acknowledged by name" is keyed by value | Plausible | `TVI-WO-1309` |
| F8 | CI never boots real ArduPilot enforcing | Plausible, and v0.1.0's HSE refusal is the consequence | `TVI-WO-1300d`, widened |
| F9 | Eight `predicted-fault` rules have no bench row, and all 36 rows read "not run" | Plausible | `TVI-WO-1309` |
| F10 | Clean records while MAVLink is lost | **Known:** found by Aethelgard `4417` | `TVI-WO-1300d` (already in scope) |

## Mediums, lows and the rest

- **`TVI-WO-1300d`, widened:**
  - F11, the live-rule set in each witness, and the subset contract;
  - F14, stdin held on a pipe in every harness, with the budget re-measured.
- **`TVI-WO-1309`:**
  - F12, fields the ledger calls judged that are only stored;
  - F13, the untested `TVI-RCC-PLL` branches and `machine Reset` cases;
  - F23, record offsets.
- **CI and release (backlog rows; the first CI work order after 1309):**
  - F15, the self-routing check;
  - F16, release provenance and immutability;
  - F18, Python outside the pinned image;
  - F24, mutants killed for the wrong reason;
  - F25, one verifier;
  - F26, the image digest defined once.
- **Docs (the architect's):** F20 is done here (the README). F21 (stale roadmap rows and the consumer checklist) and F22 go in the next docs PR.
- **Identity and citations (backlog):** F17, prose as identity; F19, a checkable citation index.
- **The seam with Aethelgard (F27, the timer's period convention):** a coordinated work order before a motor flies, as the roadmap already names.
- **Cost and subtractions:** backlog rows, starting with building the tools once per shard and fixing stdin before more budget runs.

## The auditor's paragraph for the owner, adopted

"The cheapest honest fix is a visible, non-failing record for every acknowledged or known-wrong path, so the twin stops being silent exactly where it knows it differs from silicon." That is `TVI-WO-1309`'s core.

## What held

The auditor tried and failed to break these:
- record forgery from firmware;
- `tviburi-check` against a refusal, a missing witness, a recorded witness or a wrong version;
- either verifier against an edited overlay, constant, ledger or tarball under a pinned hash;
- `sha256.rs` and `tar.rs`.

It found no locale, time, directory-order or hash-map dependence in the release, and no environment or path read in a guard. v0.1.0's asset equals its notes and its tag, byte for byte.
