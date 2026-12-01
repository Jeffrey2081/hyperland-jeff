#!/usr/bin/env python3
import http.server
import os
import pty
import re
import select
import socket
import socketserver
import subprocess
import threading
import time
from PIL import Image

REPO_ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
WORK_DIR = os.environ.get("ARCH_QEMU_DIR", "/var/tmp/arch-qemu")
DISK_PATH = os.path.join(WORK_DIR, "arch-test.qcow2")
OVMF_CODE = "/usr/share/edk2/x64/OVMF_CODE.4m.fd"
OVMF_VARS = os.path.join(WORK_DIR, "arch-OVMF_VARS.fd")
SDDM_PPM = os.path.join(REPO_ROOT, "tests/sddm-astronaut-preview.ppm")
SDDM_PNG = os.path.join(REPO_ROOT, "tests/sddm-astronaut-preview.png")
DESKTOP_PPM = os.path.join(REPO_ROOT, "tests/desktop-qemu.ppm")
DESKTOP_PNG = os.path.join(REPO_ROOT, "tests/desktop-final-preview.png")
SERIAL_LOG = "/tmp/qemu_serial_stage2.log"

def strip_ansi(text):
    return re.sub(r"\x1b(\[[0-9;?]*[a-zA-Z]|\].*?(\x07|\x1b\\)|\([a-zA-Z0-9])", "", text)

def start_http_server():
    class QuietHandler(http.server.SimpleHTTPRequestHandler):
        def log_message(self, format, *args):
            pass
    class ReusableTCPServer(socketserver.TCPServer):
        allow_reuse_address = True
    handler = lambda *args, **kwargs: QuietHandler(*args, directory=REPO_ROOT, **kwargs)
    httpd = ReusableTCPServer(("", 8089), handler)
    t = threading.Thread(target=httpd.serve_forever, daemon=True)
    t.start()
    print("✓ Local HTTP payload server active on port 8089")
    return httpd

received_desktop = False

def start_image_receiver():
    global received_desktop
    s = socket.socket(socket.AF_INET, socket.SOCK_STREAM)
    s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
    s.bind(("0.0.0.0", 8090))
    s.listen(1)
    print("✓ Image receiver listening on port 8090")
    
    while not received_desktop:
        try:
            s.settimeout(2.0)
            conn, addr = s.accept()
        except socket.timeout:
            continue
        
        data = bytearray()
        while True:
            chunk = conn.recv(65536)
            if not chunk:
                break
            data.extend(chunk)
        conn.close()
        
        if len(data) > 10000:
            with open(DESKTOP_PNG, "wb") as f:
                f.write(data)
            try:
                im = Image.open(DESKTOP_PNG)
                colors = len(set(im.getdata()))
                print(f"✓ Verified received desktop image: {im.size}, {colors} unique colors, {len(data)//1024} KB")
                received_desktop = True
                break
            except Exception as e:
                print(f"Warning: Corrupt image received ({len(data)} bytes): {e}")
        else:
            print(f"Warning: Received small data packet ({len(data)} bytes), waiting for valid image stream...")
    s.close()

def qemu_screendump(port, outfile):
    s = socket.socket()
    s.connect(("127.0.0.1", port))
    time.sleep(1)
    s.recv(1024)
    s.sendall(f"screendump {outfile}\n".encode("utf-8"))
    time.sleep(2)
    s.close()

def convert_ppm(ppm_path, png_path):
    if os.path.exists(ppm_path):
        subprocess.run(["ffmpeg", "-y", "-i", ppm_path, png_path], check=True, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
        os.remove(ppm_path)
        im = Image.open(png_path)
        colors = len(set(im.getdata()))
        print(f"✓ Verified {png_path}: {im.size}, {colors} unique colors, {os.path.getsize(png_path)//1024} KB")
        return im
    return None

def main():
    print("======================================================================")
    print("  Capturing SDDM Astronaut Theme & Apple Polish Desktop (1080p)       ")
    print("======================================================================")

    httpd = start_http_server()
    t_rx = threading.Thread(target=start_image_receiver, daemon=True)
    t_rx.start()

    monitor_port = 55578

    boot_cmd = [
        "qemu-system-x86_64",
        "-enable-kvm", "-cpu", "host", "-m", "4096", "-smp", "4",
        "-drive", f"if=pflash,format=raw,readonly=on,file={OVMF_CODE}",
        "-drive", f"if=pflash,format=raw,file={OVMF_VARS}",
        "-drive", f"file={DISK_PATH},if=virtio,format=qcow2",
        "-device", "virtio-vga,xres=1920,yres=1080",
        "-monitor", f"telnet:127.0.0.1:{monitor_port},server,nowait",
        "-netdev", "user,id=net0",
        "-device", "virtio-net-pci,netdev=net0",
        "-serial", "stdio", "-display", "none"
    ]

    master_fd, slave_fd = pty.openpty()
    proc = subprocess.Popen(boot_cmd, stdin=slave_fd, stdout=slave_fd, stderr=slave_fd, close_fds=True)
    os.close(slave_fd)

    log_f = open(SERIAL_LOG, "w")
    buffer = ""
    start = time.time()
    logged_in = False
    step = 0

    try:
        while time.time() - start < 420:
            r, _, _ = select.select([master_fd], [], [], 0.3)
            if r:
                chunk = os.read(master_fd, 2048).decode("utf-8", "replace")
                log_f.write(chunk)
                log_f.flush()
                buffer += chunk
                clean = strip_ansi(buffer)

                if not logged_in and "login:" in clean:
                    time.sleep(1)
                    os.write(master_fd, b"root\n")
                    time.sleep(1)
                    os.write(master_fd, b"archlinux\n")
                    logged_in = True
                    buffer = ""

                elif logged_in and step == 0 and ("#" in clean or "~#" in clean or "arch-workstation" in clean):
                    step = 1
                    print("-> Executing guest Stage 1 script (SDDM Astronaut theme)...")
                    os.write(master_fd, b"curl -fsSL http://10.0.2.2:8089/tests/guest_setup.sh | bash\n")
                    buffer = ""

                elif step == 1 and "+++SDDM_READY+++" in clean:
                    step = 2
                    print("-> Capturing Stage 1: SDDM Astronaut Preview via QEMU screendump...")
                    time.sleep(2)
                    qemu_screendump(monitor_port, SDDM_PPM)
                    buffer = ""

                    # Now trigger Stage 2: Desktop with autologin, swayosd, and open Alacritty
                    print("-> Executing guest Stage 2 script (Hyprland autologin & desktop)...")
                    os.write(master_fd, b"curl -fsSL http://10.0.2.2:8089/tests/guest_autologin.sh | bash\n")

                elif step == 2 and "+++DESKTOP_READY+++" in clean:
                    step = 3
                    print("-> Stage 2 complete! Capturing QEMU screendump backup for desktop...")
                    time.sleep(2)
                    qemu_screendump(monitor_port, DESKTOP_PPM)
                    time.sleep(1)
                    print("-> Executing Stage 3: Autonomous in-OS QA & runtime audit...")
                    os.write(master_fd, b"curl -fsSL http://10.0.2.2:8089/tests/in_os_audit.sh | bash\n")
                    buffer = ""

                elif step == 3 and ("+++QA_AUDIT_ALL_PASSED+++" in clean or "---QA_AUDIT_FAILURES_DETECTED" in clean):
                    step = 4
                    if "+++QA_AUDIT_ALL_PASSED+++" in clean:
                        print("✓ Autonomous in-OS QA Audit: ALL CHECKS PASSED!")
                    else:
                        print("⚠ Autonomous in-OS QA Audit: FAILURES DETECTED!")
                    time.sleep(2)
                    print("-> Powering off VM...")
                    os.write(master_fd, b"poweroff\n")
                    break

        try:
            proc.wait(timeout=15)
        except Exception:
            proc.kill()
    finally:
        log_f.close()
        os.close(master_fd)
        if proc.poll() is None:
            proc.kill()
        httpd.shutdown()

    convert_ppm(SDDM_PPM, SDDM_PNG)
    if not os.path.exists(DESKTOP_PNG) or os.path.getsize(DESKTOP_PNG) < 10000:
        print("Converting QEMU screendump backup for desktop preview...")
        convert_ppm(DESKTOP_PPM, DESKTOP_PNG)
    elif os.path.exists(DESKTOP_PPM):
        os.remove(DESKTOP_PPM)
    print("Done!")

if __name__ == "__main__":
    main()
