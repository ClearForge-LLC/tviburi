#!/bin/sh
# spike/2100/consumer-verify-test.sh TARBALL PIN — TVI-WO-2100, moved to the one verifier by TVI-WO-1312 F25 (ruled
# 2026-12-24T14:48Z Q5 (i)): the consumer's check, `ci/release.sh consumer` (`tviburi-release verify` on the extracted
# tarball), passes the release against the image's Renode and refuses each planted tarball by the verifier's own line: a
# wrong pin; one overlay byte edited; a ledger value edited, and a ledger key; a restatement byte edited (TVI-WO-1300d Q4); a fifth, hidden
# member (`.payload.cs`); a second `Tviburi.cs` member before the real one (TVI-WO-2100 adversarial pass, finding 6); the
# template's placeholder twice; and, against a fake Renode root, each kind the MANIFEST pins there: Renode.dll,
# Infrastructure.dll, a stock file edited and a stock file missing; and (TVI-WO-1312 Stage 2 adversarial pass) a symlink member
# named like the tarball, pointing at the verifier, which must neither reach it nor pass; and (#113 review, 4) a FIFO member named
# MANIFEST, which the verifier must refuse without reading. Exit 0 only if every plant held.
set -eu
here=$(cd "$(dirname "$0")/../.." && pwd)
tar=$(cd "$(dirname "$1")" && pwd)/$(basename "$1") pin=$2
scratch=${TVIBURI_SCRATCH:-$HOME/.cache/tviburi}; mkdir -p "$scratch"   # CI names a folder under $RUNNER_TEMP that does not exist yet (#113, run 51750302766)
w=$(mktemp -d "$scratch/consumer-test.XXXXXX")
trap 'rm -rf "$w"' EXIT
v() { "$here/ci/release.sh" consumer "$@" 2>&1 || true; }
bad=0
expect() { # expect NAME PATTERN OUTPUT
  case "$3" in *"$2"*) echo "ok   $1: $(echo "$3" | grep -F -- "$2" | head -n 1)" ;; *) echo "FAIL $1: $3"; bad=1 ;; esac
}
out=$(v "$tar" "$pin" image)
expect pass "VERIFY PASS" "$out"
expect assemblies-real "ok   Renode.dll under the Renode root is the MANIFEST's" "$out"
expect stock-real "ok   platforms/cpus/stm32h7.repl under the Renode root is the MANIFEST's" "$out"
expect wrongpin "is not the pinned" "$(v "$tar" "sha256:$(printf '%064d' 0)")"
mkdir "$w/x" && tar -C "$w/x" -xf "$tar" && order=$(tar -tf "$tar")   # the release's members, in its order
edit() { # edit NAME FILE SED: a copy of the release with FILE edited, retarred in the release's order
  rm -rf "$w/e" && cp -r "$w/x" "$w/e" && sed -i "$3" "$w/e/$2" && (cd "$w/e" && tar -cf "$w/$1.tar" $order)
}
edit overlay Tviburi.cs '0,/records runtime/s//records runtimE/'
expect overlay "FAIL Tviburi.cs is not the manifest's body" "$(v "$w/overlay.tar" "$pin")"
edit ledger LEDGER.jsonl '2s/"instances":\["adc3"/"instances":["adc4"/'
expect ledger "FAIL LEDGER.jsonl's rows are not the manifest's" "$(v "$w/ledger.tar" "$pin")"
edit ledger-key LEDGER.jsonl '2s/"field"/"Field"/'
expect ledger-key "FAIL LEDGER.jsonl: line 2: a row without a string \`field\`" "$(v "$w/ledger-key.tar" "$pin")"
edit restate stm32h7-rcc-restate.repl '0,/tviburiRcc/s//tviburiRcC/'
expect restate "FAIL stm32h7-rcc-restate.repl does not match the manifest" "$(v "$w/restate.tar" "$pin")"
(cd "$w/x" && echo x >.payload.cs && tar -cf "$w/hidden.tar" $order .payload.cs && rm .payload.cs)
expect hidden "FAIL the directory holds what the release does not: .payload.cs" "$(v "$w/hidden.tar" "$pin")"
mkdir "$w/j" && echo junk >"$w/j/Tviburi.cs"
(cd "$w/j" && tar -cf "$w/dup.tar" Tviburi.cs) && (cd "$w/x" && tar -rf "$w/dup.tar" $order)
expect duplicate "FAIL tviburi-release.tar does not hold exactly these files" "$(v "$w/dup.tar" "$pin")"
edit placeholder TviburiRelease.cs.template 's|"sha256:@@MANIFEST_SHA256@@"|"sha256:@@MANIFEST_SHA256@@" + "@@MANIFEST_SHA256@@"|'
expect placeholder "FAIL TviburiRelease.cs.template does not match the manifest" "$(v "$w/placeholder.tar" "$pin")"
(cd "$w/x" && ln -s /v/tviburi-release tviburi-release.tar && tar -cf "$w/symlink.tar" tviburi-release.tar $order && rm tviburi-release.tar)
out=$(v "$w/symlink.tar" "$pin")
expect symlink "FAIL tviburi-release.tar does not hold exactly these files" "$out"
expect symlink-fails "VERIFY FAIL" "$out"
rm -rf "$w/f" && cp -r "$w/x" "$w/f" && rm "$w/f/MANIFEST" && mkfifo "$w/f/MANIFEST" && (cd "$w/f" && tar -cf "$w/fifo.tar" $order)
# Under a timeout: a verifier that read the FIFO would block on it, and the plant must fail, not hang (#113 delta review).
expect fifo "FAIL no MANIFEST: not a regular file" "$(timeout 600 "$here/ci/release.sh" consumer "$w/fifo.tar" "$pin" 2>&1 || true)"
mkdir -p "$w/fake/platforms/cpus" && echo a >"$w/fake/Renode.dll" && echo b >"$w/fake/Infrastructure.dll" && echo c >"$w/fake/platforms/cpus/stm32h7.repl"
out=$(v "$tar" "$pin" "$w/fake")
expect renode-dll "FAIL Renode.dll under the Renode root is sha256" "$out"
expect infrastructure-dll "FAIL Infrastructure.dll under the Renode root is sha256" "$out"
expect stock-edited "FAIL platforms/cpus/stm32h7.repl under the Renode root is sha256" "$out"
expect stock-missing "FAIL platforms/cpus/stm32h743.repl under the Renode root:" "$out"
exit $bad
