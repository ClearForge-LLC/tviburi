# Tviburi

A digital twin for commercial microcontrollers that refuses to claim it has simulated anything it has not actually modeled.

**Status:** Phase 1's gate is judged met under the recommended cut (`TVI-WO-1205`). The first release, **v0.1.0, was published 2026-11-28** from `53478fa` (tag `v0.1.0`); its MANIFEST restates 34 STM32H7 instances. **v0.2.0 was published 2026-12-02** from `d9e9c1a` (`TVI-WO-1300d`: ArduPilot on an HSE board, guarded; MANIFEST format 3, `docs/releases/v0.2.0.md`). Phase 2, the consumer's integration, is under way: no Aethelgard verdict is guarded yet, and Aethelgard's guarded opt-in waits for `TVI-WO-1309`, which is part built (`docs/handoff.md`). **Two limits to know before trusting a pass** (`docs/reviews/2026-11-30-fable-audit.md`):
- **Not every field above the cut refuses.** Of 1,982, 399 are guarded and 1,583 are read, which means they pass with no record. 143 rows are known `stock-wrong`, and an acknowledged path passes for every firmware.
  - *Since `TVI-WO-1309` S5 (#93, unreleased):* each such path leaves an `acknowledged` record, once per field, and never changes a verdict. An `acknowledged` record compares a field with the twin's value at reset, not silicon's; where the stock model's reset differs from RM0433's, the first write recorded can move by one.
- **v0.1.0 refuses every ArduPilot H7 build with an HSE at 0 s.** v0.2.0 (`TVI-WO-1300d`) fixes it.

The supported entry points are Tviburi's runner (`scripts/tviburi-spike`) and the records contract: a load witness, then an end record, with no refusal, on Renode's log under the guarded peripheral's name. A consumer checks it with `tools/tviburi-check`. Renode's own exit status is not a verdict.

## Where to go

| I want to know | Read |
|---|---|
| Why this exists and what must stay true | [`docs/northstar.md`](docs/northstar.md) |
| What it is and how it is shaped | [`docs/architecture.md`](docs/architecture.md) |
| What order it gets built in, and what "done" means | [`docs/roadmap.md`](docs/roadmap.md) |
| The state of the work, and what is next | [`docs/handoff.md`](docs/handoff.md) |
| How work is done here, and how a build session works | [`docs/process.md`](docs/process.md), [`AGENTS.md`](AGENTS.md) |
| Past reviews and the blind comparison | [`docs/reviews/`](docs/reviews/) |

## Relationship to Aethelgard

Aethelgard is the first consumer. It will load Tviburi's guarded models into the Renode it already runs, pinned by hash, and fail a gate on any refusal. Tviburi owns the models and the gap ledger. Aethelgard owns the specification-to-board-and-firmware path, its trace, and the gates. What crosses between them is in [`docs/architecture.md`](docs/architecture.md) §1 and §4.

---

This README points. It does not define. The invariants, the rulings, and the phases each have exactly one home.

Licensed under either of MIT ([`LICENSE-MIT`](LICENSE-MIT)) or Apache-2.0 ([`LICENSE-APACHE`](LICENSE-APACHE)), at your option.
