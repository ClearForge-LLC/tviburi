#!/usr/bin/env bash
# TVI-WO-1316 (0) P1, P2: every page citation in the release's sources, by form and by the document it is to.
# citations.sh SOURCES-LIST: the paths (relative to the repository root, run from there), one a line, as a release's
# MANIFEST names them (`source <sha256> <path>`). A citation is `p`/`pp`, an optional `.` and space, a number, and an
# optional range (`-` or an en dash). Its document is the last document name before it on its line (RM0433, DS12117,
# ES0392, AN<n>, PM<n>, UM<n>), else `unnamed`. Prints: per form, per document, the distinct pages per document, and the
# section-only citations (`§x.y`) with no page on their line.
set -euo pipefail
LC_ALL=C.UTF-8 awk '
  function doc_at(s, pos,   d, t, r, o) { d = "unnamed"; t = substr(s, 1, pos - 1)
    while (match(t, /(RM0433|DS12117|ES0392|AN[0-9]+|PM[0-9]+|UM[0-9]+)/)) { d = substr(t, RSTART, RLENGTH); t = substr(t, RSTART + RLENGTH) }
    return d }
  { line = $0; off = 0
    while (match(line, /(^|[^A-Za-z0-9_])pp?\.? ?[0-9]+(-[0-9]+|\xe2\x80\x93[0-9]+)?/)) {
      c = substr(line, RSTART, RLENGTH); s = RSTART + RLENGTH
      after = substr(line, s, 1)
      if (c !~ /^p/) { c = substr(c, 2); start = RSTART + 1 } else start = RSTART
      line2 = substr(line, s)
      if (after ~ /[A-Za-z0-9_]/) { line = line2; off += s - 1; continue }
      d = doc_at($0, off + start)
      f = c; gsub(/[0-9]+/, "N", f); form[f]++; bydoc[d]++; total++
      n = c; sub(/^pp?\.? ?/, "", n); gsub(/\xe2\x80\x93/, "-", n); split(n, ab, "-"); a = ab[1] + 0; b = (ab[2] == "" ? a : ab[2] + 0); if (b < a) b = a
      for (i = a; i <= b; i++) if (!((d, i) in seen)) { seen[d, i] = 1; pages[d]++ }
      if (b > a) ranges[d]++
      line = line2; off += s - 1 }
    if ($0 ~ /\xc2\xa7[0-9]/ && $0 !~ /(^|[^A-Za-z0-9_])pp?\.? ?[0-9]/) sect++ }
  END { printf "total %d\n", total
        for (f in form) printf "form %s %d\n", f, form[f]
        for (d in bydoc) printf "doc %s citations %d distinct-pages %d ranges %d\n", d, bydoc[d], pages[d], ranges[d]
        printf "section-only lines %d\n", sect }' $(cat "$1") | sort
