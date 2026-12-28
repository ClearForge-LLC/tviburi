#!/usr/bin/env bash
# bench/twin.sh [ID...] — in the pinned tools image only (bench/selftest.sh starts it; /repo the source, read-only, /out the
# output). Builds every ELF bench/rows.tsv names (bench/elf.sh), the release (scripts/build-release), then boots each step of
# each row with a twin (column 13 not "-") on the guarded board with every guard recorded (RUL-19): the ELF loaded as
# the tests load firmware, virtual time run, then the step's reads by the monitor. Per step, /out/twin/<id>-<step>/:
# log.txt (one logFile for the whole run), split at the first R- marker the monitor logs into run-log.txt (the records while
# the firmware ran) and read-log.txt (those of the monitor's reads), and renode.out (the console). One file, not a second
# logFile after the run: Renode logs asynchronously, so records still queued at a switch landed in the second file
# (TVI-WO-1314, ruled 21:30Z: F2's two would-refuses lost from run-log.txt). The logger keeps their order, so a record made
# while the firmware ran precedes the marker logged after RunFor returns.
# Then /out/twin.tsv: id, step, elf, the would-refuse rules while the firmware ran (comma-separated, "-" for none), the guards'
# witnesses there, and the reads, NAME=0xVALUE comma-separated.
set -euo pipefail
export PATH=/opt/cargo/bin:$PATH RUSTUP_HOME=/opt/rustup CARGO_HOME=/out/cargo-home
TWIN_TIME=${TWIN_TIME:-0.2}

rows=/repo/bench/rows.tsv
/repo/bench/elf.sh /out/elf $(awk -F'\t' '!/^#/ && NF > 1 && $4 != "-" { print $4 }' "$rows" | sort -u)
/repo/scripts/build-release >/dev/null
sed -e 's#^using "\./#using "/repo/model/#' -e 's/^    mode: "enforcing"$/    mode: "recorded"/' /repo/model/tviburi-nucleo-h753zi.repl >/out/platform.repl
grep -q 'mode: "enforcing"' /out/platform.repl && { echo "twin: a guard left enforcing" >&2; exit 5; }

: >/out/twin.tsv
awk -F'\t' '!/^#/ && NF > 1 && $13 != "-" { print $1 "\t" $2 "\t" $4 "\t" $9 "\t" $13 }' "$rows" | while IFS=$'\t' read -r id step elf reads twin; do
  t=$TWIN_TIME; case $twin in *@*) t=${twin##*@} ;; esac
  if [ $# -gt 0 ] && ! printf '%s\n' "$@" | grep -qx "$id"; then continue; fi
  d=/out/twin/$id-$step
  mkdir -p "$d"
  {
    echo "logFile @$d/log.txt"
    echo "include @/out/release/Tviburi.cs"
    echo "emulation SetSeed 1"
    echo "mach create"
    echo "machine LoadPlatformDescription @/out/platform.repl"
    echo "sysbus LoadELF @/out/elf/$elf"
    echo "cpu VectorTableOffset 0x08000000"
    echo "emulation RunFor \"$t\""
    for nv in ${reads//,/ }; do echo "log \"R-${nv%%=*}\""; echo "echo \"R-${nv%%=*}\""; echo "sysbus ReadDoubleWord ${nv#*=}"; done
    echo 'log "TVIBURI-END"'
    echo 'echo "TVIBURI-END"'
    echo "quit"
  } >"$d/run.resc"
  s=$(date +%s)
  /repo/scripts/renode-held 300 renode --disable-gui --console --plain "$d/run.resc" >"$d/renode.out" 2>&1 || echo "twin: $id-$step renode exit $?" >&2
  /repo/scripts/monitor-output "$d/renode.out" >"$d/monitor.txt"
  awk -v run="$d/run-log.txt" -v rd="$d/read-log.txt" '/\] Script: (R-|TVIBURI-END$)/ { f = 1 } { print > (f ? rd : run) }' "$d/log.txt" 2>/dev/null || true
  touch "$d/run-log.txt" "$d/read-log.txt"
  vals=
  for nv in ${reads//,/ }; do
    v=$(grep -A1 -x "R-${nv%%=*}" "$d/monitor.txt" | sed -n 2p)
    vals="$vals${vals:+,}${nv%%=*}=${v:-none}"
  done
  rules=$(grep -o '"tviburi":"would-refuse".*' "$d/run-log.txt" 2>/dev/null | grep -o '"rule":"[^"]*"' | cut -d'"' -f4 | paste -sd, -) || true
  wit=$(grep -c '"tviburi":"witness"' "$d/run-log.txt" 2>/dev/null || true)
  grep -qx TVIBURI-END "$d/monitor.txt" && grep -q '\] Script: TVIBURI-END$' "$d/read-log.txt" || vals="$vals${vals:+,}END=missing"
  printf '%s\t%s\t%s\t%s\t%s\t%s\n' "$id" "$step" "$elf" "${rules:--}" "$wit" "$vals" >>/out/twin.tsv
  echo "twin: $id-$step $elf $(( $(date +%s) - s ))s rules=${rules:--} witnesses=$wit" >&2
done
