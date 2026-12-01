#!/bin/bash
# tests/1301/witnessed.sh CONSOLE MANIFEST [INSTANCE...] — TVI-WO-1204 (6): a witness per restated instance. Every instance the release puts
# under a guard (the MANIFEST's `restate` and `retype` lines) must have a witness record on the boot's console under its own name:
# named, not counted, so 30 witnesses that are not the 30 restated instances fail. The console's records are read as RUL-11
# frames them: a stamp, `[LEVEL] `, then `<source>: {"tviburi":"witness"`. Prints the instances with no witness; exit 0 only if
# there are none. Run by tests/1301/ci-memory.sh on each branch boot of the consumer's fixture, whose platform declares both
# retyped instances.
# TVI-WO-1300d (the subset contract, ruled 2026-12-01T05:16Z Q4): with INSTANCEs, the instances a consumer restated (fewer files,
# never an edited one), each one the MANIFEST puts under a guard, and those alone must witness, as tools/tviburi-check takes the
# instances it is given: the two agree on a subset run. Without, every instance the MANIFEST puts under a guard.
set -euo pipefail
[ $# -ge 2 ] || { echo "usage: witnessed.sh CONSOLE MANIFEST [INSTANCE...]" >&2; exit 2; }
want=$(awk '$1 == "restate" || $1 == "retype" {print $3}' "$2" | sort -u)
if [ $# -gt 2 ]; then
  sub=$(printf '%s\n' "${@:3}" | sort -u)
  out=$(comm -23 <(printf '%s\n' "$sub") <(printf '%s\n' "$want") | paste -sd' ' -)
  [ -z "$out" ] || { echo "witnessed: $out is not under a guard in this release"; exit 2; }
  want=$sub
fi
[ -n "$want" ] || { echo "witnessed: the manifest puts no instance under a guard"; exit 1; }
got=$(tr -d '\r' <"$1" | sed -n 's/^\[[0-9:.]*\]  *\[[A-Z]*\] \([A-Za-z0-9_]*\): {"tviburi":"witness".*/\1/p' | sort -u)
missing=$(comm -23 <(printf '%s\n' "$want") <(printf '%s\n' "$got") | paste -sd' ' -)
if [ -n "$missing" ]; then
  echo "witnessed: no witness for $missing (of $(wc -l <<<"$want") instances under a guard)"
  exit 1
fi
echo "witnessed: every one of the $(wc -l <<<"$want") instances under a guard has a witness"
