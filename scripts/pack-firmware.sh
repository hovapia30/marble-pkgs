#!/bin/sh
# pack-firmware.sh -- build the payload tarball for xiaomi-marble-firmware.
#
# Usage: scripts/pack-firmware.sh [ROOTFS] [OUTDIR]
#   ROOTFS  rootfs to read the blobs from (default: /)
#   OUTDIR  where to put marble-firmware-<ver>.tar.zst (default: current dir)
#
# The same tarball layout is used by the PKGBUILD: usr/... unpacked over /.
# Everything listed below was verified against the boot log of the 7.3 kernel:
# SLPI/ADSP/modem mdt+bXX, GPU SQE/GMU, AW88263 ACF, ath11k hw2.1, hexagonfs.
set -eu

ROOT="${1:-/}"
OUT="${2:-$(pwd)}"
VER=$(sed -n 's/^pkgver=//p' "$(dirname "$0")/../packages/xiaomi-marble-firmware/PKGBUILD" 2>/dev/null || echo 1.0)
VER=${VER:-1.0}

[ -d "$ROOT/usr/lib/firmware" ] || { echo "$ROOT does not look like a rootfs" >&2; exit 1; }

TMP=$(mktemp -d)
trap 'rm -rf "$TMP"' EXIT

copy() {
    src="$ROOT$1"
    [ -e "$src" ] || { echo "skip (missing): $1" >&2; return 0; }
    mkdir -p "$TMP$(dirname "$1")"
    cp -a "$src" "$TMP$1"
}

copy /usr/lib/firmware/qcom/sm8475
copy /usr/lib/firmware/qcom/sm8450
copy /usr/lib/firmware/qcom/vpu
copy /usr/lib/firmware/qcom/a730_sqe.fw
copy /usr/lib/firmware/qcom/gmu_gen70000.bin
copy /usr/lib/firmware/qcom/marble-voice-active.bin
copy /usr/lib/firmware/qca/wcnhpnv21g.bin
copy /usr/lib/firmware/ath11k/WCN6855/hw2.1
copy /usr/share/qcom

# Per-device and never redistributed.
find "$TMP" -name 'wlan_mac.bin' -delete
find "$TMP" -name '*.marble-disabled' -delete

# Reproducible-ish: normalise ownership and timestamps. An unprivileged
# builder cannot chown, and does not need to: makepkg re-owns everything in
# package(), which runs under fakeroot.
chown -R 0:0 "$TMP" 2>/dev/null || true
find "$TMP" -exec touch -h -d @1700000000 {} +

OUT="$OUT/marble-firmware-$VER.tar.zst"
tar -C "$TMP" --zstd -cf "$OUT" usr
echo "wrote $OUT"
sha256sum "$OUT"
du -h "$OUT"
