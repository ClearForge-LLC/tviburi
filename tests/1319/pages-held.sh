#!/bin/bash
# tests/1319/pages-held.sh [HELD_TEXT]: TVI-WO-1319, regenerate tests/1319/pages.tsv from the held RM0433 Rev 9 text (default
# ~/.cache/aet-held/rm0433-rev9.txt, sha256 8e02c0c01d35d22a...) and compare it, byte for byte, with the committed table. Run where
# the held text is (Furnace), after any change to a guard's Fields rows; CI checks the guards against the committed table
# (tests/1319/pages.sh). Exit 0 on a match.
set -euo pipefail
held=${1:-$HOME/.cache/aet-held/rm0433-rev9.txt}
here=$(cd "$(dirname "$0")" && pwd)
want=8e02c0c01d35d22a69e41325a382170d03ad17ff3c36a756f5e1c77fb659cfb4
[ -f "$held" ] || { echo "pages-held: no held text at $held"; exit 2; }
[ "$(sha256sum <"$held" | cut -c1-64)" = "$want" ] || { echo "pages-held: $held is not the held RM0433 Rev 9 text ($want)"; exit 1; }
python3 -I "$here/pages.py" regen "$held" "$here/../../model" > "$here/pages.new"
if cmp -s "$here/pages.new" "$here/pages.tsv"; then rm -f "$here/pages.new"; echo "pages-held: match"; else echo "pages-held: DIFFERS (see $here/pages.new)"; exit 1; fi
