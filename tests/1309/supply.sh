# tests/1309/supply.sh — sourced. TVI-WO-1309 S3b (F4; ruled 2026-12-02T11:57Z Q6): a case with no firmware (a monitor plant) runs
# where the board's planted firmware runs (firmware/supply.rs, S3a): the supply, Scale 1 and DBP first (tests/1309/supply.resc), and
# the scale and DBP again after each `machine Reset` (tests/1309/scale1.resc), so the PWR guard judges the case's subject, not a
# missing supply step. A case with firmware gets none of it: the firmware writes its own (a second CR3 write is TVI-PWR-SUPPLY).
plant_lines() { # plant_lines <firmware path or -> <monitor lines...>: the case's monitor lines, one per line, with the prelude
  local fw=$1 l; shift
  if [ "$fw" != - ]; then
    printf '%s\n' "$@"
    return
  fi
  echo 'include @/repo/tests/1309/supply.resc'
  for l in "$@"; do
    printf '%s\n' "$l"
    [ "$l" != 'machine Reset' ] || echo 'include @/repo/tests/1309/scale1.resc'
  done
}
