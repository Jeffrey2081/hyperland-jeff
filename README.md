# Arch Linux + Hyprland Workstation

A production-grade, automated Arch Linux installer and desktop environment configured with native Wayland, Hyprland, Btrfs with Snapper, and KVM virtualization, styled in a cohesive OneDark color scheme.

---

## Quick Start: One-Liner Bootstrap

Boot any machine into the official [Arch Linux Live ISO](https://archlinux.org/download/) in **UEFI mode**, ensure network connectivity, and execute:

```bash
curl -fsSL https://raw.githubusercontent.com/Jeffrey2081/hyperland-jeff/main/install.sh | bash
```

> **Custom Repository Target:**
> You can target any fork or branch by prepending environment variables:
> ```bash
> GITHUB_USER="your-username" GITHUB_REPO="your-repo" curl -fsSL https://raw.githubusercontent.com/your-username/your-repo/main/install.sh | bash
> ```

---

## Visual Design & Architecture

The desktop is built with native Wayland components styled in OneDark/Nordic colors:

| Component | Role & Styling |
| :--- | :--- |
| **Hyprland** (0.57+) | Native Lua compositor (`hyprland.lua`), dynamic tiling, spring animations, frosted blur & shadows |
| **Waybar** | Status bar with dot workspaces, media controls, VM monitor, notification bell, and power menu |
| **Rofi 2.x** (Native Wayland) | Application launcher, window switcher, and clipboard picker |
| **swaybg + awww + bing-wallpaper** | Native Wayland wallpaper rendering (`assets/wallpaper.png`) with Bing UHD sync |
| **grim + slurp + satty** | Interactive region capture with instant on-screen annotation |
| **wl-clipboard + cliphist** | Persistent clipboard history accessible via Super+V |
| **SwayNC** | Frosted Control Center drawer (`Super + N`) with Wi-Fi, Bluetooth, DND, Displays, and sliders |
| **Display Settings** | Frosted GTK3 dropdown tool (`Super + P` / `/usr/local/bin/display-settings`) persisting resolution, refresh rate, and scale in `monitors.lua` |
| **Hyprlock + Hypridle** | Hardware-accelerated lock screen with auto-dimming and DPMS sleep |
| **Hyprexpo / Rofi Overview** | Mission Control workspace window grid (`Super + Tab`) |
| **Hyprland Special Workspaces** | Floating scratchpads for terminal (`Super + Grave`) and `btop` (`Super + Shift + B`) |
| **GNOME Sushi + Layout Toggle** | Instant Quick Look previews in Thunar (`Space`) and layout toggle (`Super + Shift + M`) |

### OneDark Color Palette
- **Background**: `#282c34`
- **Surface / Panels**: `#21252b`
- **Borders & Dividers**: `#3e4452`
- **Foreground / Text**: `#abb2bf`
- **Blue**: `#61afef`
- **Green**: `#98c379`
- **Yellow**: `#e5c07b`
- **Red**: `#e06c75`
- **Purple**: `#c678dd`
- **Cyan**: `#56b6c2`

---

## Filesystem & Storage Architecture

The installer formats the target drive with GPT and Btrfs subvolumes:

```
[Target Disk]
 ├── /boot/efi                 (512MiB FAT32, EFI System Partition)
 └── Btrfs Root Partition
      ├── @                    -> /
      ├── @home                -> /home
      ├── @snapshots           -> /.snapshots
      ├── @log                 -> /var/log
      ├── @pkg                 -> /var/cache/pacman/pkg
      └── @libvirt             -> /var/lib/libvirt/images (nodatacow via chattr +C)
```

- **Compression & Mount Flags**: Mounted with `noatime,compress=zstd:1`.
- **SSD Optimization**: Detects SSD/NVMe drives and enables `discard=async` and `fstrim.timer`.
- **VM Disk Fragmentation Protection**: The `@libvirt` subvolume applies `chattr +C` to eliminate CoW write amplification on virtual machine disk images.
- **Dynamic ZRAM**: Configured via `zram-generator` with `zram-size = ram` and `zstd` compression.

---

## Snapshot Management & System Rollbacks

The installation integrates Snapper, `snap-pac`, and `grub-btrfs`:
1. Every `pacman` transaction automatically triggers pre- and post-install snapshots via `snap-pac`.
2. `grub-btrfsd` monitors snapshot creation and updates the GRUB boot menu automatically.
3. If an update breaks the desktop, reboot, select the target snapshot under `Arch Linux snapshots` in GRUB, and log in to a read-only state.

### Executing an Atomic Rollback
To restore a snapshot as the active system root:
```bash
# 1. View snapshot numbers
snapper -c root list

# 2. Roll back to selected snapshot number (e.g. 24)
sudo snapper --default-config rollback 24

# 3. Update GRUB entries and reboot
sudo grub-mkconfig -o /boot/grub/grub.cfg
sudo reboot
```

---

## Virtualization: Native KVM & Virt-Manager

Native QEMU/KVM virtualization is configured out of the box:
- User is added to `libvirt` and `kvm` groups.
- `libvirtd.socket` is enabled (avoiding conflicts with modular daemon units).
- Default virtual network bridge (`virbr0`, 192.168.122.0/24) is set to autostart.
- Nested virtualization is enabled for AMD (`options kvm_amd nested=1`) and Intel (`options kvm_intel nested=1`).

### Windows 11 VM Setup in Virt-Manager
1. Launch `virt-manager` from the launcher (or click the VM pill on Waybar).
2. Create a new virtual machine:
   - **Chipset**: Q35
   - **Firmware**: UEFI x86_64 (`/usr/share/edk2/x64/OVMF_CODE.4m.fd` or OVMF)
   - **TPM**: Add hardware -> TPM -> Emulated TPM 2.0 (via `swtpm`)
   - **Disk**: VirtIO SCSI or VirtIO Block (load VirtIO driver ISO during Windows install)
   - **Network**: VirtIO interface on default NAT network
3. Storage is written directly to `/var/lib/libvirt/images` to take advantage of the `nodatacow` subvolume.

### Docker and KVM Firewall Coexistence
Docker's default `iptables` configuration sets `FORWARD` policy to `DROP`, which cuts internet connectivity from `virbr0` KVM guest virtual machines.
This repository uses `firewalld` to isolate zones:
- `virbr0` is routed through the `libvirt` zone with NAT forwarding enabled.
- Docker containers run on the `trusted` or container zone without blocking KVM bridge packets.

---

## Quick-Launch Windows VM (`windows-vm`)

For users who want an instant Windows 11 environment without manual ISO configuration, the installer provides `windows-vm` (backed by `dockurr/windows` and KVM):

```bash
# Download and initialize Windows 11 container
windows-vm install

# Start Windows and launch hardware-accelerated FreeRDP session
windows-vm launch

# Stop running Windows VM container to free memory
windows-vm stop

# Inspect container state and mapped ports
windows-vm status

# Wipe container and virtual disk storage
windows-vm delete
```

- **Shared Folders**: `$HOME/Windows` is automatically mounted inside Windows as a network share (`\\host.lan\Data`).
- **FreeRDP Integration**: Launches with sound redirection, shared clipboard, and dynamic display resolution (`xfreerdp3`).
- **Auto-Stop**: When the FreeRDP window is closed, the script prompts to stop the container and release RAM back to the host.
- **Web Console**: Accessible in browser at `http://127.0.0.1:8006`.

---

## Antigravity CLI (`agy`) & Self-Healing Skill

The installation configures the Google DeepMind Antigravity CLI (`agy`) for the system user:
- Path configured in `~/.zshrc` (`$HOME/.local/bin/agy`).
- Real-time hardware and storage topology written to `~/.gemini/GEMINI.md`.
- Slash-invocable skill installed at `~/.gemini/config/skills/arch-troubleshooter/SKILL.md`.

### Running Automated Diagnostics
In `agy`, type `/arch-troubleshooter` or describe an issue to diagnose and repair:
- Resolving stale pacman database locks (`/var/lib/pacman/db.lck`).
- Keyring verification errors and mirror desynchronization.
- Snapper rollback workflows and disk usage cleanup.
- Failed systemd units and journalctl triage.
- Wayland desktop portal, PipeWire, and NVIDIA hardware cursor glitches.
- KVM NAT and Docker firewall conflicts.

---

## Keybinding Cheat Sheet

| Key Combination | Action |
| :--- | :--- |
| **Super + X** / **Super + Return** | Open Alacritty terminal (frosted translucent) |
| **Super + Alt + C** | Launch Visual Studio Code (`code`) |
| **Super + E** | Open Thunar file manager |
| **Super + P** | Open frosted Display Settings (`display-settings`) |
| **Super + R** | Application launcher (`rofi -show drun`) |
| **Super + Tab** | Mission Control workspace overview (`hyprexpo` / `rofi -show window`) |
| **Super + Grave** | Toggle floating terminal scratchpad (`special:terminal`) |
| **Super + Shift + B** | Toggle floating `btop` monitor scratchpad (`special:monitor`) |
| **Super + N** | Toggle SwayNC Frosted Control Center drawer |
| **Super + Shift + M** | Toggle workspace layout between `dwindle` and `master` |
| **Space (in Thunar)** | Quick Look preview via `sushi` (`imv` / `zathura` fallback) |
| **Super + V** | Clipboard history picker (`cliphist` + `rofi`) |
| **Super + B** | Launch web browser |
| **Super + Q** / **Super + C** | Close focused window |
| **Super + T** | Toggle floating mode |
| **Super + M** / **Super + F** | Toggle monocle fullscreen / true fullscreen |
| **Super + Print** / **Print** | Interactive screenshot with annotation (`grim` + `slurp` + `satty`) |
| **Super + Shift + L** | Lock workstation (`hyprlock`) |
| **Super + Escape** / **Super + Shift + P** | Rofi Power Menu (`powermenu` - Lock, Suspend, Reboot, Shutdown, Logout) |
| **Ctrl + Shift + Escape** | Launch Task Manager (`btop` in floating terminal) |
| **Super + W** | Cycle to newest Bing daily wallpaper (`bing-wallpaper`) |
| **Super + Shift + W** | Switch to random cached Bing wallpaper (`bing-wallpaper --random`) |
| **Super + 1..6** | Switch to workspace 1 through 6 |
| **Super + Shift + 1..6** | Move focused window to workspace 1 through 6 |
| **Super + Left/Down/Up/Right** | Change window focus |
| **XF86AudioRaiseVolume / Lower** | Adjust volume (`wpctl`) |
| **XF86AudioMute** | Toggle audio mute (`wpctl`) |
| **XF86MonBrightnessUp / Down** | Adjust display brightness (`brightnessctl`) |
| **XF86AudioPlay / Next / Prev** | Control media playback (`playerctl`) |
