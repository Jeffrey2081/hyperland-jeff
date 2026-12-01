#!/bin/bash
set -e

echo "=== GUEST SETUP STAGE 1: SDDM ASTRONAUT THEME ==="

# 1. Install Qt6 multimedia & QML dependencies for SDDM, swayosd, jq, swaync, sushi, ydotool, wtype, adw-gtk-theme, qt5ct, qt6ct
pacman -Sy --noconfirm qt6-multimedia qt6-declarative qt6-5compat qt6-svg qt6-virtualkeyboard qt6-multimedia-ffmpeg swayosd jq swaync sushi ydotool wtype adw-gtk-theme qt5ct qt6ct

# 2. Setup user config directories
mkdir -p /home/jeff/.config/hypr \
         /home/jeff/Pictures/Wallpapers/bing \
         /home/jeff/.config/swayosd \
         /home/jeff/.config/swaync \
         /home/jeff/.config/Thunar \
         /home/jeff/.config/gtk-3.0 \
         /home/jeff/.config/gtk-4.0 \
         /home/jeff/.config/rofi \
         /home/jeff/.config/waybar \
         /home/jeff/.config/alacritty \
         /home/jeff/.config/oh-my-posh \
         /home/jeff/.config/fastfetch

# 3. Assets: Wallpaper and avatar
curl -fsSL http://10.0.2.2:8089/assets/wallpaper.png -o /home/jeff/.config/hypr/wallpaper.png
rm -f /home/jeff/.config/hypr/wallpaper.jpg
ln -sf /home/jeff/.config/hypr/wallpaper.png /home/jeff/.config/hypr/wallpaper.jpg
cp /home/jeff/.config/hypr/wallpaper.png /home/jeff/Pictures/Wallpapers/bing/default.png
ln -sf /home/jeff/Pictures/Wallpapers/bing/default.png /home/jeff/.config/hypr/current-wallpaper.jpg
mkdir -p /usr/share/sddm/faces
curl -fsSL http://10.0.2.2:8089/assets/face.png -o /usr/share/sddm/faces/jeff.face.icon
cp /usr/share/sddm/faces/jeff.face.icon /home/jeff/.face.icon

# 4. Dotfiles & configs
curl -fsSL http://10.0.2.2:8089/configs/swayosd/style.css -o /home/jeff/.config/swayosd/style.css
curl -fsSL http://10.0.2.2:8089/configs/swaync/config.json -o /home/jeff/.config/swaync/config.json
curl -fsSL http://10.0.2.2:8089/configs/swaync/style.css -o /home/jeff/.config/swaync/style.css
curl -fsSL http://10.0.2.2:8089/configs/Thunar/uca.xml -o /home/jeff/.config/Thunar/uca.xml
curl -fsSL http://10.0.2.2:8089/configs/Thunar/accels.scm -o /home/jeff/.config/Thunar/accels.scm
curl -fsSL http://10.0.2.2:8089/configs/gtk-3.0/settings.ini -o /home/jeff/.config/gtk-3.0/settings.ini
curl -fsSL http://10.0.2.2:8089/configs/gtk-4.0/settings.ini -o /home/jeff/.config/gtk-4.0/settings.ini
curl -fsSL http://10.0.2.2:8089/configs/rofi/config.rasi -o /home/jeff/.config/rofi/config.rasi
curl -fsSL http://10.0.2.2:8089/configs/waybar/config.jsonc -o /home/jeff/.config/waybar/config.jsonc
curl -fsSL http://10.0.2.2:8089/configs/waybar/style.css -o /home/jeff/.config/waybar/style.css
mkdir -p /home/jeff/.config/waybar/scripts
curl -fsSL http://10.0.2.2:8089/configs/waybar/scripts/vm-status.sh -o /home/jeff/.config/waybar/scripts/vm-status.sh
chmod +x /home/jeff/.config/waybar/scripts/vm-status.sh
curl -fsSL http://10.0.2.2:8089/configs/waybar/scripts/launch.sh -o /home/jeff/.config/waybar/scripts/launch.sh
chmod +x /home/jeff/.config/waybar/scripts/launch.sh
mkdir -p /home/jeff/.config/systemd/user
curl -fsSL http://10.0.2.2:8089/configs/systemd/user/waybar.service -o /home/jeff/.config/systemd/user/waybar.service
curl -fsSL http://10.0.2.2:8089/configs/systemd/user/bing-wallpaper.service -o /home/jeff/.config/systemd/user/bing-wallpaper.service
curl -fsSL http://10.0.2.2:8089/configs/systemd/user/bing-wallpaper.timer -o /home/jeff/.config/systemd/user/bing-wallpaper.timer
curl -fsSL http://10.0.2.2:8089/configs/hypr/hyprland.conf -o /home/jeff/.config/hypr/hyprland.conf
curl -fsSL http://10.0.2.2:8089/configs/hypr/hyprland.lua -o /home/jeff/.config/hypr/hyprland.lua
curl -fsSL http://10.0.2.2:8089/configs/hypr/hyprlock.conf -o /home/jeff/.config/hypr/hyprlock.conf
curl -fsSL http://10.0.2.2:8089/configs/hypr/hypridle.conf -o /home/jeff/.config/hypr/hypridle.conf
curl -fsSL http://10.0.2.2:8089/configs/alacritty/alacritty.toml -o /home/jeff/.config/alacritty/alacritty.toml
curl -fsSL http://10.0.2.2:8089/configs/oh-my-posh/theme.omp.json -o /home/jeff/.config/oh-my-posh/theme.omp.json
curl -fsSL http://10.0.2.2:8089/configs/fastfetch/config.jsonc -o /home/jeff/.config/fastfetch/config.jsonc
curl -fsSL http://10.0.2.2:8089/configs/.zshrc -o /home/jeff/.zshrc

# User timer for bing wallpaper & system scripts
mkdir -p /home/jeff/.config/systemd/user/timers.target.wants
ln -sf /home/jeff/.config/systemd/user/bing-wallpaper.timer /home/jeff/.config/systemd/user/timers.target.wants/bing-wallpaper.timer
curl -fsSL http://10.0.2.2:8089/scripts/bing-wallpaper -o /usr/local/bin/bing-wallpaper
chmod +x /usr/local/bin/bing-wallpaper
curl -fsSL http://10.0.2.2:8089/scripts/windows-vm -o /usr/local/bin/windows-vm
chmod +x /usr/local/bin/windows-vm
curl -fsSL http://10.0.2.2:8089/scripts/powermenu -o /usr/local/bin/powermenu
chmod +x /usr/local/bin/powermenu

# Ensure agy is in /usr/local/bin
if [ -f /home/jeff/.local/bin/agy ]; then
    ln -sf /home/jeff/.local/bin/agy /usr/local/bin/agy
elif ! command -v agy >/dev/null 2>&1; then
    curl -fsSL https://antigravity.google/cli/install.sh | bash
    ln -sf /root/.local/bin/agy /usr/local/bin/agy 2>/dev/null || true
fi

chown -R jeff:jeff /home/jeff

# 5. SDDM Astronaut theme
mkdir -p /usr/share/sddm/themes
if [ ! -d /usr/share/sddm/themes/sddm-astronaut-theme ]; then
    git clone --depth=1 https://github.com/Keyitdev/sddm-astronaut-theme.git /usr/share/sddm/themes/sddm-astronaut-theme
fi
mkdir -p /usr/share/fonts/sddm-astronaut
cp -r /usr/share/sddm/themes/sddm-astronaut-theme/Fonts/* /usr/share/fonts/sddm-astronaut/ 2>/dev/null || true
fc-cache -f >/dev/null 2>&1 || true

mkdir -p /etc/sddm.conf.d
cat << "EOF" > /etc/sddm.conf.d/theme.conf
[Theme]
Current=sddm-astronaut-theme

[General]
InputMethod=qtvirtualkeyboard
EOF

# Validate QML greeter in offscreen mode
echo "Testing SDDM Astronaut theme QML loading in test mode..."
QT_QPA_PLATFORM=offscreen timeout 3 sddm-greeter-qt6 --test-mode --theme /usr/share/sddm/themes/sddm-astronaut-theme 2>&1 || true

rm -f /etc/sddm.conf.d/autologin.conf
systemctl reset-failed sddm.service
systemctl restart sddm

echo "Waiting for SDDM Astronaut theme to initialize..."
sleep 12
echo "+++SDDM_READY+++"
