#!/bin/bash
# bootstrap.sh -- turn a freshly extracted Arch Linux ARM rootfs into a working
# Marble. Run it *inside a chroot* of the target rootfs, as root.
#
# Assumes:
#   - base + base-devel + sudo are already installed (pacstrap/extract step),
#   - /etc/pacman.conf has working [core]/[extra]/[alarm] mirrors,
#   - the kernel, DTB and extlinux entry already exist (docs/INSTALL.md),
#   - a desktop account already exists. This script never creates a user and
#     never sets a password; it only points the services at an existing one.
#
# Usage: scripts/bootstrap.sh [--repo URL] [--user NAME]
set -euo pipefail

REPO_URL=""
# Default: the account that invoked sudo, otherwise resolved from /etc/passwd
# below. No account is created either way.
USER_NAME=${SUDO_USER:-}
while [ $# -gt 0 ]; do
    case "$1" in
        --repo) REPO_URL=$2; shift 2 ;;
        --user) USER_NAME=$2; shift 2 ;;
        -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
        *) echo "unknown option: $1" >&2; exit 2 ;;
    esac
done

[ "$(id -u)" = 0 ] || { echo "run as root" >&2; exit 1; }
[ -d /etc/pacman.d ] || { echo "not inside a rootfs" >&2; exit 1; }

here=$(cd -- "$(dirname -- "$0")/.." && pwd)
say() { printf '\n== %s\n' "$*"; }

say "base packages"
pacman -Syu --needed --noconfirm \
    base base-devel sudo git openssh nano htop iw which \
    systemd systemd-sysvcompat dbus

# A wheel group with sudo rights is still useful, and harmless when empty.
echo '%wheel ALL=(ALL:ALL) ALL' > /etc/sudoers.d/10-wheel
chmod 440 /etc/sudoers.d/10-wheel

say "locale"
echo 'LANG=en_US.UTF-8' > /etc/locale.conf
echo 'en_US.UTF-8 UTF-8' > /etc/locale.gen
locale-gen

say "marble repository"
if [ -n "$REPO_URL" ]; then
    grep -q '^\[marble\]' /etc/pacman.conf || cat >> /etc/pacman.conf <<EOF

[marble]
Server = $REPO_URL
SigLevel = Optional TrustAll
EOF
    pacman -Sy
else
    say "no --repo given: building the packages locally"
    # The firmware package reads a tarball that is not in git.
    "$here/scripts/pack-firmware.sh" / "$here/packages/xiaomi-marble-firmware/"
    mapfile -t pkgs < <(find "$here/packages" -name PKGBUILD -printf '%h\n')
    for d in "${pkgs[@]}"; do
        ( cd "$d" && makepkg -s --noconfirm --needed )
    done
    pacman -U --noconfirm "$here"/packages/*/*.pkg.tar.zst
fi

say "marble-setup"
pacman -S --needed --noconfirm marble-setup

# The resolver ships with marble-device-support; use it as the single source of
# truth instead of duplicating the rules here.
if [ -z "$USER_NAME" ]; then
    USER_NAME=$(/usr/libexec/marble-current-user 2>/dev/null || true)
fi
if [ -n "$USER_NAME" ] && ! getent passwd "$USER_NAME" >/dev/null 2>&1; then
    say "warning: $USER_NAME does not exist in this rootfs, ignoring it"
    USER_NAME=""
fi

say "session account"
if [ -n "$USER_NAME" ]; then
    # Persist the choice; marble-firstboot writes it into SDDM on every boot.
    sed -i "s/^MARBLE_USER=.*/MARBLE_USER=$USER_NAME/" /etc/marble/device.conf
    USER_HOME=$(getent passwd "$USER_NAME" | cut -d: -f6)
    install -d -o "$USER_NAME" -g "$USER_NAME" "$USER_HOME/.config/environment.d"
    echo 'LANG=en_US.UTF-8' > "$USER_HOME/.config/environment.d/10-locale.conf"
    chown -R "$USER_NAME:$USER_NAME" "$USER_HOME/.config"
    say "using existing account: $USER_NAME"
else
    cat >&2 <<'EOF'
no regular user account found in /etc/passwd.

This script does not create one. Create it yourself and re-run, or set
MARBLE_USER= in /etc/marble/device.conf afterwards:

  useradd -m -G wheel,video,render,input,i2c -s /bin/bash <name>
  passwd <name>

Until then SDDM shows its normal greeter instead of autologin.
EOF
fi

say "services"
systemctl enable sddm.service
systemctl enable marble-firstboot.service
systemctl preset-all

say "done"
cat <<'EOF'

Next:
  1. edit /etc/marble/device.conf  (WLAN MAC, MARBLE_USER if not detected)
  2. seed /var/lib/rmtfs if empty (modem EFS; contains IMEI, do not publish)
  3. reboot
  4. run: marble-doctor
EOF
