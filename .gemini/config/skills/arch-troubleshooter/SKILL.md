---
name: arch-troubleshooter
description: Autonomous diagnostics and self-healing triage for Arch Linux + Hyprland systems, covering pacman locks, Btrfs rollbacks, systemd service failures, Wayland/NVIDIA resets, and KVM/Docker network coexistence.
---

# Arch Linux + Hyprland Autonomous Troubleshooting Skill

This skill provides precise, step-by-step diagnostic workflows and recovery procedures for this Arch Linux + Hyprland workstation.

## General Safety Guardrails & Rules
1. **Never execute destructive commands without user consent**: Before running `snapper rollback`, `rm -rf`, `fdisk`, `btrfs subvolume delete`, or clearing pacman databases, state the exact consequence and prompt the user for confirmation.
2. **Never cause partial upgrades**: When resolving package conflicts, always use `pacman -Syu` or `yay -Syu`. Never execute `pacman -Sy <package>`.
3. **Capture state before mutation**: Inspect status with non-mutating commands (`systemctl status`, `journalctl -xe`, `btrfs subvolume list`) before modifying configuration files.

---

## 1. Pacman & AUR Triage

### Stale Database Lock (`/var/lib/pacman/db.lck`)
If pacman or yay reports `error: failed to init transaction (unable to lock database)`:
```bash
# 1. Check if pacman or packagekit is genuinely running
pgrep -l pacman || pgrep -l yay || true

# 2. If no package manager process exists, safely remove stale lock:
sudo rm -f /var/lib/pacman/db.lck
```

### PGP Keyring Verification Failures
If signatures cannot be verified:
```bash
sudo rm -rf /etc/pacman.d/gnupg
sudo pacman-key --init
sudo pacman-key --populate archlinux
sudo pacman -Sy --noconfirm archlinux-keyring
sudo pacman -Syu
```

### Mirror Desynchronization / 404 Package Errors
```bash
sudo reflector --latest 15 --protocol https --sort rate --save /etc/pacman.d/mirrorlist
sudo pacman -Syyu
```

---

## 2. Btrfs & Snapper Rollback Recovery

### Listing Snapshots
```bash
snapper -c root list
```

### Clean System Rollback
If a package update or system modification breaks the desktop:
```bash
# 1. Identify the desired target snapshot number (e.g. SNAP_NUM=42)
snapper -c root list

# 2. Execute atomic rollback (creates a new read-write snapshot copy)
sudo snapper --default-config rollback <SNAP_NUM>

# 3. Regenerate GRUB boot entries to include updated snapshot tree
sudo grub-mkconfig -o /boot/grub/grub.cfg

# 4. Reboot system to enter the rolled-back snapshot
sudo reboot
```

### Snapshot Disk Quota Verification
```bash
sudo btrfs filesystem usage /
```

---

## 3. Systemd Services & Journal Diagnostics

### Inspecting Failed Units
```bash
systemctl --failed
journalctl -p 3 -xb --no-pager
```

### Essential Core Services Status Check
```bash
systemctl is-active NetworkManager sddm docker libvirtd.socket firewalld power-profiles-daemon grub-btrfsd
```

---

## 4. Hyprland, Wayland & Audio/GPU Resets

### Wayland Portals Reset
If screen sharing or file picker dialogs freeze:
```bash
systemctl --user restart xdg-desktop-portal-hyprland
systemctl --user restart xdg-desktop-portal
```

### PipeWire & Audio Reset
If audio is muted or sinks disappear:
```bash
systemctl --user restart pipewire pipewire-pulse wireplumber
```

### NVIDIA / VM Hardware Cursor Glitches
If mouse cursor is invisible or corrupted in VM / NVIDIA:
Edit `~/.config/hypr/hardware.conf`:
```ini
cursor {
    no_hardware_cursors = true
}
```
Reload Hyprland live with `hyprctl reload`.

---

## 5. KVM / Libvirt & Docker Firewall Coexistence

### The Problem: Docker `FORWARD DROP` Blocking `virbr0`
Docker sets `iptables -P FORWARD DROP`, which drops outbound packets from KVM guest VMs connected to the `virbr0` bridge interface.

### Diagnosis
```bash
# Check if libvirtd socket is listening
systemctl status libvirtd.socket

# Check if default virtual network is active
sudo virsh net-list --all

# Check iptables forward chain policy
sudo iptables -S FORWARD
```

### Permanent Fix (Firewalld Zone Configuration)
When using `firewalld`:
```bash
# Assign virbr0 to the libvirt zone
sudo firewall-cmd --permanent --zone=libvirt --add-interface=virbr0
sudo firewall-cmd --permanent --zone=trusted --add-interface=docker0
sudo firewall-cmd --reload
```

### Alternative Fix (UFW with DOCKER-USER Drop-in)
If using `ufw`:
Add the following rule before commit in `/etc/ufw/before.rules`:
```
-A ufw-before-forward -i virbr0 -o virbr0 -j ACCEPT
-A ufw-before-forward -m conntrack --ctstate RELATED,ESTABLISHED -j ACCEPT
-A ufw-before-forward -i virbr0 -j ACCEPT
```
Reload with `sudo ufw reload`.

---

## 6. Windows VM (`windows-vm`) Recovery

### KVM Permissions Error
```bash
ls -l /dev/kvm
# Ensure user is in kvm group:
sudo usermod -aG kvm "$USER"
```

### Resetting Stuck Container
```bash
windows-vm stop
docker restart windows
```

### Inspecting Container Installation Logs
```bash
docker logs -f windows
```
Web setup console is accessible at `http://127.0.0.1:8006`.
