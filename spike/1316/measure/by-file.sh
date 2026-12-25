#!/usr/bin/env bash
# TVI-WO-1316 stage 2, P14 and P15: step 0's counter (citations.sh), per source file. For each file, its citations by the
# document named before each on its line (`unnamed` when none). Then every (document, page) cited, one a line, for P16 and P17.
# by-file.sh SOURCES-LIST OUT: run from the repository root; writes OUT.files (file, document, count) and OUT.pages
# (document, page, file).
set -euo pipefail
LC_ALL=C.UTF-8 awk -v out="$2" '
  function doc_at(s, pos,   d, t) { d = "unnamed"; t = substr(s, 1, pos - 1)
    while (match(t, /(RM0433|DS12117|ES0392|AN[0-9]+|PM[0-9]+|UM[0-9]+)/)) { d = substr(t, RSTART, RLENGTH); t = substr(t, RSTART + RLENGTH) }
    return d }
  { line = $0; off = 0
    while (match(line, /(^|[^A-Za-z0-9_])pp?\.? ?[0-9]+(-[0-9]+|\xe2\x80\x93[0-9]+)?/)) {
      c = substr(line, RSTART, RLENGTH); s = RSTART + RLENGTH; after = substr(line, s, 1)
      if (c !~ /^p/) { c = substr(c, 2); start = RSTART + 1 } else start = RSTART
      line2 = substr(line, s)
      if (after ~ /[A-Za-z0-9_]/) { line = line2; off += s - 1; continue }
      d = doc_at($0, off + start); n[FILENAME "\t" d]++
      p = c; sub(/^pp?\.? ?/, "", p); gsub(/\xe2\x80\x93/, "-", p); split(p, ab, "-"); a = ab[1] + 0; b = (ab[2] == "" ? a : ab[2] + 0); if (b < a) b = a
      for (i = a; i <= b; i++) print d "\t" i "\t" FILENAME > (out ".pages")
      line = line2; off += s - 1 } }
  END { for (k in n) print k "\t" n[k] > (out ".files") }' $(cat "$1")
sort -o "$2.files" "$2.files"; sort -u -o "$2.pages" "$2.pages"
