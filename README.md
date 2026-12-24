# OpenWrt for Airtel / Nokia AAP321NK (Beacon 3.2)

Custom OpenWrt (`qualcommax/ipq50xx`, `aarch64`, Linux `6.18.52`) build configuration and rootfs overlay for the **Airtel / Nokia AAP321NK** (Qualcomm `IPQ5018`), designed for use with the cold-boot TrustZone handoff method:

- **Handoff Repository:** [Rohith-Pillalamarri/AAP321NK-R3.0-Handoff](https://github.com/Rohith-Pillalamarri/AAP321NK-R3.0-Handoff)

---

## Compatibility

- **Supported Device:** Airtel / Nokia `AAP321NK` (`beacon3_2`, Qualcomm `IPQ5018` + `QCN6122`, dual-core Cortex-A53, 512 MB RAM, 256 MB NAND).
- **Verified Stock Firmware Base:** Nokia `OpenWrt 19.07-SNAPSHOT` (`Linux 5.4.213 armv7l`, e.g., `HJL.L91p01` / `HJL.K95p02` / `JJM.I34`).
- **Dual-Slot Layout:**
  - Stock Nokia OS stays intact on its active slot (used for the ~55–60s cold-boot stage and rollback).
  - Mainline OpenWrt is flashed to the **secondary** `rootfs` / `rootfs_1` slot (`100 MiB`).

---

## Prerequisites

1. **Persistent root SSH access** on your Stock Nokia `AAP321NK` OS.
2. **Slot verification** (`cat /proc/mtd` and `/sys/class/ubi/ubi*/mtd_num`) so you flash `factory.ubi` only onto the **inactive** slot and use the matching handoff DTB (`ubi.mtd=rootfs_1` vs `ubi.mtd=rootfs`).
3. **GitHub Actions** (using [.github/workflows/build-aap321nk.yml](.github/workflows/build-aap321nk.yml)) or an Ubuntu/Debian Linux build environment to compile the image.

---

## Features & Changes Included

### Packages ([aap321nk.config](aap321nk.config))
- **Core & LuCI:** `luci`, `luci-ssl` (HTTPS on `:443`), `curl`, `ip-full`, `dumpimage`, `openssl-util`, `ipq-wifi-glinet_gl-b3000`
- **Networking / VPN Readiness:** `kmod-tun` (`/dev/net/tun`), `iptables-nft`, `ip6tables-nft` (dual `nftables` + `iptables` compatibility)
- **Performance & Wi-Fi:** `irqbalance` (dual-core IRQ balancing), `zram-swap` (compressed RAM swap), `usteer` + `luci-app-usteer` (band steering)

### Custom Rootfs Overlay (`aap321nk-overlay/`)
- **First-Boot Defaults (`etc/uci-defaults/98-aap321nk-defaults`):**
  - Hostname: `Nokia-AAP321NK`
  - Wi-Fi defaults: open SSID `Nokia-Beacon`
- **Auto-Mount `user_data` (`etc/init.d/mount-userdata`):**
  - Automatically attaches and mounts the `user_data` (`145.6 MiB` UBIFS) NAND partition at `/opt` on every boot (preserving `/opt/iduhandoff`).

---

## Build & Installation Instructions

### 1. Build
- Download the `AAP321NK-OpenWRT-v*` artifact (versioned by run number, e.g. `AAP321NK-OpenWRT-v1`) containing `targets/openwrt-qualcommax-ipq50xx-airtel_aap321nk-squashfs-factory.ubi`, `owrt_Image`, `packages/`, and `SHA256SUMS`.

### 2. Flash & Boot via Handoff
Follow [AAP321NK-R3.0-Handoff](https://github.com/Rohith-Pillalamarri/AAP321NK-R3.0-Handoff):
1. From **Stock OS**, back up your inactive `rootfs` / `rootfs_1` partition first.
2. Flash `openwrt-qualcommax-ipq50xx-airtel_aap321nk-squashfs-factory.ubi` to the **inactive** slot (`ubiformat /dev/mtd<X> -f /tmp/factory.ubi -y`).
3. Copy `owrt_Image` and the matching handoff kit (`idu_tool`, matching `owrt_mem.dtb`, `desc_blob.bin`, `pty_owrt2.ko`, `handoff.sh`) to `/opt/iduhandoff/`.
4. Test boot with `fire-once.sh`.
5. Once in **Mainline OpenWrt**, run `mainline/install.sh` (installs `handoff-ack`), then remove `handoff.off` on `cfg` to arm cold-boot autoboot.

### 3. Post-Boot Wi-Fi Board Data (BDF) Note
- Proprietary Qualcomm vendor BDFs are **not** redistributed in this repository.
- After booting into Mainline OpenWrt, extract the vendor BDFs from your Stock slot's `wifi_fw` UBI volume into `/lib/firmware/ath11k/`:
  - **2.4 GHz:** `bdwlan.bin` → `/lib/firmware/ath11k/IPQ5018/hw1.0/board.bin` (remove `IPQ5018/hw1.0/board-2.bin` if present)
  - **5 GHz:** `qcn6122/bdwlan.b60` → `/lib/firmware/ath11k/QCN6122/hw1.0/board.bin` (remove `QCN6122/hw1.0/board-2.bin` if present)
- Reboot once so `ath11k` probes both radios with full TX power (`25 dBm` on 2.4 GHz, `30 dBm` on 5 GHz).

> **CRITICAL WARNING:** **Never** run `sysupgrade` or a factory reset from inside Mainline OpenWrt on the `AAP321NK`. Always update by disarming `handoff.off`, booting back into Stock OS, flashing the new `factory.ubi` to the secondary slot, and updating `/opt/iduhandoff/owrt_Image`.

---

## Disclaimer

This firmware configuration and scripts are provided **"AS IS"**, without warranty of any kind. Modifying ISP-supplied hardware, flashing custom firmware, or altering boot configurations carries a risk of bricking your device or voiding your warranty. You are solely responsible for verifying your partition layout, maintaining backups, and complying with applicable laws and ISP terms of service.

## License

Licensed under **GPL-2.0** — see [COPYING](COPYING) and [LICENSE](LICENSE).
