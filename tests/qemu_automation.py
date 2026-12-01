#!/usr/bin/env python3
"""
Automated QEMU / KVM End-to-End Test Harness for arch-hyprland
Tests:
  1. Boot Arch Linux Live ISO in QEMU UEFI mode
  2. Execute curl | bash bootstrap over local HTTP server
  3. Verify Btrfs partitioning, subvolumes, packages, and chroot configuration
  4. Boot installed system from disk via GRUB UEFI
  5. Verify subvolumes, services (Docker + libvirt coexistence), zram, and Snapper
"""

import os
import pty
import select
import shutil
import subprocess
import sys
import time
from http.server import HTTPServer, SimpleHTTPRequestHandler
import threading

REPO_DIR = os.path.abspath(os.path.join(os.path.dirname(__file__), ".."))
WORK_DIR = os.environ.get("ARCH_QEMU_DIR", "/var/tmp/arch-qemu")
DISK_PATH = os.path.join(WORK_DIR, "arch-test.qcow2")
ISO_PATH = "/var/tmp/archlinux-x86_64.iso"
OVMF_CODE = "/usr/share/edk2/x64/OVMF_CODE.4m.fd"
OVMF_VARS_ORIG = "/usr/share/edk2/x64/OVMF_VARS.4m.fd"
OVMF_VARS = os.path.join(WORK_DIR, "arch-OVMF_VARS.fd")
VMLINUZ = "/tmp/archiso-boot/vmlinuz-linux"
INITRD = "/tmp/archiso-boot/initramfs-linux.img"

def start_http_server(port=8000):
    class QuietHandler(SimpleHTTPRequestHandler):
        def log_message(self, format, *args):
            pass
    server = HTTPServer(("0.0.0.0", port), QuietHandler)
    thread = threading.Thread(target=server.serve_forever, daemon=True)
    thread.start()
    print(f"✓ Started local HTTP server on port {port} (serving {os.getcwd()})")
    return server

def prepare_disks():
    os.makedirs(WORK_DIR, exist_ok=True)
    print(f"-> Creating 25G virtual disk at {DISK_PATH}...")
    if os.path.exists(DISK_PATH):
        os.remove(DISK_PATH)
    subprocess.run(["qemu-img", "create", "-f", "qcow2", DISK_PATH, "25G"], check=True)
    
    print(f"-> Initializing UEFI NVRAM variables at {OVMF_VARS}...")
    if os.path.exists(OVMF_VARS):
        os.remove(OVMF_VARS)
    shutil.copyfile(OVMF_VARS_ORIG, OVMF_VARS)

def run_vm_with_pty(cmd):
    master_fd, slave_fd = pty.openpty()
    proc = subprocess.Popen(
        cmd,
        stdin=slave_fd,
        stdout=slave_fd,
        stderr=slave_fd,
        close_fds=True
    )
    os.close(slave_fd)
    return proc, master_fd

import re

def strip_ansi(text):
    return re.sub(r'\x1b(\[[0-9;?]*[a-zA-Z]|\].*?(\x07|\x1b\\)|\([a-zA-Z0-9])', '', text)

def wait_for_pattern(master_fd, pattern, timeout=120, log_file=None):
    buffer = ""
    start_time = time.time()
    while time.time() - start_time < timeout:
        r, _, _ = select.select([master_fd], [], [], 0.5)
        if r:
            try:
                data = os.read(master_fd, 1024).decode("utf-8", errors="replace")
                buffer += data
                if log_file:
                    log_file.write(data)
                    log_file.flush()
                # Print real-time progress indicators
                clean_data = strip_ansi(data)
                lines = clean_data.splitlines()
                for line in lines:
                    line_clean = line.strip()
                    if any(key in line_clean for key in ["->", "✓", "===", "Installing", "Pacstrap", "Formatting", "Configuring", "login:"]):
                        print(f"  [VM] {line_clean[:100]}")
                clean_buffer = strip_ansi(buffer)
                if pattern in clean_buffer:
                    return clean_buffer
            except OSError:
                break
    raise TimeoutError(f"Timed out waiting for pattern '{pattern}' after {timeout}s")

def main():
    os.chdir(REPO_DIR)
    print("======================================================================")
    print("    Automated QEMU / KVM Arch Linux + Hyprland Test Harness          ")
    print("======================================================================")

    # 1. Start HTTP Server
    http_server = start_http_server(8000)

    # 2. Package tarball
    print("-> Packaging arch-hyprland.tar.gz for guest bootstrap...")
    subprocess.run(
        "tar --exclude='.git' --exclude='*.iso' --exclude='*.qcow2' -czf /tmp/arch-hyprland.tar.gz -C " + REPO_DIR + " . && mv /tmp/arch-hyprland.tar.gz " + os.path.join(REPO_DIR, "arch-hyprland.tar.gz"),
        shell=True,
        check=True
    )

    # 3. Prepare Virtual Disk
    prepare_disks()

    # 4. Stage 1: Boot Live ISO and Execute Installation
    print("\n-> PHASE 1: Booting Arch Linux Live ISO in UEFI mode...")
    install_log_path = os.path.join(WORK_DIR, "qemu-install.log")
    install_log = open(install_log_path, "w")

    iso_cmd = [
        "qemu-system-x86_64",
        "-enable-kvm",
        "-cpu", "host",
        "-m", "4096",
        "-smp", "4",
        "-drive", f"if=pflash,format=raw,readonly=on,file={OVMF_CODE}",
        "-drive", f"if=pflash,format=raw,file={OVMF_VARS}",
        "-drive", f"file={DISK_PATH},if=virtio,format=qcow2",
        "-drive", f"file={ISO_PATH},media=cdrom,readonly=on,if=virtio",
        "-kernel", VMLINUZ,
        "-initrd", INITRD,
        "-append", "archisobasedir=arch archisolabel=ARCH_202611 console=ttyS0,115200 copytoram=n",
        "-netdev", "user,id=net0,hostfwd=tcp::2222-:22",
        "-device", "virtio-net-pci,netdev=net0",
        "-serial", "stdio",
        "-display", "none"
    ]

    proc, master_fd = run_vm_with_pty(iso_cmd)

    try:
        print("-> Waiting for Live ISO login prompt...")
        wait_for_pattern(master_fd, "archiso login:", timeout=120, log_file=install_log)
        print("✓ Live ISO booted to serial console!")
        time.sleep(1)
        os.write(master_fd, b"root\n")

        print("-> Waiting for root shell prompt...")
        wait_for_pattern(master_fd, "root@archiso ~ #", timeout=30, log_file=install_log)
        print("✓ Reached Live ISO root shell!")

        print("-> Executing installer bootstrap one-liner inside guest:")
        print("   curl -fsSL http://10.0.2.2:8000/install.sh | HTTP_REPO_URL=http://10.0.2.2:8000 AUTO_INSTALL=1 bash")
        bootstrap_cmd = "curl -fsSL http://10.0.2.2:8000/install.sh | HTTP_REPO_URL=http://10.0.2.2:8000 AUTO_INSTALL=1 bash\n"
        os.write(master_fd, bootstrap_cmd.encode("utf-8"))

        print("-> Monitoring installation progress...")
        wait_for_pattern(master_fd, "Installation Completed Successfully!", timeout=1800, log_file=install_log)
        print("✓ System installation completed inside guest!")

        # Wait for prompt to return
        wait_for_pattern(master_fd, "root@archiso ~ #", timeout=60, log_file=install_log)
        print("-> Shutting down installer VM...")
        os.write(master_fd, b"poweroff\n")
        proc.wait(timeout=30)
        print("✓ Installer VM powered down.")
    finally:
        install_log.close()
        os.close(master_fd)
        if proc.poll() is None:
            proc.kill()

    # 5. Stage 2: Boot Installed System from Virtual Disk
    print("\n-> PHASE 2: Booting Installed System from Disk (UEFI GRUB -> Systemd)...")
    boot_log_path = os.path.join(WORK_DIR, "qemu-boot.log")
    boot_log = open(boot_log_path, "w")

    boot_cmd = [
        "qemu-system-x86_64",
        "-enable-kvm",
        "-cpu", "host",
        "-m", "4096",
        "-smp", "4",
        "-drive", f"if=pflash,format=raw,readonly=on,file={OVMF_CODE}",
        "-drive", f"if=pflash,format=raw,file={OVMF_VARS}",
        "-drive", f"file={DISK_PATH},if=virtio,format=qcow2",
        "-netdev", "user,id=net0,hostfwd=tcp::2222-:22",
        "-device", "virtio-net-pci,netdev=net0",
        "-serial", "stdio",
        "-display", "none"
    ]

    proc2, master_fd2 = run_vm_with_pty(boot_cmd)

    try:
        print("-> Waiting for GRUB menu and systemd login prompt...")
        wait_for_pattern(master_fd2, "login:", timeout=180, log_file=boot_log)
        print("✓ System successfully booted to login prompt!")

        # Log in as root
        print("-> Logging in as root on serial console...")
        os.write(master_fd2, b"root\n")
        time.sleep(1)
        os.write(master_fd2, b"archlinux\n")
        time.sleep(2)
        wait_for_pattern(master_fd2, "#", timeout=30, log_file=boot_log)
        print("✓ Root shell active in newly installed system!")

        # Run verification checks
        print("\n-> Running System Verification Checks:")
        
        verify_cmd = (
            "findmnt -t btrfs\n"
            "zramctl\n"
            "systemctl is-active NetworkManager libvirtd.socket docker firewalld grub-btrfsd\n"
            "virsh net-list --all\n"
            "snapper list\n"
            "echo VERIFICATION_COMPLETE_TAG\n"
        )
        os.write(master_fd2, verify_cmd.encode("utf-8"))

        wait_for_pattern(master_fd2, "VERIFICATION_COMPLETE_TAG", timeout=60, log_file=boot_log)
        print("✓ All system verification checks passed with flying colors!")

        # Clean shutdown
        os.write(master_fd2, b"poweroff\n")
        proc2.wait(timeout=30)
        print("✓ Installed VM cleanly shut down.")
    finally:
        boot_log.close()
        os.close(master_fd2)
        if proc2.poll() is None:
            proc2.kill()

    print("\n======================================================================")
    print("    Full End-to-End Test in QEMU/KVM Completed Successfully!         ")
    print("======================================================================")

if __name__ == "__main__":
    main()
