set -u
export PATH=/opt/cargo/bin:$PATH RUSTUP_HOME=/opt/rustup CARGO_HOME=/out/cargo-home
h=$(sh /repo/scripts/build-release /repo /out/release) || exit 9; p=${h#sha256:}
R=/out/release.target/debug/tviburi-release
echo "== P8 baseline"; $R verify /out/release $p | tail -1
cp -r /out/release /out/evil; echo 'namespace X { class Evil {} }' > /out/evil/Evil.cs
echo "== P8a Evil.cs added"; $R verify /out/evil $p | tail -1
cp -r /out/release /out/notar; rm /out/notar/tviburi-release.tar
echo "== P8b no tarball"; $R verify /out/notar $p | tail -1
cp -r /out/release /out/evil2; echo junk > /out/evil2/Evil.cs; tar -C /out/evil2 -rf /out/evil2/tviburi-release.tar Evil.cs
echo "== extra: Evil.cs appended to the tarball, verify"; $R verify /out/evil2 $p | tail -1
cargo build --quiet --offline --locked --manifest-path /repo/tools/tviburi-check/Cargo.toml --target-dir /out/check.target || exit 8
C=/out/check.target/debug/tviburi-check
V=sha256:$p; O=sha256:0000000000000000000000000000000000000000000000000000000000000000
r() { printf '[08:46:14.4011]  [INFO] %s: %s\n' "$1" "$2"; }
{ r spi1 "{\"tviburi\":\"witness\",\"seq\":0,\"guard\":\"GuardedSTM32H7_SPI\",\"model_version\":\"$V\",\"mode\":\"enforcing\"}"; r spi1 "{\"tviburi\":\"end\",\"seq\":1,\"guard\":\"GuardedSTM32H7_SPI\",\"model_version\":\"$V\"}"; } > /out/base.log
{ r spi1 "{\"tviburi\":\"witness\",\"seq\":0,\"guard\":\"GuardedSTM32H7_SPI\",\"model_version\":\"$V\",\"mode\":\"enforcing\"}"; r spi1 "{\"tviburi\":\"end\",\"seq\":1,\"guard\":\"GuardedSTM32H7_SPI\",\"model_version\":\"$O\"}"; } > /out/endver.log
{ r spi1 "{\"tviburi\":\"witness\",\"seq\":0,\"guard\":\"GuardedSTM32_GPIOPort\",\"model_version\":\"$V\",\"mode\":\"enforcing\"}"; r spi1 "{\"tviburi\":\"end\",\"seq\":1,\"guard\":\"GuardedSTM32_GPIOPort\",\"model_version\":\"$V\"}"; } > /out/guard.log
for l in base endver guard; do echo "== P9 $l: $($C $V /out/$l.log spi1 | tail -1)"; done
