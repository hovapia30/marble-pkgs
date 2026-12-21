#!/bin/bash
# make-repo.sh -- build every package in packages/ and assemble a pacman
# repository that can be served over file://, http:// or GitHub Releases.
#
# Usage: scripts/make-repo.sh [OUTDIR] [options]
#   OUTDIR            default: ./repo
#   --register        add the [marble] section to /etc/pacman.conf if missing
#                     and run `pacman -Sy` (only useful when OUTDIR is the
#                     directory named in Server=, i.e. /var/cache/marble-repo)
#   --skip NAME       skip a package by directory name (repeatable)
#   --with NAME       also build a package marked _optin=1 (repeatable)
#   --sign KEYID      sign every package (.sig) and the database (repo-add -s -k)
#   --sign-auto       same, using the first secret key in the current keyring
#
# Firmware: firmware-xiaomi-marble ships its blobs as files/usr in the package
# directory, so it builds like every other package.
#
# Notes:
#   - makepkg needs fakeroot. On a normal Arch kernel the stock package is
#     enough; only in a chroot running on the Android kernel (CONFIG_SYSVIPC=n)
#     the TCP variant has to be installed into /usr/local first.
#   - In-repo dependencies are built first and needed ones are installed into
#     the build environment (pacman -U), so makepkg -s can resolve them from
#     the local package database instead of the public repositories.
set -euo pipefail

here=$(cd -- "$(dirname -- "$0")/.." && pwd)
OUT="$here/repo"
REGISTER=0
SKIP=()
WITH=()
SIGN_KEY=""

while [ $# -gt 0 ]; do
    case "$1" in
        --register) REGISTER=1; shift ;;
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

# --- build ------------------------------------------------------------------
shopt -s nullglob

pkg_is_skipped() {
    local dir="$1" pkgbuild="$1/PKGBUILD" name s w
    name=$(basename "$dir")
    for s in "${SKIP[@]:-}"; do
        [ "$s" = "$name" ] && return 0
    done
    if grep -q '^_optin=1' "$pkgbuild"; then
        for w in "${WITH[@]:-}"; do
            [ "$w" = "$name" ] && return 1
        done
        return 0
    fi
    return 1
}

declare -A pkg_dir=() pkg_deps=() pkg_needed=()
local_pkgnames=" "
for pkgbuild in "$here"/packages/*/PKGBUILD; do
    dir=$(dirname "$pkgbuild")
    if pkg_is_skipped "$dir"; then
        continue
    fi
    srcinfo=$(cd "$dir" && makepkg --printsrcinfo)
    pkgname=$(printf '%s\n' "$srcinfo" |
        awk -F' = ' '{ k=$1; sub(/^[[:space:]]+/, "", k) }
            k == "pkgname" { print $2; exit }')
    if [ -z "$pkgname" ]; then
        echo "cannot determine pkgname for $dir" >&2
        exit 1
    fi
    pkg_dir["$pkgname"]="$dir"
    if grep -q '^_nodeps=1' "$dir/PKGBUILD"; then
        pkg_deps["$pkgname"]=""
    else
        pkg_deps["$pkgname"]=$(printf '%s\n' "$srcinfo" |
            awk -F' = ' '{ k=$1; sub(/^[[:space:]]+/, "", k) }
                k == "depends" { print $2 }')
    fi
    local_pkgnames+="$pkgname "
done

# A package built here that another package depends on must be installed in
# dependency order before makepkg -s tries to resolve the latter's deps.
for pkgname in "${!pkg_dir[@]}"; do
    for dep in ${pkg_deps[$pkgname]}; do
        dep=${dep%%[<>=]*}
        if [[ "$local_pkgnames" == *" $dep "* ]]; then
            pkg_needed["$dep"]=1
        fi
    done
done

# Topological order (stable alphabetical fallback for cycles/missing deps).
mapfile -t pending < <(printf '%s\n' "${!pkg_dir[@]}" | sort)
build_order=()
built_pkgnames=" "
while [ "${#pending[@]}" -gt 0 ]; do
    progressed=0
    next_pending=()
    for pkgname in "${pending[@]}"; do
        ready=1
        for dep in ${pkg_deps[$pkgname]}; do
            dep=${dep%%[<>=]*}
            if [[ "$local_pkgnames" == *" $dep "* && "$built_pkgnames" != *" $dep "* ]]; then
                ready=0
                break
            fi
        done
        if [ "$ready" = 1 ]; then
            build_order+=("$pkgname")
            built_pkgnames+="$pkgname "
            progressed=1
        else
            next_pending+=("$pkgname")
        fi
    done
    if [ "$progressed" = 0 ]; then
        build_order+=("${next_pending[@]}")
        break
    fi
    pending=("${next_pending[@]}")
done

failed=()
for pkgname in "${build_order[@]}"; do
    dir=${pkg_dir[$pkgname]}
    printf '\n== building %s\n' "$pkgname"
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
         done
       ); then
        if [ -n "${pkg_needed[$pkgname]:-}" ]; then
            mapfile -t built_files < <(find "$OUT" -maxdepth 1 -type f \
                -name "$pkgname-*.pkg.tar.*" ! -name '*.sig' | sort)
            if [ "${#built_files[@]}" -eq 0 ]; then
                printf '!! %s built but package file not found in %s\n' \
                    "$pkgname" "$OUT" >&2
                failed+=("$pkgname")
                continue
            fi
            printf '   installing local dependency %s\n' \
                "$(basename "${built_files[0]}")"
            if ! sudo pacman -U --noconfirm --needed "${built_files[0]}"; then
                printf '!! failed to install local dependency %s\n' \
                    "$pkgname" >&2
                failed+=("$pkgname")
            fi
        fi
    else
        printf '!! %s failed to build\n' "$pkgname" >&2
        failed+=("$pkgname")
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

# Sign only after all packages are built/installed: pacman -U for an in-repo
# build dependency must not find a detached .sig whose key is not trusted by
# the host pacman keyring.
if [ -n "$SIGN_KEY" ]; then
    for f in "$OUT"/*.pkg.tar.*; do
        case "$f" in
            *.sig) continue ;;
        esac
        gpg --batch --yes --detach-sign --local-user "$SIGN_KEY" "$f"
    done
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
