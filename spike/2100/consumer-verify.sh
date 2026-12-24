#!/bin/sh
# spike/2100/consumer-verify.sh TARBALL PIN [RENODE_ROOT] — TVI-WO-2100 (2): the consumer's binding check (RUL-10 (a), (f)) from the
# tarball alone, with no Tviburi tool: POSIX sh, tar, head, tail, sed, wc and sha256sum. It checks what
# `tviburi-release verify` checks of the released bytes, from the MANIFEST's own lines:
#   - the MANIFEST's sha256 is PIN (the release hash the consumer pinned);
#   - `file <sha> TviburiRelease.cs.template`: the template's bytes;
#   - `overlay <sha> <n> Tviburi.cs`: the first n bytes of Tviburi.cs, and its tail is exactly the template with its one
#     placeholder (@@MANIFEST_SHA256@@) replaced by the MANIFEST's sha256 (RUL-10 (e));
#   - the tarball holds exactly MANIFEST, Tviburi.cs, LEDGER.jsonl and each `file` line's member, each once (no other member,
#     no dotfile, no duplicate a reader might take);
#   - `file <sha> <name>`: each listed member's bytes, the template and (format 3, TVI-WO-1300d Q4) the ten restatements;
#   - LEDGER.jsonl's first line names the release and schema 3 (TVI-WO-1309 S7), and its other lines hash to `ledger-rows`;
#   - with RENODE_ROOT (the consumer's Renode, e.g. /opt/renode): its Renode.dll and Infrastructure.dll have the sha256s the
#     MANIFEST's `build` lines name (the strings alone cannot name a rebuilt assembly, TVI-WO-2100 (3)).
# Exit 0 and "CONSUMER VERIFY PASS" only if all hold; otherwise the first that failed, and exit 1.
set -eu
tar=$1 pin=$2 root=${3:-}
d=$(mktemp -d)
trap 'rm -rf "$d"' EXIT
no() { echo "CONSUMER VERIFY FAIL: $*"; exit 1; }
sha() { sha256sum | cut -c1-64; }
# The MANIFEST alone first, by the pin: it names every other member.
tar -C "$d" -xf "$tar" MANIFEST 2>/dev/null || no "the tarball has no MANIFEST"
m=$(sha <"$d/MANIFEST")
[ "sha256:$m" = "$pin" ] || no "the MANIFEST is sha256:$m, not the pinned $pin"
listed=$(sed -n 's/^file [0-9a-f]\{64\} \([A-Za-z0-9._-]*\)$/\1/p' "$d/MANIFEST")
want=$(printf '%s\n' LEDGER.jsonl MANIFEST Tviburi.cs $listed | LC_ALL=C sort | tr '\n' ' ')   # sorted, as each check below lists them
[ "$(tar -tf "$tar" | LC_ALL=C sort | tr '\n' ' ')" = "$want" ] \
  || no "the tarball's members are $(tar -tf "$tar" | tr '\n' ' '), not exactly the MANIFEST's files once each"
tar -C "$d" -xf "$tar"
cd "$d"
[ "$(ls -A | LC_ALL=C sort | tr '\n' ' ')" = "$want" ] || no "the tarball holds $(ls -A | tr '\n' ' ')"
for f in $listed; do
  [ "$(sha <"$f")" = "$(sed -n "s/^file \([0-9a-f]\{64\}\) $(printf '%s' "$f" | sed 's/[.]/\\./g')\$/\1/p" MANIFEST)" ] || no "$( [ "$f" = TviburiRelease.cs.template ] && echo "the template" || echo "$f")'s bytes are not the MANIFEST's"
done
grep -q '^file [0-9a-f]\{64\} TviburiRelease\.cs\.template$' MANIFEST || no "the MANIFEST lists no template"
o=$(sed -n 's/^overlay \([0-9a-f]\{64\}\) [0-9]* Tviburi\.cs$/\1/p' MANIFEST)
n=$(sed -n 's/^overlay [0-9a-f]\{64\} \([0-9]*\) Tviburi\.cs$/\1/p' MANIFEST)
[ -n "$o" ] && [ "$(head -c "$n" Tviburi.cs | sha)" = "$o" ] || no "Tviburi.cs's first $n bytes"
[ "$(grep -o '@@MANIFEST_SHA256@@' TviburiRelease.cs.template | wc -l)" -eq 1 ] || no "the template's placeholder is not there once"
sed "s/@@MANIFEST_SHA256@@/$m/" TviburiRelease.cs.template >tail.expected
[ "$(wc -c <Tviburi.cs)" -eq $((n + $(wc -c <tail.expected))) ] || no "Tviburi.cs's length is not the overlay's plus the filled template's"
[ "$(tail -c +$((n + 1)) Tviburi.cs | sha)" = "$(sha <tail.expected)" ] || no "Tviburi.cs's tail is not the template filled with sha256:$m"
[ "$(head -n 1 LEDGER.jsonl)" = "{\"ledger\":\"tviburi\",\"release\":\"sha256:$m\",\"schema\":3}" ] || no "LEDGER.jsonl's first line does not name the release"
r=$(sed -n 's/^ledger-rows \([0-9a-f]\{64\}\) LEDGER\.jsonl$/\1/p' MANIFEST)
[ -n "$r" ] && [ "$(tail -n +2 LEDGER.jsonl | sha)" = "$r" ] || no "LEDGER.jsonl's rows"
a=""
if [ -n "$root" ]; then
  for asm in renode:Renode.dll infrastructure:Infrastructure.dll; do
    want=$(sed -n "s/^build ${asm%%:*} [^ ]* \([0-9a-f]\{64\}\)$/\1/p" MANIFEST)
    [ -n "$want" ] || no "the MANIFEST names no sha256 for ${asm#*:} (a format-1 MANIFEST?)"
    [ -f "$root/${asm#*:}" ] && [ "$(sha <"$root/${asm#*:}")" = "$want" ] || no "$root/${asm#*:} is not the assembly the release names ($want)"
  done
  a=", assemblies $root/Renode.dll and Infrastructure.dll as named"
fi
echo "CONSUMER VERIFY PASS: release sha256:$m, overlay $n bytes + the filled template, ledger rows $r, $(echo $listed | wc -w) listed files$a"
