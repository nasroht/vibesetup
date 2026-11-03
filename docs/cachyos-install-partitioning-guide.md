# CachyOS Installation, Partitioning & Dual-Boot / GRUB Guide

This guide documents the recommended disk layout, partition scheme, file systems, and bootloader setup for installing **CachyOS** on this hardware alongside or replacing Windows (MiniWin).

---

## 1. Hardware & Firmware Prerequisites

- **Firmware Mode**: UEFI (Ensure Legacy / CSM is disabled in BIOS).
- **Secure Boot**:
  - *Recommended*: Disable Secure Boot during initial CachyOS install.
  - *(Optional)*: CachyOS supports signed kernels via `sbctl` if Secure Boot is required later.
- **Fast Startup / Fast Boot**:
  - **Must be disabled in Windows** prior to resizing or installing Linux:
    - In Windows PowerShell (Admin): `powercfg -h off` (or via Control Panel -> Power Options).
    - *Why*: If Fast Startup is on, Windows leaves NTFS/drive metadata locked and in a hibernated state, risking data corruption.
- **SATA / NVMe Controller**: Ensure mode is set to **AHCI / NVMe**, not Intel RST / RAID.

---

## 2. Partition Strategy

Whether installing on a dedicated secondary NVMe SSD or dual-booting on the same drive:

### Option A: Dedicated NVMe Drive for Linux (Recommended)
Installing Linux on its own physical SSD (`/dev/nvme1n1`) keeps the Windows Boot Manager completely isolated on `/dev/nvme0n1`.

| Partition | Mount Point | Recommended Size | Filesystem | Flags / Description |
| :--- | :--- | :--- | :--- | :--- |
| **`nvme1n1p1`** | `/boot` or `/boot/efi` | **1024 MB (1 GB)** | `FAT32` | `boot, esp` (EFI System Partition) |
| **`nvme1n1p2`** | `/` (Root) | **Remaining Space** | **BTRFS** | With `zstd` compression & subvolumes |
| **Swap** | *(None)* | **16 - 32 GB** | **BTRFS Swapfile** | Or `zram-generator` (CachyOS default) |

---

### Option B: Shared NVMe Drive (Dual-Boot on Same SSD)
Shrink the existing Windows partition (`C:`) via Windows Disk Management (`diskmgmt.msc`) by **150 GB – 500 GB** to create unallocated space.

| Partition | Mount Point | Recommended Size | Filesystem | Notes |
| :--- | :--- | :--- | :--- | :--- |
| **Windows EFI** | `/boot/efi` | Existing (100–500MB) | `FAT32` | Mount existing Windows ESP (or create a dedicated 1GB `/boot` for Linux) |
| **Windows C:** | *(Windows)* | Shrunk partition | `NTFS` | Untouched |
| **Linux Root** | `/` | 150 GB+ | **BTRFS** | Subvolumes: `@` (root) and `@home` (home) |

---

## 3. Filesystem Choice: Why BTRFS with ZSTD on CachyOS

CachyOS defaults to **BTRFS** with `zstd` compression, which provides:
1. **Snapper / Btrfs Snapshots**: Automatic rollbacks before system updates (`pacman`).
2. **Transparent Compression**: Reduces AI model disk consumption and NVMe read bottlenecks.
3. **Subvolume Layout**:
   - `@` -> mounted at `/`
   - `@home` -> mounted at `/home`
   - `@snapshots` -> mounted at `/.snapshots`
   - `@cache` -> mounted at `/var/cache` (excluded from snapshots)
   - `@log` -> mounted at `/var/log`

---

## 4. Bootloader Configuration: GRUB vs. systemd-boot / Limine

CachyOS installer (Calamares) offers three bootloaders:
1. **systemd-boot (Recommended by CachyOS team for UEFI)**:
   - Ultra-fast, minimal configuration, native kernel-install hooks.
2. **GRUB (Recommended for Windows Dual-Boot detection & BTRFS snapshots)**:
   - Best if you want a visual menu showing both **CachyOS** and **Windows Boot Manager** automatically.

### Configuring GRUB for Dual-Boot & Windows Detection:
During or after CachyOS installation:

1. Install `os-prober`:
   ```bash
   sudo pacman -S --needed os-prober efibootmgr
   ```
2. Enable `os-prober` in `/etc/default/grub`:
   Ensure this line is present and uncommented:
   ```ini
   GRUB_DISABLE_OS_PROBER=false
   ```
3. Update GRUB configuration:
   ```bash
   sudo grub-mkconfig -o /boot/grub/grub.cfg
   ```
   *GRUB will scan the NVMe drives, detect `Windows Boot Manager` on the EFI partition, and add it to the startup boot menu.*

---

## 5. Post-Install VibeSetup Execution

Once booted into CachyOS with networking active:

```bash
# 1. Clone your repo
git clone https://github.com/nasroht/vibesetup.git ~/vibesetup
cd ~/vibesetup

# 2. Run the consolidated bootstrap
bash adapters/os-linux/bootstrap.sh
```

This single command completes all toolchain installs, Docker runtime configuration, GameMode hooks, Hyprland window rules, and application setups.
