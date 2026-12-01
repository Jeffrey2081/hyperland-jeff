#!/usr/bin/env bash
# Arch Linux + Hyprland Interactive Installer (TUI Stage)

set -euo pipefail

LOG_FILE="/var/log/arch-hyprland-install.log"
exec > >(tee -a "$LOG_FILE") 2>&1

error_trap() {
    local exit_code=$?
    local line_num=$1
    echo ""
    echo -e "\e[1;31m[ERROR] Installation failed in setup.sh on line ${line_num} with exit code ${exit_code}.\e[0m" >&2
    echo -e "\e[1;33mDetailed log is available at ${LOG_FILE}\e[0m" >&2
    exit "$exit_code"
}
trap 'error_trap $LINENO' ERR

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]:-$0}")" && pwd)"

# Ensure dialog is available
if ! command -v dialog >/dev/null 2>&1; then
    echo "-> Installing dialog for TUI..."
    pacman -Sy --noconfirm dialog
fi

DIALOG_TITLE="Arch Linux + Hyprland OneDark Installer"

# 1. Optimize Mirrors via Reflector
echo "-> Optimizing package mirrorlist via Reflector..."
reflector --latest 15 --protocol https --sort rate --save /etc/pacman.d/mirrorlist 2>/dev/null || true

# Check for non-interactive / automated mode (used for test harnesses and unattended setups)
AUTO_INSTALL="${AUTO_INSTALL:-0}"

if [[ "$AUTO_INSTALL" == "1" ]]; then
    echo "=== Running in Automated / Non-Interactive Mode ==="
    TARGET_DISK="${TARGET_DISK:-/dev/vda}"
    if [[ ! -b "$TARGET_DISK" ]]; then
        # Auto-detect first non-loop disk
        TARGET_DISK=$(lsblk -d -p -n -l -o NAME | grep -v "loop" | grep -v "airootfs" | head -n 1)
    fi
    STORAGE_TYPE="${STORAGE_TYPE:-SSD}"
    SYS_HOSTNAME="${SYS_HOSTNAME:-arch-workstation}"
    SYS_TIMEZONE="${SYS_TIMEZONE:-UTC}"
    KEYMAP="${KEYMAP:-us}"
    SYS_USER="${SYS_USER:-jeff}"
    SYS_USER_PASS="${SYS_USER_PASS:-archlinux}"
    SYS_ROOT_PASS="${SYS_ROOT_PASS:-archlinux}"
    INSTALL_WINDOWS_VM="${INSTALL_WINDOWS_VM:-no}"
else
    # 2. Disk Selection Prompt
    AVAILABLE_DISKS=()
    while IFS= read -r line; do
        disk_name=$(echo "$line" | awk '{print $1}')
        disk_info=$(echo "$line" | awk '{$1=""; print $0}' | sed 's/^ *//')
        AVAILABLE_DISKS+=("$disk_name" "$disk_info")
    done < <(lsblk -d -p -n -l -o NAME,SIZE,MODEL,TYPE | awk '$NF=="disk" && $1 !~ /^\/dev\/(loop|fd|sr|zram)/ { $NF=""; sub(/[[:space:]]+$/, ""); print }')

    if [ ${#AVAILABLE_DISKS[@]} -eq 0 ]; then
        dialog --title "$DIALOG_TITLE" --msgbox "Error: No candidate installation disks found." 8 50 </dev/tty >/dev/tty
        exit 1
    fi

    TARGET_DISK=$(dialog --clear --title "$DIALOG_TITLE" \
        --menu "Select target drive for Arch Linux installation:\nWARNING: ALL DATA ON THIS DRIVE WILL BE PERMANENTLY ERASED!" \
        15 65 6 "${AVAILABLE_DISKS[@]}" 2>&1 >/dev/tty </dev/tty)

    if [ -z "$TARGET_DISK" ]; then
        echo "Disk selection cancelled by user."
        exit 1
    fi

    # Explicit Destructive Wipe Confirmation
    CONFIRM_PROMPT=$(dialog --clear --title "CRITICAL: DESTRUCTIVE ACTION CONFIRMATION" \
        --inputbox "To confirm wiping $TARGET_DISK, type the exact disk path below:\n(e.g. $TARGET_DISK)" \
        12 60 2>&1 >/dev/tty </dev/tty)

    if [ "$CONFIRM_PROMPT" != "$TARGET_DISK" ]; then
        dialog --title "$DIALOG_TITLE" --msgbox "Confirmation path mismatch ($CONFIRM_PROMPT != $TARGET_DISK).\nInstallation aborted." 8 60 </dev/tty >/dev/tty
        exit 1
    fi

    # 3. Storage Type Selector (SSD/NVMe vs HDD)
    STORAGE_TYPE=$(dialog --clear --title "$DIALOG_TITLE" \
        --radiolist "Select disk storage media type (determines mount optimizations & TRIM timers):" \
        12 60 2 \
        "SSD" "Solid State Drive or NVMe (enables discard=async & fstrim)" ON \
        "HDD" "Mechanical Hard Disk Drive (optimized CoW compression, no discard)" OFF \
        2>&1 >/dev/tty </dev/tty)

    # 4. Hostname Prompt
    SYS_HOSTNAME=$(dialog --clear --title "$DIALOG_TITLE" \
        --inputbox "Enter the system hostname:" 10 50 "arch-workstation" 2>&1 >/dev/tty </dev/tty)
    [ -z "$SYS_HOSTNAME" ] && SYS_HOSTNAME="arch-workstation"

    # 5. Timezone Prompt
    DETECTED_TZ="UTC"
    if command -v curl >/dev/null 2>&1; then
        DETECTED_TZ=$(curl -s --connect-timeout 3 http://ip-api.com/line?fields=timezone 2>/dev/null || echo "UTC")
        [[ -z "$DETECTED_TZ" || ! -f "/usr/share/zoneinfo/$DETECTED_TZ" ]] && DETECTED_TZ="UTC"
    fi

    SYS_TIMEZONE=$(dialog --clear --title "$DIALOG_TITLE" \
        --inputbox "Enter your timezone (Region/City):" 10 50 "$DETECTED_TZ" 2>&1 >/dev/tty </dev/tty)
    [ -z "$SYS_TIMEZONE" ] && SYS_TIMEZONE="UTC"

    # 6. Keyboard Layout Prompt
    KEYMAP=$(dialog --clear --title "$DIALOG_TITLE" \
        --inputbox "Enter console keyboard keymap (e.g. us, de, fr):" 10 50 "us" 2>&1 >/dev/tty </dev/tty)
    [ -z "$KEYMAP" ] && KEYMAP="us"

    # 7. Username Prompt
    SYS_USER=$(dialog --clear --title "$DIALOG_TITLE" \
        --inputbox "Enter primary non-root username:" 10 50 "jeff" 2>&1 >/dev/tty </dev/tty)
    [ -z "$SYS_USER" ] && SYS_USER="jeff"

    # 8. User Password Prompts (Hidden + Confirmation)
    while true; do
        PASS1=$(dialog --clear --title "$DIALOG_TITLE" --insecure --passwordbox "Enter password for user '$SYS_USER':" 10 50 2>&1 >/dev/tty </dev/tty)
        PASS2=$(dialog --clear --title "$DIALOG_TITLE" --insecure --passwordbox "Confirm password for user '$SYS_USER':" 10 50 2>&1 >/dev/tty </dev/tty)
        if [[ "$PASS1" == "$PASS2" && -n "$PASS1" ]]; then
            SYS_USER_PASS="$PASS1"
            break
        else
            dialog --title "$DIALOG_TITLE" --msgbox "Passwords do not match or empty. Please re-enter." 8 50 </dev/tty >/dev/tty
        fi
    done

    # 9. Root Password Prompts (Hidden + Confirmation)
    while true; do
        ROOT_PASS1=$(dialog --clear --title "$DIALOG_TITLE" --insecure --passwordbox "Enter root password (or press Enter to match user password):" 10 50 2>&1 >/dev/tty </dev/tty)
        if [[ -z "$ROOT_PASS1" ]]; then
            SYS_ROOT_PASS="$SYS_USER_PASS"
            break
        fi
        ROOT_PASS2=$(dialog --clear --title "$DIALOG_TITLE" --insecure --passwordbox "Confirm root password:" 10 50 2>&1 >/dev/tty </dev/tty)
        if [[ "$ROOT_PASS1" == "$ROOT_PASS2" ]]; then
            SYS_ROOT_PASS="$ROOT_PASS1"
            break
        else
            dialog --title "$DIALOG_TITLE" --msgbox "Root passwords do not match. Please re-enter." 8 50 </dev/tty >/dev/tty
        fi
    done

    # 10. Optional Windows VM Quick-Launcher Toggle
    INSTALL_WINDOWS_VM="no"
    if dialog --clear --title "$DIALOG_TITLE" \
        --yesno "Install hardware-accelerated Windows 11 VM quick-launcher (dockurr/windows + KVM + FreeRDP) alongside virt-manager?" 10 65 </dev/tty >/dev/tty; then
        INSTALL_WINDOWS_VM="yes"
    fi
fi

clear
echo "======================================================================"
echo " Starting Installation with Configuration:"
echo " Target Disk:    $TARGET_DISK"
echo " Storage Type:   $STORAGE_TYPE"
echo " Hostname:       $SYS_HOSTNAME"
echo " Timezone:       $SYS_TIMEZONE"
echo " Keymap:         $KEYMAP"
echo " Username:       $SYS_USER"
echo " Windows VM:     $INSTALL_WINDOWS_VM"
echo "======================================================================"
sleep 2

# 11. Partitioning Disk
echo "-> Unmounting any existing target partitions..."
swapoff -a 2>/dev/null || true
umount -R /mnt 2>/dev/null || true

echo "-> Wiping partition table and filesystem signatures on $TARGET_DISK..."
wipefs -af "$TARGET_DISK"
sgdisk -Z "$TARGET_DISK"
sgdisk -o "$TARGET_DISK"

echo "-> Creating GPT partitions: 512MiB EFI System Partition and Btrfs root..."
sgdisk -n 1:0:+512M -t 1:ef00 -c 1:"EFI System Partition" "$TARGET_DISK"
sgdisk -n 2:0:0     -t 2:8300 -c 2:"Arch Linux Root" "$TARGET_DISK"

# Determine partition naming convention (nvme0n1p1 vs sda1)
if [[ "$TARGET_DISK" =~ [0-9]$ ]]; then
    EFI_PART="${TARGET_DISK}p1"
    ROOT_PART="${TARGET_DISK}p2"
else
    EFI_PART="${TARGET_DISK}1"
    ROOT_PART="${TARGET_DISK}2"
fi

# Ensure kernel recognizes new partition layout
partprobe "$TARGET_DISK" || true
sleep 2

echo "-> Formatting EFI partition as FAT32 ($EFI_PART)..."
mkfs.fat -F32 -n "EFI" "$EFI_PART"

echo "-> Formatting Root partition as Btrfs ($ROOT_PART)..."
mkfs.btrfs -f -L "arch-root" "$ROOT_PART"

# 12. Create Btrfs Subvolumes
echo "-> Creating Btrfs subvolumes (@, @home, @snapshots, @log, @pkg, @libvirt)..."
mount "$ROOT_PART" /mnt
btrfs subvolume create /mnt/@
btrfs subvolume create /mnt/@home
btrfs subvolume create /mnt/@snapshots
btrfs subvolume create /mnt/@log
btrfs subvolume create /mnt/@pkg
btrfs subvolume create /mnt/@libvirt
umount /mnt

# 13. Determine Mount Options & Mount Hierarchy
if [[ "$STORAGE_TYPE" == "SSD" ]]; then
    MOUNT_OPTS="noatime,compress=zstd:1,discard=async"
else
    MOUNT_OPTS="noatime,compress=zstd:1"
fi

echo "-> Mounting subvolume layout using options: $MOUNT_OPTS..."
mount -o "${MOUNT_OPTS},subvol=@" "$ROOT_PART" /mnt

mkdir -p /mnt/{boot/efi,home,.snapshots,var/log,var/cache/pacman/pkg,var/lib/libvirt/images}

mount -o "${MOUNT_OPTS},subvol=@home" "$ROOT_PART" /mnt/home
mount -o "${MOUNT_OPTS},subvol=@snapshots" "$ROOT_PART" /mnt/.snapshots
mount -o "${MOUNT_OPTS},subvol=@log" "$ROOT_PART" /mnt/var/log
mount -o "${MOUNT_OPTS},subvol=@pkg" "$ROOT_PART" /mnt/var/cache/pacman/pkg
mount -o "${MOUNT_OPTS},subvol=@libvirt" "$ROOT_PART" /mnt/var/lib/libvirt/images

echo "-> Disabling CoW for VM disk storage (@libvirt) via chattr +C..."
chattr +C /mnt/var/lib/libvirt/images

echo "-> Mounting EFI partition..."
mount "$EFI_PART" /mnt/boot/efi

# 14. Pacstrap Base System
echo "-> Pacstrapping base packages to /mnt..."
pacstrap -K /mnt \
    base \
    base-devel \
    linux \
    linux-headers \
    linux-firmware \
    btrfs-progs \
    networkmanager

# 15. Generate /mnt/etc/fstab
echo "-> Generating /etc/fstab with UUIDs..."
genfstab -U /mnt >> /mnt/etc/fstab

# 16. Configure ZRAM
echo "-> Configuring dynamic ZRAM swap via zram-generator..."
mkdir -p /mnt/etc/systemd
cat << 'EOF' > /mnt/etc/systemd/zram-generator.conf
[zram0]
zram-size = ram
compression-algorithm = zstd
EOF

# 17. Prepare Chroot Setup Payload
CHROOT_STAGE_DIR="${CHROOT_STAGE_DIR:-/root/arch-hyprland}"
echo "-> Copying installation codebase and configurations into target ${CHROOT_STAGE_DIR}..."
mkdir -p "/mnt${CHROOT_STAGE_DIR}"
cp -a "${SCRIPT_DIR}/." "/mnt${CHROOT_STAGE_DIR}/"

# Save installation configuration parameters
cat << EOF > "/mnt${CHROOT_STAGE_DIR}/install.conf"
TARGET_DISK="$TARGET_DISK"
EFI_PART="$EFI_PART"
ROOT_PART="$ROOT_PART"
STORAGE_TYPE="$STORAGE_TYPE"
MOUNT_OPTS="$MOUNT_OPTS"
SYS_HOSTNAME="$SYS_HOSTNAME"
SYS_TIMEZONE="$SYS_TIMEZONE"
KEYMAP="$KEYMAP"
SYS_USER="$SYS_USER"
SYS_USER_PASS="$SYS_USER_PASS"
SYS_ROOT_PASS="$SYS_ROOT_PASS"
INSTALL_WINDOWS_VM="$INSTALL_WINDOWS_VM"
CHROOT_STAGE_DIR="$CHROOT_STAGE_DIR"
EOF

chmod 600 "/mnt${CHROOT_STAGE_DIR}/install.conf"

# 18. Execute Post-Install Configuration in Chroot
echo "-> Entering arch-chroot to complete system configuration..."
arch-chroot /mnt /bin/bash "${CHROOT_STAGE_DIR}/chroot-setup.sh"

# 19. Copy Install Log to Target System
echo "-> Preserving installation log in /mnt/var/log/arch-hyprland-install.log..."
cp "$LOG_FILE" /mnt/var/log/arch-hyprland-install.log 2>/dev/null || true

# 20. Clean Unmount
echo "-> Unmounting target filesystems..."
umount -R /mnt 2>/dev/null || true

echo ""
echo "======================================================================"
echo "    Arch Linux + Hyprland Installation Completed Successfully!       "
echo "======================================================================"
echo ""
echo "You can now reboot into your new OneDark Hyprland workstation."
echo "Remove the installation media and reboot with: reboot"
echo ""

if [[ "$AUTO_INSTALL" != "1" ]] && command -v dialog >/dev/null 2>&1; then
    dialog --title "$DIALOG_TITLE" --yesno "Installation complete! Would you like to reboot the system now?" 8 60 </dev/tty >/dev/tty && reboot || true
fi
