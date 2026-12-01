#!/bin/bash
# TVI-WO-1300d F14: the budget job's boot (tests/1301/ci-memory.sh's container call, recorded mode, main 89dc35e's release),
# stdin at /dev/null (h-null) against a held pipe carrying quit (h-pipe), interleaved, order alternating each round.
set -u
W=$HOME/.cache/tvi-1300d/kit/f14; K=$HOME/.cache/tvi-1300d/kit
IMAGE=ghcr.io/clearforge-llc/aethelgard-tools@sha256:1e0ab105ec42bdba66b773464f0b6679d622e4afdafef30ec4931e4326f49c63
export XDG_RUNTIME_DIR=/run/user/$(id -u)
c() { flock $K/container.lock nice -n 10 ~/bin/capped-run --mem 4G -- --rm --network none "$@"; }
[ -s $W/rel/release/MANIFEST ] || c -v $W/tree:/repo:ro -v $W/rel:/out $IMAGE sh /repo/scripts/build-release /repo /out/release > $W/rel.hash 2> $W/rel.err
echo "release $(cat $W/rel.hash)"
for r in $(seq 1 ${ROUNDS:-4}); do
  if [ $((r % 2)) = 1 ]; then order="null pipe"; else order="pipe null"; fi
  for v in $order; do
    o=$W/out/$v-$r; rm -rf $o; mkdir -p $o
    c -e ACCEPT_MODE=recorded -e ACCEPT_EXTERNAL="PB6:up PB7:up" -v $W/cap:/cap:ro -v $W/tree:/repo:ro -v $W/h-$v:/h:ro \
      -v $W/rel/release:/tmp/release:ro -v $o:/out $IMAGE bash /h/replay-1301.sh 2 accept > $o/replay.txt 2>&1 || true
    echo "$v $r $(cat $o/2-accept.cost.txt 2>/dev/null | tr '\n' ' ') end=$(grep -a -c '^AETHELGARD-BOOT-END' $o/2-accept.console.txt) load=$(cut -d' ' -f1 /proc/loadavg)"
  done
done
