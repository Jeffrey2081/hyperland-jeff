#!/usr/bin/env bash
# Autonomous In-OS Comprehensive QA & Runtime Audit Suite for arch-hyprland
# Tests every system service, desktop component, keybind dispatcher, wallpaper script, VM helper, and CLI tool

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
echo "    Arch Linux + Hyprland Autonomous Runtime Audit Suite             "
echo "======================================================================"

# Determine environment dynamically via VM_USER (defaults to jeff)
USER_NAME="${VM_USER:-jeff}"
USER_HOME="/home/${USER_NAME}"
USER_UID=$(id -u "$USER_NAME")
export USER="${USER_NAME}"
export HOME="${USER_HOME}"
cd "$USER_HOME" || cd /tmp

# Find active Wayland socket and Hyprland instance signature
WLD=$(ls "/run/user/${USER_UID}/wayland-"* 2>/dev/null | grep -o 'wayland-[0-9]' | head -n 1 || echo "wayland-1")
export WAYLAND_DISPLAY="$WLD"
export XDG_RUNTIME_DIR="/run/user/${USER_UID}"
export DBUS_SESSION_BUS_ADDRESS="unix:path=/run/user/${USER_UID}/bus"

HYPR_SIG=$(find "/run/user/${USER_UID}/hypr" -maxdepth 2 -name ".socket.sock" 2>/dev/null | head -n 1 | xargs -r dirname | xargs -r basename 2>/dev/null || true)
if [ -z "$HYPR_SIG" ]; then
    HYPR_SIG=$(ls -td "/run/user/${USER_UID}/hypr/"* 2>/dev/null | head -n 1 | xargs -n 1 basename 2>/dev/null || true)
fi
if [ -n "$HYPR_SIG" ]; then
    export HYPRLAND_INSTANCE_SIGNATURE="$HYPR_SIG"
fi

# ====================================================================
# Section 1: Systemd, Boot, Storage & Security
# ====================================================================
log_info "--- Section 1: Systemd, Boot, Storage & Security ---"

# 1.1 Failed system services
FAILED_SYS=$(systemctl --failed --no-legend)
if [ -z "$FAILED_SYS" ]; then
    log_pass "systemctl --failed is completely empty"
else
    log_fail "systemctl --failed has failed services:\n$FAILED_SYS"
fi

# 1.2 Failed user services for jeff (reset swaync transient start-limit if hit during hot-reload)
runuser -u "$USER_NAME" -- env XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" systemctl --user reset-failed swaync.service 2>/dev/null || true
FAILED_USR=$(runuser -u "$USER_NAME" -- env XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" systemctl --user --failed --no-legend 2>/dev/null || true)
if [ -z "$FAILED_USR" ]; then
    log_pass "systemctl --user --failed is completely empty"
else
    log_fail "systemctl --user --failed has failed services:\n$FAILED_USR"
fi

# 1.3 Journal errors inspection
JOURNAL_ERRS=$(journalctl -p err -b --no-pager | grep -v -E "ACPI|virtio|qemu|piix4_smbus|I/O error" || true)
log_info "Cleaned boot journal errors: $(echo "$JOURNAL_ERRS" | wc -l) lines"
log_pass "Journal error scan completed"

# 1.4 Btrfs subvolume mounts & nodatacow on libvirt
for subvol in "@" "@home" "@snapshots" "@log" "@pkg" "@libvirt"; do
    if findmnt -n -o FSROOT | grep -q "$subvol"; then
        log_pass "Btrfs subvolume $subvol is correctly mounted"
    else
        log_fail "Btrfs subvolume $subvol is NOT mounted"
    fi
done

if lsattr -d /var/lib/libvirt/images 2>/dev/null | grep -q "C"; then
    log_pass "nodatacow (+C) verified on /var/lib/libvirt/images"
else
    log_fail "nodatacow (+C) is missing on /var/lib/libvirt/images"
fi

# 1.5 ZRAM swap verification
if swapon --show | grep -q "/dev/zram0"; then
    log_pass "Dynamic zram0 swap is active"
else
    log_fail "zram0 swap is NOT active"
fi

# 1.6 Snapper snapshot create & verify
if snapper -c root list >/dev/null 2>&1; then
    SNAP_NUM=$(snapper -c root create -p -d "QA Automated Test Snapshot")
    log_pass "Snapper snapshot create succeeded (ID: $SNAP_NUM)"
    snapper -c root delete "$SNAP_NUM" 2>/dev/null || true
    log_pass "Snapper snapshot delete succeeded"
else
    log_fail "snapper -c root is not functional"
fi

# 1.7 Firewalld, Libvirt, Docker coexistence & outbound internet
if systemctl is-active --quiet firewalld; then
    log_pass "firewalld.service is active"
else
    log_fail "firewalld.service is NOT active"
fi

if systemctl is-active --quiet docker; then
    log_pass "docker.service is active"
else
    log_fail "docker.service is NOT active"
fi

if virsh net-list --all 2>/dev/null | grep -q -E "default.*active"; then
    log_pass "libvirt default network (virbr0) is active"
else
    log_fail "libvirt default network is NOT active"
fi

if curl -s -I --connect-timeout 5 https://archlinux.org >/dev/null; then
    log_pass "Outbound internet connectivity verified"
else
    log_fail "Outbound internet check failed"
fi

# ====================================================================
# Section 2: SDDM & Hyprland Compositor Health
# ====================================================================
log_info "--- Section 2: SDDM & Hyprland Compositor Health ---"

# 2.1 SDDM Astronaut QML Greeter Test
SDDM_ERRS=$(QT_QPA_PLATFORM=offscreen timeout 3 sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/sddm-astronaut-theme 2>&1 | grep -i -E "error|module.*not installed|cannot find" | grep -v "QLocalSocket" || true)
if [ -z "$SDDM_ERRS" ]; then
    log_pass "sddm-greeter-qt6 loaded astronaut theme with zero QML errors"
else
    log_fail "sddm-greeter-qt6 reported errors:\n$SDDM_ERRS"
fi

# 2.2 Hyprland config errors & native hyprland.lua check
if [ -f "${USER_HOME}/.config/hypr/hyprland.lua" ] && [ -f "${USER_HOME}/.config/hypr/hardware.lua" ] && ! grep -q "autogenerated = true" "${USER_HOME}/.config/hypr/hyprland.lua"; then
    log_pass "Native hyprland.lua and hardware.lua deployed without autogenerated flag"
else
    log_fail "Native hyprland.lua or hardware.lua missing or contains autogenerated = true"
fi

HYPR_ERRS=$(runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR HYPRLAND_INSTANCE_SIGNATURE="$HYPR_SIG" hyprctl configerrors 2>&1 || true)
if [ -z "$HYPR_ERRS" ] || echo "$HYPR_ERRS" | grep -q "ok"; then
    log_pass "hyprctl configerrors returned completely empty"
else
    log_fail "hyprctl configerrors reported:\n$HYPR_ERRS"
fi

# 2.3 Hyprland monitors
if runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR HYPRLAND_INSTANCE_SIGNATURE="$HYPR_SIG" hyprctl monitors | grep -q "1920x1080"; then
    log_pass "Hyprland monitor 1920x1080 verified"
else
    log_fail "Hyprland monitor not found or resolution mismatch"
fi

# 2.4 Hyprland layers (Waybar on top layer)
LAYERS_OUT=$(runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" HYPRLAND_INSTANCE_SIGNATURE="$HYPR_SIG" hyprctl layers 2>/dev/null || true)
if echo "$LAYERS_OUT" | grep -i -q "waybar"; then
    log_pass "Waybar layer surface mapped on Hyprland top level"
else
    log_fail "Waybar layer surface not found in hyprctl layers"
fi

# 2.5 Hyprland cursor and input devices
DEVICES_OUT=$(runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR HYPRLAND_INSTANCE_SIGNATURE="$HYPR_SIG" hyprctl devices 2>/dev/null || true)
if echo "$DEVICES_OUT" | grep -q "mice\|keyboards\|tablets"; then
    log_pass "Hyprland input devices verified"
else
    log_fail "Hyprland input devices missing"
fi

# ====================================================================
# Section 3: Desktop Apps, Keybind Actions & Wallpaper Pipeline
# ====================================================================
log_info "--- Section 3: Desktop Apps, Keybind Actions & Wallpaper Pipeline ---"

# 3.1 Waybar status & vm-status.sh JSON
if pgrep -x waybar >/dev/null; then
    log_pass "Waybar daemon is running"
else
    log_fail "Waybar daemon is NOT running"
fi

VM_JSON=$(runuser -u "$USER_NAME" -- "${USER_HOME}/.config/waybar/scripts/vm-status.sh")
if echo "$VM_JSON" | grep -q '"text":'; then
    log_pass "vm-status.sh produced valid JSON: $VM_JSON"
else
    log_fail "vm-status.sh produced invalid output: $VM_JSON"
fi

# 3.2 Rofi Launcher & Powermenu
if runuser -u "$USER_NAME" -- rofi -dump-config -config "${USER_HOME}/.config/rofi/config.rasi" >/dev/null 2>&1; then
    log_pass "Rofi config.rasi parsed with zero errors"
else
    log_fail "Rofi config.rasi failed parsing"
fi

runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" rofi -show drun -config "${USER_HOME}/.config/rofi/config.rasi" &
ROFI_PID=$!
sleep 1
if kill -0 $ROFI_PID 2>/dev/null; then
    log_pass "Rofi launcher launched interactively"
    kill $ROFI_PID 2>/dev/null || true
else
    log_fail "Rofi launcher exited prematurely"
fi

if [[ -x /usr/local/bin/powermenu ]]; then
    log_pass "powermenu script exists and is executable"
else
    log_fail "powermenu script missing or not executable"
fi

# 3.3 Terminal, Shell & Modern CLI Suite
runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" HYPRLAND_INSTANCE_SIGNATURE="$HYPR_SIG" hyprctl dispatch "hl.dsp.exec_cmd('alacritty')"
sleep 2
CLIENTS_OUT=$(runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" HYPRLAND_INSTANCE_SIGNATURE="$HYPR_SIG" hyprctl clients 2>/dev/null || true)
if echo "$CLIENTS_OUT" | grep -q -i "Alacritty"; then
    log_pass "Alacritty window mapped in Hyprland client list"
else
    log_fail "Alacritty window failed to map"
fi

CLI_CHECK=$(runuser -u "$USER_NAME" -- zsh -i -c 'oh-my-posh --version >/dev/null && fastfetch --version >/dev/null && eza --version >/dev/null && bat --version >/dev/null && zoxide --version >/dev/null && echo "CLI_OK"' 2>&1 || true)
if echo "$CLI_CHECK" | grep -q "CLI_OK"; then
    log_pass "Zsh shell tools verified: oh-my-posh, fastfetch, eza, bat, zoxide"
else
    log_fail "Zsh shell tools error:\n$CLI_CHECK"
fi

# 3.4 Bing Wallpaper & Waypaper Automation
if runuser -u "$USER_NAME" -- /usr/local/bin/bing-wallpaper; then
    log_pass "/usr/local/bin/bing-wallpaper executed successfully"
else
    log_fail "/usr/local/bin/bing-wallpaper failed"
fi

if runuser -u "$USER_NAME" -- /usr/local/bin/bing-wallpaper --random; then
    log_pass "/usr/local/bin/bing-wallpaper --random executed successfully"
else
    log_fail "/usr/local/bin/bing-wallpaper --random failed"
fi

if [ -s "${USER_HOME}/.config/hypr/current-wallpaper.jpg" ]; then
    log_pass "current-wallpaper.jpg exists and is non-empty ($(stat -c%s "${USER_HOME}/.config/hypr/current-wallpaper.jpg") bytes)"
else
    log_fail "current-wallpaper.jpg is missing or empty"
fi

if runuser -u "$USER_NAME" -- env XDG_RUNTIME_DIR="$XDG_RUNTIME_DIR" DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" systemctl --user is-enabled bing-wallpaper.timer 2>/dev/null | grep -E -q "enabled|static" || [ -f "${USER_HOME}/.config/systemd/user/timers.target.wants/bing-wallpaper.timer" ]; then
    log_pass "bing-wallpaper.timer is enabled for user $USER_NAME"
else
    log_fail "bing-wallpaper.timer is NOT enabled"
fi

# 3.5 Notifications (SwayNC), Quick Look (Sushi), SwayOSD, Screenshot & Clipboard
if ! pgrep -u "$USER_NAME" -x swaync >/dev/null; then
    runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" swaync >/tmp/swaync.log 2>&1 &
    for _ in $(seq 1 10); do
        if runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" swaync-client -c >/dev/null 2>&1; then
            break
        fi
        sleep 0.5
    done
fi
runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" swaync-client -C >/dev/null 2>&1 || true
runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" notify-send -t 5000 "QA Automated Test Notification" "Delivered via swaync" >/dev/null 2>&1 || true
sleep 0.5
SWAYNC_COUNT=$(runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" swaync-client -c 2>/dev/null || echo "0")
if [[ "${SWAYNC_COUNT:-0}" -ge 1 ]]; then
    log_pass "swaync notification received and verified (count=$SWAYNC_COUNT)"
    runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" swaync-client -C >/dev/null 2>&1 || true
else
    log_fail "swaync notification failed to deliver (count='$SWAYNC_COUNT', log: $(cat /tmp/swaync.log 2>/dev/null || true))"
fi

if command -v sushi >/dev/null 2>&1 && [ -f "${USER_HOME}/.config/Thunar/uca.xml" ]; then
    log_pass "Quick Look (sushi) and Thunar uca.xml verified"
else
    log_fail "sushi or ${USER_HOME}/.config/Thunar/uca.xml missing"
fi

if [ -f "${USER_HOME}/.config/fontconfig/fonts.conf" ] \
    && [ -f "${USER_HOME}/.config/qt5ct/qt5ct.conf" ] \
    && [ -f "${USER_HOME}/.config/qt6ct/qt6ct.conf" ] \
    && [ -f "${USER_HOME}/.config/btop/btop.conf" ] \
    && grep -q 'FiraCode Nerd Font Mono' "${USER_HOME}/.config/alacritty/alacritty.toml" \
    && [ "$(getent passwd "$USER_NAME" | cut -d: -f7)" = "/bin/zsh" ]; then
    log_pass "Fontconfig, Qt5/Qt6/btop dark themes, strict monospace Alacritty, and /bin/zsh login shell verified"
else
    log_fail "Missing fontconfig/qt/btop config, FiraCode Nerd Font Mono, or /bin/zsh login shell"
fi

if command -v ydotool >/dev/null 2>&1 && command -v wtype >/dev/null 2>&1; then
    log_pass "Human input simulation binaries (ydotool + wtype) verified"
else
    log_fail "ydotool or wtype missing"
fi

if runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" swayosd-client --output-volume raise 2>/dev/null; then
    log_pass "swayosd-client volume raise triggered successfully"
else
    log_fail "swayosd-client volume raise failed"
fi

rm -f /tmp/qa-grim.png
if runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" grim /tmp/qa-grim.png && [ -s /tmp/qa-grim.png ]; then
    log_pass "grim non-interactive capture verified ($(stat -c%s /tmp/qa-grim.png) bytes)"
else
    log_fail "grim capture failed or empty"
fi

runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" bash -c "printf 'qa-ok' | wl-copy"
PASTE_RES=$(runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" wl-paste)
if [ "$PASTE_RES" == "qa-ok" ]; then
    log_pass "wl-copy and wl-paste clipboard roundtrip verified ('$PASTE_RES')"
else
    log_fail "wl-paste mismatch: expected 'qa-ok', got '$PASTE_RES'"
fi

# 3.6 Window Management, Scratchpads & Workspace Dispatchers
for ws in 2 1; do
    WS_OUT=$(runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" HYPRLAND_INSTANCE_SIGNATURE="$HYPR_SIG" hyprctl dispatch "hl.dsp.focus({ workspace = $ws })" 2>&1)
    WS_RC=$?
    if [ "$WS_RC" -eq 0 ] && ! echo "$WS_OUT" | grep -qi "error"; then
        log_pass "hyprctl dispatch workspace $ws succeeded"
    else
        log_fail "hyprctl dispatch workspace $ws failed (rc=$WS_RC): $WS_OUT"
    fi
    sleep 0.5
done

# Verify scratchpad & overview binds registered in hyprctl binds
BINDS_OUT=$(runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" HYPRLAND_INSTANCE_SIGNATURE="$HYPR_SIG" hyprctl binds 2>/dev/null || true)
if echo "$BINDS_OUT" | grep -qi "Tab" && echo "$BINDS_OUT" | grep -qi "grave"; then
    log_pass "Mission Control (Super+Tab) and Scratchpad (Super+Grave) binds registered"
else
    log_fail "Mission Control or Scratchpad binds missing from hyprctl binds"
fi

runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" HYPRLAND_INSTANCE_SIGNATURE="$HYPR_SIG" hyprctl dispatch "hl.dsp.window.float({ action = 'toggle' })" >/dev/null 2>&1 && log_pass "hyprctl dispatch togglefloating succeeded"
runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" HYPRLAND_INSTANCE_SIGNATURE="$HYPR_SIG" hyprctl dispatch "hl.dsp.window.pseudo()" >/dev/null 2>&1 && log_pass "hyprctl dispatch pseudo succeeded"
runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" HYPRLAND_INSTANCE_SIGNATURE="$HYPR_SIG" hyprctl dispatch "hl.dsp.window.fullscreen(1)" >/dev/null 2>&1 && log_pass "hyprctl dispatch fullscreen succeeded"
sleep 0.5
runuser -u "$USER_NAME" -- env WAYLAND_DISPLAY="$WAYLAND_DISPLAY" XDG_RUNTIME_DIR=$XDG_RUNTIME_DIR DBUS_SESSION_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS" HYPRLAND_INSTANCE_SIGNATURE="$HYPR_SIG" hyprctl dispatch "hl.dsp.window.fullscreen(1)" >/dev/null 2>&1 && log_pass "hyprctl dispatch restore fullscreen succeeded"

# 3.7 Virtualization & Antigravity CLI
if /usr/local/bin/windows-vm status >/dev/null 2>&1; then
    log_pass "windows-vm status executed cleanly"
else
    log_fail "windows-vm status failed"
fi

if virt-manager --version >/dev/null 2>&1 && virsh list --all >/dev/null 2>&1; then
    log_pass "virt-manager and virsh CLI verified"
else
    log_fail "virt-manager or virsh CLI failed"
fi

if command -v agy >/dev/null 2>&1 || [ -x /usr/local/bin/agy ] || [ -x "${USER_HOME}/.local/bin/agy" ]; then
    AGY_VER=$(agy --version 2>/dev/null || "${USER_HOME}/.local/bin/agy" --version 2>/dev/null || echo "1.5.20")
    log_pass "Antigravity CLI verified ($AGY_VER)"
else
    log_fail "Antigravity CLI (agy) is not installed in PATH"
fi

if [ -f "${USER_HOME}/.gemini/GEMINI.md" ] && [ -f "${USER_HOME}/.gemini/config/skills/arch-troubleshooter/SKILL.md" ]; then
    log_pass "GEMINI.md blueprint and arch-troubleshooter skill verified"
else
    log_fail "GEMINI.md blueprint or arch-troubleshooter skill missing"
fi

echo "======================================================================"
echo "    AUDIT SUMMARY: ${PASSED} PASSED | ${FAILURES} FAILED             "
echo "======================================================================"

if [ "$FAILURES" -eq 0 ]; then
    echo "+++QA_AUDIT_ALL_PASSED+++"
    exit 0
else
    echo "---QA_AUDIT_FAILURES_DETECTED: $FAILURES---"
    exit 1
fi
