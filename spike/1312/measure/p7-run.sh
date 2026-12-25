#!/usr/bin/env bash
W=/scratch/forge/tvi1312-work; src=$W/main/src
# H21 alone, through the mutant harness, on main's archive
TVIBURI_MUTANTS=H21-afNoSourceHold TVIBURI_SCRATCH=$W/p7/h21 $src/tests/mutants.sh $src > $W/p7/h21.txt 2>&1
for i in 1 2 3 4 5 6 7 8 9 10; do
  for c in adc-rate2 i2c-nackpll; do
    while [ "$(awk '/MemAvailable/{print int($2/1048576)}' /proc/meminfo)" -lt 16 ]; do sleep 60; done
    s=$(date +%s.%N); l=$(cut -d' ' -f1-3 /proc/loadavg)
    out=$(TVIBURI_TESTS=$c TVIBURI_SCRATCH=$W/p7/s $src/tests/spike.sh $src 2>&1); rc=$?
    e=$(date +%s.%N)
    printf '%s\t%s\t%s\t%s\t%.0f\t%s\n' "$i" "$c" "$rc" "$(grep -E '^(ok|FAIL) ' <<<"$out" | cut -c1-4 | tr '\n' ' ')" "$(echo "$e - $s" | bc)" "$l" >> $W/p7/results.tsv
    rm -rf $W/p7/s/spike.*
  done
done
echo done >> $W/p7/results.tsv
