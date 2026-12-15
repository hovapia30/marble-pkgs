#!/bin/bash
# make-repo.sh -- build every package in packages/ and assemble a pacman
# repository that can be served over file://, http:// or GitHub Releases.
#
# Usage: scripts/make-repo.sh [OUTDIR] [options]
#   OUTDIR            default: ./repo
#   --register        add the [marble] section to /etc/pacman.conf if missing
#                     and run `pacman -Sy` (only useful when OUTDIR is the
#                     directory named in Server=, i.e. /var/cache/marble-repo)
#   --root ROOTFS     rootfs to take the firmware blobs from (default: /)
#   --no-firmware     do not build the firmware tarball even if it is missing
#   --skip NAME       skip a package by directory name (repeatable)
#   --with NAME       also build a package marked _optin=1 (repeatable)
#   --sign KEYID      sign every package (.sig) and the database (repo-add -s -k)
#   --sign-auto       same, using the first secret key in the current keyring
#
# Firmware: xiaomi-marble-firmware needs marble-firmware-<ver>.tar.zst next to
# its PKGBUILD. If it is missing, this script builds it with
# scripts/pack-firmware.sh from ROOTFS before calling makepkg.
#
# Notes:
#   - makepkg needs fakeroot. On a normal Arch kernel the stock package is
#     enough; only in a chroot running on the Android kernel (CONFIG_SYSVIPC=n)
#     the TCP variant has to be installed into /usr/local first, see
#     docs/PACKAGING.md.
set -euo pipefail

here=$(cd -- "$(dirname -- "$0")/.." && pwd)
OUT="$here/repo"
REGISTER=0
ROOTFS=/
NO_FIRMWARE=0
SKIP=()
WITH=()
SIGN_KEY=""

while [ $# -gt 0 ]; do
    case "$1" in
        --register) REGISTER=1; shift ;;
        --root) ROOTFS=$2; shift 2 ;;
        --root=*) ROOTFS=${1#*=}; shift ;;
        --no-firmware) NO_FIRMWARE=1; shift ;;
        --skip) SKIP+=("$2"); shift 2 ;;
        --with) WITH+=("$2"); shift 2 ;;
        --sign) SIGN_KEY=$2; shift 2 ;;
        --sign=*) SIGN_KEY=${1#*=}; shift ;;
        --sign-auto)
            SIGN_KEY=$(gpg --batch --list-secret-keys --with-colons 2>/dev/null |
                awk -F: '/^fpr/{print $10; exit}')
            if [ -z "$SIGN_KEY" ]; then
                echo "--sign-auto: no secret GPG key in the keyring" >&2
                exit 1
            fi
            shift ;;
        -h|--help) sed -n '2,24p' "$0"; exit 0 ;;
        -*) echo "unknown option: $1" >&2; exit 2 ;;
        *) OUT=$1; shift ;;
    esac
done

# makepkg runs the build inside packages/<name>/, so the output directory must
# be absolute: a relative "repo/" would resolve below the package directory.
case "$OUT" in
    /*) ;;
    *) OUT="$PWD/$OUT" ;;
esac

# Packages marked _nodeps=1 ship no code (metapackages), so their dependencies
# are not needed at build time; makepkg -d keeps it from installing them.
NODEPS=0

mkdir -p "$OUT"

# Arch ARM's makepkg.conf defaults to .xz; keep one format everywhere.
export PKGEXT=${PKGEXT:-.pkg.tar.zst}
export SRCEXT=${SRCEXT:-.src.tar.gz}

# --- firmware payload -------------------------------------------------------
fwdir="$here/packages/xiaomi-marble-firmware"
fwver=$(sed -n 's/^pkgver=//p' "$fwdir/PKGBUILD")
fwtar="$fwdir/marble-firmware-$fwver.tar.zst"
if [ "$NO_FIRMWARE" = 0 ] && [ ! -f "$fwtar" ]; then
    printf '\n== building firmware tarball from %s\n' "$ROOTFS"
    "$here/scripts/pack-firmware.sh" "$ROOTFS" "$fwdir"
fi
if [ ! -f "$fwtar" ]; then
    printf '!! %s is missing and --no-firmware was given\n' "$fwtar" >&2
    printf '   xiaomi-marble-firmware cannot be built without it\n' >&2
fi

# --- build ------------------------------------------------------------------
shopt -s nullglob
failed=()
for pkgbuild in "$here"/packages/*/PKGBUILD; do
    dir=$(dirname "$pkgbuild")
    name=$(basename "$dir")

    skip=0
    for s in "${SKIP[@]:-}"; do
        [ "$s" = "$name" ] && skip=1
    done
    # packages marked _optin=1 are not built unless asked for explicitly
    if grep -q '^_optin=1' "$pkgbuild"; then
        skip=1
        for w in "${WITH[@]:-}"; do
            [ "$w" = "$name" ] && skip=0
        done
    fi
    if [ "$skip" = 1 ]; then
        printf '\n== skipping %s\n' "$name"
        continue
    fi

    printf '\n== building %s\n' "$name"
    # set -e inside the subshell: otherwise the trailing for-loop masks a
    # failing makepkg and the failure is reported as success.
    if ( set -e
         cd "$dir"
         if grep -q '^_nodeps=1' PKGBUILD; then
             makepkg -d -s --noconfirm --needed
         else
             makepkg -s --noconfirm --needed
         fi
         for f in *.pkg.tar.*; do
             mv -f "$f" "$OUT/"
             if [ -n "$SIGN_KEY" ]; then
                 gpg --batch --yes --detach-sign --local-user "$SIGN_KEY" \
                     "$OUT/$f"
             fi
         done
       ); then
        :
    else
        printf '!! %s failed to build\n' "$name" >&2
        failed+=("$name")
    fi
done

# --- verify ----------------------------------------------------------------
printf '\n== built packages\n'
count=0
for pkgbuild in "$here"/packages/*/PKGBUILD; do
    name=$(basename "$(dirname "$pkgbuild")")
    pkgname=$(sed -n 's/^pkgname=//p' "$pkgbuild")
    skip=0
    for s in "${SKIP[@]:-}"; do
        [ "$s" = "$name" ] && skip=1
    done
    if grep -q '^_optin=1' "$pkgbuild"; then
        skip=1
        for w in "${WITH[@]:-}"; do
            [ "$w" = "$name" ] && skip=0
        done
    fi
    [ "$skip" = 1 ] && continue
    if compgen -G "$OUT/$pkgname-*.pkg.tar.*" >/dev/null; then
        printf '  ok    %s\n' "$pkgname"
        count=$((count + 1))
    else
        printf '  FAIL  %s (no package in %s)\n' "$pkgname" "$OUT"
        failed+=("$pkgname")
    fi
done
printf '  %d package(s) in %s\n' "$count" "$OUT"

if [ "${#failed[@]}" -gt 0 ]; then
    printf '!! failed: %s\n' "${failed[*]}" >&2
    exit 1
fi
if [ "$count" -eq 0 ]; then
    printf '!! nothing was built; not touching the repository metadata\n' >&2
    exit 1
fi

# --- repo-add ---------------------------------------------------------------
# Only the packages themselves: the .sig files produced above live in the same
# directory, and repo-add rejects them ("is not a package file, skipping"),
# which aborts the run on the first one.
printf '\n== repo-add %s\n' "$OUT"
if [ -n "$SIGN_KEY" ]; then
    printf '   signing with %s\n' "$SIGN_KEY"
    ( cd "$OUT" && repo-add -s -k "$SIGN_KEY" -n -R marble.db.tar.gz ./*.pkg.tar.zst )
else
    ( cd "$OUT" && repo-add -n -R marble.db.tar.gz ./*.pkg.tar.zst )
fi

# --- optional pacman registration ------------------------------------------
if [ "$REGISTER" = 1 ]; then
    conf=/etc/pacman.conf
    [ -w "$conf" ] || { echo "--register needs root" >&2; exit 1; }
    if grep -q '^\[marble\]' "$conf"; then
        printf '\n== [marble] already present in %s\n' "$conf"
    else
        printf '\n== adding [marble] to %s (Server = file://%s)\n' "$conf" "$OUT"
        siglevel="Optional TrustAll"
        [ -n "$SIGN_KEY" ] && siglevel="Required DatabaseOptional"
        cat >> "$conf" <<EOF

[marble]
SigLevel = $siglevel
Server = file://$OUT
EOF
    fi
    pacman -Sy
fi

cat <<EOF

Repository written to $OUT
Serve it:
  file://$OUT
  or upload marble.db*, *.pkg.tar.zst (+ .sig when signed) to a GitHub release and use
  Server = https://github.com/hovapia30/marble-pkgs/releases/latest/download

pacman.conf entry (make-repo.sh --register does this for you):
  [marble]
  SigLevel = Required DatabaseOptional
  Server = file://$OUT
EOF
