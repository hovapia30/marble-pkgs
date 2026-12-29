# marble-pkgs — kernel, DTB and boot requirements

This repository installs the rootfs only. Everything below must exist before
`scripts/bootstrap.sh` runs, and it is what `marble-doctor` verifies afterwards.

## Partitions

| Partition | Purpose |
|---|---|
| `sda34` (ESP, vfat) | `/vmlinuz`, `/sm8475-xiaomi-marble.dtb`, `/extlinux/` |
| `sda35` (`rootfs2`, ext4) | Arch Linux ARM |

`sda1..sda33` belong to Android and must not be touched.

## Kernel

- Locally built `7.4.0-ambigous+`, modules in `/usr/lib/modules/7.4.0-ambigous+`.
- Required options: `CONFIG_SECURITY_LANDLOCK=y`,
  `CONFIG_ARM_SMMU_DISABLE_BYPASS_BY_DEFAULT=y`.
- No initramfs: the root filesystem is mounted by PARTUUID.

## extlinux

```text
label arch74
    menu label Arch Linux ARM (7.4)
    kernel /vmlinuz
    fdt /sm8475-xiaomi-marble.dtb
    append root=PARTUUID=<ROOT-PARTUUID> rootfstype=ext4 rootwait rw console=tty0 console=ttyGS0,115200 console=ttyMSM0,115200n8 earlycon printk.devkmsg=on pstore.compress=none log_buf_len=2M msm_geni_serial.con_enabled=0 clk_ignore_unused pd_ignore_unused regulator_ignore_unused fw_devlink=permissive pcie_aspm=off panic=10 loglevel=4
```

Why each non-obvious one:

- `fdt` is mandatory — without it U-Boot hands over its own control device tree
  and display, PCIe and Wi-Fi never probe;
- `root=PARTUUID=<ROOT-PARTUUID>` — `root=UUID=` caused a VFS panic. The
  value is unique per installation, read it from the root filesystem and
  substitute it:

  ```bash
  blkid -s PARTUUID -o value /dev/sda35
  ```
- `pcie_aspm=off` — Wi-Fi is unstable otherwise;
- `msm_geni_serial.con_enabled=0` — keep the serial port away from the Android
  console;
- `console=ttyGS0` — USB gadget console for the rescue getty.

## What the kernel and DTB must expose to userspace

- `qcom-spmi-haptics` (input device `qcom-spmi-haptics`, `EV_FF`);
- `goodix_berlin_spi` (touch, threaded IRQ);
- `remoteproc` slpi/adsp/modem via `qcom_q6v5_pas`;
- `qcom_pd_mapper` (the userspace `pd-mapper` is not needed);
- `ath11k_pci` for WCN6855;
- DRM/MSM (freedreno) — KWin runs on it, not on KGSL.

If any of these is missing, `marble-doctor` reports FAIL and no package can fix
it.

## Modem EFS

`/var/lib/rmtfs` must contain `modem_fs1`, `modem_fs2`, `modem_fsc` and
`modem_fsg`. These are device-unique (IMEI and calibration), are never part of
the repository, and are seeded once from the phone itself.

## After installation

```bash
marble-doctor          # 0 fail means usable
marble-doctor -q       # problems only
```

Logs: `/var/log/boot-capture/latest/` (`snapshot.txt`, `dmesg.log`,
`journal.log`, `dmesg-full.log`).

## Account

Nothing in this repository creates a user or sets a password. The desktop
account must already exist before the first boot; `bootstrap.sh` only detects
it (the `sudo` caller, then the first human account in `/etc/passwd`).

To pin a specific account, set it in `/etc/marble/device.conf`:

```ini
MARBLE_USER=yourname
```

`marble-firstboot` resolves the account on every boot through
`/usr/libexec/marble-current-user` and writes the result into
`/etc/sddm.conf.d/10-wayland.conf` (`User=`). The same resolver drives the USB
rescue console, so no service is tied to a hardcoded name. With no account at
all SDDM shows its greeter and the serial console asks for a login.
