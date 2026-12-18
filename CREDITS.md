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

## Upstream projects packaged here

All from the [linux-msm](https://github.com/linux-msm) organisation, built by
`marble-qcom-tools`:

- [qrtr](https://github.com/linux-msm/qrtr) — QRTR name service (`qrtr-ns`)
- [rmtfs](https://github.com/linux-msm/rmtfs) — remote filesystem server
- [tqftpserv](https://github.com/linux-msm/tqftpserv) — TrustZone TQFT service
- [pd-mapper](https://github.com/linux-msm/pd-mapper) — protection-domain mapper
- [hexagonrpc](https://github.com/linux-msm/hexagonrpc) — FastRPC daemons and
  `libhexagonrpc`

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
- [Linux (marble-7.3 tree)](https://github.com/iLtanaka/linux-marble/tree/marble-7.3),
  based on [upstream Linux](https://www.kernel.org), with the msm SoC
  support — the kernel and DTB are out of scope here, but nothing below them
  would exist without that work.

## Contributors

- [hovapia30](https://github.com/hovapia30) — repository, Arch packaging,
  install/boot bring-up on the device.
