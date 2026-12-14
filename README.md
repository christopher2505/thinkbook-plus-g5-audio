# Linux Audio Fix for Lenovo ThinkBook Plus Gen 5 Hybrid (21N9)

Fixes both sets of speakers on the **Lenovo ThinkBook Plus Gen 5 Hybrid** (14" Intel Core Ultra Station + detachable Android Hybrid Tab, model `21N9`) under Linux.

On Windows, audio plays through **both** the laptop base speakers and the docked tablet speakers simultaneously. Out of the box on Linux:
- The **base speakers** are silent on cold boot (or after waking from sleep / switching back from Tablet mode).
- The **docked tablet speakers** never turn on at all.

This repository fixes both issues permanently, survives kernel updates via DKMS, and automatically re-enables the tablet speakers after boot, sleep/resume, lid open, and switching back from Tablet mode. Volume control works normally for both speaker sets together.

---

## Requirements

- **Hardware:** Lenovo ThinkBook Plus Gen 5 Hybrid (`21N9`, audio subsystem ID `17aa:38fd`).
- **Kernel headers** matching your running kernel (e.g. `linux-headers`, `linux-cachyos-headers`, `linux-lts-headers`, `kernel-devel`, or `linux-headers-generic`).
- **Kernel firmware:** standard `linux-firmware` package (must include `TAS2XXX38FD.bin`).
- **Secure Boot note:** Because this installs an out-of-tree DKMS kernel module (`thinkbook_hybrid_wmi`), Secure Boot must either be disabled or configured with MOK / `sbctl` module signing.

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
sudo dkms remove thinkbook-hybrid-wmi/1.0.0 --all
sudo rm -rf /usr/src/thinkbook-hybrid-wmi-1.0.0 \
    /etc/modules-load.d/thinkbook-hybrid-wmi.conf \
    /etc/modprobe.d/thinkbook-tas2781.conf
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
<summary><strong>2. Docked tablet speakers — WMI kernel driver (<code>thinkbook_hybrid_wmi.c</code>)</strong></summary>

The docked Android tablet does not expose a USB audio device or use DisplayPort/HDMI audio. Instead, it receives audio from the Station directly and keeps its internal Smart AMP muted until told to unmute via ACPI WMI.

On Windows, the TI `TAS2xxx.sys` audio driver checks for SSID `17aa:38fd` and calls WMI class `LENOVO_TB_G5_CTRL` (`{E8FFBD48-5673-1B2D-816F-C01E972A130E}`), method `0x19` (`AndroidSmartAmpControl`) with parameter `2`.

`thinkbook_hybrid_wmi` is a clean-room Linux WMI kernel module that binds to `LENOVO_TB_G5_CTRL` and the `WMTB` WMI event GUIDs (`0245439E-...`, `838CAB95-...`, `A413453A-...`) and automatically invokes `AndroidSmartAmpControl(2)` whenever the tablet is docked and PC-owned (`slate_status != 1` and `slate_panel_owner == 1`):
- On boot / module load
- On switching back from Tablet mode or re-docking
- On lid open and resume from suspend/hibernation

</details>

<details>
<summary><strong>3. Sysfs controls (optional manual control)</strong></summary>

Available under `/sys/bus/wmi/devices/E8FFBD48-5673-1B2D-816F-C01E972A130E-22/`:

| File | Mode | Description |
| :--- | :--- | :--- |
| `auto_enable` | RW | Default `1`; write `0` to disable automatic re-enabling |
| `android_smart_amp` | RW | Write `2` to enable the tablet Smart AMP (`1` = stop) |
| `slate_status` | RO | `1` = detached, `2`/`3` = docked |
| `slate_panel_owner` | RO | `1` = Linux/PC owns the display |
| `hybrid_manager_status` | RO | Android Hybrid Manager status |
| `hybrid_audio_policy` | RW | EC hybrid audio policy register |
| `win_hybrid_service_status` | WO | Windows Hybrid Service status heartbeat |

</details>

---

## License

GPL-2.0-only — see [LICENSE](LICENSE).
