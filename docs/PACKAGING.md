# marble-pkgs — building and hosting the binary repository

## What lives where

- **GitHub (git)** — `PKGBUILD`s, configs, scripts, documentation. Nothing
  binary except the four KWin patches.
- **GitHub Releases** — built `*.pkg.tar.zst`, `marble.db*` and
  `marble-firmware-<ver>.tar.zst`. The same release doubles as the pacman
  server.

Rationale: git should not carry 190 MB of firmware or rebuilt packages, and a
`git clone` must not be needed just to fix one udev rule.

## Building

Two options: a real Arch aarch64 machine, or the phone itself (see
"Building on the phone itself" below).

```bash
git clone https://github.com/hovapia30/marble-pkgs
cd marble-pkgs

# firmware: build the tarball from a live rootfs
scripts/pack-firmware.sh /mnt/arch
cp marble-firmware-1.0.tar.zst packages/xiaomi-marble-firmware/

# everything else + repo-add
scripts/make-repo.sh ./repo
```

`make-repo.sh` collects the packages into `./repo` and runs `repo-add`.

Useful options:

| Option | Effect |
|---|---|
| `--register` | append `[marble]` to `/etc/pacman.conf` if missing, then `pacman -Sy` |
| `--root ROOTFS` | take firmware blobs from another rootfs than `/` |
| `--no-firmware` | do not build the firmware tarball |
| `--skip NAME` | skip a package directory (repeatable) |
| `--with NAME` | build a package marked `_optin=1`; none ship here, the flag exists for packages that replace a core component |

The script ends with a per-package summary. Anything not listed as `ok` is
missing from the repository and `pacman -S marble-setup` will fail on it — by
design, so a partial build cannot look successful.
`xiaomi-marble-firmware` has `SKIP` in `sha256sums`; for a release, paste the
hash printed by `pack-firmware.sh`.

## Installing on the phone

The repository is a normal pacman repository served over HTTPS; nothing in
pacman needs to be patched. Add it once, either by hand:

```ini
# /etc/pacman.conf — append at the end
[marble]
Server = https://github.com/hovapia30/marble-pkgs/releases/latest/download
SigLevel = Optional TrustAll
```

…or let `scripts/make-repo.sh --register` do it when the built repository is
local (`Server = file:///var/cache/marble-repo`). Then:

```bash
pacman -Sy
pacman -S --needed marble-setup
marble-doctor
```

`SigLevel = Optional TrustAll` is acceptable for a single device. For a signed
repository use `repo-add -s -k <gpg-key>` plus `SigLevel = Required
DatabaseOptional` and a `marble-keyring` package.

## Publishing a release

```bash
gh release create repo-$(date +%Y%m%d) \
    repo/marble.db repo/marble.db.tar.gz repo/marble.files* \
    repo/*.pkg.tar.zst \
    --title "marble-pkgs $(date +%Y-%m-%d)"
```

pacman treats `releases/latest/download` like any HTTP directory: it only needs
`marble.db` to exist at that base URL. `--latest` therefore matters — otherwise
`Server` has to point at a specific tag.

GitHub limits worth knowing:

- 2 GB per file and no practical cap per release, so 190 MB of firmware is fine;
- GitHub Pages is not suitable: 1 GB per site and 100 MB per file;
- assets are not removed when a tag is re-uploaded, old versions are cleaned by
  hand.

## GitHub Actions

`.github/workflows/build.yml` runs on `ubuntu-24.04-arm` (the free arm64
runner available for public repositories) **inside an Arch Linux ARM
container** — the runner's Ubuntu userland has no `pacman` or `makepkg`. It
creates an unprivileged `builder` account (makepkg refuses to run as root),
builds everything except the firmware and attaches the results to a release on
`repo-*` tags. The image ships without a pacman keyring, so the first step
initializes it (`pacman-key --init`, `--populate archlinuxarm`) before
installing anything.

Firmware is not built in CI: it needs the phone's own partitions. Upload
`marble-firmware-<ver>.tar.zst` to the release by hand.

## Updating a package

1. edit the file under `packages/<name>/files/`
2. bump `pkgver`/`pkgrel` in the `PKGBUILD`
3. `make-repo.sh`, then a new release

`marble-device-support` and `marble-config` install straight from `files/`, so
there is no separate tarball step.

## Pre-commit checks

```bash
shellcheck scripts/*.sh packages/*/files/usr/bin/* 2>/dev/null || true
bash -n scripts/*.sh
sh -n packages/marble-tools/files/usr/local/bin/*
sh -n packages/marble-device-support/files/scripts/*
for f in packages/*/PKGBUILD; do (cd "$(dirname "$f")" && makepkg --printsrcinfo >/dev/null); done
```

## Building on the phone itself

It works, and it is the fastest option: same aarch64, no cross-compilation.
`makepkg` runs `package()` under `fakeroot`, and the stock package is fine
when the Arch system boots on its own kernel.

### If you build inside a chroot on the Android kernel

This only applies when the Arch rootfs is chrooted from Android: that kernel
is built with `CONFIG_SYSVIPC=n`, and Debian's `fakeroot` needs a SYSV message
queue for its `faked` daemon:

```text
fakeroot, while creating message channels: Function not implemented
This may be due to a lack of SYSV IPC support.
fakeroot: error while starting the `faked' daemon.
```

`fakeroot-tcp` (same code, `--with-ipc=tcp`, talks over TCP instead) has no
such dependency. Build it once inside the chroot and install it into
`/usr/local`, which precedes `/usr/bin` in PATH:

```bash
# inside the Arch chroot, as the target account
mkdir -p ~/src/fakeroot-tcp && cd ~/src/fakeroot-tcp
curl -fsSLO http://ftp.debian.org/debian/pool/main/f/fakeroot/fakeroot_2.1.4.orig.tar.xz
tar xf fakeroot_2.1.4.orig.tar.xz && cd fakeroot-2.1.4
./configure --prefix=/usr/local --libdir=/usr/local/lib/libfakeroot \
            --disable-static --with-ipc=tcp
make && sudo make install

fakeroot -- sh -c 'id -u'   # must print 0
```

Notes:

- the chroot needs a working `/etc/resolv.conf` to download the tarball
  (`mount --bind /etc/resolv.conf` is enough);
- `configure` may need `autoconf`/`automake` if the tarball has no `configure`;
- on a normal Arch kernel, do not install this: the stock `fakeroot` works;
- anything that replaces the compositor needs its full `makedepends` installed
  in the chroot (Qt6/KF6, several hundred MB), that is the only real cost.

Verified in this setup: `marble-tools`, `marble-config`, `marble-setup` and
`marble-device-support` build with plain `makepkg` inside the chroot.
