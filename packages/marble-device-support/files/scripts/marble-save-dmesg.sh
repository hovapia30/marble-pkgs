#!/bin/sh
# marble-save-dmesg: one-shot boot reporter for a display-less device.
# Appends cmdline, DRM/framebuffer state and dmesg to /dmesg-void.txt on ESP.
sleep 20
mkdir -p /run/esp

# Locate the ESP by GPT label, then by the known UFS path, then by scanning
# for a vfat filesystem labelled esp. No partition UUID is hardcoded: the ESP
# may be recreated, and its PARTUUID differs from install to install.
DEV=/dev/disk/by-partlabel/esp
[ -b "$DEV" ] || DEV=/dev/sda34
if [ ! -b "$DEV" ] && command -v lsblk >/dev/null 2>&1; then
    DEV=$(lsblk -rno NAME,LABEL,FSTYPE 2>/dev/null |
          awk '$2 == "esp" && $3 == "vfat" { print "/dev/" $1; exit }')
fi
i=0
while [ ! -b "$DEV" ] && [ "$i" -lt 60 ]; do sleep 1; i=$((i + 1)); done

if [ -b "$DEV" ] && mount -t vfat -o rw,utf8 "$DEV" /run/esp; then
    {
        echo
        echo "===== boot $(date) ====="
        echo "cmdline: $(cat /proc/cmdline)"
        uname -a
        echo "--- drm nodes"
        ls -l /sys/class/drm/ 2>&1
        for d in /sys/class/drm/card*/device/driver; do
            [ -e "$d" ] && echo "$d -> $(readlink -f "$d")"
        done
        echo "--- framebuffers"
        ls -l /dev/fb* 2>&1
        echo "--- udc"
        ls -l /sys/class/udc/ 2>&1
        echo "--- modules"
        cat /proc/modules
        echo "--- usb-gadget log"
        cat /run/usb-gadget.log 2>&1
        echo "--- dmesg"
        dmesg
    } >> /run/esp/dmesg-void.txt 2>&1
    sync
    umount /run/esp
fi
