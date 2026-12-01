#!/usr/bin/env bash
# QEMU / KVM Virtual Machine Test Harness for arch-hyprland
# Tests full live ISO boot, Btrfs subvolumes, GRUB UEFI, and network coexistence

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/.." && pwd)"

if [[ "${1:-}" == "--auto" || "${AUTO_TEST:-0}" == "1" ]]; then
    echo "Starting automated end-to-end QEMU test..."
    exec python3 "${SCRIPT_DIR}/qemu_automation.py"
fi

VM_DIR="${ARCH_QEMU_DIR:-/var/tmp/arch-qemu}"
DISK_IMAGE="${VM_DIR}/arch-test.qcow2"
DISK_SIZE="25G"
RAM_SIZE="4096"
SMP_CORES="4"
ISO_PATH="/var/tmp/archlinux-x86_64.iso"
ISO_URL="https://geo.mirror.pkgbuild.com/iso/latest/archlinux-x86_64.iso"

print_header() {
    echo "======================================================================"
    echo "    $1"
    echo "======================================================================"
}

mkdir -p "$VM_DIR"

print_header "Arch Linux + Hyprland QEMU / KVM Test Harness"

# 1. Check for QEMU and KVM
if ! command -v qemu-system-x86_64 >/dev/null 2>&1; then
    echo "Error: qemu-system-x86_64 is not installed. Install via: pacman -S qemu-desktop" >&2
    exit 1
fi

KVM_FLAG=""
if [[ -e /dev/kvm && -r /dev/kvm && -w /dev/kvm ]]; then
    echo "✓ KVM hardware acceleration available."
    KVM_FLAG="-enable-kvm -cpu host"
else
    echo "⚠ Warning: /dev/kvm not writable or absent. Running with TCG emulation (slower)."
    KVM_FLAG="-cpu max"
fi

# 2. Locate UEFI OVMF Firmware
OVMF_CODE=""
OVMF_VARS_ORIG=""
OVMF_CANDIDATES=(
    "/usr/share/edk2/x64/OVMF_CODE.4m.fd"
    "/usr/share/edk2-ovmf/x64/OVMF_CODE.fd"
    "/usr/share/ovmf/x64/OVMF_CODE.fd"
    "/usr/share/OVMF/OVMF_CODE.fd"
)

for cand in "${OVMF_CANDIDATES[@]}"; do
    if [[ -f "$cand" ]]; then
        OVMF_CODE="$cand"
        break
    fi
done

if [[ -z "$OVMF_CODE" ]]; then
    echo "Error: OVMF UEFI firmware not found. Install via: pacman -S edk2-ovmf" >&2
    exit 1
fi

OVMF_VARS_CANDIDATES=(
    "/usr/share/edk2/x64/OVMF_VARS.4m.fd"
    "/usr/share/edk2-ovmf/x64/OVMF_VARS.fd"
    "/usr/share/ovmf/x64/OVMF_VARS.fd"
)
for cand in "${OVMF_VARS_CANDIDATES[@]}"; do
    if [[ -f "$cand" ]]; then
        OVMF_VARS_ORIG="$cand"
        break
    fi
done

OVMF_VARS="${VM_DIR}/arch-OVMF_VARS.fd"
if [[ -f "$OVMF_VARS_ORIG" ]]; then
    cp -f "$OVMF_VARS_ORIG" "$OVMF_VARS"
fi

echo "✓ Using UEFI firmware: $OVMF_CODE"

# 3. Create or Reset Virtual Disk
if [[ ! -f "$DISK_IMAGE" || "${1:-}" == "--reset" ]]; then
    echo "-> Creating virtual test disk (${DISK_SIZE}) at ${DISK_IMAGE}..."
    qemu-img create -f qcow2 "$DISK_IMAGE" "$DISK_SIZE"
else
    echo "-> Using existing virtual disk: $DISK_IMAGE"
fi

# 4. Check or Download Arch ISO
if [[ ! -f "$ISO_PATH" ]]; then
    echo "-> Arch Linux Live ISO not found at ${ISO_PATH}."
    echo "   Downloading latest official ISO from Arch Linux mirrors..."
    curl -L -o "$ISO_PATH" "$ISO_URL"
fi

echo ""
echo "Starting QEMU VM with Live ISO and Test Disk..."
echo "  RAM:       ${RAM_SIZE}MB"
echo "  CPUs:      ${SMP_CORES}"
echo "  Disk:      ${DISK_IMAGE} (${DISK_SIZE})"
echo "  Firmware:  UEFI (${OVMF_CODE})"
echo "  SSH Port:  Forwarded to localhost:2222"
echo ""
echo "Inside the live ISO shell, test the installer with:"
echo "  curl -fsSL https://raw.githubusercontent.com/Jeffrey2081/arch-hyprland/main/install.sh | bash"
echo ""

# Launch QEMU
# shellcheck disable=SC2086
exec qemu-system-x86_64 \
    $KVM_FLAG \
    -m "$RAM_SIZE" \
    -smp "$SMP_CORES" \
    -drive if=pflash,format=raw,readonly=on,file="$OVMF_CODE" \
    -drive if=pflash,format=raw,file="$OVMF_VARS" \
    -drive file="$DISK_IMAGE",if=virtio,format=qcow2 \
    -cdrom "$ISO_PATH" \
    -boot order=d,menu=on \
    -netdev user,id=net0,hostfwd=tcp::2222-:22 \
    -device virtio-net-pci,netdev=net0 \
    -vga virtio \
    -display default
