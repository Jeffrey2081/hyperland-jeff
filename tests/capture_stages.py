#!/usr/bin/env python3
"""
Automated Capture of VM Lifecycle Stages at Full 1920x1080 Resolution:
  Stage 1: SDDM Login Screen
  Stage 2: Full Hyprland Desktop (OneDark + Waybar + Wallpaper)
"""

import os
import pty
import re
import select
import socket
import subprocess
import time
from PIL import Image

REPO_ROOT = "/home/jeff/arch-hyprland"
WORK_DIR = "/var/tmp/arch-qemu"
DISK_PATH = os.path.join(WORK_DIR, "arch-test.qcow2")
OVMF_CODE = "/usr/share/edk2/x64/OVMF_CODE.4m.fd"
OVMF_VARS = os.path.join(WORK_DIR, "arch-OVMF_VARS.fd")
STAGE1_PPM = os.path.join(REPO_ROOT, "tests/stage1-login-screen.ppm")
STAGE1_PNG = os.path.join(REPO_ROOT, "tests/stage1-login-screen.png")
STAGE2_PPM = os.path.join(REPO_ROOT, "tests/stage2-desktop.ppm")
STAGE2_PNG = os.path.join(REPO_ROOT, "tests/stage2-desktop.png")

def strip_ansi(text):
    return re.sub(r"\x1b(\[[0-9;?]*[a-zA-Z]|\].*?(\x07|\x1b\\)|\([a-zA-Z0-9])", "", text)

def qemu_screendump(port, outfile):
    s = socket.socket()
    s.connect(("127.0.0.1", port))
    time.sleep(1)
    s.recv(1024)
    cmd = f"screendump {outfile}\n"
    s.sendall(cmd.encode("utf-8"))
    time.sleep(2)
    s.close()
    print(f"✓ Screendump saved to {outfile}")

def convert_ppm_to_png(ppm_path, png_path):
    subprocess.run(["ffmpeg", "-y", "-i", ppm_path, png_path], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
    if os.path.exists(ppm_path):
        os.remove(ppm_path)
    im = Image.open(png_path)
    print(f"✓ Generated {png_path} ({im.width}x{im.height}, {os.path.getsize(png_path) // 1024} KB)")
    return im

def main():
    print("======================================================================")
    print("    Capturing Full 1080p VM Stages: SDDM Login Screen & Desktop     ")
    print("======================================================================")

    monitor_port = 55560
    boot_cmd = [
        "qemu-system-x86_64",
        "-enable-kvm",
        "-cpu", "host",
        "-m", "4096",
        "-smp", "4",
        "-drive", f"if=pflash,format=raw,readonly=on,file={OVMF_CODE}",
        "-drive", f"if=pflash,format=raw,file={OVMF_VARS}",
        "-drive", f"file={DISK_PATH},if=virtio,format=qcow2",
        "-device", "virtio-vga,xres=1920,yres=1080",
        "-monitor", f"telnet:127.0.0.1:{monitor_port},server,nowait",
        "-netdev", "user,id=net0,hostfwd=tcp::2222-:22",
        "-device", "virtio-net-pci,netdev=net0",
        "-serial", "stdio",
        "-display", "none"
    ]

    master_fd, slave_fd = pty.openpty()
    proc = subprocess.Popen(boot_cmd, stdin=slave_fd, stdout=slave_fd, stderr=slave_fd, close_fds=True)
    os.close(slave_fd)

    buffer = ""
    start_time = time.time()
    logged_in = False
    stage1_captured = False
    stage2_captured = False

    try:
        while time.time() - start_time < 180:
            r, _, _ = select.select([master_fd], [], [], 0.5)
            if r:
                chunk = os.read(master_fd, 1024).decode("utf-8", "replace")
                buffer += chunk
                clean = strip_ansi(buffer)

                # 1. Log in as root on serial console
                if not logged_in and "login:" in clean:
                    print("-> Serial console login prompt reached.")
                    time.sleep(1)
                    os.write(master_fd, b"root\n")
                    time.sleep(1)
                    os.write(master_fd, b"archlinux\n")
                    logged_in = True
                    buffer = ""

                # 2. Stage 1: Disable autologin to capture SDDM Login Screen
                elif logged_in and not stage1_captured and "#" in clean:
                    print("\n-> STEP 1: Configuring SDDM Login Screen...")
                    disable_autologin_cmd = (
                        "rm -f /etc/sddm.conf.d/autologin.conf && "
                        "systemctl restart sddm && "
                        "echo SDDM_RESTARTED_FOR_STAGE1\n"
                    )
                    os.write(master_fd, disable_autologin_cmd.encode("utf-8"))
                    buffer = ""

                elif logged_in and not stage1_captured and "SDDM_RESTARTED_FOR_STAGE1" in clean:
                    print("-> Waiting 12 seconds for SDDM login screen to render at 1920x1080...")
                    time.sleep(12)
                    print("-> Capturing Stage 1: SDDM Login Screen...")
                    qemu_screendump(monitor_port, STAGE1_PPM)
                    stage1_captured = True
                    buffer = ""

                    # 3. Stage 2: Enable autologin to boot straight into Hyprland desktop
                    print("\n-> STEP 2: Enabling autologin for user 'jeff' into Hyprland...")
                    enable_autologin_cmd = (
                        "mkdir -p /etc/sddm.conf.d && "
                        "cat << \"EOF\" > /etc/sddm.conf.d/autologin.conf\n"
                        "[Autologin]\nUser=jeff\nSession=hyprland.desktop\nEOF\n"
                        "systemctl restart sddm && "
                        "echo SDDM_RESTARTED_FOR_STAGE2\n"
                    )
                    os.write(master_fd, enable_autologin_cmd.encode("utf-8"))

                elif stage1_captured and not stage2_captured and "SDDM_RESTARTED_FOR_STAGE2" in clean:
                    print("-> Waiting 10 seconds for Hyprland session startup...")
                    time.sleep(10)
                    print("-> Switching to active VT 1 for Hyprland DRM display...")
                    os.write(master_fd, b"chvt 1\n")
                    time.sleep(4)
                    print("-> Capturing Stage 2: Full Hyprland Desktop...")
                    qemu_screendump(monitor_port, STAGE2_PPM)
                    stage2_captured = True
                    print("-> Powering off test VM...")
                    os.write(master_fd, b"poweroff\n")
                    break

        proc.wait(timeout=30)
    finally:
        os.close(master_fd)
        if proc.poll() is None:
            proc.kill()

    # Convert captures to PNG
    print("\n-> Converting and verifying screenshot captures:")
    im1 = convert_ppm_to_png(STAGE1_PPM, STAGE1_PNG)
    im2 = convert_ppm_to_png(STAGE2_PPM, STAGE2_PNG)

    print("\n======================================================================")
    print("    Both VM Screenshots Captured and Verified Successfully!          ")
    print("======================================================================")
    print(f"Stage 1 (Login Screen): {STAGE1_PNG} ({im1.width}x{im1.height})")
    print(f"Stage 2 (Desktop):      {STAGE2_PNG} ({im2.width}x{im2.height})")

if __name__ == "__main__":
    main()
