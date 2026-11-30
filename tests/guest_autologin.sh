#!/bin/bash
set -e

echo "=== GUEST SETUP STAGE 2: HYPRLAND AUTOLOGIN & DESKTOP POLISH ==="

# 1. Enable autologin for user jeff into Hyprland
mkdir -p /etc/sddm.conf.d
cat << "EOF" > /etc/sddm.conf.d/autologin.conf
[Autologin]
User=jeff
Session=hyprland
EOF

systemctl reset-failed sddm.service
systemctl restart sddm

# 2. Wait for Hyprland compositor socket
echo "Waiting for Hyprland socket in /run/user/1000..."
WLD=""
for i in $(seq 1 45); do
    CANDIDATE=$(ls /run/user/1000/wayland-* 2>/dev/null | grep -o 'wayland-[0-9]' | head -n 1)
    if [ -n "$CANDIDATE" ]; then
        if su - jeff -c "WAYLAND_DISPLAY=$CANDIDATE XDG_RUNTIME_DIR=/run/user/1000 hyprctl monitors >/dev/null 2>&1"; then
            WLD="$CANDIDATE"
            echo "✓ Found active Hyprland compositor: $WLD"
            break
        fi
    fi
    sleep 1
done

if [ -z "$WLD" ]; then
    WLD=$(ls /run/user/1000/wayland-* 2>/dev/null | grep -o 'wayland-[0-9]' | head -n 1 || echo "wayland-1")
    echo "Warning: Timeout waiting for monitor check, using $WLD"
fi

# 3. Ensure background, waybar, and swayosd are up
su - jeff -c "WAYLAND_DISPLAY=$WLD XDG_RUNTIME_DIR=/run/user/1000 swaybg -i /home/jeff/.config/hypr/wallpaper.png -m fill &"
sleep 2
su - jeff -c "WAYLAND_DISPLAY=$WLD XDG_RUNTIME_DIR=/run/user/1000 /home/jeff/.config/waybar/scripts/launch.sh &"
sleep 3
echo "=== /tmp/waybar.log content: ==="
cat /tmp/waybar.log 2>/dev/null || true
echo "=== Active processes: ==="
ps aux | grep -E "waybar|hyprland|swaybg" | grep -v grep || true
su - jeff -c "WAYLAND_DISPLAY=$WLD XDG_RUNTIME_DIR=/run/user/1000 swayosd-server &"
sleep 2

# 4. Open frosted Alacritty terminal
su - jeff -c "WAYLAND_DISPLAY=$WLD XDG_RUNTIME_DIR=/run/user/1000 alacritty -e zsh &"
sleep 6

# 5. Trigger swayosd volume pill
su - jeff -c "WAYLAND_DISPLAY=$WLD XDG_RUNTIME_DIR=/run/user/1000 swayosd-client --output-volume raise || true"
sleep 2

# 6. Capture screenshot with grim
rm -f /tmp/desktop.png
su - jeff -c "WAYLAND_DISPLAY=$WLD XDG_RUNTIME_DIR=/run/user/1000 grim /tmp/desktop.png"
ls -lh /tmp/desktop.png || true

# 7. Stream image to host
if [ -s /tmp/desktop.png ]; then
    cat /tmp/desktop.png > /dev/tcp/10.0.2.2/8090 || true
    echo "✓ Desktop screenshot streamed to host"
fi

echo "+++DESKTOP_READY+++"
