# tests/ci/container.sh — the one CI container() (TVI-WO-1320, ruled 2026-12-26T22:05Z; RUL-22), sourced by every harness when
# TVIBURI_CI=1, which then has $here (its tree) and $work (its outputs). Each container runs through scripts/oom-sign, its
# entrypoint, which writes a sign file into a fresh $work/oom.* when the kernel OOM-killed a process in the container, for
# tests/mutants.sh (oomed, which gives why).
# tests/ci/common.sh keeps its own: its containers build and run the router, not a test.
# A container that ran but left no sign (its count unread, its write failed, or it was killed whole) leaves `unread`, which
# oomed reads as no verdict (#141 review, S2: fail closed); podman's own failures (125, 126, 127) start no oom-sign.
container() {
  local o r=0; o=$(mktemp -d "$work/oom.XXXXXX")
  podman run --rm --network none -v "$here/scripts/oom-sign:/tviburi-oom-sign:ro" -v "$o:/tviburi-oom" --entrypoint /tviburi-oom-sign "$@" || r=$?
  [ -s "$o/kernel.oom" ] || case $r in 125|126|127) ;; *) echo "unread: podman exit $r, no sign from scripts/oom-sign" >"$o/kernel.oom" ;; esac
  return $r
}
