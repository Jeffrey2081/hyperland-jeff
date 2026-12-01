#!/bin/bash
set -e

VM_USER="${VM_USER:-jeff}"
USER_HOME="/home/${VM_USER}"
USER_UID=$(id -u "$VM_USER")

echo "=== GUEST SETUP STAGE 2: HYPRLAND AUTOLOGIN & DESKTOP POLISH ==="

# 1. Enable autologin for target user into Hyprland
mkdir -p /etc/sddm.conf.d
cat << EOF > /etc/sddm.conf.d/autologin.conf
[Autologin]
User=${VM_USER}
Session=hyprland
EOF

systemctl reset-failed sddm.service
systemctl restart sddm

# 2. Wait for Hyprland compositor socket
echo "Waiting for Hyprland socket in /run/user/${USER_UID}..."
WLD=""
for _ in $(seq 1 45); do
    CANDIDATE=$(ls "/run/user/${USER_UID}/wayland-"* 2>/dev/null | grep -o 'wayland-[0-9]' | head -n 1 || true)
    if [ -n "$CANDIDATE" ]; then
        if su - "$VM_USER" -c "WAYLAND_DISPLAY=$CANDIDATE XDG_RUNTIME_DIR=/run/user/${USER_UID} hyprctl monitors >/dev/null 2>&1"; then
            WLD="$CANDIDATE"
            echo "✓ Found active Hyprland compositor: $WLD"
            break
        fi
    fi
    sleep 1
done

if [ -z "$WLD" ]; then
    WLD=$(ls "/run/user/${USER_UID}/wayland-"* 2>/dev/null | grep -o 'wayland-[0-9]' | head -n 1 || echo "wayland-1")
    echo "Warning: Timeout waiting for monitor check, using $WLD"
fi

# 3. Ensure background, waybar, and swayosd are up
su - "$VM_USER" -c "WAYLAND_DISPLAY=$WLD XDG_RUNTIME_DIR=/run/user/${USER_UID} swaybg -i '${USER_HOME}/Pictures/Wallpapers/bing/default.png' -m fill &"
sleep 2
su - "$VM_USER" -c "WAYLAND_DISPLAY=$WLD XDG_RUNTIME_DIR=/run/user/${USER_UID} '${USER_HOME}/.config/waybar/scripts/launch.sh' &"
sleep 3
su - "$VM_USER" -c "WAYLAND_DISPLAY=$WLD XDG_RUNTIME_DIR=/run/user/${USER_UID} swayosd-server &"
sleep 2

# 4. Open frosted Alacritty terminal in user HOME running zsh
su - "$VM_USER" -c "WAYLAND_DISPLAY=$WLD XDG_RUNTIME_DIR=/run/user/${USER_UID} alacritty --working-directory '${USER_HOME}' -e zsh &"
sleep 6

# 5. Trigger swayosd volume pill
su - "$VM_USER" -c "WAYLAND_DISPLAY=$WLD XDG_RUNTIME_DIR=/run/user/${USER_UID} swayosd-client --output-volume raise || true"
sleep 2

# 6. Capture screenshot with grim
rm -f /tmp/desktop.png
su - "$VM_USER" -c "WAYLAND_DISPLAY=$WLD XDG_RUNTIME_DIR=/run/user/${USER_UID} grim /tmp/desktop.png"
ls -lh /tmp/desktop.png || true

# 7. Stream image to host
if [ -s /tmp/desktop.png ]; then
    cat /tmp/desktop.png > /dev/tcp/10.0.2.2/8090 || true
    echo "✓ Desktop screenshot streamed to host"
fi

echo "+++DESKTOP_READY+++"
