#!/usr/bin/env bash
# Arch Linux + Hyprland Live ISO Bootstrapper
# Production-ready, hardware-aware installer inspired by OneDark aesthetics

set -euo pipefail

LOG_FILE="/var/log/arch-hyprland-install.log"
INSTALL_DIR="/tmp/arch-hyprland"
GITHUB_USER="${GITHUB_USER:-jeff}"
GITHUB_REPO="${GITHUB_REPO:-arch-hyprland}"
REPO_URL="${REPO_URL:-https://github.com/${GITHUB_USER}/${GITHUB_REPO}.git}"

# Create log directory and setup logging
mkdir -p "$(dirname "$LOG_FILE")"
exec > >(tee -a "$LOG_FILE") 2>&1

error_trap() {
    local exit_code=$?
    local line_num=$1
    echo ""
    echo -e "\e[1;31m[ERROR] Bootstrap failed on line ${line_num} with exit code ${exit_code}.\e[0m" >&2
    echo -e "\e[1;33mPlease review the installation log at ${LOG_FILE}\e[0m" >&2
    exit "$exit_code"
}
trap 'error_trap $LINENO' ERR

echo "======================================================================"
echo "    Arch Linux + Hyprland Installer Bootstrap (Live ISO Mode)        "
echo "======================================================================"
echo ""

# 1. Root Check
if [[ $EUID -ne 0 ]]; then
    echo -e "\e[1;31m[ERROR] This installer must be run as root inside the Arch Live ISO environment.\e[0m" >&2
    exit 1
fi

# 2. UEFI Mode Verification
echo "-> Verifying system boot mode..."
if [[ ! -d /sys/firmware/efi/efivars ]]; then
    echo -e "\e[1;31m[ERROR] System booted in Legacy BIOS mode.\e[0m" >&2
    echo "This installation requires modern UEFI boot mode."
    echo "Please restart, enter firmware setup (UEFI/BIOS), and boot the Arch Live ISO in UEFI mode."
    exit 1
fi
echo -e "\e[1;32m✓ UEFI boot mode confirmed.\e[0m"

# 3. Time Synchronization
echo "-> Synchronizing system clock via NTP..."
timedatectl set-ntp true || true

# 4. Network Connectivity Check
echo "-> Verifying internet connectivity to archlinux.org..."
if ! ping -c 1 -W 5 archlinux.org >/dev/null 2>&1; then
    echo -e "\e[1;31m[ERROR] No internet connection detected.\e[0m" >&2
    echo ""
    echo "Please connect to a network before running the installer:"
    echo "  - For Ethernet: plug in the cable and run 'dhcpcd' if needed."
    echo "  - For Wi-Fi, run 'iwctl':"
    echo "      iwctl"
    echo "      station wlan0 scan"
    echo "      station wlan0 get-networks"
    echo "      station wlan0 connect <Your_WiFi_SSID>"
    echo "      exit"
    echo ""
    exit 1
fi
echo -e "\e[1;32m✓ Internet connectivity verified.\e[0m"

# 5. Enable [multilib] and Parallel Downloads in Live ISO environment
echo "-> Updating Live ISO pacman configuration..."
if grep -q "#\[multilib\]" /etc/pacman.conf; then
    sed -i "/\[multilib\]/,/Include/ s/^#//" /etc/pacman.conf
elif ! grep -q "\[multilib\]" /etc/pacman.conf; then
    cat << 'EOF' >> /etc/pacman.conf
[multilib]
Include = /etc/pacman.d/mirrorlist
EOF
fi
sed -i 's/^#Color/Color/' /etc/pacman.conf || true
sed -i 's/^#ParallelDownloads.*/ParallelDownloads = 10/' /etc/pacman.conf || true
if ! grep -q "^ParallelDownloads" /etc/pacman.conf; then
    sed -i '/\[options\]/a ParallelDownloads = 10' /etc/pacman.conf || true
fi

# 6. Install Prerequisites on Live ISO
echo "-> Installing installer prerequisites (git, dialog, pciutils, reflector)..."
pacman -Sy --needed --noconfirm git dialog pciutils reflector

# 7. Clone Repository cleanly into /tmp/arch-hyprland
echo "-> Fetching installation codebase..."
if [[ -d "$INSTALL_DIR" ]]; then
    rm -rf "$INSTALL_DIR"
fi

# If running from a local repository (for container or offline tests), reuse it
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
if [[ -f "${SCRIPT_DIR}/setup.sh" && -f "${SCRIPT_DIR}/chroot-setup.sh" && "${SCRIPT_DIR}" != "$INSTALL_DIR" ]]; then
    echo "-> Copying local installer files from ${SCRIPT_DIR}..."
    cp -r "${SCRIPT_DIR}" "$INSTALL_DIR"
else
    echo "-> Cloning ${REPO_URL} into ${INSTALL_DIR}..."
    git clone --depth=1 "$REPO_URL" "$INSTALL_DIR"
fi

chmod +x "${INSTALL_DIR}/setup.sh" "${INSTALL_DIR}/chroot-setup.sh" "${INSTALL_DIR}/scripts/windows-vm"

echo "-> Handing over execution to the interactive TUI setup..."
exec bash "${INSTALL_DIR}/setup.sh" </dev/tty
