#!/usr/bin/env python3
"""spike/1310/rows.py LOG OUT.tsv: a CI budget job's log back to the runs.tsv that `tests/1301/ci-memory.sh` wrote, from its
per-boot lines ("main boot 1: peak … KiB (VmHWM …), wall … s, boot end …, witnesses of its release … and of another …, GPIO
would-refuse …, host MemAvailable before … kB; at the peak RssAnon/…/snapshot-sum a/b/…"), in ci-memory.sh's column order, so
the judge can be re-run on it offline (TVI-WO-1310 acceptance). Exit 1 if the log has no such line or a line does not parse."""
import re
import sys

HEADER = ["side", "run", "peak_kib", "vmhwm_kib", "wall_s", "boot_end", "witnesses_own", "witnesses_other", "would_refuse",
          "rss_anon_kib", "rss_file_kib", "rss_shmem_kib", "anon_huge_kib", "threads", "processes", "snapshot_sum_kib"]
BOOT = re.compile(r"(main|branch) boot (\d+): peak (\S+) KiB \(VmHWM (\S*)\), wall (\S+) s, boot end (\d+), witnesses of its "
                  r"release (\d+) and of another (\d+), GPIO would-refuse (\d+), host MemAvailable before \S+ kB; at the peak "
                  r"RssAnon/RssFile/RssShmem/AnonHugePages/Threads/processes/snapshot-sum (.*)$")


def main():
    log, out = sys.argv[1], sys.argv[2]
    rows = []
    for line in open(log, errors="replace"):
        if " boot " not in line or ": peak " not in line:
            continue
        m = BOOT.search(line.rstrip("\r\n"))
        if not m:
            sys.exit(f"{log}: a boot line that does not parse: {line.strip()[:120]}")
        g = list(m.groups())
        parts = g[9].split("/")
        if len(parts) != 7:
            sys.exit(f"{log}: {len(parts)} breakdown fields, not 7: {g[9]}")
        rows.append([("" if v == "none" else v) for v in g[:9]] + parts)
    if not rows:
        sys.exit(f"{log}: no boot lines")
    with open(out, "w") as f:
        f.write("\t".join(HEADER) + "\n")
        for r in rows:
            f.write("\t".join(r) + "\n")


main()
