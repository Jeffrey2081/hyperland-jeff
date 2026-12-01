#!/usr/bin/env bash
# Human-Like UI Simulation Test Suite using ydotool, wtype, hyprctl, and grim
# Runs inside the active Hyprland Wayland session to verify real keybinds and mouse interactions.

set -u

FAILURES=0
PASSED=0

log_pass() {
    echo -e "[\033[1;32mPASS\033[0m] $1"
    PASSED=$((PASSED + 1))
}

log_fail() {
    echo -e "[\033[1;31mFAIL\033[0m] $1"
    FAILURES=$((FAILURES + 1))
}

log_info() {
    echo -e "[\033[1;34mINFO\033[0m] $1"
}

echo "======================================================================"
echo "    Human-Like UI Interaction E2E Suite (ydotool + wtype + grim)      "
echo "======================================================================"

USER_NAME="${VM_USER:-jeff}"
USER_HOME="/home/${USER_NAME}"
USER_UID=$(id -u "$USER_NAME")
export XDG_RUNTIME_DIR="/run/user/${USER_UID}"
export DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/${USER_UID}/bus"
export WAYLAND_DISPLAY
WAYLAND_DISPLAY=$(ls "/run/user/${USER_UID}/wayland-"* 2>/dev/null | grep -o 'wayland-[0-9]' | head -n 1 || echo "wayland-1")
HYPR_SIG=$(find "/run/user/${USER_UID}/hypr" -maxdepth 2 -name ".socket.sock" 2>/dev/null | head -n 1 | xargs -r dirname | xargs -r basename 2>/dev/null || true)
export HYPRLAND_INSTANCE_SIGNATURE="$HYPR_SIG"
export YDOTOOL_SOCKET="/tmp/.ydotool_socket"

hctl() {
    if [ "$(id -u)" -eq 0 ]; then
        runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" HYPRLAND_INSTANCE_SIGNATURE="$HYPR_SIG" hyprctl "$@"
    else
        hyprctl "$@"
    fi
}

ykey() {
    YDOTOOL_SOCKET="$YDOTOOL_SOCKET" ydotool key "$@"
}

ymove_click() {
    local tx="$1" ty="$2"
    # ydotool 1.0.4 uses 2x coordinate units relative to Hyprland logical pixels; send half-coords and fine-step if needed
    local yx=$((tx / 2)) yy=$((ty / 2))
    YDOTOOL_SOCKET="$YDOTOOL_SOCKET" ydotool mousemove --absolute -x "$yx" -y "$yy"
    sleep 0.2
    YDOTOOL_SOCKET="$YDOTOOL_SOCKET" ydotool click 0xC0 >/dev/null
}

wtype_user() {
    if [ "$(id -u)" -eq 0 ]; then
        runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" wtype "$@"
    else
        wtype "$@"
    fi
}

# Start ydotoold if needed
if [ ! -S "$YDOTOOL_SOCKET" ]; then
    log_info "Starting ydotoold at $YDOTOOL_SOCKET..."
    if [ "$(id -u)" -eq 0 ]; then
        ydotoold --socket-path="$YDOTOOL_SOCKET" --socket-own=${USER_UID}:${USER_UID} >/tmp/ydotoold.log 2>&1 &
    else
        sudo ydotoold --socket-path="$YDOTOOL_SOCKET" --socket-own=${USER_UID}:${USER_UID} >/tmp/ydotoold.log 2>&1 &
    fi
    sleep 1
fi

# 1. Super + X -> spawn Alacritty, type echo HUMAN_TEST_OK, close with Super + Q
BEFORE_ALACRITTY=$(hctl clients | grep -c "class: Alacritty" || true)
ykey 125:1 45:1 45:0 125:0
sleep 1.5
AFTER_ALACRITTY=$(hctl clients | grep -c "class: Alacritty" || true)
if [ "$AFTER_ALACRITTY" -gt "$BEFORE_ALACRITTY" ]; then
    wtype_user "echo HUMAN_TEST_OK"
    wtype_user -k Return
    sleep 0.4
    ykey 125:1 16:1 16:0 125:0
    sleep 0.8
    FINAL_ALACRITTY=$(hctl clients | grep -c "class: Alacritty" || true)
    if [ "$FINAL_ALACRITTY" -eq "$BEFORE_ALACRITTY" ]; then
        log_pass "Super+X spawned Alacritty, typed text via wtype, and Super+Q closed it"
    else
        log_fail "Super+Q failed to close Alacritty (before=$BEFORE_ALACRITTY, after=$AFTER_ALACRITTY, final=$FINAL_ALACRITTY)"
    fi
else
    log_fail "Super+X did not spawn Alacritty (before=$BEFORE_ALACRITTY, after=$AFTER_ALACRITTY)"
fi

# 2. Super + R -> Rofi launcher opens, type text, Escape dismisses
ykey 125:1 19:1 19:0 125:0
sleep 1
if hctl layers | grep -qi "rofi"; then
    wtype_user "alacritty"
    sleep 0.3
    ykey 1:1 1:0
    sleep 0.5
    if ! hctl layers | grep -qi "rofi"; then
        log_pass "Super+R opened Rofi, accepted input, and Escape dismissed it"
    else
        log_fail "Escape did not dismiss Rofi"
        pkill -x rofi || true
    fi
else
    log_fail "Super+R did not open Rofi layer"
fi

# Ensure no special workspace is active before testing scratchpad toggles
CUR_SP=$(hctl -j monitors | jq -r '.[0].specialWorkspace.name // ""' 2>/dev/null || true)
if [ "$CUR_SP" = "special:terminal" ]; then
    ykey 125:1 41:1 41:0 125:0
    sleep 0.5
elif [ "$CUR_SP" = "special:monitor" ]; then
    ykey 125:1 42:1 48:1 48:0 42:0 125:0
    sleep 0.5
fi

# 3. Super + Grave -> special:terminal toggles open and closed
ykey 125:1 41:1 41:0 125:0
sleep 1.5
if hctl monitors | grep -q "special workspace:.*terminal"; then
    ykey 125:1 41:1 41:0 125:0
    sleep 0.6
    if ! hctl monitors | grep -q "special workspace:.*terminal"; then
        log_pass "Super+Grave toggled special:terminal scratchpad open and closed"
    else
        log_fail "Super+Grave second press did not hide special:terminal"
    fi
else
    log_fail "Super+Grave did not open special:terminal scratchpad"
fi

# 4. Super + Shift + B -> special:monitor (btop) toggles open and closed
ykey 125:1 42:1 48:1 48:0 42:0 125:0
sleep 1.5
if hctl monitors | grep -q "special workspace:.*monitor"; then
    ykey 125:1 42:1 48:1 48:0 42:0 125:0
    sleep 0.6
    if ! hctl monitors | grep -q "special workspace:.*monitor"; then
        log_pass "Super+Shift+B toggled special:monitor (btop) open and closed"
    else
        log_fail "Super+Shift+B second press did not hide special:monitor"
    fi
else
    log_fail "Super+Shift+B did not open special:monitor scratchpad"
fi

# 5. Super + Tab -> Mission Control overview triggers cleanly
ykey 125:1 15:1 15:0 125:0
sleep 1
if hctl layers | grep -qi "rofi" || hctl clients | grep -qi "hyprexpo" || pgrep -x rofi >/dev/null; then
    log_pass "Super+Tab triggered Mission Control overview"
    ykey 1:1 1:0
    sleep 0.4
    pkill -x rofi 2>/dev/null || true
else
    log_fail "Super+Tab failed to trigger overview"
fi

# 6. Super + Shift + W -> bing-wallpaper --random cycles wallpaper
BEFORE_WP=$(readlink -f "${USER_HOME}/.config/hypr/current-wallpaper.jpg" 2>/dev/null || true)
ykey 125:1 42:1 17:1 17:0 42:0 125:0
sleep 2
AFTER_WP=$(readlink -f "${USER_HOME}/.config/hypr/current-wallpaper.jpg" 2>/dev/null || true)
if [ -n "$AFTER_WP" ] && [ -s "$AFTER_WP" ]; then
    log_pass "Super+Shift+W triggered bing-wallpaper --random (target=$AFTER_WP, prev=$BEFORE_WP)"
else
    log_fail "Super+Shift+W failed to keep valid current-wallpaper.jpg"
fi

# 7. Super + Shift + M -> toggle dwindle <-> master layout
LAYOUT_1=$(hctl getoption general:layout | awk '/str:/ {print $2}')
ykey 125:1 42:1 50:1 50:0 42:0 125:0
sleep 0.6
LAYOUT_2=$(hctl getoption general:layout | awk '/str:/ {print $2}')
ykey 125:1 42:1 50:1 50:0 42:0 125:0
sleep 0.6
LAYOUT_3=$(hctl getoption general:layout | awk '/str:/ {print $2}')
if [ "$LAYOUT_1" != "$LAYOUT_2" ] && [ "$LAYOUT_1" = "$LAYOUT_3" ]; then
    log_pass "Super+Shift+M toggled layout ($LAYOUT_1 -> $LAYOUT_2 -> $LAYOUT_3)"
else
    log_fail "Super+Shift+M failed layout toggle ($LAYOUT_1 -> $LAYOUT_2 -> $LAYOUT_3)"
fi

# 8. Super + 2 -> Super + 1 workspace switch
ykey 125:1 3:1 3:0 125:0
sleep 0.6
WS_2=$(hctl -j activeworkspace | jq -r '.id // empty' 2>/dev/null || true)
ykey 125:1 2:1 2:0 125:0
sleep 0.6
WS_1=$(hctl -j activeworkspace | jq -r '.id // empty' 2>/dev/null || true)
if [ "$WS_2" = "2" ] && [ "$WS_1" = "1" ]; then
    log_pass "Super+2 and Super+1 physically switched workspaces (1 -> 2 -> 1)"
else
    log_fail "Workspace hotkeys failed (ws2='$WS_2', ws1='$WS_1')"
fi

# 9. Super + T (float) & Super + M (fullscreen 1) on an open Alacritty window
ykey 125:1 45:1 45:0 125:0
sleep 1.2
ykey 125:1 20:1 20:0 125:0
sleep 0.4
FLOAT_STATE=$(hctl -j activewindow | jq -r '.floating // false' 2>/dev/null || echo "false")
ykey 125:1 50:1 50:0 125:0
sleep 0.4
FS_STATE=$(hctl -j activewindow | jq -r '.fullscreen // 0' 2>/dev/null || echo "0")
ykey 125:1 16:1 16:0 125:0
sleep 0.5
if [ "$FLOAT_STATE" = "true" ] && [ "$FS_STATE" -ge 1 ]; then
    log_pass "Super+T floating ($FLOAT_STATE) and Super+M monocle fullscreen ($FS_STATE) verified"
else
    log_fail "Super+T / Super+M state mismatch (floating=$FLOAT_STATE, fullscreen=$FS_STATE)"
fi

# 10. Waybar Mouse Clicks: Arch Icon, SwayNC Notification Pill & Power Button
MON_W=$(hctl -j monitors | jq -r '.[0].width // 1920' 2>/dev/null || echo 1920)
PWR_X=$((MON_W - 14))

ymove_click 18 13
sleep 1
if hctl layers | grep -qi "rofi"; then
    log_pass "Waybar Arch icon left-click opened Rofi launcher"
    ykey 1:1 1:0
    sleep 0.4
else
    log_fail "Waybar Arch icon click did not open Rofi"
fi

# Click SwayNC notification pill on Waybar (top-right immediately before custom/power)
SWAYNC_OPENED=0
for pill_x in $((MON_W - 44)) $((MON_W - 48)) $((MON_W - 38)) $((MON_W - 54)); do
    ymove_click "$pill_x" 13
    sleep 0.7
    if hctl layers | grep -qi "swaync-control-center"; then
        SWAYNC_OPENED=1
        log_pass "Waybar notification pill click (x=$pill_x) opened swaync-control-center"
        ymove_click "$pill_x" 13
        sleep 0.5
        break
    fi
done
if [ "$SWAYNC_OPENED" -eq 0 ]; then
    log_fail "Waybar notification pill click did not open swaync-control-center"
fi

ymove_click "$PWR_X" 13
sleep 1
if hctl layers | grep -qi "rofi"; then
    log_pass "Waybar power button left-click (x=$PWR_X) opened powermenu Rofi dialog"
    ykey 1:1 1:0
    sleep 0.4
else
    log_fail "Waybar power button click (x=$PWR_X) did not open powermenu Rofi"
fi

# 11. SwayOSD Volume & Brightness overlay check
if runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" swayosd-client --output-volume raise >/dev/null 2>&1 \
    && sleep 0.3 \
    && hctl layers | grep -qi "swayosd"; then
    log_pass "SwayOSD volume overlay mapped cleanly on screen"
else
    log_fail "SwayOSD volume overlay did not map"
fi
runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" swayosd-client --brightness raise >/dev/null 2>&1 || true

# Clean final grim verification
if runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" grim /tmp/human_e2e_final.png && [ -s /tmp/human_e2e_final.png ]; then
    log_pass "Final grim screenshot verified ($(stat -c%s /tmp/human_e2e_final.png) bytes)"
else
    log_fail "Final grim screenshot failed"
fi

echo "======================================================================"
echo "    HUMAN E2E SUMMARY: ${PASSED} PASSED | ${FAILURES} FAILED          "
echo "======================================================================"

if [ "$FAILURES" -eq 0 ]; then
    echo "+++HUMAN_E2E_ALL_PASSED+++"
    exit 0
else
    echo "---HUMAN_E2E_FAILURES_DETECTED: $FAILURES---"
    exit 1
fi
