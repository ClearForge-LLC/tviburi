#!/usr/bin/env bash
# ci/rebuild-tags.sh DIGESTS [TAG...] — TVI-WO-1312 F16 (b) (ruled 2026-12-24T14:48Z Q2 (b)): every published release rebuilt from
# its tag, in the image its own tests/spike.sh pins, and its tviburi-release.tar held to the digest GitHub records for the
# release's asset. DIGESTS holds `<tag> sha256:<hex>` lines (.github/workflows/release-rebuild.yml writes them from the releases
# API); TAG defaults to every `v*` tag, and then a release with no such tag fails too. A tag with no asset digest fails, as
# does a build that does not run.
# Its own plant, per tag: the same tarball judged against a wrong digest must fail, naming the tag.
# Exit 0 only if every tag rebuilt to its digest and every plant failed as planted. In CI (TVIBURI_CI=1) containers run bare;
# elsewhere under capped-run (tests/ci/common.sh).
set -euo pipefail
. "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tests/ci/common.sh"   # here, container(), scratch, ci
[ $# -ge 1 ] && [ -f "$1" ] || { echo "usage: ci/rebuild-tags.sh DIGESTS [TAG...]" >&2; exit 2; }
digests=$1; shift
every=""; [ $# -gt 0 ] || { every=1; set -- $(git -C "$here" tag -l 'v*' | sort -V); }
[ $# -gt 0 ] || { echo "FAIL no v* tag to rebuild"; exit 1; }
fails=0
judge() { # judge TAG GOT WANT: one line, ok or FAIL
  if [ -z "$3" ] || [ "$3" = null ]; then echo "FAIL $1: no published asset digest ('$3')"
  elif [ "$2" = "$3" ]; then echo "ok   $1: rebuilt to $2, the published asset's digest"
  else echo "FAIL $1: rebuilt to $2, but the published asset is $3"; fi
}
for t in "$@"; do
  want=$(awk -v t="$t" '$1 == t {print $2}' "$digests")
  tree=$ci/$t.tree out=$ci/$t.out
  mkdir -p "$tree" "$out"
  git -C "$here" archive "$t" | tar -C "$tree" -xf -
  img=$(sed -n 's/^IMAGE=//p' "$tree/tests/spike.sh")
  if ! container -v "$tree:/repo:ro,Z" -v "$out:/out:Z" "$img" sh /repo/scripts/build-release /repo /out/release >"$out/build.txt" 2>&1; then
    tail -n 3 "$out/build.txt"; echo "FAIL $t: the build in $img did not run"; fails=$((fails + 1)); continue
  fi
  got=sha256:$(sha256sum <"$out/release/tviburi-release.tar" | cut -c1-64)
  line=$(judge "$t" "$got" "$want"); echo "$line (image $img)"
  case "$line" in ok*) ;; *) fails=$((fails + 1)) ;; esac
  case "$(judge "$t" "$got" "sha256:$(printf '%064d' 0)")" in
    "FAIL $t: rebuilt to $got, but the published asset is sha256:$(printf '%064d' 0)") echo "ok   $t-plant: a wrong digest fails" ;;
    *) echo "FAIL $t-plant: a wrong digest was not refused"; fails=$((fails + 1)) ;;
  esac
done
if [ -n "$every" ]; then   # every published release is some tag's (Stage 2 adversarial pass, finding 4)
  for t in $(awk '{print $1}' "$digests"); do
    case " $* " in *" $t "*) ;; *) echo "FAIL $t: a published release with no v* tag here"; fails=$((fails + 1)) ;; esac
  done
fi
[ $fails = 0 ] && echo "REBUILD PASS ($# tags)" || { echo "REBUILD FAIL ($fails)"; exit 1; }
