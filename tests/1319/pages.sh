#!/usr/bin/env bash
# tests/1319/pages.sh [SRC]: TVI-WO-1319, every guard field row's RM0433 Rev 9 page against tests/1319/pages.tsv (the page that
# heads the field, from the held text by tests/1319/pages.py regen; tests/1319/pages-held.sh reruns that on Furnace). Each case
# one container in the pinned tools image, no network, the source read-only.
#   table  the guards' rows and the table agree, row for row
#   plant  a copy of the guards with one page planted wrong (DMA_LIFCR CTCIF0 at p660, its old page) fails, naming the row
#   width  a copy of the table that marks a row not ruled (DMA_LIFCR CTCIF0) as beyond the drawn width fails, naming it
#   TVIBURI_TESTS="table plant"  run only these cases. Exit 0 only if every selected case passed.
set -euo pipefail
here=$(cd "$(dirname "$0")/../.." && pwd)
CASES="table plant width"
IMAGE=$(sed -n 's/^IMAGE=//p' "$here/tests/spike.sh")
src=$(cd "${1:-$here}" && pwd)
scratch=${TVIBURI_SCRATCH:-$HOME/.cache/tviburi}
mkdir -p "$scratch"
work=$(mktemp -d "$scratch/pages.XXXXXX")
if [ "${TVIBURI_CI:-}" = 1 ]; then
  container() { podman run --rm --network none "$@"; }
else
  [ -x "$HOME/bin/capped-run" ] || { echo "no ~/bin/capped-run; TVIBURI_CI=1 is for CI runners only" >&2; exit 2; }
  container() { nice -n 10 "$HOME/bin/capped-run" --mem 2G -- --rm --network none "$@"; }
fi
fails=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }
run() { local rc=0; container -v "$src:/repo:ro,Z" -v "$work:/w:Z" "$IMAGE" sh -c "$1" </dev/null >"$work/$2.out" 2>&1 || rc=$?; echo $rc; }
for t in ${TVIBURI_TESTS:-$CASES}; do
  case $t in
  table)
    rc=$(run 'python3 -I /repo/tests/1319/pages.py check /repo/tests/1319/pages.tsv /repo/model' table)
    check "table: every guard field row cites the page that heads its field, as tests/1319/pages.tsv records (RM0433 Rev 9)" \
      "[ $rc = 0 ] && grep -qE '^pages: [0-9]+ rows, 0 differences$' '$work/table.out'" ;;
  plant)
    rc=$(run 'cp -r /repo/model /w/model && sed -i "s/\"CTCIF0\", 5, 5, \(.*\), 661),\$/\"CTCIF0\", 5, 5, \1, 660),/" /w/model/GuardedSTM32DMA.cs \
      && grep -q "\"CTCIF0\", 5, 5, .*, 660),\$" /w/model/GuardedSTM32DMA.cs && python3 -I /repo/tests/1319/pages.py check /repo/tests/1319/pages.tsv /w/model' plant)
    check "plant: DMA_LIFCR CTCIF0 planted at p660 fails the check, naming the row and the page that heads it (p661)" \
      "[ $rc = 1 ] && grep -q 'DMA_LIFCR/CTCIF0/5: cites p660, its field is headed on p661\$' '$work/plant.out' && grep -qE '^pages: [0-9]+ rows, 1 differences$' '$work/plant.out'" ;;
  width)
    rc=$(run 'awk -F"\t" -v OFS="\t" "\$2 == \"DMA_LIFCR\" && \$3 == \"CTCIF0\" { \$6 = \"width\"; \$7 = \$8 = \"\" } { print }" /repo/tests/1319/pages.tsv > /w/pages.tsv \
      && grep -q "	CTCIF0	5	661	width" /w/pages.tsv && python3 -I /repo/tests/1319/pages.py check /w/pages.tsv /repo/model' width)
    check "width: a row not ruled beyond the drawn width (DMA_LIFCR CTCIF0) marked so fails the check, naming it (Amendment 1, Q2)" \
      "[ $rc = 1 ] && grep -q 'DMA_LIFCR/CTCIF0/5: width, but not a ruled key\$' '$work/width.out'" ;;
  *) echo "unknown case: $t" >&2; exit 2 ;;
  esac
done
[ "$fails" = 0 ]
