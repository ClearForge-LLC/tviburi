#!/usr/bin/env bash
# spike/1320/probe.sh N OUT — TVI-WO-1320 step 0 (spike/1320/PREDICTIONS.md): tests/1308/pwr.sh's `second` case, N times, with
# its container capped at 200M as mutverdict's `oom` row caps it. It runs on Furnace (capped-run) and on a CI runner
# (TVIBURI_CI=1, plain podman). The tree is a `git archive HEAD` copy with pwr.sh edited, as the row edits it, plus:
#   - in the CI branch, the container is named and kept until podman's OOMKilled and exit code are read, then removed;
#   - inside the container, an EXIT trap prints its own cgroup's memory.max, memory.events and memory.peak, and /proc/self/cgroup.
# PROBE_MEM (default 200M) is the cap; PROBE_ENV and PROBE_JOBS=N set cargo's jobs in the container. Per run it prints /proc/vmstat oom_kill before and after, pwr.sh's rc, the PROBE lines, and the first OOM-like line of
# each output. Diagnostic only; nothing here is a test.
set -euo pipefail
n=$1; out=$(mkdir -p "$2" && cd "$2" && pwd)
here=$(cd "$(dirname "$0")/../.." && pwd)
src=$out/src; rm -rf "$src"; mkdir -p "$src"
git -C "$here" archive HEAD | tar -x -C "$src"
p=$src/tests/1308/pwr.sh
edit() { python3 -I -c 'import sys; f,a,b=sys.argv[1:]; s=open(f).read(); assert s.count(a)==1, (f, a); open(f,"w").write(s.replace(a,b))' "$@"; }
edit "$p" '  container() { podman run --rm --network none "$@"; }' \
  '  container() { local c=p1320-$$-$RANDOM r=0; podman run --name "$c" --network none --memory ${PROBE_MEM:-200M} --memory-swap ${PROBE_MEM:-200M} "$@" || r=$?; podman inspect "$c" --format "PROBE podman OOMKilled={{.State.OOMKilled}} exit={{.State.ExitCode}} id={{.Id}}" >>"$PROBE_DIAG" 2>&1 || true; echo "PROBE podman events: $(podman events --stream=false --since 30m --filter container=$c --format "{{.Status}}" 2>&1 | sort | uniq -c | tr -s " \n" " ")" >>"$PROBE_DIAG"; podman rm -f "$c" >/dev/null 2>&1 || true; return $r; }'
edit "$p" '  container() { nice -n 10 "$HOME/bin/capped-run" --mem 8G -- --rm --network none "$@"; }' \
  '  container() { nice -n 10 "$HOME/bin/capped-run" --mem ${PROBE_MEM:-200M} -- --rm --network none "$@"; }'
edit "$p" '    export PATH=/opt/cargo/bin:$PATH RUSTUP_HOME=/opt/rustup CARGO_HOME=/out/cargo-home
    v=$(/repo/scripts/build-release) || exit 92' \
  '    export PATH=/opt/cargo/bin:$PATH RUSTUP_HOME=/opt/rustup CARGO_HOME=/out/cargo-home
    probe() { for f in memory.max memory.events memory.peak; do echo "PROBE $f: $(tr "\n" " " < /sys/fs/cgroup/$f 2>&1)"; done; echo "PROBE cgroup: $(tr "\n" " " < /proc/self/cgroup)"; }; trap probe EXIT
    v=$(/repo/scripts/build-release) || exit 92'
# Stage marks, in a file on the mount (it survives a kill): the step that was running when the container ended.
edit "$p" '    v=$(/repo/scripts/build-release) || exit 92' '    echo build-release >/out/stage; v=$(/repo/scripts/build-release) || exit 92'
edit "$p" '    cargo build --quiet --offline --locked --manifest-path /repo/tools/tviburi-check/Cargo.toml' '    echo check-build >/out/stage; cargo build --quiet --offline --locked --manifest-path /repo/tools/tviburi-check/Cargo.toml'
edit "$p" '    /repo/scripts/renode-held 120 renode' '    echo renode >/out/stage; /repo/scripts/renode-held 120 renode'
# PROBE_ENV: words exported in the container before the build (e.g. DOTNET_GCHeapHardLimit=0x2000000, which is hex).
if [ -n "${PROBE_ENV:-}" ]; then
  edit "$p" '    probe() { for f' "    export $PROBE_ENV
    probe() { for f"
fi
# PROBE_JOBS: cargo's jobs inside the container (a 4-vCPU runner's default), where Furnace's would be its 20 cores.
if [ -n "${PROBE_JOBS:-}" ]; then
  edit "$p" '    probe() { for f' "    export CARGO_BUILD_JOBS=$PROBE_JOBS
    probe() { for f"
fi
vm() { awk '$1 == "oom_kill" { print $2 }' /proc/vmstat; }
for i in $(seq "$n"); do
  w=$out/run$i; rm -rf "$w"; mkdir -p "$w"
  a=$(vm); t0=$(date +%s); rc=0
  PROBE_DIAG=$w/podman.txt TVIBURI_TESTS=second TVIBURI_SCRATCH=$w bash "$p" "$src" >"$w/pwr.txt" 2>&1 || rc=$?
  b=$(vm); t1=$(date +%s)
  echo "== run $i: rc=$rc vmstat_oom_kill $a->$b wall=$((t1 - t0))s $(grep -h '^\(ok\|FAIL\) ' "$w/pwr.txt" | head -1 | cut -c1-80)"
  cat "$w/podman.txt" 2>/dev/null || true
  # The unit that held the container, in the user journal: capped-run's scope (Furnace), or podman's libpod-<id>.scope (runner).
  u=$(grep -ho 'run-p[0-9]*-i[0-9]*\.scope' "$w"/pwr.*/second.stdout 2>/dev/null | head -1 || true)
  [ -n "$u" ] || u=$(sed -n 's/.* id=\([0-9a-f]*\)$/libpod-\1.scope/p' "$w/podman.txt" 2>/dev/null | head -1)
  [ -z "$u" ] || echo "journal $u: $(XDG_RUNTIME_DIR=/run/user/$(id -u) journalctl --user --no-pager -u "$u" 2>/dev/null | grep -oE "killed some processes in this unit|Failed with result '[a-z-]*'" | sort -u | tr '\n' ';')"
  for g in "$w"/pwr.*/second/stage; do [ -f "$g" ] && echo "stage at the end: $(cat "$g")"; done
  grep -rh '^PROBE \|renode-exit=' "$w" --include='*.stdout' 2>/dev/null | cut -c1-220 || true
  for r in "$w"/pwr.*/second/renode.out; do [ -f "$r" ] && { echo "renode.out: $(wc -l < "$r") lines; last:"; tail -n 4 "$r" | cut -c1-200; }; done
  grep -rhoiE 'OutOfMemory[A-Za-z]*|out of memory[^"]{0,60}|^Killed|memory allocation of [0-9]+ bytes failed|signal: 9|SIGKILL|exit code 137|GC heap hard limit[^"]{0,40}' "$w" 2>/dev/null | sort | uniq -c | head -5 || true
done
