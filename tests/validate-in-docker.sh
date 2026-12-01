#!/usr/bin/env bash
# Automated Docker Validation Suite for arch-hyprland
# Validates package resolution, bash syntax, dotfiles, AUR build, and Antigravity CLI

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"

echo "======================================================================"
echo "    Running arch-hyprland Validation inside Docker (archlinux:latest) "
echo "======================================================================"
echo ""

docker run -i --rm \
    -v "${REPO_ROOT}:/workspace:ro" \
    -w /workspace \
    archlinux:latest bash << 'EOF'
set -euo pipefail

echo "=== [1/6] Enabling multilib and synchronizing pacman databases ==="
cat << "CONF_EOF" >> /etc/pacman.conf
[multilib]
Include = /etc/pacman.d/mirrorlist
CONF_EOF
sed -i "s/^#ParallelDownloads.*/ParallelDownloads = 10/" /etc/pacman.conf
pacman -Sy --noconfirm >/dev/null

echo "=== [2/6] Installing test runner utilities (shellcheck, zsh, python, hyprland, rofi) ==="
pacman -S --needed --noconfirm shellcheck zsh python base-devel git sudo curl ca-certificates hyprland rofi >/dev/null 2>&1

echo "=== [3/6] Validating Shell Scripts Syntax and ShellCheck ==="
SCRIPTS=(
    install.sh
    setup.sh
    chroot-setup.sh
    scripts/windows-vm
    scripts/bing-wallpaper
    scripts/powermenu
    configs/waybar/scripts/vm-status.sh
    configs/waybar/scripts/launch.sh
    scripts/launch-vm.sh
    tests/test-in-qemu.sh
)

for script in "${SCRIPTS[@]}"; do
    echo "  -> Checking bash -n on $script..."
    bash -n "$script"
    echo "  -> Running shellcheck on $script..."
    shellcheck -e SC1091 -e SC2034 "$script"
done
echo "✓ All scripts passed bash -n and shellcheck."

echo "=== [4/6] Validating Every Official Package Name Resolution ==="
PACKAGES=(
    base base-devel linux linux-headers linux-firmware btrfs-progs snapper snap-pac grub-btrfs inotify-tools
    zram-generator networkmanager network-manager-applet reflector pacman-contrib grub efibootmgr git curl wget openssh man-db man-pages
    hyprland uwsm waybar rofi hyprlock hypridle hyprpolkitagent swaync cmake meson cpio pkgconf sushi ydotool wtype xdg-desktop-portal-hyprland xdg-desktop-portal-gtk xdg-utils xdg-user-dirs xorg-xwayland qt5-wayland qt6-wayland grim slurp satty wl-clipboard cliphist nwg-look
    pipewire pipewire-pulse pipewire-alsa pipewire-jack wireplumber pavucontrol brightnessctl swayosd playerctl power-profiles-daemon gst-plugins-good gst-plugins-bad gst-plugins-ugly
    chromium thunar tumbler ffmpegthumbnailer gvfs gvfs-mtp udisks2 ntfs-3g file-roller unzip 7zip alacritty mpv imv zathura zathura-pdf-mupdf flatpak papirus-icon-theme adw-gtk-theme qt5ct qt6ct noto-fonts noto-fonts-cjk noto-fonts-emoji ttf-jetbrains-mono-nerd ttf-liberation otf-font-awesome
    zsh neovim btop fastfetch eza bat fzf zoxide ripgrep fd tealdeer
    qt6-svg qt6-virtualkeyboard qt6-multimedia qt6-multimedia-ffmpeg qt6-declarative qt6-5compat ttf-firacode-nerd fontconfig code awww swaybg jq
    sddm
    qemu-desktop libvirt virt-manager virt-viewer dnsmasq iptables edk2-ovmf swtpm openbsd-netcat dmidecode virtiofsd firewalld
    docker docker-compose freerdp
    amd-ucode intel-ucode
    mesa lib32-mesa vulkan-radeon lib32-vulkan-radeon xf86-video-amdgpu
    vulkan-intel lib32-vulkan-intel intel-media-driver
    nvidia-open-dkms nvidia-utils lib32-nvidia-utils egl-wayland
    bluez bluez-utils blueman
    qemu-guest-agent virtualbox-guest-utils open-vm-tools
    dialog pciutils
)

echo "  -> Resolving ${#PACKAGES[@]} packages via pacman -Si..."
FAILED_PKGS=()
for pkg in "${PACKAGES[@]}"; do
    if ! pacman -Si "$pkg" >/dev/null 2>&1; then
        FAILED_PKGS+=("$pkg")
    fi
done

if [ ${#FAILED_PKGS[@]} -gt 0 ]; then
    echo "❌ Missing packages: ${FAILED_PKGS[*]}"
    exit 1
fi
echo "✓ All ${#PACKAGES[@]} official packages resolved cleanly!"

echo "=== [5/6] Validating Dotfiles Syntax, Hyprland Keywords & SKILL.md Frontmatter ==="
echo "  -> Checking zsh syntax on .zshrc..."
zsh -n configs/.zshrc

echo "  -> Validating TOML files (alacritty.toml)..."
python3 -c "
import tomllib
with open('configs/alacritty/alacritty.toml', 'rb') as fp:
    tomllib.load(fp)
print('    ✓ Validated configs/alacritty/alacritty.toml')
"

echo "  -> Validating JSON/JSONC files (theme.omp.json, fastfetch/config.jsonc, waybar/config.jsonc, swaync/config.json)..."
python3 -c "
import json
for f in ['configs/oh-my-posh/theme.omp.json', 'configs/waybar/config.jsonc', 'configs/fastfetch/config.jsonc', 'configs/swaync/config.json']:
    with open(f, 'r') as fp:
        lines = [line for line in fp if not line.strip().startswith('//')]
        json.loads(''.join(lines))
    print(f'    ✓ Validated {f}')
"

echo "  -> Validating JSONC file (waybar/config.jsonc)..."
python3 -c "
import json, re
with open(\"configs/waybar/config.jsonc\", \"r\") as f:
    content = f.read()
# Strip line and block comments for JSONC parsing
cleaned = re.sub(r\"//.*?$|/\*.*?\*/\", \"\", content, flags=re.MULTILINE|re.DOTALL)
json.loads(cleaned)
print(\"    ✓ Validated configs/waybar/config.jsonc\")
"

echo "  -> Validating Rofi configuration syntax..."
rofi -dump-config -config configs/rofi/config.rasi >/dev/null
echo "    ✓ Validated configs/rofi/config.rasi"

echo "  -> Validating Fontconfig XML & Qt5/Qt6/btop configs..."
python3 -c "
import xml.etree.ElementTree as ET, configparser
ET.parse('configs/fontconfig/fonts.conf')
for p in ('configs/qt5ct/qt5ct.conf', 'configs/qt6ct/qt6ct.conf'):
    cp = configparser.ConfigParser()
    cp.read(p)
    assert 'Appearance' in cp
with open('configs/btop/btop.conf') as f:
    assert 'onedark' in f.read()
print('    ✓ Validated fontconfig/fonts.conf, qt5ct, qt6ct, btop.conf')
"

echo "  -> Checking repository for hardcoded user/file URI paths..."
python3 -c "
import subprocess, sys
bad_tokens = ['/home/' + 'jeff', 'file:///' + 'home/']
files = subprocess.check_output(['git', '-c', 'safe.directory=/workspace', 'ls-files'], text=True).splitlines()
hits = []
for f in files:
    try:
        txt = open(f, errors='ignore').read()
    except OSError:
        continue
    for tok in bad_tokens:
        if tok in txt:
            hits.append((f, tok))
if hits:
    print('❌ Hardcoded paths found:', hits)
    sys.exit(1)
print('    ✓ Zero hardcoded user or file:// paths across all tracked files')
"

echo "  -> Validating Hyprland config syntax against installed $(hyprland --version | head -n 1)..."
useradd -m hyprcheck 2>/dev/null || true
mkdir -p /tmp/hyprcheck-xdg /home/hyprcheck/.config/hypr
cp configs/hypr/hardware.lua /home/hyprcheck/.config/hypr/hardware.lua
chown -R hyprcheck:hyprcheck /tmp/hyprcheck-xdg /home/hyprcheck
su - hyprcheck -c "XDG_RUNTIME_DIR=/tmp/hyprcheck-xdg Hyprland --verify-config --config $(pwd)/configs/hypr/hyprland.lua" >/dev/null
echo "    ✓ Validated configs/hypr/hyprland.lua via Hyprland --verify-config"

echo "  -> Validating YAML frontmatter on arch-troubleshooter/SKILL.md..."
python3 -c '
with open(".gemini/config/skills/arch-troubleshooter/SKILL.md", "r") as f:
    lines = f.readlines()
assert lines[0].strip() == "---", "Missing opening frontmatter delimiter"
end_idx = None
for i in range(1, len(lines)):
    if lines[i].strip() == "---":
        end_idx = i
        break
assert end_idx is not None, "Missing closing frontmatter delimiter"
frontmatter = "".join(lines[1:end_idx])
assert "name: arch-troubleshooter" in frontmatter
assert "description:" in frontmatter
print("    ✓ Validated SKILL.md YAML frontmatter")
'

echo "=== [6/6] Validating non-root yay-bin build and agy installation ==="
useradd -m -s /bin/bash testbuilder
echo "testbuilder ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/testbuilder
su - testbuilder -c "
    git clone https://aur.archlinux.org/yay-bin.git /tmp/yay-bin
    cd /tmp/yay-bin
    makepkg -si --noconfirm
    yay --version
    rm -rf /tmp/yay-bin
"
echo "✓ yay-bin built cleanly as non-root user."

su - testbuilder -c "
    curl -fsSL https://antigravity.google/cli/install.sh | bash
    export PATH=\"\$HOME/.local/bin:\$PATH\"
    agy --version
"
echo "✓ agy installed and executed successfully."

echo ""
echo "======================================================================"
echo "    ALL DOCKER CHECKS PASSED WITH ZERO ERRORS!                       "
echo "======================================================================"
EOF
