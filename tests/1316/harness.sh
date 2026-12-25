#!/usr/bin/env bash
# tests/1316/harness.sh [SRC] — TVI-WO-1316's harness cases, on the host, no container. parse (F33): tests/mutants.sh's sign of a
# shell or awk program that does not parse, read from
# SRC's tests/mutants.sh (its `local parse=` and `local notparse=` lines), held to each parser's own messages, measured on
# 2026-12-25: bash 5.2.37 (the image's, and the CI runners') and 5.3.9 (Furnace's), dash (the image's sh), mawk 1.3.4 (the
# image's awk) and gawk (the host's). A message that is a parse error must match; a run-time error, a nested run's quote of a
# sign mid-line and a Renode line must not. suites (R1): a SUITES row whose file is missing, or holds no CASES line, stops
# tests/spike.sh's list (exit 2), so no suite is dropped unseen. SRC defaults to this checkout.
#   TVIBURI_TESTS="parse suites"  run only these cases.
# Exit 0 only if every selected case passed.
set -euo pipefail

here=$(cd "$(dirname "$0")/../.." && pwd)
CASES="parse suites"
src=$(cd "${1:-$here}" && pwd)

fails=0
check() { if eval "$2"; then echo "ok   $1"; else echo "FAIL $1"; fails=$((fails + 1)); fi; }

for t in ${TVIBURI_TESTS:-$CASES}; do
  case $t in
  parse)
    parse=$(sed -n "s/^    local parse='\(.*\)'$/\1/p" "$src/tests/mutants.sh")
    notparse=$(sed -n "s/^    local notparse='\([^']*\)'.*$/\1/p" "$src/tests/mutants.sh")
    sign() { [ -n "$parse" ] && [ -n "$notparse" ] && printf '%s\n' "$1" | grep -E "$parse" | grep -qv "$notparse"; }
    all() { local l; while IFS= read -r l; do sign "$l" || return 1; done; }
    none() { local l; while IFS= read -r l; do ! sign "$l" || return 1; done; }
    check "bash: its parse errors, in eval, -c and a script, 5.2 and 5.3, are signs" "all <<'X'
/w/spike.x/mutants.y/row/tests/1308/pwr.sh: eval: line 40: syntax error: unexpected end of file
bash: eval: line 2: syntax error: unexpected end of file from \`(' command on line 1
bash: -c: line 1: syntax error near unexpected token \`then'
bash: -c: line 1: syntax error near \`]]'
bash: eval: line 1: unexpected EOF while looking for matching \`\"'
X"
    check "dash: its parse errors are signs" "all <<'X'
sh: 1: Syntax error: \"then\" unexpected
sh: 1: Syntax error: Unterminated quoted string
X"
    check "mawk: its compile errors, a program text or a file, are signs" "all <<'X'
awk: line 1: syntax error at or near x
awk: /repo/model/stm32h7-pwr-restate.awk: line 7: syntax error at or near (
awk: p.awk: line 3: missing ) near end of line
X"
    check "gawk: its caret lines are signs" "all <<'X'
awk: cmd. line:1:             ^ unterminated string
awk: /tmp/p.awk:3:        ^ unexpected newline or end of string
X"
    check "runtime: run-time errors, a nested run's BROKEN line, a FAIL line and a Renode line are not signs" "none <<'X'
bash: line 1: 1 + : syntax error: operand expected (error token is \"+ \")
s2.sh: line 1: 1 +: arithmetic syntax error: operand expected (error token is \"+\")
awk: run time error: not enough arguments passed to printf(\"%d %d\")
awk: cannot open \"/no/such\" (No such file or directory)
awk: cmd. line:1: error: division by zero attempted
awk: fatal: cannot open file \`/no/such' for reading: No such file or directory
BROKEN parsecond (a script does not parse: pwr.sh: eval: line 40: syntax error: unexpected end of file; log /w/x.log)
FAIL regen: every model/stm32h7-*-restate.repl regenerates
10:00:00.1234 [ERROR] sysbus: Syntax error in line 3
X"
    ;;
  suites)
    w=$(mktemp -d "${TVIBURI_SCRATCH:-$HOME/.cache/tviburi}/harness.XXXXXX")
    mkdir "$w/gone" "$w/empty"; cp -r "$src/tests" "$w/gone/"; cp -r "$src/tests" "$w/empty/"
    rm "$w/gone/tests/1308/pwr.sh"; sed -i 's/^CASES=".*"$/CASES=""/' "$w/empty/tests/1308/pwr.sh"
    g=0; TVIBURI_TESTS=list "$w/gone/tests/spike.sh" >"$w/gone.out" 2>&1 || g=$?
    e=0; TVIBURI_TESTS=list "$w/empty/tests/spike.sh" >"$w/empty.out" 2>&1 || e=$?
    check "suites: a SUITES row whose file is gone, or whose CASES line is empty, stops the list, exit 2, naming the suite" \
      "[ \$g = 2 ] && [ \$e = 2 ] && grep -qx \"SUITES: pwr's 1308/pwr.sh holds no CASES line\" '$w/gone.out' && grep -qx \"SUITES: pwr's 1308/pwr.sh holds no CASES line\" '$w/empty.out'"
    rm -rf "$w" ;;
  *) echo "unknown case: $t" >&2; exit 2 ;;
  esac
done
[ $fails -eq 0 ] && echo "ALL PASS" || echo "$fails FAILED"
[ $fails -eq 0 ]
