# Keychron K2 HE ISO Battery Firmware (v1.2.1 + `0xA4`)

Reproducible QMK firmware build for the **Keychron K2 HE ISO** (`VID_3434&PID_0E21`) enabling battery percentage, cell voltage (mV), and charging state reporting over both **USB cable** (`0xA4` Raw HID pull) and the **2.4 GHz Keychron Link dongle** (`PID_D030`, autonomous push).

## Attribution

- Base QMK source: [Keychron/qmk_firmware](https://github.com/Keychron/qmk_firmware) (`2025q3` branch, commit `2b493ff95f2665db719b1e95c91babb5036e72f3`)
- Original Raw HID `0xA4` protocol: [OutersGIT/k10he-battery-firmware](https://github.com/OutersGIT/k10he-battery-firmware)
- K2 HE port: [ImperaLuna/keychron-k2he-1.2.1-battery](https://github.com/ImperaLuna/keychron-k2he-1.2.1-battery) (with `BATTERY_PUSH_HEARTBEAT` adjusted from `30000` ms to `10000` ms so one-shot YASB reads catch a 2.4 GHz push promptly)

## Important Caveats Before Flashing

1. **Version `1.3.0` → `1.2.1`:** Keychron's stock `v1.3.0` firmware source is not public on GitHub. This build uses Keychron's newest public source (`v1.2.1`). Features introduced exclusively in `1.3.0` are unavailable while running this build until you flash stock back.
2. **ISO variant only:** Built with target `keychron/k2_he/iso:keychron` (`PID_0E21`). Do not flash ANSI (`0x0E20`) builds onto an ISO board.
3. **Settings & HE calibration backup:** Switching firmware versions can reset EEPROM (custom keymaps, actuation points, Rapid Trigger, HE calibration). **Export/back up your configuration in [Keychron Launcher](https://launcher.keychron.com/) first.**
4. **No wireless radio modification:** This only updates the main `STM32F401` QMK firmware; it never touches the `KCH_KB1` wireless module or the `Keychron Link` dongle. The STM32 hardware ROM DFU bootloader remains intact for recovery.

## Building on Windows

Install the user-space toolchain via Scoop (once):

```powershell
scoop install versions/gcc-arm-none-eabi10.3 main/make main/dfu-util
```

Build `build\keychron_k2_he_iso_keychron.bin` (sources are cloned in `%LOCALAPPDATA%\vibesetup\qmk-build` to avoid spaces in the repo path):

```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File .\firmware\keychron-k2-he-iso\build-iso.ps1
```

## Flashing Safely (Manual User Action)

1. Unplug the USB cable and switch the keyboard's side toggle to **Cable**.
2. Hold **Esc** (or remove the spacebar and hold the physical **Reset** button underneath) while plugging the USB cable back in to enter **STM32 DFU** mode (`0483:DF11`).
3. Flash via **QMK Toolbox** (`keychron_k2_he_iso_keychron.bin`, MCU `STM32F401`) or `dfu-util`:

```powershell
dfu-util -a 0 -d 0483:df11 -s 0x08000000:leave -D .\firmware\keychron-k2-he-iso\build\keychron_k2_he_iso_keychron.bin
```

4. Switch back to **2.4G** (or stay on **Cable**) and verify with the Go CLI:

```powershell
C:\Scripts\vibe-keyboard-battery.exe --debug
```

5. If needed, run a quick Hall Effect sensor calibration in [Keychron Launcher](https://launcher.keychron.com/) and restore your backed-up keymap.

## Reverting to Stock `v1.3.0`

Open [Keychron Launcher](https://launcher.keychron.com/) in Chrome/Edge while connected over USB cable, go to **Firmware Update**, and flash the official stock `v1.3.0` firmware (or enter DFU mode using the spacebar Reset button and flash via Launcher / QMK Toolbox).
