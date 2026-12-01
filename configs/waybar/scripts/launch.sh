#!/usr/bin/env bash
# Robust Waybar launcher and auto-restarter for Hyprland

# 1. Wait until Hyprland wayland socket is available
for i in {1..40}; do
    if [[ -n "${WAYLAND_DISPLAY:-}" && -e "${XDG_RUNTIME_DIR:-/run/user/1000}/${WAYLAND_DISPLAY}" ]]; then
        break
    fi
    sleep 0.2
done

if [[ -z "${HYPRLAND_INSTANCE_SIGNATURE:-}" ]]; then
    # shellcheck disable=SC2012
    SIG=$(ls -td "${XDG_RUNTIME_DIR:-/run/user/1000}/hypr/"* 2>/dev/null | head -n 1 | xargs -n 1 basename 2>/dev/null || true)
    if [[ -n "$SIG" ]]; then
        export HYPRLAND_INSTANCE_SIGNATURE="$SIG"
    fi
fi

# 2. Wait for at least one active monitor
for i in {1..30}; do
    if hyprctl monitors 2>/dev/null | grep -q "Monitor"; then
        break
    fi
    sleep 0.2
done

# 3. Kill any stale waybar instance
pkill -x waybar 2>/dev/null || true

# 4. Launch Waybar with full logging to /tmp/waybar.log
exec /usr/bin/waybar \
    -c "$HOME/.config/waybar/config.jsonc" \
    -s "$HOME/.config/waybar/style.css" \
    > /tmp/waybar.log 2>&1
