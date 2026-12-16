# marble-pkgs — building and hosting the binary repository

## What lives where

- **GitHub (git)** — `PKGBUILD`s, configs, scripts, documentation, the four
  KWin patches, and the firmware blobs of `firmware-xiaomi-marble` under
  `packages/firmware-xiaomi-marble/files/usr/`.
- **GitHub Releases** — built `*.pkg.tar.zst` and `marble.db*`. The `repo-*`
  releases double as the pacman server.

Rationale: the firmware sits in the package directory as plain files, so CI
packages it like any other file and it installs from `[marble]`. Rebuilt
packages stay out of git; they are release assets.

## Building

Two options: a real Arch aarch64 machine, or the phone itself (see
"Building on the phone itself" below).

```bash
git clone https://github.com/hovapia30/marble-pkgs
cd marble-pkgs

# everything, firmware included
scripts/make-repo.sh ./repo
```

`make-repo.sh` collects the packages into `./repo` and runs `repo-add`.

Useful options:

| Option | Effect |
|---|---|
| `--register` | append `[marble]` to `/etc/pacman.conf` if missing, then `pacman -Sy` |
| `--skip NAME` | skip a package directory (repeatable) |
| `--with NAME` | build a package marked `_optin=1`; none ship here, the flag exists for packages that replace a core component |
| `--sign KEYID` | sign every package (`.sig`) and the database (`repo-add -s -k`) |
| `--sign-auto` | same, using the first secret key in the current GPG keyring |

The script ends with a per-package summary. Anything not listed as `ok` is
missing from the repository and `pacman -S marble-setup` will fail on it — by
design, so a partial build cannot look successful.

Two details that matter when the build runs somewhere other than this phone:

- The output directory is resolved to an absolute path before anything is
  built. `makepkg` runs inside `packages/<name>/`, so a relative `repo/`
  argument would otherwise be created under the package directory.
- Packages marked `_nodeps=1` (today: `marble-setup`, a metapackage that ships
  no code) are built with `makepkg -d`. Their dependencies — the firmware,
  the rest of the `marble-*` set, `plasma-mobile` and friends — do not exist in
  any pacman repository, and installing them is pointless for a package that
  only carries `depends`.
`firmware-xiaomi-marble` has no sources to fetch: `package()` copies
`files/usr` into the package. The blobs are ordinary tracked files, so a change
to them shows up in review like any other change.

## Installing on the phone

The repository is a pacman repository signed with the `marble-pkgs signing
key` (fingerprint
`77B6AA8E2763477B2C2A072D7F5B8811F8159A7C`), served over HTTPS. Trust the key
once, then add the repository:

```bash
# 1. import and locally sign the repository key (one time)
sudo pacman-key --add marble-pkgs.gpg
sudo pacman-key --lsign-key 77B6AA8E2763477B2C2A072D7F5B8811F8159A7C
```

`marble-pkgs.gpg` is the public key shipped in
`packages/marble-keyring/files/usr/share/pacman/keyrings/marble-pkgs.gpg`; for
example:

```bash
curl -fsSLo marble-pkgs.gpg \
  https://raw.githubusercontent.com/hovapia30/marble-pkgs/main/packages/marble-keyring/files/usr/share/pacman/keyrings/marble-pkgs.gpg
```

```ini
# /etc/pacman.conf — append at the end
[marble]
Server = https://github.com/hovapia30/marble-pkgs/releases/latest/download
SigLevel = Required DatabaseOptional
```

Then:

```bash
pacman -Sy
pacman -S --needed marble-setup
```

The `marble-keyring` package does the `pacman-key --add`/`--lsign-key` step by
itself on install/upgrade, so on additional machines it is enough to trust the
key once as shown above and then let the package maintain it.

`SigLevel = Optional TrustAll` is only for local unsigned test repositories
built without `--sign`; `make-repo.sh --register` picks it automatically when
no signing key is given.

## Signing

The repository key is an Ed25519 signing key without a passphrase; the secret
part lives only in the GitHub Actions secret `GPG_PRIVATE_KEY` (ASCII-armored
secret key). To create a replacement key:

```bash
cat > keyparams <<'KEY'
%no-protection
Key-Type: eddsa
Key-Curve: ed25519
Key-Usage: sign
Name-Real: marble-pkgs signing key
Name-Email: hovapia30@users.noreply.github.com
Expire-Date: 2y
%commit
KEY
gpg --batch --generate-key keyparams
fpr=$(gpg --list-keys --with-colons | awk -F: '/^fpr/{print $10; exit}')
gpg --armor --export "$fpr" \
    > packages/marble-keyring/files/usr/share/pacman/keyrings/marble-pkgs.gpg
gpg --batch --pinentry-mode loopback --passphrase '' --armor \
    --export-secret-keys "$fpr" > marble-signing.asc   # add to GPG_PRIVATE_KEY
```

Update the fingerprint in this file, `packages/marble-keyring/PKGBUILD` and
`marble-keyring.install`, then trust the new key on the phone.

Locally, with the secret key imported into your GPG keyring, sign a release
build with `scripts/make-repo.sh repo --sign "$fpr"`. In CI the key is imported
from the secret and `--sign-auto` uses it.

## Publishing a release

A repository release is always created as a **draft**, its assets are attached,
and only then is it published. Publishing by hand keeps a build reviewable
before it becomes `latest`; immutable releases lock the assets and tag from that
moment on, so this is the last chance to look at them.

Everything needed for installation is in the draft, the firmware package
included, so nothing has to be added by hand.

```bash
tag=repo-$(date +%Y%m%d)            # the tag CI built, e.g. repo-20261215
gh release edit "$tag" --draft=false --latest
```

To build and upload everything by hand instead:

```bash
tag=repo-$(date +%Y%m%d)
gh release create "$tag" --verify-tag --draft \
    repo/marble.db repo/marble.db.sig \
    repo/marble.db.tar.gz repo/marble.db.tar.gz.sig \
    repo/marble.files repo/marble.files.sig \
    repo/marble.files.tar.gz repo/marble.files.tar.gz.sig \
    repo/*.pkg.tar.zst repo/*.pkg.tar.zst.sig \
    --title "marble-pkgs $tag" \
    --notes "Signed pacman repository for $tag."
gh release edit "$tag" --draft=false --latest
```

## Updating the firmware

The blobs are tracked files under `packages/firmware-xiaomi-marble/files/usr/`,
laid out exactly as they must appear in `/`. To change them, replace the files in
that tree, bump `pkgrel` (or `pkgver` for a new blob set) and commit. Nothing is
published separately: the next `repo-*` release carries the rebuilt package.

pacman treats `releases/latest/download` like any HTTP directory: it only needs
`marble.db` to exist at that base URL. `--latest` therefore matters — otherwise
`Server` has to point at a specific tag.

GitHub limits worth knowing:

- 2 GB per file and no practical cap per release, so 190 MB of firmware is fine;
- GitHub Pages is not suitable: 1 GB per site and 100 MB per file;
- an existing release is never modified: `--draft` plus `--verify-tag` and the
  create-only workflow step mean a new timestamped tag is required for a new
  build.

## Source integrity

- Git sources are pinned to full commit ids in the `PKGBUILD`
  (`_qrtr_commit`, `_rmtfs_commit`, ...), not to `HEAD` or a tag name. A moved
  tag or a compromised upstream branch cannot change what a signed package is
  built from. `sha256sums=('SKIP')` for `git+` sources is expected: makepkg
  cannot checksum a VCS checkout, and the commit id is the integrity anchor.
- Tarball sources must carry a real `sha256sums` entry. The firmware is not a
  tarball source any more: its files are tracked in this repository, so they are
  reviewed and packaged directly.
- Never point a source at a branch or `HEAD`; updating a dependency means
  changing the pinned commit (and `pkgrel`) in a reviewed commit.

## Rollback protection

pacman verifies signatures, but it has no `Valid-Until` field: a correctly
signed old database is still accepted. A rollback therefore has to be stopped
at the release layer.

Enable these in the GitHub repository settings:

1. **Settings → Releases → Enable release immutability.** Assets and tags of
   published releases can no longer be changed or deleted. Applies to future
   releases only.
2. **Rulesets → Tags:** target `repo-*`, block force pushes and deletions, and
   restrict who may create or update them.
3. **Rulesets → Branches:** target `main`, block force pushes and deletions. If
   anyone else ever gets write access, also require a pull request and review.

The workflow enforces the same idea from its side:

- only the `release` job has `contents: write`; `build` is read-only;
- the release is created with `gh release create --verify-tag --draft` and the
  job refuses to touch an existing release, so a force-moved tag cannot replace
  published assets;
- the tag commit must be the current tip of `main` (an old commit under a
  fresh tag is rejected);
- a tag older than the latest `repo-*` release is rejected as a downgrade;
- publishing is manual, so a draft can be reviewed before it becomes `latest`.

One residual limitation: even with immutable releases, someone with write
access can mark an old release as "latest" without changing its assets. Keep
write access to yourself, enable 2FA, and use the rulesets above. If that risk
is not acceptable, point `Server` at a specific `repo-YYYYMMDD` tag instead of
`releases/latest/download` and update it deliberately.

## GitHub Actions

`.github/workflows/build.yml` runs on `ubuntu-24.04-arm` (the free arm64
runner available for public repositories) **inside an Arch Linux ARM
container** — the runner's Ubuntu userland has no `pacman` or `makepkg`. The
image itself is pinned to a manifest-list digest, so a repointed
`menci/archlinuxarm:base-devel` tag cannot change what runs next to the signing
key. It creates an unprivileged `builder` account (makepkg refuses to run as root),
imports the signing key from the `GPG_PRIVATE_KEY` secret and builds every
package with `--sign-auto`, firmware included. A separate `release` job — the only
one with `contents: write` — creates a **draft** release on a `repo-*` tag with
the packages, database and their `.sig` files. Publish the draft by hand (see
above). The image ships without a pacman keyring, so the
first step initializes it (`pacman-key --init`, `--populate archlinuxarm`)
before installing anything. pacman 7's Landlock sandbox is unavailable inside
the Actions container, so the workflow disables `DisableSandboxFilesystem` and
`DisableSandboxSyscalls` before the first database sync.

PR triggers (`pull_request` / `pull_request_target`) are deliberately absent:
the workflow holds a signing secret. All third-party actions are pinned to full
commit SHAs (with the release tag in a comment), so a mutable tag cannot change
what runs alongside the secret.

Firmware is built in CI too: the blobs are ordinary files in the checkout, so
CI needs no phone partitions and no download.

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
