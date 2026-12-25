#!/usr/bin/env bash
# TVI-WO-1316 (0) P8, P13: the seven generator compares (t_allowlist's, and the six `regen` cases in tests/1302-1307), each
# run on the host and in the pinned tools image, timed, with their outputs compared byte for byte.
# compares.sh TREE OUT: TREE is a git-archive snapshot (read-only to the container); OUT an empty folder for the outputs.
# allowlist.py writes nothing in `check` mode and prints whether it regenerates byte for byte; fields.py prints the table.
set -uo pipefail
tree=$1 out=$2
img=$(sed -n 's/^IMAGE=//p' "$tree/tests/spike.sh")
echo "host $(python3 --version 2>&1); image $(~/bin/capped-run --mem 1G -- --rm --network none "$img" python3 --version 2>/dev/null)"
gens=("tests/1300/allowlist.py check"
      "tests/1302/fields.py tests/1302/data/rm0433-rev9-tim18-fields.tsv"
      "tests/1303/fields.py"
      "tests/1304/fields.py tests/1304/data/rm0433-rev9-flash-fields.tsv"
      "tests/1305/fields.py tests/1305/data/rm0433-rev9-usart-fields.tsv"
      "tests/1306/fields.py tests/1306/data/rm0433-rev9-i2c-fields.tsv"
      "tests/1307/fields.py tests/1307/data/rm0433-rev9-adc-fields.tsv")
for g in "${gens[@]}"; do
  set -- $g; n=${1%%/[a-z]*.py}; n=${n#tests/}; py=$1; shift
  host_args=(); img_args=(); for a in "$@"; do case $a in tests/*) host_args+=("$tree/$a"); img_args+=("/repo/$a") ;; *) host_args+=("$a"); img_args+=("$a") ;; esac; done
  s=$(date +%s.%N); python3 -I "$tree/$py" "${host_args[@]}" >"$out/$n.host" 2>&1; hrc=$?; e=$(date +%s.%N)
  ht=$(echo "$e - $s" | bc)
  s=$(date +%s.%N); nice -n 10 ~/bin/capped-run --mem 2G -- --rm --network none -v "$tree:/repo:ro,Z" "$img" python3 -I "/repo/$py" "${img_args[@]}" >"$out/$n.image" 2>"$out/$n.image.err"; irc=$?; e=$(date +%s.%N)
  it=$(echo "$e - $s" | bc)
  sed -i "s#$tree#TREE#g" "$out/$n.host"; sed -i "s#/repo#TREE#g" "$out/$n.image"
  if cmp -s "$out/$n.host" "$out/$n.image"; then same=identical; else same=DIFFER; fi
  printf '%s\thost rc %s %.2f s\timage rc %s %.2f s\t%s\t%s bytes\t%s\n' "$py" "$hrc" "$ht" "$irc" "$it" "$same" "$(wc -c <"$out/$n.host")" "$(tail -1 "$out/$n.host" | cut -c1-80)"
done
