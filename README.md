# Linux Audio and Video Fixes & WMI Driver for Lenovo ThinkBook Plus Gen 5 Hybrid (21N9)

Fixes audio, Tablet-to-Linux display switching, and exposes native Linux WMI hardware controls on the **Lenovo ThinkBook Plus Gen 5 Hybrid** (14" Intel Core Ultra Station + detachable Android Hybrid Tab, model `21N9`).

Out of the box on Linux:
- The **base speakers** are silent on cold boot (or after waking from sleep / switching back from Tablet mode).
- The **docked tablet speakers** never turn on at all.
- Switching back from **Android Tablet mode to Linux** leaves the screen **black** until you close and reopen the lid, and pops up a spurious **"Only use built-in screen"** display-switch OSD.
- None of the Hybrid WMI controls (dock/tablet status, tablet battery, battery sharing mode, software Tablet switch, etc.) are exposed.

This repository provides:
1. A `modprobe.d` quirk (`thinkbook-tas2781.conf`) that fixes the **base speakers** permanently.
2. A DKMS Linux WMI platform driver (`thinkbook_hybrid_wmi`) that automatically manages the **docked tablet speakers** (enabling on boot, resume, lid open, and Tablet-mode return; releasing on sleep/shutdown to save tablet battery) and exposes **Hybrid WMI telemetry & controls** via sysfs.
3. Seamless **Tablet → Linux display recovery** (`thinkbook-hybrid-video.conf` + udev/systemd eDP DPMS retrain) so returning from Tablet mode brings the screen right back on without folding the lid or triggering the Display Switch popup.
4. An interactive guided CLI (`thinkbook-hybrid`) to view status (including decoded tablet battery %) and configure settings without touching raw sysfs paths.

Volume control works normally for both speaker sets together, and DKMS automatically rebuilds the driver on every kernel update.

---

## Requirements

- **Hardware:** Lenovo ThinkBook Plus Gen 5 Hybrid (`21N9`, audio subsystem ID `17aa:38fd`).
- **Kernel headers** matching your running kernel (e.g. `linux-headers`, `linux-cachyos-headers`, `linux-lts-headers`, `kernel-devel`, or `linux-headers-generic`).
- **Kernel firmware:** standard `linux-firmware` package (must include `TAS2XXX38FD.bin`).
- **Secure Boot note:** On distros that enforce kernel lockdown / module signing under Secure Boot (such as Fedora and Ubuntu), enroll your DKMS MOK signing key (`mokutil`) or disable Secure Boot so `thinkbook_hybrid_wmi.ko` can load. On Arch/CachyOS kernels without `MODULE_SIG_FORCE` / EFI lockdown enabled, unsigned DKMS modules load even with Secure Boot on.

---

## Installation

### Arch Linux, CachyOS, EndeavourOS (Recommended)

This builds and installs a pacman-managed DKMS package (`thinkbook-plus-g5-audio-dkms`) containing both fixes:

```bash
git clone https://github.com/christopher2505/thinkbook-plus-g5-audio.git
cd thinkbook-plus-g5-audio
makepkg -si
```

Then **reboot**. `pacman` and DKMS will automatically rebuild the module whenever your kernel updates.

### Fedora, Ubuntu, Debian, openSUSE, and other distros

Install `dkms` and your kernel headers first (plus `clang`/`lld` if you run a Clang-built kernel), then run:

```bash
git clone https://github.com/christopher2505/thinkbook-plus-g5-audio.git
cd thinkbook-plus-g5-audio
sudo bash install-dkms.sh
```

Then **reboot**.

---

## Verify It's Working

After rebooting, play any audio — sound should come from **both** the laptop base and the docked tablet speakers, controlled together by your desktop volume slider.

To verify both fixes loaded properly:

```bash
# Should print: 17aa:391f
cat /sys/module/snd_sof_intel_hda_generic/parameters/hda_model

# Should show thinkbook-hybrid-wmi installed for your kernel
dkms status thinkbook-hybrid-wmi

# Should show "AndroidSmartAmpControl(2) -> 1"
sudo dmesg | grep -iE "TXNW2781|thinkbook-hybrid-wmi"
```

---

## Troubleshooting

- **Base speakers are still silent after reboot:** Your distro may load `snd_sof_intel_hda_generic` inside the early initramfs before `/usr/lib/modprobe.d/` or `/etc/modprobe.d/` is read. Rebuild your initramfs (e.g. `sudo mkinitcpio -P`, `sudo limine-mkinitcpio`, `sudo dracut --regenerate-all --force`, or `sudo update-initramfs -u`) and reboot.
- **DKMS build fails during install:** Make sure the kernel headers package for your *exact* running kernel (`uname -r`) is installed.
- **Tablet speakers didn't re-enable after switching back from Tablet mode:** Check `sudo dmesg | grep thinkbook-hybrid-wmi` to see if the WMI event fired. You can also trigger it manually at any time:
  ```bash
  echo 2 | sudo tee /sys/bus/wmi/devices/E8FFBD48-5673-1B2D-816F-C01E972A130E-22/android_smart_amp
  ```

---

## Uninstall

**Arch / CachyOS / EndeavourOS:**

```bash
sudo pacman -R thinkbook-plus-g5-audio-dkms
```

**Other distros (installed via `install-dkms.sh`):**

```bash
sudo rmmod thinkbook_hybrid_wmi
sudo dkms remove thinkbook-hybrid-wmi/1.2.0 --all
sudo rm -rf /usr/src/thinkbook-hybrid-wmi-1.2.0 \
    /etc/modules-load.d/thinkbook-hybrid-wmi.conf \
    /etc/modprobe.d/thinkbook-tas2781.conf \
    /etc/modprobe.d/thinkbook-hybrid-video.conf \
    /etc/udev/rules.d/99-thinkbook-hybrid.rules \
    /etc/systemd/system/thinkbook-hybrid-display-reset.service \
    /usr/lib/thinkbook-hybrid \
    /usr/local/bin/thinkbook-hybrid
sudo udevadm control --reload-rules
sudo systemctl daemon-reload
```

---

## Using the Guided CLI (`thinkbook-hybrid`)

Run `thinkbook-hybrid` with no arguments for an interactive menu that shows live hardware status and walks you through audio, battery sharing, display switching, and advanced WMI settings (automatically using `sudo` only when saving a change):

```bash
thinkbook-hybrid
```

Direct subcommands are also available for scripts and desktop shortcuts (e.g. KDE Plasma):

```bash
thinkbook-hybrid status                # Print all current WMI values
thinkbook-hybrid speakers on           # Enable / re-trigger docked tablet speakers
thinkbook-hybrid speakers auto-on      # Enable automatic recovery (default)
thinkbook-hybrid battery tablet-first  # Base battery prioritizes charging the tablet
thinkbook-hybrid battery eq            # Base & tablet batteries discharge evenly
thinkbook-hybrid tablet                # Switch display to Android Tablet mode (add --yes to skip prompt)
```

---

## WMI Sysfs Controls

All controls are exposed directly by the kernel driver under `/sys/bus/wmi/devices/E8FFBD48-5673-1B2D-816F-C01E972A130E-22/` (the trailing `-22` instance suffix may vary slightly depending on BIOS version; `thinkbook-hybrid` detects it automatically).

> **Note:** Several controls talk to the docked Android tablet through the Embedded Controller (EC). When the tablet is physically detached (`slate_status = 1`), the firmware returns `255` (`0xFF`) for tablet-dependent queries/commands.

### Audio

- **`auto_enable`** (`RW`, default `1`)
  Controls the driver's automatic tablet speaker recovery. When set to `1`, the driver automatically sends `AndroidSmartAmpControl(2)` after boot, after resuming from suspend/hibernation, on lid open, and whenever the display switches back from Android Tablet mode to Linux (only when docked and PC-owned). Write `0` if you want to manage `android_smart_amp` manually or disable automatic re-enabling.
- **`android_smart_amp`** (`RW`, values: `1`, `2`)
  Directly invokes `LENOVO_TB_G5_CTRL.AndroidSmartAmpControl` (`0x19`) to control the docked Android tablet's internal smart amplifier:
  - `2` — **Start / enable** the tablet Smart AMP so audio plays through both the laptop base speakers and the docked tablet speakers simultaneously.
  - `1` — Sends the firmware's **stop** command (used by Windows `TAS2xxx.sys` on playback stop; note that on Linux once enabled, the amp typically stays active until a mode switch or sleep).
  Reading this file returns the last value written since the module loaded (or `unset`).
- **`hybrid_audio_policy`** (`RW`, values: `0`–`255`)
  Reads/writes the EC's `AAOP` audio policy register (`Get/SetHybridAudioPolicy`, `0x0F` / `0x10`). Defaults to `0` on this machine; changing it is not required for dual-speaker playback (which is controlled by `android_smart_amp`), but it is exposed for completeness and experimentation.

### Tablet Status & Display Switching

- **`slate_status`** (`RO`)
  Reports whether the Android Hybrid Tab is physically docked to the Station (`GetSlateStatus`, `0x01`):
  - `1` — **Detached** (tablet is undocked from the base).
  - `2` or `3` — **Docked** (tablet is attached to the base; `2` is normal docked mode).
  - `0` — Docked/standby state.
- **`slate_panel_owner`** (`RW`, values: `1`, `2`)
  Reports or switches which operating system currently owns the tablet display (`Get/SetSlatePanelOwner`, `0x13` / `0x12`):
  - `1` — **Linux / PC** owns the display (normal laptop mode).
  - `2` — **Android Tablet** owns the display. Writing `2` from Linux triggers a live switch into Android Tablet mode (the same call Windows Lenovo Hybrid Center makes when you click "Switch to Tablet"). Use the hardware switch key or Android's switcher to return to Linux.
- **`slate_battery_status`** (`RO`)
  Reads the EC's raw 16-bit `STBS` tablet battery status register (`GetSlateBatteryStatus`, `0x20`), printed in hex:
  - **Low byte (`val & 0xFF`):** tablet battery percentage (`0x00`–`0x64` = `0%`–`100%`).
  - **High byte (`(val >> 8) & 0xFF`):** power state (`0x01` = Charging / AC, `0x02` = Discharging).
  For example, `0x0164` = 100% Charging/AC and `0x0264` = 100% Discharging. `thinkbook-hybrid status` decodes this automatically.
- **`lid_status`** (`RO`)
  Reports the hardware lid sensor state (`GetLidStatus`, `0x11`) as `open` (raw `0xAA`) or `closed` (raw `0x55`). Useful for debugging sleep/lid-open events.
- **`hybrid_manager_status`** (`RO`)
  Reads the EC's `AHMS` register (`GetHybridManagerStatus`, `0x1A`), which reflects the state of the Android-side Hybrid Manager service on the docked tablet (typically `2` when ready and docked).
- **`animation_function`** (`RW`, values: `0`–`2`)
  Reads/writes the EC's `AMIF` panel auto-switch flag (`Get/SetAnimationFunction`, `0x15` / `0x14`), which controls whether the firmware automatically handles panel switching notifications when changing modes (`2` = enabled).

### Power & Battery Sharing Policies

These mirror the dual-battery power settings found in Lenovo Hybrid Center on Windows, which persist in the EC and otherwise cannot be changed from Linux:

- **`base_battery_output_policy`** (`RW`, values: `0`–`255`)
  Controls how the Station (laptop base) battery shares power with the docked tablet while running on battery (`Get/SetBaseBatteryOutputPolicy`, `0x09` / `0x0A`):
  - `2` — **Tablet First mode:** the base battery prioritizes charging the docked tablet so the tablet stays topped up if you plan to undock it.
  - `3` — **Equalize (EQ) mode:** the base and tablet batteries discharge evenly together for balanced laptop runtime.
- **`ac_charging_policy`** (`RW`, values: `0`–`255`, *experimental*)
  Reads/writes the EC's `ACHP` register (`Get/SetACChargingPolicy`, `0x07` / `0x08`), defined in firmware for AC adapter charging priority between the Station and docked tablet. Note: Lenovo's Windows Hybrid Center UI does not call this method, so non-zero values are unverified.
- **`battery_output_level`** (`WO`, values: `0`–`100`, *experimental*)
  Writes the EC's `BOPL` register (`SetBatteryOutputLevel`, `0x17`), defined in firmware as a base battery output level/threshold. Note: write-only and unused by Lenovo's Windows Hybrid Center UI, so its exact EC behavior is unverified.

### Peripherals & Hotkeys

- **`hybrid_camera_policy`** (`RW`, values: `0`–`255`)
  Reads/writes the EC's `ACMP` register (`Get/SetHybridCameraPolicy`, `0x0B` / `0x0C`), which controls how the docked tablet's UVC webcam (`17ef:7ebf`) is shared/routed to the PC side.
- **`mtp_and_acm`** (`RW`, values: `0`–`255`)
  Reads/writes the EC's `MTPM` register (`Get/SetMTPandACM`, `0x1D` / `0x1C`), controlling whether the docked tablet exposes its USB MTP (file transfer) and CDC-ACM (`/dev/ttyACM0`) interfaces to the Station.
- **`smart_key_swap`** (`RW`, values: `0`–`255`)
  Reads/writes the EC's `KSWP` register (`Get/SetSmartKeySwap`, `0x1F` / `0x1E`), controlling the Smart Key / mode-switch hotkey swap behavior in firmware.

Examples:
```bash
# Inspect current status directly via sysfs
WMI=/sys/bus/wmi/devices/E8FFBD48-5673-1B2D-816F-C01E972A130E-22
for f in slate_status slate_panel_owner lid_status slate_battery_status base_battery_output_policy ac_charging_policy; do
    echo "$f = $(cat $WMI/$f)"
done

# Switch battery sharing to Equalize mode (3) or Tablet-First mode (2)
echo 3 | sudo tee $WMI/base_battery_output_policy

# Switch display into Android Tablet mode from Linux
echo 2 | sudo tee $WMI/slate_panel_owner
```

---

## How It Works (Technical Details)

<details>
<summary><strong>1. Base speakers — modprobe quirk (<code>thinkbook-tas2781.conf</code>)</strong></summary>

The Station pairs a Realtek ALC287 codec (`0x10ec0287`, SSID `17aa:38fd`) with two Texas Instruments TAS2781 I2C smart amplifiers exposed in ACPI under hardware ID `TXNW2781`.

Mainline Linux (`sound/hda/codecs/realtek/alc269.c`) maps `17aa:38fd` to `ALC287_FIXUP_TAS2781_I2C`, which looks for ACPI HID `TIAS2781` instead of `TXNW2781`. Because the HID does not match, the side-codec driver never binds and `/lib/firmware/TAS2XXX38FD.bin` is never loaded into the amplifiers.

Setting `options snd_sof_intel_hda_generic hda_model=17aa:391f` selects the `ALC287_FIXUP_TXNW2781_I2C` quirk so the `TXNW2781` amplifiers bind properly, while the TAS2781 driver still reads the board's real SSID (`38fd`) and loads the correct `TAS2XXX38FD.bin` calibration firmware.

</details>

<details>
<summary><strong>2. Docked tablet speakers & Hybrid controls — WMI kernel driver (<code>thinkbook_hybrid_wmi.c</code>)</strong></summary>

The docked Android tablet does not expose a USB audio device or use DisplayPort/HDMI audio. Instead, it receives audio from the Station directly and keeps its internal Smart AMP muted until told to unmute via ACPI WMI.

On Windows, the TI `TAS2xxx.sys` audio driver checks for SSID `17aa:38fd` and calls WMI class `LENOVO_TB_G5_CTRL` (`{E8FFBD48-5673-1B2D-816F-C01E972A130E}`), method `0x19` (`AndroidSmartAmpControl`) with parameter `2`.

`thinkbook_hybrid_wmi` is a clean-room Linux WMI kernel module that binds to `LENOVO_TB_G5_CTRL` and the `WMTB` WMI event GUIDs (`0245439E-...`, `838CAB95-...`, `A413453A-...`) and automatically manages the tablet Smart AMP whenever the tablet is docked and PC-owned (`slate_status != 1` and `slate_panel_owner == 1`):
- Enables (`AndroidSmartAmpControl(2)`) on boot / module load, on switching back from Tablet mode or re-docking, on lid open, and on resume from suspend/hibernation.
- Releases (`AndroidSmartAmpControl(1)`) cleanly on suspend/hibernation prepare, system shutdown/reboot, and module unload so the tablet can power down its Smart AMP to save battery.

</details>

<details>
<summary><strong>3. Tablet → Linux display recovery (<code>thinkbook-hybrid-video.conf</code> + udev/systemd)</strong></summary>

When switching to Android Tablet mode, the EC switches the internal eDP display mux away from the Intel GPU (`i915`) to the Qualcomm Android SoC, and switches it back when returning (`WMI event slate_execution: 0x107`). Because eDP is an internal panel, `i915` does not automatically re-train the eDP link or power sequence, leaving the screen black until a modeset/DPMS cycle occurs. In addition, the EC fires `Notify(GFX0, 0x81)`, causing Linux's `acpi_video` (`Video Bus`) driver to emit a fake `KEY_SWITCHVIDEOMODE` keypress that pops up the desktop's Display Switch OSD.

- `thinkbook-hybrid-video.conf` sets `options video report_key_events=2` to suppress firmware output-switch keypresses while keeping brightness keys and keyboard `Meta+P` working.
- On `slate_execution: 0x107`, `thinkbook_hybrid_wmi` emits a `THINKBOOK_HYBRID_EVENT=pc_mode` uevent. `99-thinkbook-hybrid.rules` triggers `thinkbook-hybrid-display-reset.service`, which runs `/usr/lib/thinkbook-hybrid/retrain-display.sh` to perform a brief DPMS off→on cycle (`kscreen-doctor` on KDE Wayland, `Mutter PowerSaveMode` on GNOME Wayland, `wlr-randr` on wlroots, or `xset` on X11), instantly retraining the eDP panel without suspending or locking the session.

</details>

---

## License

GPL-2.0-only — see [LICENSE](LICENSE).
