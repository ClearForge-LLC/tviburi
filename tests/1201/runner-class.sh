# tests/1201/runner-class.sh: sourced, never run. The runner class, read one way by the memory budget's step
# (tests/1301/ci-memory.sh) and by its own tests (tests/1201/test-budget.sh), and budget-tests' verdict on a class that
# tools/tviburi-budget/not-judged.txt lists (TVI-WO-1310c, ruled 2026-12-25T02:15Z; corrected at #116's review, 04:20Z).
# One trimming rule, the judge's (tools/tviburi-budget): the model and each line of the list are trimmed at both ends, and
# only then is an empty line or a `#` comment not a model. Trimmed here is [[:space:]], ASCII; Rust's trim also strips Unicode
# blanks such as U+00A0, which no /proc/cpuinfo holds. tests/spike.sh `budgetlisted` plants each function's inputs.
# not-judged.txt unreadable reads as unlisted here, and fails the step: the judge takes the file in when it is built.

# runner_cpu [CPUINFO]: the first `model name` of CPUINFO (default /proc/cpuinfo), trimmed at both ends.
runner_cpu() { sed -n 's/^model name[[:space:]]*:[[:space:]]*//; T; s/[[:space:]]*$//; p; q' "${1:-/proc/cpuinfo}"; }

# listed_class MODEL LIST: status 0 if MODEL is one of LIST's models. An empty MODEL never is.
listed_class() { sed 's/^[[:space:]]*//; s/[[:space:]]*$//' "$2" | grep -v -e '^#' -e '^$' | grep -xF -- "$1" >/dev/null; }

# listed_planted MODEL RC OUT BOOTS RAN: on a listed class, the step (exit RC, output OUT) judged nothing as it must: exit 3,
# one verdict line and that the NOT JUDGED line for MODEL, the plant run in each of at least 5 branch boots (BOOTS, RAN).
# Status 0, silent, if so; otherwise a FAIL line and status 1.
listed_planted() {
  local want="NOT JUDGED: runner class $1, where main's early spike masks about 200 MiB of later growth (1310c-F1)"
  if [ "$2" = 3 ] && grep -qxF -- "$want" <<<"$3" && [ "$(grep -c '^\(NOT JUDGED\|REFUSE\|MEDIANS\|PASS\)' <<<"$3")" = 1 ] \
    && [ "$4" -ge 5 ] && [ "$5" = "$4" ]; then return 0; fi
  echo "FAIL planted-256-MiB: on $1, a listed runner class: exit $2, the plant in $5 of $4 boots (want exit 3 and only '$want', every boot)"
  return 1
}

# budget_tests_end FAILS [MODEL]: budget-tests' last line and status. Any failure fails (1), on a listed class too, so a broken
# run is never NOT JUDGED. With none: on a listed class (MODEL given) NOT JUDGED (3), never green, since no plant was judged
# (a gate that judged nothing counts for nothing); otherwise ALL PASS (0).
budget_tests_end() {
  if [ "$1" != 0 ]; then echo "$1 FAILED"; return 1; fi
  if [ -n "${2:-}" ]; then echo "NOT JUDGED: budget-tests ran no plant judgement on runner class $2 (1310c-F1)"; return 3; fi
  echo "ALL PASS"
}
