#!/usr/bin/env bash
# tests/ci/held-pages.sh [--write] — TVI-WO-1316 (1), R1: on Furnace, where the held texts are, the page index's
# recorded evidence. It builds this checkout's release (ci/release.sh tree, in the pinned image), then runs
# `tviburi-release pages` against the held RM0433 Rev 9 and DS12117 Rev 10 texts (~/.cache/aet-held, or TVIBURI_HELD).
# That regenerates tests/ci/pages.tsv from the release's sources and ledger, the hand inputs (tests/ci/pages-hand.tsv) and
# the held texts, and compares it with the committed one. On a pass it writes tests/ci/pages.log and its pin,
# tests/ci/pages.log.sha256, which CI checks (`tviburi-release pages-check`). With --write, it replaces tests/ci/pages.tsv
# first. The held texts are mounted read-only and nothing of theirs is written: the index holds line numbers and hashes.
# Exit 0 on a pass; 1 when the index is not what the held texts give, or a row is refused; 2 on a usage error.
set -euo pipefail
. "$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)/common.sh"   # here, IMAGE, container(), ci
trap 'rm -rf "$ci"' EXIT
write= mode=ro
[ "${1:-}" != --write ] || { write=--write mode=rw; shift; }
[ $# -eq 0 ] || { echo "usage: tests/ci/held-pages.sh [--write]" >&2; exit 2; }
held=${TVIBURI_HELD:-$HOME/.cache/aet-held}
for f in rm0433-rev9.txt ds12117-rev10.txt; do
  [ -f "$held/$f" ] || { echo "held-pages: no held text at $held/$f: run on Furnace" >&2; exit 2; }
done
"$here/ci/release.sh" tree "$here" "$ci/rel" >/dev/null || { echo "held-pages: this checkout's release did not build" >&2; exit 1; }
in_image "cargo build --quiet --offline --locked --manifest-path tools/tviburi-release/Cargo.toml --target-dir /w/target" \
  || { echo "held-pages: tviburi-release did not build" >&2; exit 1; }
rc=0
container -v "$here:/repo:$mode,Z" -v "$ci:/w:ro,Z" -v "$held:/held:ro,Z" "$IMAGE" /w/target/debug/tviburi-release \
  pages $write /w/rel/release /repo /held/rm0433-rev9.txt /held/ds12117-rev10.txt >"$ci/pages.log" || rc=$?
cat "$ci/pages.log"
[ $rc = 0 ] || exit 1
cp "$ci/pages.log" "$here/tests/ci/pages.log"
sha256sum <"$here/tests/ci/pages.log" | cut -c1-64 >"$here/tests/ci/pages.log.sha256"
echo "held-pages: wrote tests/ci/pages.log and its pin"
