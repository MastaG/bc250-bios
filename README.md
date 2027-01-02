# BC-250 BIOS: P3.00 + fTPM + MeiMeiDXEv3 + CU unlock

A modified P3.00 BIOS for the ASRock/AMD BC-250 with:

- **TPM 2.0** (AMD's own fTPM) and **Secure Boot** (off by default)
- **All 8 CPU cores**, SMU unlock, SMU reporting patch, ACPI patch and cold boot fix (MeiMeiDXEv3)
- **CU unlock in the BIOS**: up to 40 CUs, or choose the working pairs yourself

> **Flashing can brick your board.** Have a **3.3 V** SPI programmer (CH341A, Pico) and a backup of your own BIOS.
> This image has been tested on **three of our boards** and two of users ([#1](https://github.com/MastaG/bc250-bios/issues/1), [#2](https://github.com/MastaG/bc250-bios/issues/2)). Use it at your own risk, without any warranty.

## Download

Take the `.zip` from the [releases](https://github.com/MastaG/bc250-bios/releases), not *Code > Download ZIP*: only the release has the BIOS file.
Unpack it and work in that folder.

## What has been tried

| What | Result |
|---|---|
| TPM 2.0, 8 cores, SMU sensors | works on five boards, CachyOS |
| *Unlock All* (40 CUs) | works on four boards |
| *Custom* (one bad pair off, 38 CUs) | works on one board |
| Flash from Linux with the tool | works on four boards: three with a Winbond chip (two with the first release's tool, one with the present tool, [#2](https://github.com/MastaG/bc250-bios/issues/2)), one with a Macronix chip (the present tool) |
| Boards with the Macronix chip | works on one board, reported by a user ([#1](https://github.com/MastaG/bc250-bios/issues/1)) |
| Flash the whole image with a programmer | **not tried** |
| Bazzite, SteamOS, other systems | **not tried** with this image. Ciphay's BIOS, which the TPM part is from, works for an owner with Bazzite |
| Secure Boot switched on, IOMMU enabled | works on two boards, CachyOS |
| Easy Anti-Cheat: Fortnite, with the `linux-cachyos-eac` kernel | a full match played on one board, reported by a user ([#2](https://github.com/MastaG/bc250-bios/issues/2)). See [Anti-cheat games](#anti-cheat-games-on-cachyos) |
| Weeks of gaming | **not yet** |

Did you try something from this list? Please [report it](https://github.com/MastaG/bc250-bios/issues), also when it works.

## Before you flash

- **BIOS chip:** Winbond **W25Q128** or Macronix **MX25L12835F**. The tool finds out which one you have, and stops with any other chip.
- **Never run two `flashrom` commands at the same time.** They disturb each other.
- For the **BC-250 with a P3.00 based BIOS** only. The tool checks this and refuses other versions.
- Turn Secure Boot off and use a stable power supply.
- Does your system have the older service `bc250-smu-metrics-patch`? Turn it off first: a user reports that it overwrites the sensor data of this BIOS.
  `sudo systemctl disable --now bc250-smu-metrics-patch.service`
- Not every board has 40 working CUs. If you already know which CUs are bad on your board, write them down first.
- Works with any Linux, but it has only been tested on **CachyOS** with a BC-250 kernel. Steps for other systems are marked.
- Windows, or no Linux on the board? Use a programmer, or start a Linux from a USB stick.

## Flash from Linux (keeps your settings)

1. Install `flashrom` and `python3`:

| System | Command |
|---|---|
| Arch, CachyOS | `sudo pacman -S --needed flashrom python` |
| Fedora | `sudo dnf install flashrom python3` |
| Debian, Ubuntu | `sudo apt install flashrom python3` |
| Bazzite (not tested) | `rpm-ostree install flashrom`, then restart |
| SteamOS (not tested) | see below |

SteamOS has a read-only system. Installed packages are gone after the next SteamOS update, which is fine here:

```bash
sudo steamos-readonly disable
sudo pacman-key --init
sudo pacman-key --populate
sudo pacman -Sy --needed flashrom python
sudo steamos-readonly enable
```

2. Open a terminal **on the BC-250 itself**, in this folder:

```bash
sudo bash tools/flash.sh check              # makes a backup, writes nothing
```

A long warning about laptops is normal. If it cannot read the chip: Secure Boot must be off. If flashrom reports a `/dev/mem` error, add `iomem=relaxed` to the
kernel options for one start, and remove it after flashing.

3. Copy the `bios-backup-....rom` file to another device. Only continue if the last line says **Compatible**:

```bash
sudo bash tools/flash.sh flash              # type FLASH to confirm
```

- Do **not** power off or restart while it writes.
- At **OK**: shut down completely, unplug the power for 10 seconds, and start again.
- After the first start: check the GPU temperature **before** you play (see the next chapter).
- At **FAILED**: do not power off. Run the `restore` command it shows.

Going back later: `sudo bash tools/flash.sh restore bios-backup-....rom`

## Check your system after flashing

### GPU temperature

Look at the GPU temperature in any monitor, or run `cat /sys/class/drm/card*/device/hwmon/hwmon*/temp1_input`
(45000 = 45 °C). About 30-60 °C on the desktop is normal.

**It shows 0 °C or nonsense? Then don't play yet.** A GPU governor cannot protect a hot GPU with a wrong temperature.

- Cause: this BIOS keeps AMD's own sensor table and adds cores 7 and 8 at the end. Some BC-250 kernels have a patch for
  8 cores that expects the **older**, wider table.
- Fix: update to a kernel that knows both tables. [linux-cachyos-bc250](https://github.com/MastaG/linux-cachyos-bc250) (CachyOS) does since **7.4.0-6.560**. For another BC-250 kernel,
  ask its maker for support of the "stock layout with marker 0x67" of the MeiMeiDXEv3 SMU Patch.
- Kernels without such a patch should read the GPU values correctly, but this has not been tested.
- No fix for your system yet? Go back with `restore` (see above).

### Tools that change clocks or voltages

A CPU overclock tool, a GPU governor and some sensor drivers can talk to the same chip (the SMU) without waiting for each
other. If two do that at the same moment, a setting can fail or a value can be wrong. With this BIOS the CPU overclock
sometimes failed at startup. If you use such tools:

- Set the CPU overclock **first**. Start everything else that uses the SMU after it.
- Don't run an overclock tool by hand while a program shows the **memory temperatures** (`bc250_memory` driver).
  VRM readings (`bc250_vrm` driver) don't use the SMU.
- Don't use an overclock tool that you don't know to work with this BIOS.

Example for systems with systemd (also Bazzite and SteamOS), with `bc250-smu-oc` and `cyan-skillfish-governor-smu`. This was
tested on CachyOS. Look up your own names with `systemctl list-unit-files | grep -iE 'bc250|smu|governor'` and change them
in both places:

```bash
sudo mkdir -p /etc/systemd/system/bc250-smu-oc.service.d
printf '%s\n' '[Unit]' 'After=systemd-modules-load.service' 'Before=cyan-skillfish-governor-smu.service systemd-user-sessions.service' '[Service]' 'Type=oneshot' 'TimeoutStartSec=15' | sudo tee /etc/systemd/system/bc250-smu-oc.service.d/order.conf
sudo systemctl daemon-reload
```

No such tools? Then you don't need this.

## Flash with a programmer

Chip: Winbond W25Q128 or Macronix MX25L12835F, 16 MB, **3.3 V** (never 5 V). Board power **off** and unplugged.
The board also has a smaller chip of 512 KB: **do not write to that one**. With the Macronix chip, use its name after `-c`
(`flashrom` shows it).

```bash
flashrom -p ch341a_spi -c W25Q128.V -r backup1.rom
flashrom -p ch341a_spi -c W25Q128.V -r backup2.rom
cmp backup1.rom backup2.rom                 # must print nothing
flashrom -p ch341a_spi -c W25Q128.V -w bios/bc250-p3.00-ftpm-meimeiv3-cu-20261231-v2.rom
```

This resets **all** BIOS settings, including the memory split. Disconnect the programmer before you power the board.
Writing this whole image with a programmer has not been tested.

## Settings

Press **Del** at startup, then *Advanced > MeiMeiDXEv3 Menu*:

| Option | Use |
|---|---|
| Compute Unlock: Factory | default, normal number of CUs |
| Compute Unlock: Unlock All | 40 CUs, only for boards where every CU works |
| Compute Unlock: Custom | choose the pairs in *Individual WGPs*; keep at least one per bank |
| Core Unlock | all 8 cores or your own selection: an even number, the same in both groups of 4 |

SMU Unlock must be Enabled. *Unlock All* is tested on four boards, *Custom* on one (WGP 0 off, 38 CUs). Until now you unlocked the
CUs in Linux, with a script or a kernel option (for example `amdgpu.bc250_cc_write_mode=3`)? You can turn that off when the
BIOS unlock works. **With *Custom* you must turn it off**: an unlock in Linux can switch the bad CUs on again.

Do you turn off a bad pair with the kernel option `amdgpu.disable_cu=`? This is the same pair in the menu:

| disable_cu | WGP in the BIOS |
|---|---|
| 0.0.x | x (bank 0) |
| 0.1.x | 5 + x (bank 1) |
| 1.0.x | 10 + x (bank 2) |
| 1.1.x | 15 + x (bank 3) |

Leave *SIO Configuration* alone.

**Leave *IOMMU* off (or on Auto).** You only need it for a few special things, such as [anti-cheat games](#anti-cheat-games-on-cachyos), and there are two problems:

- On Linux 7.4 a [kernel bug with several NVMe drives](https://github.com/CachyOS/linux-cachyos/issues/1263) can show up when it is on.
  One owner of another computer reported **corrupted files**.
  No trouble so far with a Kootion X15 Lite 1 TB ([#2](https://github.com/MastaG/bc250-bios/issues/2)).
- On Linux 7.3 or older the screen stays black without an extra script.

If you do need it, read [Ciphay's guide](https://github.com/Ciphay/bc250-bios-ftpm-secureboot#iommu-on-linux) first.

## Anti-cheat games on CachyOS

Easy Anti-Cheat on Linux needs TPM 2.0, Secure Boot, the IOMMU and a kernel signed by CachyOS. Follow the
[CachyOS guide](https://wiki.cachyos.org/configuration/easy_anti_cheat/), and read about the IOMMU [above](#settings) first.

That kernel, `linux-cachyos-eac`, has no BC-250 patches and blocks tools that talk to the SMU directly:

- CPU overclock tools don't work, and some sensors are missing.
- The GPU goes from 1000 to 2000 MHz, not higher.
- CUs unlocked in the BIOS stay on. A kernel option such as `amdgpu.bc250_cc_write_mode=3` does nothing there.

### GPU governor

`cyan-skillfish-governor-smu` works on that kernel too, but with other settings. Keep your normal `config.toml` and make a
second file for the anti-cheat kernel:

```bash
cd /etc/cyan-skillfish-governor-smu
sudo cp config.toml config-eac.toml
sudo nano config-eac.toml
```

Change these values. Add a line if it is missing, but don't make the same `[section]` twice:

```toml
[gpu-usage]
method = "busy-flag"    # this kernel has no load reading
temp-read = "sysfs"
fix-metrics = false
fix-freq = false

[gpu]
set-method = "kernel"   # not through the SMU, that is blocked

[frequency-range]
min = 1000
max = 2000
```

Then look at the `[[safe-points]]`: **remove every point below 1000 and above 2000 MHz**, and keep your own voltages for the
others. There must be a point at 1000. Is your highest point below 2000? Then use that frequency as `max`.

Now let the governor choose the file by the running kernel:

```bash
sudo mkdir -p /etc/systemd/system/cyan-skillfish-governor-smu.service.d
sudo tee /etc/systemd/system/cyan-skillfish-governor-smu.service.d/eac.conf >/dev/null <<'EOF'
[Service]
ExecStart=
ExecStart=/bin/sh -c 'c=config; case "$$(uname -r)" in *-cachyos-eac) c=config-eac;; esac; exec /usr/bin/cyan-skillfish-governor-smu /etc/cyan-skillfish-governor-smu/$$c.toml'
EOF
sudo systemctl daemon-reload
```

Restart into the anti-cheat kernel and check it with `systemctl status cyan-skillfish-governor-smu`. These governor settings
run on one of our boards. Did you change the voltages later? Change them in both files.

## Credits

This BIOS only puts the work of others together. **All thanks go to them:**

- fTPM, Secure Boot and the flash tool, by Ciphay: https://github.com/Ciphay/bc250-bios-ftpm-secureboot
- MeiMeiDXEv3 modules (8 cores, SMU, ACPI, CU unlock; MIT), by RescueMei: https://github.com/RescueMei/BC250-DXEv3-BIOSMOD
- Base image and logo, by Forbidden-Darkness: https://github.com/Forbidden-Darkness/AMD-BC-250-UEFI-v2.2-Firmware-Menu-Script

Changes to the MeiMeiDXEv3 modules:

- CU unlock: the automatic "learning" step is disabled (`licenses/cu-unlock-no-learning.patch`).
- SMU patch: correct power for cores 7 and 8 and working average values (`licenses/smu-patch-extra-cores.patch`).

The menu entries of the SMU governor module are hidden, because that module is not included.

The image contains AMI and AMD code that belongs to its owners. Not affiliated with AMD, ASRock or AMI.
