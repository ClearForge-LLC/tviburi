# Sentinel-03 (HSE) unarmed, as Aethelgard runs it: the fixture for TVI-WO-1300d F8's enforcing boot in CI

Ruled by the architect, 2026-12-01T05:16Z (Q6): vendor the board definition and a new 5 s unarmed capture, and pin the ELF
by its own hash. `tests/1301/ci-enforcing.sh` uses it, with `ACCEPT_RETYPE=drop` (below).

| Here | What | Source |
|---|---|---|
| `argv.bin` | the Renode argv of `aethelgard simulate --spec examples/sentinel-03.json --platform <generated>/board/sentinel-03.foreign.repl --firmware <the ELF below> --foreign 5000ms`, captured from `/proc/<pid>/cmdline` as Renode started; its scratch path (`/cache/scr/s03`) rewritten to `/var/lib/aethelgard`, where `tests/1301/replay-1301.sh` puts `varlib` | Aethelgard `main` `14357f4add99ec060e1ec74963cb5a530d0e8908`, its CLI and bridge built offline in its pinned tools image (`aethelgard-tools@sha256:5072d92f…`), captured on Furnace 2026-12-01 by Aethelgard `spike/4417/sh/capture.sh` (paths adapted). The CLI's own verdict: `pass`, peak 771,592 KiB |
| `varlib/…/tool/` | the CLI's scratch at that boot: `platform-booted.repl` (its `platform.repl` was byte-identical and is left out), `renode.config` (the same path rewrite), `reset.resc`, and Aethelgard's two sensor models `models/BMP581.cs` and `models/ICM42688P.cs` (MIT OR Apache-2.0, their own headers). **Left out:** `firmware.elf` (CI builds it), and Aethelgard's DShot models `AethelgardSTM32Timer.cs` and `AethelgardSTM32DMA.cs`: the argv still includes them, and `ACCEPT_RETYPE=drop` removes those includes with the platform's `retype.rs` block, so Tviburi's own timer and DMA guards run, as every guard must in the enforcing boot | the same capture |
| `boards/sentinel-03.hwdef.dat` | the board definition the ELF is built from: `OSCILLATOR_HZ 16000000` (an HSE, so ChibiOS selects `MCO1` = `hse_ck`) and USART6 (its WIFI MAVLink port) | Aethelgard `main` `14357f4a`, `crates/aethelgard-hwdef/tests/fixtures/sentinel-03.hwdef.dat`, last changed at `3ac0c729` (2026-11-30) |

**The ELF:** `ardupilot-build.sh boards sentinel-03` with the HSI fixture's build script (`../aet-1c32c8ea-ardupilot/container/ardupilot-build.sh`, sha256 `77cf09bd…`; Aethelgard `main`'s is `562c8e09…` today and was not used), `--network none`, in Aethelgard's pinned image `ghcr.io/clearforge-llc/aethelgard-ardupilot@sha256:e1809b909b02c7fd01b593a65f32d191169a5027ef61ceeae8e74cc08117c2b6`, must give sha256 `fc09d3d61187f830ebe546b6de221d5a073a7336109780c4d36c6696af8c8699`. Measured on Furnace, 2026-12-01: it does, byte for byte.

**Why not `ffec68c5…`**, the Sentinel-03 ELF Aethelgard's own runs used (AET-WO-4417 R5): that one is the output of Aethelgard's generator at `294e1071` (its `ardupilot-image` CI job, run 46270076486), a different commit from the committed hwdef fixture above. Both are HSE builds with USART6; this one is pinned by its own hash.
ArduPilot is GPL-3.0; its corresponding source is that image's, as Aethelgard publishes it (its `/SOURCES.md`).
