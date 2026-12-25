#!/usr/bin/env bash
# TVI-WO-1316 (0) P7: does an edit to an A-row home's prose, outside its A-rows, move the release hash? (audit F17)
# prose-hash.sh TREE OUT: builds the release (scripts/build-release in the pinned image) from TREE as is, and from a copy
# whose docs/work-orders/TVI-WO-1206.rm0433.md has one character changed in §1 (line 10's first `the` becomes `teh`,
# outside §3's A-rows), and prints each hash.
set -euo pipefail
tree=$1 out=$2 f=docs/work-orders/TVI-WO-1206.rm0433.md
img=$(sed -n 's/^IMAGE=//p' "$tree/tests/spike.sh")
cp -r "$tree" "$out/edited"
sed -i '10s/\bthe\b/teh/' "$out/edited/$f"
echo "edit: $(diff "$tree/$f" "$out/edited/$f" | grep -c '^[<>]') lines differ, line 10 only: $(diff "$tree/$f" "$out/edited/$f" | sed -n 1p)"
for side in as-is edited; do
  t=$tree; [ $side = edited ] && t=$out/edited
  mkdir -p "$out/$side"
  h=$(nice -n 10 ~/bin/capped-run --mem 6G -- --rm --network none --cpus 6 -e CARGO_BUILD_JOBS=6 -v "$t:/repo:ro,Z" -v "$out/$side:/out:Z" "$img" sh /repo/scripts/build-release /repo /out/release 2>/dev/null)
  echo "$side $h"
done
