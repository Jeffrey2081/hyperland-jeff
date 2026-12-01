#!/usr/bin/env bash
set -euo pipefail

VM_DIR="${ARCH_QEMU_DIR:-/var/tmp/arch-qemu}"
DISK_IMAGE="${VM_DIR}/arch-test.qcow2"
OVMF_CODE="/usr/share/edk2/x64/OVMF_CODE.4m.fd"
OVMF_VARS="${VM_DIR}/arch-OVMF_VARS.fd"

if [[ ! -f "$DISK_IMAGE" ]]; then
    echo "Error: Virtual disk $DISK_IMAGE not found." >&2
    exit 1
fi

export WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-1}"
export DISPLAY="${DISPLAY:-:0}"
export XDG_RUNTIME_DIR="${XDG_RUNTIME_DIR:-/run/user/1000}"

echo "======================================================================"
echo "  Launching Arch Linux + Hyprland VM (Live Interactive Mode)          "
echo "======================================================================"
echo "  Display:    GTK with hardware OpenGL acceleration (Wayland/X11)"
echo "  Audio:      PipeWire"
echo "  Input:      VirtIO smooth tablet pointer"
echo "  Resolution: 1920x1080"
echo "  SSH:        ssh jeff@localhost -p 2222 (password: archlinux)"
echo "======================================================================"

exec qemu-system-x86_64 \
    -enable-kvm -cpu host \
    -m 4096 \
    -smp 4 \
    -drive if=pflash,format=raw,readonly=on,file="$OVMF_CODE" \
    -drive if=pflash,format=raw,file="$OVMF_VARS" \
    -drive file="$DISK_IMAGE",if=virtio,format=qcow2 \
    -device virtio-vga-gl,xres=1920,yres=1080 \
    -display gtk,gl=on,zoom-to-fit=on \
    -device virtio-tablet-pci \
    -audiodev pipewire,id=snd0 \
    -device intel-hda \
    -device hda-duplex,audiodev=snd0 \
    -netdev user,id=net0,hostfwd=tcp::2222-:22 \
    -device virtio-net-pci,netdev=net0
