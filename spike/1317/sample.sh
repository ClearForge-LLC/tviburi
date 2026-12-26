#!/bin/bash
# TVI-WO-1317 step 0: the sampler beside one probe's Renode, inside its container. It changes nothing in the run.
# Every 2 s, one line:
#   wall (s since the epoch), records so far (refusal or would-refuse), the console's last virtual stamp,
#   Renode's CPU ticks over its live threads, its busiest live thread's, and every matching process's together (utime+stime from
#   /proc/PID/stat, which keeps the ticks of threads that have exited), then the busiest live thread's name, utime and stime.
# Usage: sample.sh PID OUTDIR (PID: the replay script's; it stops when that exits).
set -u
pid=$1 c=$2/console.txt
while kill -0 "$pid" 2>/dev/null; do
  if [ -f "$c" ]; then
    rp=$(pgrep -f /usr/local/bin/renode | head -1)
    cpu=$(cat /proc/"$rp"/task/*/stat 2>/dev/null | sed 's/^.*) //' | awk '{t = $12 + $13; s += t; if (t > m) m = t} END {print s + 0, m + 0}')
    n=$(grep -c '"tviburi":"\(refusal\|would-refuse\)"' "$c")
    v=$(tail -c 65536 "$c" | grep -o '\[[0-9][0-9]:[0-9][0-9]:[0-9][0-9]\.[0-9]*\]' | tail -1)
    pc=$(for q in $(pgrep -f /usr/local/bin/renode); do sed 's/^.*) //' /proc/$q/stat 2>/dev/null; done | awk '{s += $12 + $13} END {print s + 0}')
    top=$(for t in /proc/"$rp"/task/*; do printf '%s ' "$(cat $t/comm 2>/dev/null | tr ' ' _)"; sed 's/^.*) //' $t/stat 2>/dev/null; done | awk '{u = $13; k = $14; if (u + k > m) {m = u + k; b = $1 " " u " " k}} END {print b}')
    echo "$(date +%s.%N) $n $v $cpu ${pc:-0} ${top:-- 0 0}"
  fi
  sleep 2
done
