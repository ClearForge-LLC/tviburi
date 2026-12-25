#!/bin/bash
# TVI-WO-1317 step 0: the sampler beside one probe's Renode, inside its container. It changes nothing in the run.
# Every 2 s, one line:
#   wall (s since the epoch), records so far (refusal or would-refuse), the console's last virtual stamp,
#   Renode's CPU ticks over all its threads, and its busiest thread's.
# Usage: sample.sh PID OUTDIR (PID: the replay script's; it stops when that exits).
set -u
pid=$1 c=$2/console.txt
while kill -0 "$pid" 2>/dev/null; do
  if [ -f "$c" ]; then
    rp=$(pgrep -f /usr/local/bin/renode | head -1)
    cpu=$(cat /proc/"$rp"/task/*/stat 2>/dev/null | sed 's/^.*) //' | awk '{t = $12 + $13; s += t; if (t > m) m = t} END {print s + 0, m + 0}')
    n=$(grep -c '"tviburi":"\(refusal\|would-refuse\)"' "$c")
    v=$(tail -c 65536 "$c" | grep -o '\[[0-9][0-9]:[0-9][0-9]:[0-9][0-9]\.[0-9]*\]' | tail -1)
    echo "$(date +%s.%N) $n $v $cpu"
  fi
  sleep 2
done
