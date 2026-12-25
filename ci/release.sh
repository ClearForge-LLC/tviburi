#!/usr/bin/env bash
# ci/release.sh — TVI-WO-2100 (1): the release job's steps, the same on a CI runner (TVIBURI_CI=1, run by
# .github/workflows/release.yml) and on a workstation (under ~/bin/capped-run). It never tags and never publishes.
#
#   ci/release.sh all COMMIT [MAIN]   COMMIT, a full sha, must be on MAIN, a full refname (default refs/remotes/origin/main,
#                                     so no tag named origin/main can stand for it: TVI-WO-1312 #113 review, 1), and the
#                                     checkout clean. Two builds of
#                                     COMMIT, each from its own `git archive` extraction (umask 022 and 077, mtimes 2000
#                                     and 2030, as tests/spike.sh's `reproducible` makes them), compared byte for byte;
#                                     `verify` on the first against the hash it printed; then the
#                                     tarball, MANIFEST and LEDGER.jsonl kept in RELEASE_OUT with summary.md.
#   ci/release.sh dry COMMIT          `all` without the on-main check and without keeping: the pull request's own tree built
#                                     twice, compared and verified, so a change to the release's tools is exercised before it
#                                     merges (the release job's pull_request trigger; Q24 (a) builds, as `all`, the merge base
#                                     of the pull request's head and main: TVI-WO-1312 #113 review, 2);
#                                     the first build's tarball and its hash are left in RELEASE_OUT/dry for the job's checks
#   ci/release.sh tree TREE OUT       one build of the source tree TREE into OUT/release (the hash on stdout)
#   ci/release.sh compare A B         byte-compare two builds' files; on a difference, the file and its first differing byte
#   ci/release.sh verify DIR PIN      `tviburi-release verify` on DIR against PIN (sha256:<hex>)
#   ci/release.sh consumer TAR PIN [ROOT]  the consumer's binding check from the tarball alone (TVI-WO-1312 F25, ruled
#                                     2026-12-24T14:48Z Q5 (i): the one verifier): TAR extracted, with TAR beside its members,
#                                     then `tviburi-release verify` built from this checkout; with ROOT (a directory, or `image`
#                                     for the image's /opt/renode), its assemblies and stock files are held to the MANIFEST's.
#                                     Prints every line of the verifier's; exit 0 only on VERIFY PASS
# Exit 0 only when every step held; 1 on a failed check (named); 2 on a usage error.
set -euo pipefail
# belt-and-suspenders: every step of twice (run inside `h=$(twice ... | tail)`, where bash drops -e without this) checks its
# own status; this keeps -e there for a step added without one (TVI-WO-1312 #113 delta review, 1).
shopt -s inherit_errexit
. "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)/tests/ci/common.sh"   # here, IMAGE, container(), scratch
fail() { echo "RELEASE FAIL: $*"; exit 1; }

build_tree() { # build_tree TREE OUT: the tree's own scripts/build-release, in the pinned image, the tree read-only
  local tree=$1 out=$2
  mkdir -p "$out"
  container ${CARGO_BUILD_JOBS:+-e "CARGO_BUILD_JOBS=$CARGO_BUILD_JOBS"} -v "$tree:/repo:ro,Z" -v "$out:/out:Z" "$IMAGE" sh /repo/scripts/build-release /repo /out/release \
    2>"$out/build.err" | tail -n 1
}

compare() { # compare A B: the two release directories' listings, then every file, byte for byte, the tarball last (it
  # holds the others, so a difference inside it is named by the file that carries it)
  local a=$1/release b=$2/release f d=""
  [ "$(cd "$a" && ls -A)" = "$(cd "$b" && ls -A)" ] || fail "the two builds hold different files: $(cd "$a" && ls -A | tr '\n' ' ')/ $(cd "$b" && ls -A | tr '\n' ' ')"
  for f in $(cd "$a" && ls -A | grep -vx tviburi-release.tar) tviburi-release.tar; do
    cmp -s "$a/$f" "$b/$f" || d="$d $f ($( { cmp "$a/$f" "$b/$f" || true; } | sed 's/^[^ ]* [^ ]* //'));"
  done
  [ -z "$d" ] || fail "the two builds differ:$d"
  echo "the two builds are byte-identical: $(cd "$a" && ls -A | tr '\n' ' ')"
}

build_verifier() { # build_verifier TREE: tviburi-release built from TREE in the image, into $ci/target/debug
  container -v "$1:/repo:ro,Z" -v "$ci:/w:Z" "$IMAGE" sh -c "export PATH=/opt/cargo/bin:\$PATH \
    RUSTUP_HOME=/opt/rustup CARGO_HOME=/w/cargo-home ${CARGO_BUILD_JOBS:+CARGO_BUILD_JOBS=$CARGO_BUILD_JOBS}
    cargo build --quiet --offline --locked --manifest-path /repo/tools/tviburi-release/Cargo.toml --target-dir /w/target"
}

verify() { # verify DIR PIN [TREE]: the verifier built from TREE (the released commit's own tree; default this checkout)
  local dir=$1 pin=$2 tree=${3:-$here} v
  v=$(build_verifier "$tree" 2>&1 && container -v "$dir:/rel:ro,Z" -v "$ci/target/debug:/v:ro,Z" "$IMAGE" \
    /v/tviburi-release verify /rel/release "$pin" 2>&1) && { echo "$v" | tail -n 1; return 0; }
  # Every FAIL line, wherever it falls, then the rest of the last five (a build's error): a check added before the end cannot push
  # a failure out of what is printed (#113: P5's restatement line had fallen out of the last five since F25's directory line).
  echo "$v" | grep '^FAIL ' || true
  echo "$v" | tail -n 5 | grep -v '^FAIL ' || true
  fail "verify against $pin"
}

consumer() { # consumer TAR PIN [ROOT]: see the header. The verifier is built in one container; the tarball is extracted and
  # verified in a second, read-only but for its own empty directory, the verifier mounted read-only, so no member (a symlink
  # named like the tarball, say) can reach it (TVI-WO-1312 Stage 2 adversarial pass, finding 1).
  local tar=$1 pin=$2 root=${3:-} m=() r=""
  case "$root" in "") ;; image) r=/opt/renode ;; *) m=(-v "$root:/renode:ro,Z"); r=/renode ;; esac
  build_verifier "$here" || exit 2
  mkdir "$ci/consumer"
  container --read-only -v "$tar:/t/rel.tar:ro" -v "$ci/target/debug:/v:ro,Z" -v "$ci/consumer:/d:Z" "${m[@]}" "$IMAGE" sh -c \
    'tar -C /d -xf /t/rel.tar && rm -rf /d/tviburi-release.tar && cp /t/rel.tar /d/tviburi-release.tar || exit 2
     /v/tviburi-release verify /d "$@"' _ "$pin" ${r:+"$r"}
}

extract() { # extract COMMIT DIR UMASK STAMP: the commit's tree, as a consumer's checkout would differ from this one. Its status is
  # its first failed step's: its callers name the failure with `||`, under which bash runs it with -e off (#113 delta review, 1)
  mkdir -p "$2" &&
    (umask "$3" && git -C "$here" archive "$1" | tar -C "$2" -xf - -m --no-same-permissions) &&
    find "$2" -exec touch -h -t "$4" {} +
}

twice() { # twice COMMIT: two builds of COMMIT from two extractions, compared and verified; the hash on stdout's last line
  local commit=$1 h1 h2
  [ -z "$(git -C "$here" status --porcelain --untracked-files=normal)" ] || fail "the checkout is not clean: $(git -C "$here" status --porcelain | head -n 3 | tr '\n' ' ')"
  extract "$commit" "$ci/a.tree" 022 200001010000 || fail "the extraction of $commit into a.tree (umask 022, mtimes 2000) failed"
  extract "$commit" "$ci/b.tree" 077 203012312359 || fail "the extraction of $commit into b.tree (umask 077, mtimes 2030) failed"
  h1=$(build_tree "$ci/a.tree" "$ci/a") || fail "the first build failed: $(tail -n 3 "$ci/a/build.err")"
  h2=$(build_tree "$ci/b.tree" "$ci/b") || fail "the second build failed: $(tail -n 3 "$ci/b/build.err")"
  [ "$h1" = "$h2" ] || fail "the two builds printed different hashes: $h1, $h2"
  compare "$ci/a" "$ci/b"
  verify "$ci/a" "$h1" "$ci/a.tree"
  echo "$h1"
}

dry() { # dry COMMIT
  local commit h out=${RELEASE_OUT:-$ci/out}/dry
  commit=$(git -C "$here" rev-parse --verify -q "$1^{commit}") || fail "$1 is not a commit"
  h=$(twice "$commit" | tee /dev/stderr | tail -n 1)
  mkdir -p "$out" && cp "$ci/a/release/tviburi-release.tar" "$out/" && echo "$h" >"$out/hash"
  echo "dry run of $commit (not a release; not on main): two builds byte-identical, verify passed, $h"
}

all() { # all COMMIT [MAIN]
  local commit=$1 main mainsha h1 out=${RELEASE_OUT:-$ci/out}
  main=${2:-refs/remotes/origin/main}
  [[ $main == refs/* ]] || fail "$main is not a full refname: a tag named like it would stand for it"
  [[ $commit =~ ^[0-9a-f]{40}$ ]] || fail "$commit is not a full commit sha"
  git -C "$here" rev-parse --verify -q "$commit^{commit}" >/dev/null || fail "$commit is not a commit"
  # Only the exact ref: with no such ref here, rev-parse would take a tag named like it (#113 delta review, 2)
  mainsha=$(git -C "$here" show-ref --verify --hash "$main" 2>/dev/null) || fail "$main is not a ref here"
  git -C "$here" merge-base --is-ancestor "$commit" "$mainsha" || fail "$commit is not on $main"
  h1=$(twice "$commit" | tee /dev/stderr | tail -n 1)
  mkdir -p "$out"
  for f in tviburi-release.tar MANIFEST LEDGER.jsonl; do cp "$ci/a/release/$f" "$out/$f"; done
  { echo "## Tviburi release (not tagged, not published)"; echo
    echo "| | |"; echo "|---|---|"
    echo "| commit | \`$commit\` (on \`$main\` at \`$mainsha\`) |"
    echo "| release hash (sha256 of MANIFEST; the witnesses' model_version) | \`$h1\` |"
    echo "| ledger sha256 (LEDGER.jsonl) | \`sha256:$(sha256sum <"$out/LEDGER.jsonl" | cut -c1-64)\` |"
    echo "| ledger rows (MANIFEST \`ledger-rows\`) | \`sha256:$(sed -n 's/^ledger-rows \([0-9a-f]*\) .*/\1/p' "$out/MANIFEST")\` |"
    echo "| tarball sha256 | \`sha256:$(sha256sum <"$out/tviburi-release.tar" | cut -c1-64)\` |"
    for asm in renode infrastructure; do
      echo "| \`build $asm\` (MANIFEST: the build string, then its assembly's sha256) | \`$(sed -n "s/^build $asm //p" "$out/MANIFEST")\` |"
    done
    echo "| image | \`$IMAGE\` |"
    echo; echo "Two builds byte-identical (every file in each); \`verify\` passed against \`$h1\`."; } >"$out/summary.md"
  cat "$out/summary.md"
}

case "${1:-}" in
  all) [ $# -ge 2 ] && [ $# -le 3 ] || exit 2; all "${@:2}" ;;
  dry) [ $# -eq 2 ] || exit 2; dry "$2" ;;
  tree) [ $# -eq 3 ] || exit 2; build_tree "$(cd "$2" && pwd)" "$3" ;;
  compare) [ $# -eq 3 ] || exit 2; compare "$2" "$3" ;;
  verify) [ $# -eq 3 ] || exit 2; verify "$(cd "$2" && pwd)" "$3" ;;
  consumer) [ $# -eq 3 ] || [ $# -eq 4 ] || exit 2; consumer "$(cd "$(dirname "$2")" && pwd)/$(basename "$2")" "$3" ${4:+"$4"} ;;
  *) echo "usage: ci/release.sh all COMMIT [MAIN] | dry COMMIT | tree TREE OUT | compare A B | verify DIR PIN | consumer TAR PIN [ROOT]" >&2; exit 2 ;;
esac
