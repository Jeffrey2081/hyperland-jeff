#!/usr/bin/env bash
# Arch Linux + Hyprland Interactive Installer (Nordic Gum + Dark Dialog TUI)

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
AUTO_INSTALL="${AUTO_INSTALL:-0}"
DIALOG_TITLE="hyperland-jeff // Arch Linux + Hyprland Installer"

ensure_dark_dialogrc() {
    if [[ -n "${DIALOGRC:-}" && -f "${DIALOGRC}" ]]; then
        return
    fi
    cat << 'EOF' > /tmp/nord-dialogrc
use_shadow = OFF
use_colors = ON
screen_color = (WHITE,BLACK,OFF)
dialog_color = (WHITE,BLACK,OFF)
title_color = (CYAN,BLACK,ON)
border_color = (CYAN,BLACK,OFF)
border2_color = (BLACK,BLACK,ON)
button_active_color = (BLACK,CYAN,ON)
button_inactive_color = (WHITE,BLACK,OFF)
button_key_active_color = (BLACK,CYAN,ON)
button_key_inactive_color = (CYAN,BLACK,OFF)
button_label_active_color = (BLACK,CYAN,ON)
button_label_inactive_color = (WHITE,BLACK,OFF)
inputbox_color = (WHITE,BLACK,OFF)
inputbox_border_color = (CYAN,BLACK,OFF)
inputbox_border2_color = (BLACK,BLACK,ON)
menubox_color = (WHITE,BLACK,OFF)
menubox_border_color = (CYAN,BLACK,OFF)
menubox_border2_color = (BLACK,BLACK,ON)
item_color = (WHITE,BLACK,OFF)
item_selected_color = (BLACK,CYAN,ON)
tag_color = (CYAN,BLACK,ON)
tag_selected_color = (BLACK,CYAN,ON)
tag_key_color = (CYAN,BLACK,ON)
tag_key_selected_color = (BLACK,CYAN,ON)
check_color = (WHITE,BLACK,OFF)
check_selected_color = (BLACK,CYAN,ON)
uarrow_color = (CYAN,BLACK,ON)
darrow_color = (CYAN,BLACK,ON)
EOF
    export DIALOGRC=/tmp/nord-dialogrc
}

USE_GUM="false"
if [[ "$AUTO_INSTALL" != "1" ]]; then
    ensure_dark_dialogrc
    if ! command -v gum >/dev/null 2>&1; then
        pacman -Sy --needed --noconfirm gum >/dev/null 2>&1 || true
    fi
    if command -v gum >/dev/null 2>&1; then
        USE_GUM="true"
    elif ! command -v dialog >/dev/null 2>&1; then
        echo "-> Installing dialog fallback for TUI..."
        pacman -Sy --noconfirm dialog
    fi
fi

render_banner() {
    clear >/dev/tty 2>/dev/null || true
    if [[ "$USE_GUM" == "true" ]]; then
        gum style \
            --border rounded \
            --border-foreground "#61afef" \
            --foreground "#eceff4" \
            --padding "1 3" \
            --bold \
            "hyperland-jeff // Arch Linux + Hyprland Workstation Installer" >/dev/tty
        echo "" >/dev/tty
    fi
}

tui_input() {
    local prompt="$1"
    local default_val="${2:-}"
    local val=""
    if [[ "$USE_GUM" == "true" ]]; then
        val=$(gum input \
            --prompt "${prompt} " \
            --prompt.foreground "#61afef" \
            --cursor.foreground "#61afef" \
            --value "$default_val" \
            --placeholder "$default_val" \
            </dev/tty 2>/dev/tty)
    else
        val=$(dialog --clear --title "$DIALOG_TITLE" \
            --inputbox "$prompt" 10 55 "$default_val" \
            2>&1 >/dev/tty </dev/tty)
    fi
    [[ -z "$val" ]] && val="$default_val"
    printf '%s' "$val"
}

tui_password() {
    local prompt="$1"
    if [[ "$USE_GUM" == "true" ]]; then
        gum input \
            --password \
            --prompt "${prompt} " \
            --prompt.foreground "#61afef" \
            --cursor.foreground "#61afef" \
            --placeholder "Enter password..." \
            </dev/tty 2>/dev/tty
    else
        dialog --clear --title "$DIALOG_TITLE" \
            --insecure --passwordbox "$prompt" 10 55 \
            2>&1 >/dev/tty </dev/tty
    fi
}

run_stage() {
    local title="$1"
    shift
    if [[ "$USE_GUM" == "true" && "$AUTO_INSTALL" != "1" ]]; then
        gum spin --spinner dot --spinner.foreground "#61afef" --show-output --title "$title" -- "$@" </dev/tty
    else
        echo "-> $title"
        "$@"
    fi
}

# 1. Optimize Mirrors via Reflector
echo "-> Optimizing package mirrorlist via Reflector..."
reflector --latest 15 --protocol https --sort rate --save /etc/pacman.d/mirrorlist 2>/dev/null || true

if [[ "$AUTO_INSTALL" == "1" ]]; then
    echo "=== Running in Automated / Non-Interactive Mode ==="
    TARGET_DISK="${TARGET_DISK:-/dev/vda}"
    if [[ ! -b "$TARGET_DISK" ]]; then
        TARGET_DISK=$(lsblk -dnpo NAME,TYPE | awk '$2=="disk" && $1 !~ /^\/dev\/(loop|fd|sr|zram)/ {print $1; exit}')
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
    render_banner

    # 2. Direct Enter-to-Select Physical Drive Picker
    DRIVE_ITEMS=()
    DIALOG_DRIVES=()
    while IFS= read -r line; do
        disk_name=$(awk '{print $1}' <<< "$line")
        disk_size=$(awk '{print $2}' <<< "$line")
        disk_model=$(awk '{$1=""; $2=""; $NF=""; sub(/^ +| +$/, ""); print}' <<< "$line")
        desc="${disk_size}${disk_model:+ · ${disk_model}}"
        DRIVE_ITEMS+=("${disk_name}  (${desc})")
        DIALOG_DRIVES+=("$disk_name" "$desc")
    done < <(lsblk -dnpo NAME,SIZE,MODEL,TYPE | awk '$NF=="disk" && $1 !~ /^\/dev\/(loop|fd|sr|zram)/')

    if [[ ${#DRIVE_ITEMS[@]} -eq 0 ]]; then
        if [[ "$USE_GUM" == "true" ]]; then
            gum style --foreground "#e06c75" --bold "Error: No valid physical installation disks detected." >/dev/tty
        else
            dialog --title "$DIALOG_TITLE" --msgbox "Error: No candidate installation disks found." 8 55 </dev/tty >/dev/tty
        fi
        exit 1
    fi

    if [[ "$USE_GUM" == "true" ]]; then
        gum style --foreground "#abb2bf" "Select target installation drive (Enter selects immediately):" >/dev/tty
        SELECTED_DISK_ENTRY=$(gum choose \
            --cursor.foreground "#61afef" \
            --selected.foreground "#61afef" \
            --item.foreground "#d8dee9" \
            "${DRIVE_ITEMS[@]}" \
            </dev/tty 2>/dev/tty)
        TARGET_DISK=$(awk '{print $1}' <<< "$SELECTED_DISK_ENTRY")
    else
        TARGET_DISK=$(dialog --clear --title "$DIALOG_TITLE" \
            --menu "Select target drive for Arch Linux installation (Enter selects immediately):" \
            15 68 6 "${DIALOG_DRIVES[@]}" 2>&1 >/dev/tty </dev/tty)
        SELECTED_DISK_ENTRY="$TARGET_DISK"
    fi

    if [[ -z "$TARGET_DISK" || ! -b "$TARGET_DISK" ]]; then
        echo "Disk selection cancelled or invalid target drive."
        exit 1
    fi

    # Destructive Wipe Confirmation naming exact selected disk
    if [[ "$USE_GUM" == "true" ]]; then
        if ! gum confirm \
            --prompt.foreground "#e06c75" \
            --selected.background "#e06c75" \
            --selected.foreground "#1e222a" \
            --affirmative "Wipe & Install" \
            --negative "Abort" \
            "PERMANENTLY ERASE ALL DATA ON ${SELECTED_DISK_ENTRY}?" \
            </dev/tty 2>/dev/tty; then
            echo "Installation aborted by user at disk confirmation."
            exit 1
        fi
    else
        if ! dialog --clear --title "CONFIRM DISK WIPE" \
            --yesno "PERMANENTLY ERASE ALL DATA ON ${SELECTED_DISK_ENTRY}?" 9 62 </dev/tty >/dev/tty; then
            echo "Installation aborted by user at disk confirmation."
            exit 1
        fi
    fi

    # 3. Storage Media Type
    if [[ "$USE_GUM" == "true" ]]; then
        gum style --foreground "#abb2bf" "Select storage media optimization:" >/dev/tty
        MEDIA_CHOICE=$(gum choose \
            --cursor.foreground "#61afef" \
            --selected.foreground "#61afef" \
            "SSD  (Solid State / NVMe: discard=async + fstrim)" \
            "HDD  (Mechanical Disk: CoW compression, no discard)" \
            </dev/tty 2>/dev/tty)
        STORAGE_TYPE=$(awk '{print $1}' <<< "$MEDIA_CHOICE")
    else
        STORAGE_TYPE=$(dialog --clear --title "$DIALOG_TITLE" \
            --menu "Select disk storage media type:" 12 64 2 \
            "SSD" "Solid State Drive / NVMe (discard=async + fstrim)" \
            "HDD" "Mechanical Hard Disk Drive (no discard)" \
            2>&1 >/dev/tty </dev/tty)
    fi
    [[ "$STORAGE_TYPE" != "HDD" ]] && STORAGE_TYPE="SSD"

    # 4. Hostname
    SYS_HOSTNAME=$(tui_input "Hostname:" "arch-workstation")

    # 5. Live Fuzzy-Searchable Timezone Picker
    TIMEZONES=()
    if command -v timedatectl >/dev/null 2>&1; then
        mapfile -t TIMEZONES < <(timedatectl list-timezones 2>/dev/null || true)
    fi
    if [[ ${#TIMEZONES[@]} -eq 0 ]]; then
        mapfile -t TIMEZONES < <(find /usr/share/zoneinfo -maxdepth 3 -type f \
            ! -path '*/posix/*' ! -path '*/right/*' ! -path '*/Etc/*' \
            ! -name '*.tab' ! -name '*.list' ! -name '*.zi' ! -name 'leapseconds' \
            -printf '%P\n' | sort)
    fi

    if [[ "$USE_GUM" == "true" ]]; then
        gum style --foreground "#abb2bf" "Search & select system timezone (Enter confirms):" >/dev/tty
        SYS_TIMEZONE=$(printf '%s\n' "${TIMEZONES[@]}" | gum filter \
            --placeholder "Type to search timezone (e.g. Kolkata)..." \
            --height 16 \
            --indicator.foreground "#61afef" \
            --match.foreground "#98c379" \
            --prompt.foreground "#61afef" \
            2>/dev/tty)
    else
        TZ_DIALOG_ITEMS=()
        for tz in "${TIMEZONES[@]}"; do
            TZ_DIALOG_ITEMS+=("$tz" "Timezone")
        done
        SYS_TIMEZONE=$(dialog --clear --title "$DIALOG_TITLE" --default-item "Asia/Kolkata" \
            --menu "Select timezone (press / to search, e.g. /kolkata -> Enter):" \
            20 68 12 "${TZ_DIALOG_ITEMS[@]}" 2>&1 >/dev/tty </dev/tty)
    fi

    if [[ -z "$SYS_TIMEZONE" || ! -f "/usr/share/zoneinfo/${SYS_TIMEZONE}" ]]; then
        echo "Invalid or missing timezone selection: '${SYS_TIMEZONE}'"
        exit 1
    fi

    # 6. Keymap & Username
    KEYMAP=$(tui_input "Console Keymap:" "us")
    SYS_USER=$(tui_input "Primary Username:" "jeff")

    # 7. User Password
    while true; do
        PASS1=$(tui_password "Password for '${SYS_USER}':")
        PASS2=$(tui_password "Confirm password for '${SYS_USER}':")
        if [[ "$PASS1" == "$PASS2" && -n "$PASS1" ]]; then
            SYS_USER_PASS="$PASS1"
            break
        fi
        if [[ "$USE_GUM" == "true" ]]; then
            gum style --foreground "#e06c75" "Passwords did not match or were empty. Try again." >/dev/tty
        else
            dialog --title "$DIALOG_TITLE" --msgbox "Passwords do not match or empty." 8 50 </dev/tty >/dev/tty
        fi
    done

    # 8. Root Password
    while true; do
        ROOT_PASS1=$(tui_password "Root password (leave empty to match '${SYS_USER}'):")
        if [[ -z "$ROOT_PASS1" ]]; then
            SYS_ROOT_PASS="$SYS_USER_PASS"
            break
        fi
        ROOT_PASS2=$(tui_password "Confirm root password:")
        if [[ "$ROOT_PASS1" == "$ROOT_PASS2" ]]; then
            SYS_ROOT_PASS="$ROOT_PASS1"
            break
        fi
        if [[ "$USE_GUM" == "true" ]]; then
            gum style --foreground "#e06c75" "Root passwords did not match. Try again." >/dev/tty
        else
            dialog --title "$DIALOG_TITLE" --msgbox "Root passwords do not match." 8 50 </dev/tty >/dev/tty
        fi
    done

    # 9. Optional Windows 11 VM Quick-Launcher
    INSTALL_WINDOWS_VM="no"
    if [[ "$USE_GUM" == "true" ]]; then
        if gum confirm --default=true \
            --prompt.foreground "#d8dee9" \
            --selected.background "#61afef" \
            --selected.foreground "#1e222a" \
            "Install Windows 11 VM quick-launcher (KVM + FreeRDP) alongside virt-manager?" \
            </dev/tty 2>/dev/tty; then
            INSTALL_WINDOWS_VM="yes"
        fi
    else
        if dialog --clear --title "$DIALOG_TITLE" \
            --yesno "Install Windows 11 VM quick-launcher (KVM + FreeRDP) alongside virt-manager?" 9 65 </dev/tty >/dev/tty; then
            INSTALL_WINDOWS_VM="yes"
        fi
    fi
fi

if [[ "$USE_GUM" == "true" && "$AUTO_INSTALL" != "1" ]]; then
    echo "" >/dev/tty
    gum style \
        --border rounded \
        --border-foreground "#61afef" \
        --foreground "#d8dee9" \
        --padding "1 2" \
        "Install Summary" \
        "Target Disk : ${TARGET_DISK} (${STORAGE_TYPE})" \
        "Hostname    : ${SYS_HOSTNAME}" \
        "Timezone    : ${SYS_TIMEZONE} | Keymap: ${KEYMAP}" \
        "Username    : ${SYS_USER} | Windows VM: ${INSTALL_WINDOWS_VM}" >/dev/tty
    echo "" >/dev/tty
else
    clear 2>/dev/null || true
    echo "======================================================================"
    echo " Starting Installation with Configuration:"
    echo " Target Disk:    $TARGET_DISK ($STORAGE_TYPE)"
    echo " Hostname:       $SYS_HOSTNAME"
    echo " Timezone:       $SYS_TIMEZONE"
    echo " Keymap:         $KEYMAP"
    echo " Username:       $SYS_USER"
    echo " Windows VM:     $INSTALL_WINDOWS_VM"
    echo "======================================================================"
fi

# Determine mount options and partition naming
if [[ "$STORAGE_TYPE" == "SSD" ]]; then
    MOUNT_OPTS="noatime,compress=zstd:1,discard=async"
else
    MOUNT_OPTS="noatime,compress=zstd:1"
fi

if [[ "$TARGET_DISK" =~ [0-9]$ ]]; then
    EFI_PART="${TARGET_DISK}p1"
    ROOT_PART="${TARGET_DISK}p2"
else
    EFI_PART="${TARGET_DISK}1"
    ROOT_PART="${TARGET_DISK}2"
fi

partition_and_mount() {
    swapoff -a 2>/dev/null || true
    umount -R /mnt 2>/dev/null || true

    wipefs -af "$TARGET_DISK"
    sgdisk -Z "$TARGET_DISK"
    sgdisk -o "$TARGET_DISK"
    sgdisk -n 1:0:+512M -t 1:ef00 -c 1:"EFI System Partition" "$TARGET_DISK"
    sgdisk -n 2:0:0     -t 2:8300 -c 2:"Arch Linux Root" "$TARGET_DISK"

    partprobe "$TARGET_DISK" || true
    sleep 2

    mkfs.fat -F32 -n "EFI" "$EFI_PART"
    mkfs.btrfs -f -L "arch-root" "$ROOT_PART"

    mount "$ROOT_PART" /mnt
    btrfs subvolume create /mnt/@
    btrfs subvolume create /mnt/@home
    btrfs subvolume create /mnt/@snapshots
    btrfs subvolume create /mnt/@log
    btrfs subvolume create /mnt/@pkg
    btrfs subvolume create /mnt/@libvirt
    umount /mnt

    mount -o "${MOUNT_OPTS},subvol=@" "$ROOT_PART" /mnt
    mkdir -p /mnt/{boot/efi,home,.snapshots,var/log,var/cache/pacman/pkg,var/lib/libvirt/images}
    mount -o "${MOUNT_OPTS},subvol=@home" "$ROOT_PART" /mnt/home
    mount -o "${MOUNT_OPTS},subvol=@snapshots" "$ROOT_PART" /mnt/.snapshots
    mount -o "${MOUNT_OPTS},subvol=@log" "$ROOT_PART" /mnt/var/log
    mount -o "${MOUNT_OPTS},subvol=@pkg" "$ROOT_PART" /mnt/var/cache/pacman/pkg
    mount -o "${MOUNT_OPTS},subvol=@libvirt" "$ROOT_PART" /mnt/var/lib/libvirt/images

    chattr +C /mnt/var/lib/libvirt/images
    mount "$EFI_PART" /mnt/boot/efi
}

export -f partition_and_mount
export TARGET_DISK EFI_PART ROOT_PART MOUNT_OPTS

run_stage "Partitioning disk & creating Btrfs subvolumes..." bash -c partition_and_mount
run_stage "Pacstrapping base Arch Linux packages to /mnt..." pacstrap -K /mnt \
    base base-devel linux linux-headers linux-firmware btrfs-progs networkmanager

echo "-> Generating /etc/fstab with UUIDs..."
genfstab -U /mnt >> /mnt/etc/fstab

echo "-> Configuring dynamic ZRAM swap via zram-generator..."
mkdir -p /mnt/etc/systemd
cat << 'EOF' > /mnt/etc/systemd/zram-generator.conf
[zram0]
zram-size = ram
compression-algorithm = zstd
EOF

CHROOT_STAGE_DIR="${CHROOT_STAGE_DIR:-/root/arch-hyprland}"
echo "-> Copying installation codebase into target ${CHROOT_STAGE_DIR}..."
mkdir -p "/mnt${CHROOT_STAGE_DIR}"
cp -a "${SCRIPT_DIR}/." "/mnt${CHROOT_STAGE_DIR}/"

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

run_stage "Running chroot-setup.sh inside /mnt..." arch-chroot /mnt /bin/bash "${CHROOT_STAGE_DIR}/chroot-setup.sh"

echo "-> Preserving installation log in /mnt/var/log/arch-hyprland-install.log..."
cp "$LOG_FILE" /mnt/var/log/arch-hyprland-install.log 2>/dev/null || true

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

if [[ "$AUTO_INSTALL" != "1" ]]; then
    if [[ "$USE_GUM" == "true" ]]; then
        gum confirm --default=false "Installation complete! Reboot now?" </dev/tty 2>/dev/tty && reboot || true
    elif command -v dialog >/dev/null 2>&1; then
        dialog --title "$DIALOG_TITLE" --yesno "Installation complete! Would you like to reboot the system now?" 8 60 </dev/tty >/dev/tty && reboot || true
    fi
fi
