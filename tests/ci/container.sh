# tests/ci/container.sh — the one CI container() (TVI-WO-1320, ruled 2026-12-26T22:05Z; RUL-22), sourced by every harness when
# TVIBURI_CI=1, which then has $here (its tree) and $work (its outputs). Each container runs through scripts/oom-sign, its
# entrypoint, which writes a sign file into a fresh $work/oom.* when the kernel OOM-killed a process in the container, for
# tests/mutants.sh (oomed): a runner journals no unit for it and podman reports none (runs 52009741178, 52012041456).
# tests/ci/common.sh keeps its own: its containers build and run the router, not a test.
container() {
  local o; o=$(mktemp -d "$work/oom.XXXXXX")
  podman run --rm --network none -v "$here/scripts/oom-sign:/tviburi-oom-sign:ro" -v "$o:/tviburi-oom" --entrypoint /tviburi-oom-sign "$@"
}
