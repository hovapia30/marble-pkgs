# Credits

`marble-pkgs` is mostly packaging: almost everything it installs was written by
other people. This file lists where that work comes from.

## Device support

- **[iLtanaka/marble-device-support](https://github.com/iLtanaka/marble-device-support)**
  — the hardware support layer for `xiaomi-marble` (SM7475): ALSA UCM2 profiles
  for the AW88263S speakers / WCD9385 codec, udev rules for touch, vibrator,
  storage and the SSC sensors, the tuning daemons (`marble-touchboost`,
  `marble-compositor-boost`, `marble-hardware-tuning`, `marble-panel-on`) and
  the systemd/WirePlumber/sysctl drop-ins. The `marble-device-support` package
  here started as that tree and was re-packaged for Arch, with device-local
  additions. Thank you.

## Fingerprint

- **[GhfunNiHe/marble-device-support](https://github.com/GhfunNiHe/marble-device-support)**
  and **[GhfunNiHe/marble-deb-packages](https://github.com/GhfunNiHe/marble-deb-packages)**
  — `marble-fpc-sensor`/`marble-fpc-test` (MIT; `fpc_qtee_compat.h` is from
  ianchb's Xiaomi Sheng FPC1553 project, Apache-2.0), the `marble_fpc`
  libfprint driver and the `fprintd`/`modem_a` systemd integration. The
  Arch packages `marble-fpc-sensor` and `libfprint-marble` repackage that
  work and port the libfprint patch to 1.94.100.
- **[libfprint](https://gitlab.freedesktop.org/libfprint/libfprint)** and
  **[fprintd](https://gitlab.freedesktop.org/libfprint/fprintd)** — stock
  fingerprint daemon/stack (fprintd comes from the Arch repositories).
- **[Qualcomm minkipc](https://github.com/qualcomm/minkipc)**,
  **[quic-teec](https://github.com/quic/quic-teec)** and
  **[QCBOR](https://github.com/laurencelundblade/QCBOR)** — bundled statically
  into `marble-fpc-sensor` at pinned commits (BSD-3-Clause); their license
  texts ship in `/usr/share/doc/marble-fpc-sensor/`.

## Upstream projects packaged here

All from the [linux-msm](https://github.com/linux-msm) organisation, built by
`marble-qcom-tools`:

- [qrtr](https://github.com/linux-msm/qrtr) — QRTR name service (`qrtr-ns`)
- [rmtfs](https://github.com/linux-msm/rmtfs) — remote filesystem server
- [tqftpserv](https://github.com/linux-msm/tqftpserv) — TrustZone TQFT service
- [pd-mapper](https://github.com/linux-msm/pd-mapper) — protection-domain mapper
- [hexagonrpc](https://github.com/linux-msm/hexagonrpc) — FastRPC daemons and
  `libhexagonrpc`
- [uMTP-Responder](https://github.com/viveris/uMTP-Responder) — lightweight
  FunctionFS MTP responder daemon (packaged here as `umtp-responder`)

## Video encode

- **[iLtanaka/v4l2enc-vaapi](https://github.com/iLtanaka/v4l2enc-vaapi)** —
  VA-API encode driver over the V4L2 stateful encoder (Qualcomm Iris),
  packaged here as `v4l2enc-vaapi`.

## Firmware

`firmware-xiaomi-marble` repackages blobs taken from the phone's own
partitions and initially collected in
[iLtanaka/firmware-xiaomi-marble](https://github.com/iLtanaka/firmware-xiaomi-marble):
SLPI/ADSP/CDSP/modem images, ath11k WCN6855 board files and regulatory
database, Adreno SQE/GMU firmware and speaker ACF. They remain the property
of Xiaomi, Qualcomm and the respective vendors and are not covered by this
repository's license.

## Desktop and userspace

- [KDE Plasma Mobile](https://invent.kde.org/plasma/plasma-mobile), KWin, SDDM
  and the rest of the KDE stack
- [plasma-nm](https://invent.kde.org/plasma/plasma-nm) — NetworkManager applet
  and KCMs (packaged here as `plasma-nm-marble` with a fix for the Wi-Fi KCM
  toggle loop)
- [mobile-config-firefox](https://gitlab.nura.eco/nura/mobile-config-firefox)
  — Firefox mobile tweaks (packaged here as `mobile-config-firefox`, with a
  local patch for Google search on regional domains)
- [qbootctl](https://github.com/linux-msm/qbootctl) — A/B slot control for
  Qualcomm devices (built locally, not shipped here)
- [libssc](https://github.com/DylanVanAssche/libssc),
  [iio-sensor-proxy](https://gitlab.freedesktop.org/hadess/iio-sensor-proxy),
  [feedbackd](https://source.puri.sm/Librem5/feedbackd),
  [WirePlumber](https://pipewire.pages.freedesktop.org/wireplumber/) and
  [rtkit](https://github.com/heftig/rtkit) — sensors, haptics and audio glue

## Base system

- [Arch Linux ARM](https://archlinuxarm.org) — root filesystem and package
  set
- [Linux (`untested` branch of the marble-7.3 tree)](https://github.com/iLtanaka/linux-marble/tree/untested),
  based on [upstream Linux](https://www.kernel.org), with the msm SoC
  support — the kernel and DTB are out of scope here, but nothing below them
  would exist without that work.

## Contributors

- [hovapia30](https://github.com/hovapia30) — repository, Arch packaging,
  install/boot bring-up on the device.
