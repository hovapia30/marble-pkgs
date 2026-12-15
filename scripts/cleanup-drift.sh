#!/bin/bash
# cleanup-drift.sh -- remove the leftovers that existed only because the
# userspace was configured by hand before it was packaged.
#
# Default is a dry run; pass --apply to delete. Only the paths listed below are
# touched. Everything here is either now owned by a marble-* package at a
# different (correct) location, or was an abandoned experiment.
#
# Run this *after* `pacman -S marble-setup`, otherwise the system loses its
# udev rules and units without a replacement. As a safety net, --apply refuses
# to run unless the replacement packages are installed (--force overrides).
set -euo pipefail

APPLY=0
FORCE=0
for arg in "$@"; do
    case "$arg" in
        --apply) APPLY=1 ;;
        --force) FORCE=1 ;;
        -h|--help) sed -n '2,14p' "$0"; exit 0 ;;
    esac
done

say() { printf '%s\n' "$*"; }

if [ "$APPLY" = 1 ] && [ "$FORCE" = 0 ]; then
    missing=""
    for p in marble-device-support marble-tools marble-config; do
        pacman -Q "$p" >/dev/null 2>&1 || missing="$missing $p"
    done
    if [ -n "$missing" ]; then
        cat >&2 <<EOF
refusing to delete anything: these packages are not installed:$missing

Build and install them first:
  scripts/make-repo.sh /var/cache/marble-repo --register
  pacman -S --needed marble-setup

(--force skips this check, but then the udev rules and units listed below are
removed without a replacement.)
EOF
        exit 1
    fi
fi

# /etc copies now shipped in /usr/lib by the packages. Left in place they win
# over the package version (/etc/systemd/system has priority over /usr/lib).
CONF_COPIES=(
    /etc/udev/rules.d/73-marble-feedbackd.rules
    /etc/udev/rules.d/79-marble-ssc-accel.rules
    /etc/udev/rules.d/90-marble-wlan-mac.rules
    /etc/systemd/system/boot-log-capture.service
    /etc/systemd/system/marble-dmesg-follow.service
)

# Symlinks that the preset files replace.
WANTS_LINKS=(
    /etc/systemd/system/multi-user.target.wants/boot-log-capture.service
    /etc/systemd/system/multi-user.target.wants/marble-dmesg-follow.service
)

# Superseded by 79-marble-ssc-accel.rules (the 90- rule ran after
# 80-iio-sensor-proxy.rules, where the "no sensor type" check already passed).
SUPERSEDED=(
    /usr/lib/udev/rules.d/90-iio-sensor-proxy-ssc-accel-proximity.rules
    /usr/libexec/marble-panel-on.sh
    /usr/libexec/marble-compositor-boost.sh
    /usr/libexec/marble-save-dmesg.sh
)

# Abandoned experiments, never referenced by any unit.
JUNK=(
    /usr/local/bin/kwin_wayland.patched
    /usr/local/bin/plasma-mobile-session
    /usr/local/bin/plasma-session
    /usr/local/bin/adreno-session
    /usr/local/bin/adreno-session-mobile
    /usr/local/bin/touch-diag
    /usr/local/bin/usb-gadget
    /usr/lib/systemd/system/touch-diag.service
    /etc/adreno/config
)

drop() {
    for f in "$@"; do
        if [ ! -e "$f" ] && [ ! -L "$f" ]; then
            continue
        fi
        if [ "$APPLY" = 1 ]; then
            rm -rf -- "$f"
            say "removed $f"
        else
            say "would remove $f"
        fi
    done
}

drop "${CONF_COPIES[@]}"
drop "${WANTS_LINKS[@]}"
drop "${SUPERSEDED[@]}"
drop "${JUNK[@]}"

# Backup files left by hand edits.
for f in /etc/modprobe.d/qcom-adreno.conf.bak-* /etc/*.bak-* ; do
    [ -e "$f" ] || continue
    if [ "$APPLY" = 1 ]; then rm -f -- "$f"; say "removed $f"; else say "would remove $f"; fi
done

if [ "$APPLY" = 1 ]; then
    if [ -d /run/systemd/system ]; then
        systemctl daemon-reload
        udevadm control --reload || true
        systemd-hwdb update || true
        udevadm trigger || true
        say "reloaded systemd and udev"
    else
        # chroot or recovery shell: nothing is running, units and rules are
        # read from scratch at the next boot.
        say "systemd is not running here; reload skipped"
    fi
else
    say ""
    say "dry run only; re-run with --apply"
fi
