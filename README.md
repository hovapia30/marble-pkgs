# marble-pkgs

Userspace for running Arch Linux ARM on the **Xiaomi Poco F5 / Redmi Note 12
Turbo** (`xiaomi-marble`, SM7475 / Snapdragon 7+ Gen 2).

Everything the phone needs above the kernel and the bootloader, packaged so it
can be installed, upgraded and removed with pacman instead of by hand. Kernel,
DTB and the ESP boot entry are deliberately **out of scope** — see
[docs/INSTALL.md](docs/INSTALL.md) for what the kernel must provide.

## Packages

| Package | Role |
|---|---|
| `firmware-xiaomi-marble` | Vendor blobs: SLPI/ADSP/modem, ath11k WCN6855 hw2.1, GPU SQE/GMU, speaker ACF, shared sensor config defaults. The blobs are plain files in the package directory, so CI packages them and the package installs from `[marble]` like the rest. |
| `marble-device-support` | udev rules, systemd units and drop-ins, ALSA UCM, WirePlumber policy, modprobe/sysctl/environment, tuning helpers (`marble-touchboost`, `marble-input-latency`, …). |
| `marble-fpc-sensor` | FPC 1540 backend helper (`marble-fpc-sensor`), `marble-fpc-test` diagnostic, and the `fprintd` drop-in / read-only `modem_a` firmware mount for QTEE. Installs `/etc/modprobe.d/disable-fpc1540.conf` and masks both service units by default, so the sensor stays disabled until explicitly enabled. |
| `libfprint-marble` | `libfprint` 1.95.1+tod1 with the Xiaomi Marble `marble_fpc` driver (`provides/conflicts/replaces libfprint`). |
| `marble-config` | Host-specific `/etc`: SDDM (autologin written per boot), NetworkManager (MAC policy, Life APN), journald, logind, `/etc/marble/device.conf`. All files are in `backup=()`. |
| `marble-qcom-tools` | `qrtr-ns`, `rmtfs`, `tqftpserv`, `hexagonrpcd`, `pd-mapper` from linux-msm. |
| `marble-tools` | `marble-doctor`, boot log capture, `marble-lag-record`. Diagnostics only. |
| `umtp-responder` | Lightweight USB MTP responder daemon (FunctionFS), started by `usb-gadget` in `marble-usb-console.service` in the `mtp`/`combo` USB modes; config in `/etc/umtprd/umtprd.conf`. |
| `v4l2enc-vaapi` | VA-API encode backend over the Iris V4L2 stateful encoder: hardware H.264/HEVC encode for ffmpeg, GStreamer and Qt Multimedia. |
| `mobile-config-firefox` | Mobile-friendly Firefox prefs, policies and user-agent rules (current 5.5.2 release plus the Google regional-domain search UA patch). |
| `plasma-nm-marble` | `plasma-nm` 6.8.4 with the Wi-Fi KCM toggle-loop and GSM SIM PIN duplicate-dialog fixes (`provides/conflicts/replaces plasma-nm`). |
| `marble-setup` | Meta package + `marble-firstboot` (writes `wlan_mac.bin`, machine-id, EFS directory). |

Install order is handled by dependencies: `pacman -S marble-setup`.

## What is *not* in packages

Per-device or secret data must not live in a public repository:

| Data | Where it goes |
|---|---|
| WLAN MAC | empty in `/etc/marble/device.conf`; `marble-firstboot` writes it to `wlan_mac.bin` and to the `.link`. Ships with the placeholder `02:00:00:00:00:01` |
| Modem EFS (`modem_fs*`) | `/var/lib/rmtfs`, seeded from the phone's own partitions (contains IMEI) |
| SSC sensor registry and factory sensor calibration | per-device, on the `persist` partition; `marble-ssc-registry.service` mounts it read-only with the Android system uid remapped onto `fastrpc` (idmapped mount) over `/usr/share/qcom/sensors/registry` before `hexagonrpcd` starts |
| SSH host keys, `machine-id` | generated on the device |
| Desktop account | created by you; packages only read it. `MARBLE_USER` in `/etc/marble/device.conf` selects it, otherwise the first human account (uid 1000-59999) is used |
| Wi-Fi PSK | never shipped, set from the UI |
| `kwinoutputconfig.json` | written by KWin (brightness and scale are per-device) |
| Root `PARTUUID` | belongs to the boot entry, not to a package; see [docs/extlinux.conf.example](docs/extlinux.conf.example) |

No package contains a filesystem UUID, partition UUID or stable device identity.
The NetworkManager profile UUID in `life.nmconnection` is only a keyfile
identifier, not an identifier of the phone.

## Install from the `[marble]` repository

Prebuilt packages are published to the latest GitHub release of this
repository and signed with the `marble-pkgs` key (fingerprint
`77B6AA8E2763477B2C2A072D7F5B8811F8159A7C`).

1. Trust the signing key once:

   ```bash
   curl -fsSLo /tmp/marble-pkgs.gpg \
     https://raw.githubusercontent.com/hovapia30/marble-pkgs/main/packages/marble-keyring/files/usr/share/pacman/keyrings/marble-pkgs.gpg
   sudo pacman-key --add /tmp/marble-pkgs.gpg
   sudo pacman-key --lsign-key 77B6AA8E2763477B2C2A072D7F5B8811F8159A7C
   ```

2. Append the repository to `/etc/pacman.conf`:

   ```ini
   [marble]
   Server = https://github.com/hovapia30/marble-pkgs/releases/latest/download
   SigLevel = Required DatabaseOptional
   ```

3. Sync and install:

   ```bash
   sudo pacman -Sy
   sudo pacman -S --needed marble-setup
   ```

The `marble-keyring` package keeps the key imported and locally signed on
install/upgrade. `SigLevel = Optional TrustAll` is only for local unsigned
test repositories built without `--sign`.

## Quick start on the phone

Run as root inside the booted Arch install. `sda35` must be the rootfs you are
working on, and `/mnt/arch` below is only used when you edit it from another
system.

```bash
git clone https://github.com/hovapia30/marble-pkgs
cd marble-pkgs

# 1. build every package and add it to a local repository
scripts/make-repo.sh /var/cache/marble-repo --register

#    --register writes this to /etc/pacman.conf and runs `pacman -Sy`:
#      [marble]
#      SigLevel = Optional TrustAll
#      Server = file:///var/cache/marble-repo
#
#    Without --register, add the section by hand and run `pacman -Sy`, or
#    pacman will answer "target not found: marble-setup".
#
#    Do not continue until the summary shows every expected package as "ok".

# 2. install, then remove the hand-made leftovers
pacman -S --needed marble-setup
scripts/cleanup-drift.sh --apply

# 3. verify
marble-doctor
```

Order matters: build first, install second, delete leftovers third.
`cleanup-drift.sh --apply` refuses to run while `marble-device-support`,
`marble-tools` and `marble-config` are not installed, because it deletes the
hand-made copies of the same udev rules and units.

## License

Packaging, scripts and configuration: MIT. Upstream components keep their own
licenses; firmware blobs are proprietary and are redistributed only for this device.

See [CREDITS.md](CREDITS.md) for the upstream projects this repository builds
on, including [iLtanaka/marble-device-support](https://github.com/iLtanaka/marble-device-support).
