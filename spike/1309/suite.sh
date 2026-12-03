#!/usr/bin/env bash
# spike/1309/suite.sh VARIANT — TVI-WO-1309 stage (1): the whole suite (tests/spike.sh, group "all") on a scratch copy of HEAD.
#   probe      the stage (1) probes patched in (spike/1309/probe/patch.py). No verdict may change: the probes log, they never
#              record. Each case's probe lines are what each new rule would have said there.
#   probe-pwr  the same, with the PWR guard on Tviburi's own board (model/stm32h7-pwr-restate.repl added to the board, `tviburiPwr`
#              enforcing at revision V, `pwr` added to scripts/guards): every verdict that changes is F4's cost.
#   probe-pwr-vos1  probe-pwr, with every firmware but pwr.rs and flash.rs given the supply and VOS1 first (prelude.py): the cost
#              left once the firmware is fixed.
#   flash-cr3  probe-pwr-vos1, with flash.rs given the supply configuration only (prelude.py --flash-cr3), and only the flash-*
#              tests run: what refuses behind the supply clause.
# Under Furnace's full-suite lock (~/.cache/aet-architect/full-suite.lock). Output: $TVIBURI_SCRATCH/suite-VARIANT.txt and the
# suite's own per-case directories under $TVIBURI_SCRATCH/suite-VARIANT/.
set -euo pipefail
here=$(cd "$(dirname "$0")/../.." && pwd)
v=$1
scratch=${TVIBURI_SCRATCH:-$HOME/.cache/tvi-1309}
out=$scratch/suite-$v; mkdir -p "$out"
src=$(mktemp -d "$scratch/src-$v.XXXXXX")
git -C "$here" archive HEAD | tar -x -C "$src"
python3 -I "$here/spike/1309/probe/patch.py" "$src" > "$out/patch.txt"
if [ "$v" = probe-pwr ] || [ "$v" = probe-pwr-vos1 ] || [ "$v" = flash-cr3 ]; then
  b=$src/model/tviburi-nucleo-h753zi.repl
  sed -i 's#^using "\./stm32h7-adc-restate.repl"$#&\nusing "./stm32h7-pwr-restate.repl"#' "$b"
  printf '\n// TVI-WO-1309 stage (1) measurement: the PWR guard on the board (F4).\ntviburiPwr:\n    mode: "enforcing"\n    revision: "V"\n' >> "$b"
  sed -i 's/ dmamux1"$/ dmamux1 pwr"/' "$src/scripts/guards"
  grep -q 'stm32h7-pwr-restate' "$b" && grep -q ' pwr"$' "$src/scripts/guards"
  # tests/1308/pwr.sh appends the restatement and tviburiPwr to the board, which now has both (E02 in every pwr case of the first
  # probe-pwr run): it takes the board as it is. Its nopwr and addr cases lose their meaning here (the board has PWR; the
  # declaration line is in the using'd file, out of PLATFORM_SED's reach).
  python3 -I - "$src/tests/1308/pwr.sh" <<'PY'
import sys
p = sys.argv[1]; s = open(p).read()
old = '        echo; cat "$src/model/stm32h7-pwr-restate.repl"; printf \'\\ntviburiPwr:\\n    mode: "enforcing"\\n    revision: "V"\\n\'\n'
assert s.count(old) == 1, 'pwr.sh append line not found'
open(p, 'w').write(s.replace(old, '        :\n'))
PY
fi
[ "$v" = probe-pwr-vos1 ] && python3 -I "$here/spike/1309/prelude.py" "$src" >> "$out/patch.txt"
tests=all
if [ "$v" = flash-cr3 ]; then
  python3 -I "$here/spike/1309/prelude.py" "$src" --flash-cr3 >> "$out/patch.txt"
  tests=$(TVIBURI_TESTS=list "$src/tests/spike.sh" "$src" | grep '^flash-' | tr '\n' ' ')
fi
echo "src $src" > "$out/run.txt"
TVIBURI_TESTS=$tests TVIBURI_SCRATCH=$out flock "$HOME/.cache/aet-architect/full-suite.lock" "$here/tests/spike.sh" "$src" >> "$out/run.txt" 2>&1 || echo "suite exit $?" >> "$out/run.txt"
echo "suite done" >> "$out/run.txt"
