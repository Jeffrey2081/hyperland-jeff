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

REPO_ROOT = "/home/jeff/arch-hyprland"
WORK_DIR = "/var/tmp/arch-qemu"
DISK_PATH = os.path.join(WORK_DIR, "arch-test.qcow2")
OVMF_CODE = "/usr/share/edk2/x64/OVMF_CODE.4m.fd"
OVMF_VARS = os.path.join(WORK_DIR, "arch-OVMF_VARS.fd")
SDDM_PPM = os.path.join(REPO_ROOT, "tests/sddm-astronaut-preview.ppm")
SDDM_PNG = os.path.join(REPO_ROOT, "tests/sddm-astronaut-preview.png")
DESKTOP_PPM = os.path.join(REPO_ROOT, "tests/desktop-final-preview.ppm")
DESKTOP_PNG = os.path.join(REPO_ROOT, "tests/desktop-final-preview.png")

def start_http_server():
    class QuietHandler(http.server.SimpleHTTPRequestHandler):
        def log_message(self, format, *args):
            pass
    handler = lambda *args, **kwargs: QuietHandler(*args, directory=REPO_ROOT, **kwargs)
    httpd = socketserver.TCPServer(("", 8089), handler)
    t = threading.Thread(target=httpd.serve_forever, daemon=True)
    t.start()
    print("✓ Local HTTP payload server active on port 8089")
    return httpd

def strip_ansi(text):
    return re.sub(r"\x1b(\[[0-9;?]*[a-zA-Z]|\].*?(\x07|\x1b\\)|\([a-zA-Z0-9])", "", text)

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
    print("    Capturing SDDM Astronaut Theme & Final Desktop Previews (1080p)   ")
    print("======================================================================")

    httpd = start_http_server()
    monitor_port = 55575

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

    buffer = ""
    start = time.time()
    logged_in = False
    step = 0

    try:
        while time.time() - start < 200:
            r, _, _ = select.select([master_fd], [], [], 0.5)
            if r:
                chunk = os.read(master_fd, 1024).decode("utf-8", "replace")
                buffer += chunk
                clean = strip_ansi(buffer)

                if not logged_in and "login:" in clean:
                    time.sleep(1)
                    os.write(master_fd, b"root\n")
                    time.sleep(1)
                    os.write(master_fd, b"archlinux\n")
                    logged_in = True
                    buffer = ""

                elif logged_in and step == 0 and "#" in clean:
                    step = 1
                    print("-> Synchronizing all updated configs, wallpaper, avatar, and Oh My Posh...")
                    sync_cmds = (
                        # Install Oh My Posh
                        "command -v oh-my-posh >/dev/null 2>&1 || curl -fsSL https://ohmyposh.dev/install.sh | bash -s -- -d /usr/local/bin\n"
                        # Fetch wallpaper
                        "mkdir -p /home/jeff/.config/hypr /home/jeff/Pictures/Wallpapers/bing\n"
                        "curl -fsSL http://10.0.2.2:8089/assets/wallpaper.png -o /home/jeff/.config/hypr/wallpaper.png\n"
                        "cp /home/jeff/.config/hypr/wallpaper.png /home/jeff/.config/hypr/wallpaper.jpg\n"
                        "cp /home/jeff/.config/hypr/wallpaper.png /home/jeff/Pictures/Wallpapers/bing/default.png\n"
                        "ln -sf /home/jeff/Pictures/Wallpapers/bing/default.png /home/jeff/.config/hypr/current-wallpaper.jpg\n"
                        # Fetch avatar
                        "mkdir -p /usr/share/sddm/faces\n"
                        "curl -fsSL http://10.0.2.2:8089/assets/face.png -o /usr/share/sddm/faces/jeff.face.icon\n"
                        "cp /usr/share/sddm/faces/jeff.face.icon /home/jeff/.face.icon\n"
                        # Fetch configs
                        "mkdir -p /home/jeff/.config/oh-my-posh /home/jeff/.config/fastfetch /home/jeff/.config/waybar /home/jeff/.config/alacritty\n"
                        "curl -fsSL http://10.0.2.2:8089/configs/hypr/hyprland.conf -o /home/jeff/.config/hypr/hyprland.conf\n"
                        "curl -fsSL http://10.0.2.2:8089/configs/hypr/hyprland.lua -o /home/jeff/.config/hypr/hyprland.lua\n"
                        "curl -fsSL http://10.0.2.2:8089/configs/hypr/hyprpaper.conf -o /home/jeff/.config/hypr/hyprpaper.conf\n"
                        "curl -fsSL http://10.0.2.2:8089/configs/hypr/hyprlock.conf -o /home/jeff/.config/hypr/hyprlock.conf\n"
                        "curl -fsSL http://10.0.2.2:8089/configs/alacritty/alacritty.toml -o /home/jeff/.config/alacritty/alacritty.toml\n"
                        "curl -fsSL http://10.0.2.2:8089/configs/oh-my-posh/theme.omp.json -o /home/jeff/.config/oh-my-posh/theme.omp.json\n"
                        "curl -fsSL http://10.0.2.2:8089/configs/fastfetch/config.jsonc -o /home/jeff/.config/fastfetch/config.jsonc\n"
                        "curl -fsSL http://10.0.2.2:8089/configs/waybar/config.jsonc -o /home/jeff/.config/waybar/config.jsonc\n"
                        "curl -fsSL http://10.0.2.2:8089/configs/waybar/style.css -o /home/jeff/.config/waybar/style.css\n"
                        "curl -fsSL http://10.0.2.2:8089/configs/.zshrc -o /home/jeff/.zshrc\n"
                        # Fetch scripts
                        "curl -fsSL http://10.0.2.2:8089/scripts/bing-wallpaper -o /usr/local/bin/bing-wallpaper && chmod +x /usr/local/bin/bing-wallpaper\n"
                        "curl -fsSL http://10.0.2.2:8089/scripts/powermenu -o /usr/local/bin/powermenu && chmod +x /usr/local/bin/powermenu\n"
                        "chown -R jeff:jeff /home/jeff\n"
                        # Setup SDDM theme
                        "mkdir -p /usr/share/sddm/themes\n"
                        "[ -d /usr/share/sddm/themes/sddm-astronaut-theme ] || git clone --depth=1 https://github.com/Keyitdev/sddm-astronaut-theme.git /usr/share/sddm/themes/sddm-astronaut-theme\n"
                        "mkdir -p /usr/share/fonts/sddm-astronaut && cp -r /usr/share/sddm/themes/sddm-astronaut-theme/Fonts/* /usr/share/fonts/sddm-astronaut/ 2>/dev/null || true\n"
                        "fc-cache -f >/dev/null 2>&1 || true\n"
                        "mkdir -p /etc/sddm.conf.d\n"
                        "cat << \"EOF\" > /etc/sddm.conf.d/theme.conf\n[Theme]\nCurrent=sddm-astronaut-theme\n\n[General]\nInputMethod=qtvirtualkeyboard\nEOF\n"
                        "rm -f /etc/sddm.conf.d/autologin.conf\n"
                        "systemctl restart sddm\n"
                        "echo SDDM_ASTRONAUT_LIVE\n"
                    )
                    os.write(master_fd, sync_cmds.encode("utf-8"))
                    buffer = ""

                elif step == 1 and "SDDM_ASTRONAUT_LIVE" in clean:
                    step = 2
                    print("-> Waiting 12 seconds for SDDM Astronaut Theme + Avatar to render...")
                    time.sleep(12)
                    print("-> Capturing Stage 1: SDDM Astronaut Preview...")
                    qemu_screendump(monitor_port, SDDM_PPM)
                    buffer = ""

                    # Now trigger Stage 2: Desktop with autologin and open Alacritty
                    print("-> Triggering Hyprland autologin for user jeff...")
                    autologin_cmds = (
                        "cat << \"EOF\" > /etc/sddm.conf.d/autologin.conf\n[Autologin]\nUser=jeff\nSession=hyprland.desktop\nEOF\n"
                        "systemctl restart sddm\n"
                        "sleep 8\n"
                        "SESSION_ID=$(loginctl list-sessions --no-legend 2>/dev/null | grep jeff | awk '{print $1}' | head -n 1)\n"
                        "VT=$(loginctl show-session \"$SESSION_ID\" -p VTNr --value 2>/dev/null || echo '1')\n"
                        "[ -n \"$VT\" ] && chvt \"$VT\" || chvt 1\n"
                        "sleep 3\n"
                        "WLD=$(ls /run/user/1000/wayland-* 2>/dev/null | grep -o 'wayland-[0-9]' | head -n 1 || echo 'wayland-0')\n"
                        "echo \"[DEBUG] Session: $SESSION_ID, VT: $VT, Wayland: $WLD\"\n"
                        "su - jeff -c \"XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=$WLD swaybg -i /home/jeff/.config/hypr/wallpaper.png -m fill &\"\n"
                        "sleep 1\n"
                        "su - jeff -c \"XDG_RUNTIME_DIR=/run/user/1000 WAYLAND_DISPLAY=$WLD alacritty -e zsh &\"\n"
                        "sleep 8\n"
                        "echo DESKTOP_STAGE_LIVE\n"
                    )
                    os.write(master_fd, autologin_cmds.encode("utf-8"))

                elif step == 2 and "DESKTOP_STAGE_LIVE" in clean:
                    step = 3
                    print("-> Capturing Stage 2: Final Hyprland Desktop Preview...")
                    time.sleep(2)
                    qemu_screendump(monitor_port, DESKTOP_PPM)
                    print("-> Previews captured! Powering off VM...")
                    os.write(master_fd, b"poweroff\n")
                    break

        proc.wait(timeout=30)
    finally:
        os.close(master_fd)
        if proc.poll() is None:
            proc.kill()
        httpd.shutdown()

    convert_ppm(SDDM_PPM, SDDM_PNG)
    convert_ppm(DESKTOP_PPM, DESKTOP_PNG)
    print("Done!")

if __name__ == "__main__":
    main()
