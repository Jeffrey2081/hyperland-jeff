#!/usr/bin/env bash
# Headless Hyprland + Waybar + Rofi Render Test in Docker Container
# Captures a live screenshot of the Wayland compositor rendering the OneDark desktop

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PREVIEW_OUT="${REPO_ROOT}/tests/desktop-preview.png"

echo "======================================================================"
echo "    Testing Headless Hyprland Desktop Render in Docker               "
echo "======================================================================"
echo ""

# Check DRI device availability on host
DRI_FLAG=""
if [[ -d /dev/dri ]]; then
    DRI_FLAG="--device /dev/dri:/dev/dri"
    echo "✓ Passing host /dev/dri hardware acceleration to container."
fi

# Detect active Wayland socket on host
WAYLAND_SOCKET_FLAG=""
HOST_WAYLAND_DISPLAY="${WAYLAND_DISPLAY:-wayland-1}"
if [[ -S "/run/user/1000/${HOST_WAYLAND_DISPLAY}" ]]; then
    WAYLAND_SOCKET_FLAG="-v /run/user/1000/${HOST_WAYLAND_DISPLAY}:/tmp/host-runtime/${HOST_WAYLAND_DISPLAY} -e HOST_WAYLAND_DISPLAY=${HOST_WAYLAND_DISPLAY}"
    echo "✓ Passing host Wayland socket (/run/user/1000/${HOST_WAYLAND_DISPLAY}) for nested compositor testing."
fi

docker run --rm \
    $DRI_FLAG \
    $WAYLAND_SOCKET_FLAG \
    -v "${REPO_ROOT}:/workspace:ro" \
    -v "${REPO_ROOT}/tests:/output" \
    archlinux:latest bash -c '
set -euo pipefail

echo "-> 1. Enabling multilib and installing desktop stack..."
cat << "EOF" >> /etc/pacman.conf
[multilib]
Include = /etc/pacman.d/mirrorlist
EOF
sed -i "s/^#ParallelDownloads.*/ParallelDownloads = 10/" /etc/pacman.conf
pacman -Sy --needed --noconfirm \
    hyprland waybar rofi mako alacritty wayvnc grim slurp \
    ttf-jetbrains-mono-nerd noto-fonts mesa >/dev/null 2>&1

echo "-> 2. Creating test user and staging OneDark configs..."
useradd -m -u 1000 -G video,render testuser
USER_HOME="/home/testuser"
mkdir -p "${USER_HOME}/.config" "${USER_HOME}/.cache"
cp -r /workspace/configs/* "${USER_HOME}/.config/"
chown -R testuser:testuser "$USER_HOME"

echo "-> 3. Setting up runtime directory and sockets..."
mkdir -p /tmp/runtime
chmod 700 /tmp/runtime
if [[ -n "${HOST_WAYLAND_DISPLAY:-}" && -S "/tmp/host-runtime/${HOST_WAYLAND_DISPLAY}" ]]; then
    cp -a "/tmp/host-runtime/${HOST_WAYLAND_DISPLAY}" "/tmp/runtime/${HOST_WAYLAND_DISPLAY}"
fi
chown -R testuser:testuser /tmp/runtime

echo "-> 4. Launching Hyprland with OneDark config..."
su - testuser -c "
    export XDG_RUNTIME_DIR=/tmp/runtime
    export WAYLAND_DISPLAY=\"\${HOST_WAYLAND_DISPLAY:-wayland-1}\"
    export AQ_NO_MODIFIERS=1

    # Start Hyprland with repo config
    Hyprland -c ~/.config/hypr/hyprland.conf > /tmp/hyprland.log 2>&1 &
    HYPR_PID=\$!

    echo \"Waiting for nested Wayland compositor socket...\"
    NESTED_DISPLAY=\"\"
    for i in \$(seq 1 30); do
        for sock in \$XDG_RUNTIME_DIR/wayland-*; do
            if [[ -S \"\$sock\" && \"\$(basename \"\$sock\")\" != \"\${HOST_WAYLAND_DISPLAY:-wayland-1}\" ]]; then
                NESTED_DISPLAY=\"\$(basename \"\$sock\")\"
                echo \"✓ Connected to nested compositor socket: \$NESTED_DISPLAY on attempt \$i\"
                break 2
            fi
        done
        sleep 0.5
    done

    if [[ -z \"\$NESTED_DISPLAY\" ]]; then
        echo \"❌ Failed to detect nested Wayland socket. Hyprland log:\"
        cat /tmp/hyprland.log
        kill \$HYPR_PID 2>/dev/null || true
        exit 1
    fi

    export WAYLAND_DISPLAY=\"\$NESTED_DISPLAY\"
    for sig in \$XDG_RUNTIME_DIR/hypr/*; do
        if [[ -d \"\$sig\" ]]; then
            export HYPRLAND_INSTANCE_SIGNATURE=\"\$(basename \"\$sig\")\"
            break
        fi
    done

    # Start Waybar in background
    waybar -c ~/.config/waybar/config.jsonc -s ~/.config/waybar/style.css > /tmp/waybar.log 2>&1 &
    WAYBAR_PID=\$!

    # Start Rofi in background to display launcher menu in screenshot
    rofi -show drun -theme ~/.config/rofi/config.rasi > /tmp/rofi.log 2>&1 &
    ROFI_PID=\$!

    sleep 3

    echo \"Capturing desktop screenshot via grim...\"
    grim /tmp/desktop-preview.png

    echo \"Verifying captured screenshot file...\"
    ls -lh /tmp/desktop-preview.png

    cp /tmp/desktop-preview.png /output/desktop-preview.png
    echo \"✓ desktop-preview.png successfully written to /output/desktop-preview.png\"

    # Clean shutdown of test processes
    kill \$ROFI_PID \$WAYBAR_PID \$HYPR_PID 2>/dev/null || true
"

echo "=== Waybar Log Preview ==="
cat /tmp/waybar.log 2>/dev/null || true

echo "✓ Headless render test completed successfully!"
'

if [[ -f "$PREVIEW_OUT" ]]; then
    echo "✓ Successfully captured desktop preview at: $PREVIEW_OUT"
    ls -lh "$PREVIEW_OUT"
else
    echo "❌ Error: desktop-preview.png was not generated."
    exit 1
fi
