#!/bin/bash
# spike/2101/armed-inner.sh -- inside the pinned image, for spike/2101/armed.sh: spike/1100a/harness/inner.sh's patch of the
# committed replay (mounted at /h), never edited, written to /tmp: its one release-include line replaced by the same include,
# the argv's `emulation RunFor "16.0000000005"` cut to 0.000000001, and `include @/inj/inject.resc;` before that RunFor (the
# injection runs its own 14 s); and the external-levels gate pointed at the tarball's overlay (below). The diff is
# /out/patch.diff.
set -eu
src=/h/replay-1301.sh
pat="args[\$((i + 1))]=\${c/'mach create; '/'include @/tmp/release/Tviburi.cs; mach create; '}"
n=$(grep -nF -- "$pat" "$src" | cut -d: -f1)
[ "$(printf '%s\n' "$n" | grep -c .)" = 1 ] || { echo "armed-inner: the patch point is not one line ($n)" >&2; exit 4; }
{ head -n $((n - 1)) "$src"
  cat <<'EOF'
  c=${c/'mach create; '/'include @/tmp/release/Tviburi.cs; mach create; '}
  c=${c/'emulation RunFor "16.0000000005"'/'emulation RunFor "0.000000001"'}
  c=${c/'emulation RunFor'/'include @/inj/inject.resc; emulation RunFor'}
  args[$((i + 1))]=$c
EOF
  tail -n +$((n + 1)) "$src"; } > /tmp/replay.sh
# The external-levels gate reads the GPIO guard's source in /repo/model, which a tarball-only tree does not hold, so the
# board's PB6/PB7 pull-ups would be dropped without a word (the port's witness then says external none). It reads the
# tarball's overlay instead, which holds that source.
g=$(grep -c "/repo/model/GuardedSTM32_GPIOPort.cs" /tmp/replay.sh)
[ "$g" = 1 ] || { echo "armed-inner: the external gate is not one line ($g)" >&2; exit 4; }
sed -i 's|/repo/model/GuardedSTM32_GPIOPort.cs|/tmp/release/Tviburi.cs|' /tmp/replay.sh
diff "$src" /tmp/replay.sh > /out/patch.diff || true
bash /tmp/replay.sh s03 accept
