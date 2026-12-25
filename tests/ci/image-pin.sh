#!/bin/sh
# tests/ci/image-pin.sh THEIRS [TREE] (TVI-WO-1312 F26): Tviburi pins the tools image once, as tests/spike.sh's
# IMAGE= line (every workflow and suite script reads it there), and that pin must be Aethelgard's: THEIRS is a copy
# of Aethelgard main's container/IMAGE, fetched by .github/workflows/image-pin.yml. TREE defaults to this
# repository. Each side must be exactly one ghcr.io/clearforge-llc/aethelgard-tools@sha256:<64 hex> line; anything
# else (an empty or unreadable side, a tag, a second line or IMAGE=) is no comparison. Exit 0 if the two pins are the same, 1 if
# they differ (both named), 2 if THEIRS cannot be read or either side holds no single pin.
set -eu
tree=${2:-$(cd "$(dirname "$0")/../.." && pwd)}
pin='ghcr\.io/clearforge-llc/aethelgard-tools@sha256:[0-9a-f]{64}'
one() { # one <what> <lines>: exactly one line, and it is a pin; or exit 2
  [ "$(printf '%s\n' "$2" | wc -l)" = 1 ] && printf '%s\n' "$2" | grep -Eqx "$pin" ||
    { echo "image-pin: $1 is not one pin: '$2'"; exit 2; }
}
ours=$(sed -n 's/^IMAGE=//p' "$tree/tests/spike.sh")
theirs=$(cat "$1") || { echo "image-pin: cannot read $1"; exit 2; }
one "tests/spike.sh's IMAGE" "$ours"
one "Aethelgard's container/IMAGE" "$theirs"
[ "$ours" = "$theirs" ] || { echo "IMAGE DRIFT: Tviburi pins $ours; Aethelgard main pins $theirs"; exit 1; }
echo "image-pin: one pin, Aethelgard's: $ours"
