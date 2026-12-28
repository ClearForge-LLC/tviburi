#!/bin/bash
# TVI-WO-1317 step 0: one probe of Sentinel-03's HSE replay (1300d r5), cut at WALLCAP wall seconds, as 1315 F1's bisect ran
# it (the kit's caps.log, 15:36-15:41Z: UDR=0 WALLCAP=300 RETYPE=drop HSE=16000000 ...). It runs in a copy of the 1315 kit,
# unchanged but for its own paths, and changes no kit script. The tree is `git archive COMMIT` of this repo, with one
# diagnostic edit at most (DIAG); a diagnostic tree may change a refusal and never reaches the fix (R1).
# A sampler beside Renode (sample.sh, beside this script) writes TAG.series: every 2 s the wall, the records so far, the
# console's last virtual stamp, and Renode's CPU ticks (sample.sh's header).
# PEXTRA: more monitor commands for a diagnostic run (e.g. `sysbus LogAllPeripheralsAccess true`), after the kit's own.
# Usage: probe.sh TAG COMMIT enforcing|recorded [DIAG]
set -u
tag=$1 commit=$2 mode=$3 diag=${4:-}
K=${KIT:-/scratch/forge/tvi-1317/kit} R=/scratch/forge/tviburi-1317 P=$K/p17
mkdir -p $P
wait_mem() { while [ $(awk '/MemAvailable/{print int($2/1048576)}' /proc/meminfo) -lt 16 ]; do sleep 30; done; }
rm -rf $K/tvi-br && mkdir $K/tvi-br && git -C $R archive $commit | tar -x -C $K/tvi-br
T=$K/tvi-br/model/GuardedSTM32_Timer.cs
edit() { # edit FILE OLD NEW: OLD must occur exactly once
  python3 -I -c 'import sys; f,a,b=sys.argv[1:]; s=open(f).read(); assert s.count(a)==1, (f, a); open(f,"w").write(s.replace(a,b))' "$@"
}
case $diag in
  "") ;;
  # psc-29 (on 570e848): the PSC row lets 0x29 through, read for it as #124's row is; an Any row cannot build there (its
  # release refuses an audited row wider than its read set, TVI-WO-1309 S6a).
  psc-29) edit $T '"PSC[15:0]", 15, 0, new uint[] { 0, 0x3f, 0xc7 }' '"PSC[15:0]", 15, 0, new uint[] { 0, 0x29, 0x3f, 0xc7 }'
    edit $T 'read for 0x0,0x3f,0xc7 (' 'read for 0x0,0x29,0x3f,0xc7 (' ;;
  psc-narrow) edit $T '"PSC[15:0]", 15, 0, Any' '"PSC[15:0]", 15, 0, new uint[] { 0, 0x3f, 0xc7 }' ;;
  ug-narrow) edit $T '"UG", 0, 0, Any' '"UG", 0, 0, new uint[] { 1 }' ;;
  # psc-pass (on 570e848): a refused write is still refused, recorded and paused, but a refused PSC word also reaches the
  # stock timer; it tells the stock timer's state after the refusal (fast) from the guard's (slow).
  psc-pass) edit $T $'else if(RefusedDmar(offset, b, word, width) || RefusedLock(offset, b, word, width) || RefusedField(offset, b, word, width))\n            {\n                return;' $'else if(RefusedDmar(offset, b, word, width) || RefusedLock(offset, b, word, width) || RefusedField(offset, b, word, width))\n            {\n                if(b == 0x28) { Pass(b, word); }\n                return;' ;;
  *) echo "unknown DIAG $diag"; exit 2 ;;
esac
# The kit's replay script for the tree: a commit that still has spike/2100/consumer-verify.sh (7c3399c, 570e848) verifies with
# it, as the bisect did (the kit's replay-br.sh.pre-verify, its script at 15:36-15:41Z); a later one with its own
# tviburi-release verify, which takes the Renode root (the kit's replay-br.sh).
rb=replay-br.sh; [ -f $K/tvi-br/spike/2100/consumer-verify.sh ] && rb=replay-br.sh.pre-verify
# ICOUNT_FROM (option (1), ruled 2026-12-26T20:12Z): the kit script's copy, with the instruction-count hook (icount.py) run on
# the replay's own input.resc after the capture is restored; the kit's scripts are not edited.
if [ -n "${ICOUNT_FROM:-}" ]; then
  cp "$(dirname "$0")/icount.py" $K/p17-icount.py
  awk -v f="$ICOUNT_FROM" '{print} index($0, "cp -r /cache/cap/$cap/$n/scr/. /cache/scr/$cap/") {print "for f in /cache/scr/$cap/*/tool/input.resc; do python3 -I /cache/p17-icount.py \"$f\" " f "; done"}' $K/$rb > $K/$rb.icount
  grep -q p17-icount $K/$rb.icount || { echo "icount hook not placed"; exit 2; }
  rb=$rb.icount
fi
echo "tag=$tag commit=$(git -C $R rev-parse --short $commit) mode=$mode diag=${diag:-none} script=$rb pextra=${PEXTRA:-none}" | tee $P/$tag.txt
cd $K
cp "$(dirname "$0")/sample.sh" $K/p17-sample.sh
wait_mem
rm -rf relbr/out relbr/out.target tvi-check-target
bash img.sh 'sh /cache/tvi-br/scripts/build-release /cache/tvi-br /cache/relbr/out > /cache/relbr/hash 2>/cache/relbr/err; echo rc=$?' > $P/$tag.build 2>&1
tail -1 $P/$tag.build | tee -a $P/$tag.txt
bash img.sh 'cd /cache/tvi-br/tools/tviburi-check && CARGO_TARGET_DIR=/cache/tvi-check-target cargo build --offline -q; echo rc=$?' >> $P/$tag.build 2>&1
wait_mem
echo "load before $(cut -d' ' -f1-3 /proc/loadavg) $(date -u +%T)" | tee -a $P/$tag.txt
bash img.sh "O=/cache/rep/br-r5-1-$tag; rm -rf \$O
  MODE=$mode UDR=0 WALLCAP=${WALLCAP:-300} RETYPE=drop HSE=16000000 ADC_LEVELS=\"adcM1S2:10:1.40\" EXTRA=\"sysbus.usart6 CreateFileBackend @/cache/scr/r5/aethelgard-7432-1795971826153591103/tool/capture-input/usart6.bin true${PEXTRA:+; $PEXTRA}\" bash /cache/$rb r5 1 guarded $tag > /cache/p17/$tag.log 2>&1 &
  p=\$!
  bash /cache/p17-sample.sh \$p \$O > /cache/p17/$tag.series
  wait \$p; cp \$O/console.txt /cache/p17/$tag.console.txt; cp \$O/cost.txt /cache/p17/$tag.cost 2>/dev/null; true" >> $P/$tag.txt 2>&1
echo "load after $(cut -d' ' -f1-3 /proc/loadavg) $(date -u +%T)" | tee -a $P/$tag.txt
grep -v '^capped' $P/$tag.log | head -4 | cut -c1-300 | tee -a $P/$tag.txt
