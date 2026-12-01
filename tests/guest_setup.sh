#!/bin/bash
set -e

VM_USER="${VM_USER:-jeff}"
USER_HOME="/home/${VM_USER}"
HOST_HTTP="${HOST_HTTP:-http://10.0.2.2:8089}"

echo "=== GUEST SETUP STAGE 1: SDDM ASTRONAUT & DESKTOP ALIGNMENT ==="

# 1. Install packages aligned with chroot-setup.sh
pacman -Sy --noconfirm \
    qt6-multimedia qt6-declarative qt6-5compat qt6-svg qt6-virtualkeyboard qt6-multimedia-ffmpeg \
    swayosd jq swaync sushi ydotool wtype adw-gtk-theme qt5ct qt6ct btop \
    ttf-firacode-nerd ttf-jetbrains-mono-nerd noto-fonts noto-fonts-emoji otf-font-awesome fontconfig

# Ensure login shell is zsh
usermod -s /bin/zsh "$VM_USER"

# 2. Setup user config directories
mkdir -p \
    "${USER_HOME}/.config/hypr" \
    "${USER_HOME}/Pictures/Wallpapers/bing" \
    /usr/share/backgrounds/arch-hyprland \
    "${USER_HOME}/.config/swayosd" \
    "${USER_HOME}/.config/swaync" \
    "${USER_HOME}/.config/Thunar" \
    "${USER_HOME}/.config/gtk-3.0" \
    "${USER_HOME}/.config/gtk-4.0" \
    "${USER_HOME}/.config/qt5ct/colors" \
    "${USER_HOME}/.config/qt6ct/colors" \
    "${USER_HOME}/.config/btop/themes" \
    "${USER_HOME}/.config/fontconfig" \
    "${USER_HOME}/.config/rofi" \
    "${USER_HOME}/.config/waybar/scripts" \
    "${USER_HOME}/.config/alacritty" \
    "${USER_HOME}/.config/oh-my-posh" \
    "${USER_HOME}/.config/fastfetch" \
    "${USER_HOME}/.config/systemd/user/timers.target.wants"

# 3. Canonical wallpaper and avatar
curl -fsSL "${HOST_HTTP}/assets/wallpaper.png" -o /usr/share/backgrounds/arch-hyprland/wallpaper.png
cp /usr/share/backgrounds/arch-hyprland/wallpaper.png "${USER_HOME}/Pictures/Wallpapers/bing/default.png"
ln -sf "${USER_HOME}/Pictures/Wallpapers/bing/default.png" "${USER_HOME}/.config/hypr/current-wallpaper.jpg"
mkdir -p /usr/share/sddm/faces
curl -fsSL "${HOST_HTTP}/assets/face.png" -o "/usr/share/sddm/faces/${VM_USER}.face.icon"
cp "/usr/share/sddm/faces/${VM_USER}.face.icon" "${USER_HOME}/.face.icon"

# 4. Dotfiles & configs
curl -fsSL "${HOST_HTTP}/configs/swayosd/style.css" -o "${USER_HOME}/.config/swayosd/style.css"
curl -fsSL "${HOST_HTTP}/configs/swaync/config.json" -o "${USER_HOME}/.config/swaync/config.json"
curl -fsSL "${HOST_HTTP}/configs/swaync/style.css" -o "${USER_HOME}/.config/swaync/style.css"
curl -fsSL "${HOST_HTTP}/configs/Thunar/uca.xml" -o "${USER_HOME}/.config/Thunar/uca.xml"
curl -fsSL "${HOST_HTTP}/configs/Thunar/accels.scm" -o "${USER_HOME}/.config/Thunar/accels.scm"
curl -fsSL "${HOST_HTTP}/configs/gtk-3.0/settings.ini" -o "${USER_HOME}/.config/gtk-3.0/settings.ini"
curl -fsSL "${HOST_HTTP}/configs/gtk-4.0/settings.ini" -o "${USER_HOME}/.config/gtk-4.0/settings.ini"
curl -fsSL "${HOST_HTTP}/configs/qt5ct/qt5ct.conf" -o "${USER_HOME}/.config/qt5ct/qt5ct.conf"
curl -fsSL "${HOST_HTTP}/configs/qt5ct/colors/onedark.conf" -o "${USER_HOME}/.config/qt5ct/colors/onedark.conf"
curl -fsSL "${HOST_HTTP}/configs/qt6ct/qt6ct.conf" -o "${USER_HOME}/.config/qt6ct/qt6ct.conf"
curl -fsSL "${HOST_HTTP}/configs/qt6ct/colors/onedark.conf" -o "${USER_HOME}/.config/qt6ct/colors/onedark.conf"
curl -fsSL "${HOST_HTTP}/configs/btop/btop.conf" -o "${USER_HOME}/.config/btop/btop.conf"
curl -fsSL "${HOST_HTTP}/configs/btop/themes/onedark.theme" -o "${USER_HOME}/.config/btop/themes/onedark.theme"
curl -fsSL "${HOST_HTTP}/configs/fontconfig/fonts.conf" -o "${USER_HOME}/.config/fontconfig/fonts.conf"
curl -fsSL "${HOST_HTTP}/configs/rofi/config.rasi" -o "${USER_HOME}/.config/rofi/config.rasi"
curl -fsSL "${HOST_HTTP}/configs/waybar/config.jsonc" -o "${USER_HOME}/.config/waybar/config.jsonc"
curl -fsSL "${HOST_HTTP}/configs/waybar/style.css" -o "${USER_HOME}/.config/waybar/style.css"
curl -fsSL "${HOST_HTTP}/configs/waybar/scripts/vm-status.sh" -o "${USER_HOME}/.config/waybar/scripts/vm-status.sh"
curl -fsSL "${HOST_HTTP}/configs/waybar/scripts/launch.sh" -o "${USER_HOME}/.config/waybar/scripts/launch.sh"
chmod +x "${USER_HOME}/.config/waybar/scripts/vm-status.sh" "${USER_HOME}/.config/waybar/scripts/launch.sh"
curl -fsSL "${HOST_HTTP}/configs/systemd/user/bing-wallpaper.service" -o "${USER_HOME}/.config/systemd/user/bing-wallpaper.service"
curl -fsSL "${HOST_HTTP}/configs/systemd/user/bing-wallpaper.timer" -o "${USER_HOME}/.config/systemd/user/bing-wallpaper.timer"
curl -fsSL "${HOST_HTTP}/configs/hypr/hyprland.lua" -o "${USER_HOME}/.config/hypr/hyprland.lua"
curl -fsSL "${HOST_HTTP}/configs/hypr/hyprlock.conf" -o "${USER_HOME}/.config/hypr/hyprlock.conf"
curl -fsSL "${HOST_HTTP}/configs/hypr/hypridle.conf" -o "${USER_HOME}/.config/hypr/hypridle.conf"
curl -fsSL "${HOST_HTTP}/configs/alacritty/alacritty.toml" -o "${USER_HOME}/.config/alacritty/alacritty.toml"
curl -fsSL "${HOST_HTTP}/configs/oh-my-posh/theme.omp.json" -o "${USER_HOME}/.config/oh-my-posh/theme.omp.json"
curl -fsSL "${HOST_HTTP}/configs/fastfetch/config.jsonc" -o "${USER_HOME}/.config/fastfetch/config.jsonc"
curl -fsSL "${HOST_HTTP}/configs/.zshrc" -o "${USER_HOME}/.zshrc"

GTK_ACTIVE_THEME="adw-gtk3-dark"
[[ -d "/usr/share/themes/Nordic" ]] && GTK_ACTIVE_THEME="Nordic"
sed -i "s|^gtk-theme-name=.*|gtk-theme-name=${GTK_ACTIVE_THEME}|" "${USER_HOME}/.config/gtk-3.0/settings.ini" "${USER_HOME}/.config/gtk-4.0/settings.ini" 2>/dev/null || true
sed -i "s|^color_scheme_path=.*|color_scheme_path=${USER_HOME}/.config/qt5ct/colors/onedark.conf|" "${USER_HOME}/.config/qt5ct/qt5ct.conf"
sed -i "s|^color_scheme_path=.*|color_scheme_path=${USER_HOME}/.config/qt6ct/colors/onedark.conf|" "${USER_HOME}/.config/qt6ct/qt6ct.conf"

cat << 'EOF' > "${USER_HOME}/.config/hypr/hardware.lua"
return {
    no_hardware_cursors = true,
    env = {},
}
EOF

# Remove legacy conf files if upgrading an existing test disk
rm -f "${USER_HOME}/.config/hypr/hyprland.conf" "${USER_HOME}/.config/hypr/hardware.conf" "${USER_HOME}/.config/hypr/hyprpaper.conf"

ln -sf "${USER_HOME}/.config/systemd/user/bing-wallpaper.timer" "${USER_HOME}/.config/systemd/user/timers.target.wants/bing-wallpaper.timer"
curl -fsSL "${HOST_HTTP}/scripts/bing-wallpaper" -o /usr/local/bin/bing-wallpaper
curl -fsSL "${HOST_HTTP}/scripts/windows-vm" -o /usr/local/bin/windows-vm
curl -fsSL "${HOST_HTTP}/scripts/powermenu" -o /usr/local/bin/powermenu
chmod +x /usr/local/bin/bing-wallpaper /usr/local/bin/windows-vm /usr/local/bin/powermenu

# Keep sshd active only in the QEMU test harness
systemctl enable --now sshd || true
fc-cache -fv >/dev/null 2>&1 || true

chown -R "${VM_USER}:${VM_USER}" "$USER_HOME"

# 5. SDDM Astronaut theme
mkdir -p /usr/share/sddm/themes
if [ ! -d /usr/share/sddm/themes/sddm-astronaut-theme ]; then
    git clone --depth=1 https://github.com/Keyitdev/sddm-astronaut-theme.git /usr/share/sddm/themes/sddm-astronaut-theme
fi
mkdir -p /usr/share/fonts/sddm-astronaut
cp -r /usr/share/sddm/themes/sddm-astronaut-theme/Fonts/* /usr/share/fonts/sddm-astronaut/ 2>/dev/null || true
fc-cache -fv >/dev/null 2>&1 || true

mkdir -p /etc/sddm.conf.d
cat << "EOF" > /etc/sddm.conf.d/theme.conf
[Theme]
Current=sddm-astronaut-theme

[General]
InputMethod=qtvirtualkeyboard
EOF

QT_QPA_PLATFORM=offscreen timeout 3 sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/sddm-astronaut-theme 2>&1 || true

rm -f /etc/sddm.conf.d/autologin.conf
systemctl reset-failed sddm.service
systemctl restart sddm

sleep 12
echo "+++SDDM_READY+++"
