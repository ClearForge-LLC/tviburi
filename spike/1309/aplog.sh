#!/usr/bin/env bash
# S6a (ruled 2026-12-06T16:46Z item 7): today's HSI ArduPilot boot, as CI's enforcing boot runs it, with the RCC's accesses logged
# (sysbus LogPeripheralAccess sysbus.rcc, planted before the ELF loads). Usage: aplog.sh REPO OUTDIR
set -uo pipefail
r=$1; w=$2; mkdir -p "$w/src" "$w/rel"
git -C "$r" archive HEAD | tar -x -C "$w/src"
echo "head $(git -C "$r" rev-parse --short HEAD) start $(date -u +%H:%MZ)"
img=$(sed -n 's/^IMAGE=//p' "$w/src/tests/spike.sh")
h=$(nice -n 10 ~/bin/capped-run --mem 8G -- --rm --network none -v "$w/src:/repo:ro" -v "$w/rel:/out" "$img" sh /repo/scripts/build-release /repo /out/release </dev/null 2>"$w/build.err" | grep -v '^capped-run:' | tail -1)
echo "release hash: $h"
f=$w/src/tests/1301/ci-aplog.sh
n=$(grep -n '^hsi=(-e ACCEPT_EXTERNAL' "$w/src/tests/1301/ci-enforcing.sh" | cut -d: -f1)
head -n "$n" "$w/src/tests/1301/ci-enforcing.sh" > "$f"
cat >> "$f" <<'EOS'
ack=hsi boot aplog aet-1c32c8ea-ardupilot sentinel-02 a799dfb6633537e74a8c3b7d8b6a464f185c255e377a612b7f9fcf8378dab1ef "${hsi[@]}" -e ACCEPT_PLANT="sysbus LogPeripheralAccess sysbus.rcc true"
check "aplog: the HSI boot, the RCC's accesses logged, passes tviburi-check --expect" "grep -qx 'CHECK PASS' '$work/aplog/check.txt'"
echo "outputs: $work"
EOS
TVIBURI_SCRATCH=$w bash "$f" "$w/rel/release/tviburi-release.tar" "$h" </dev/null > "$w/aplog.txt" 2>&1; echo "aplog-exit=$? end $(date -u +%H:%MZ)"
