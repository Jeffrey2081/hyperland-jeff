#!/usr/bin/env bash
# Arch Linux + Hyprland Post-Pacstrap Chroot Configuration
# Executes inside the arch-chroot environment

set -euo pipefail

LOG_FILE="/var/log/arch-hyprland-install.log"
exec > >(tee -a "$LOG_FILE") 2>&1

error_trap() {
    local exit_code=$?
    local line_num=$1
    echo ""
    echo -e "\e[1;31m[ERROR] chroot-setup.sh failed on line ${line_num} with exit code ${exit_code}.\e[0m" >&2
    exit "$exit_code"
}
trap 'error_trap $LINENO' ERR

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
CONF_FILE="${SCRIPT_DIR}/install.conf"
if [[ ! -f "$CONF_FILE" ]]; then
    echo -e "\e[1;31m[ERROR] Configuration file $CONF_FILE not found.\e[0m" >&2
    exit 1
fi
# shellcheck disable=SC1090
source "$CONF_FILE"
STAGE_DIR="${CHROOT_STAGE_DIR:-$SCRIPT_DIR}"

echo "======================================================================"
echo "    Configuring System within arch-chroot                            "
echo "======================================================================"
echo ""

# 1. Timezone and Hardware Clock
echo "-> Setting timezone to $SYS_TIMEZONE..."
ln -sf "/usr/share/zoneinfo/$SYS_TIMEZONE" /etc/localtime
hwclock --systohc 2>/dev/null || true

# 2. Locale and Keyboard
echo "-> Configuring locales and keyboard keymap..."
sed -i 's/^#en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen
locale-gen
echo "LANG=en_US.UTF-8" > /etc/locale.conf
echo "KEYMAP=$KEYMAP" > /etc/vconsole.conf

# 3. Hostname and Hosts
echo "-> Configuring hostname ($SYS_HOSTNAME) and network hosts..."
echo "$SYS_HOSTNAME" > /etc/hostname
cat << EOF > /etc/hosts
127.0.0.1   localhost
::1         localhost
127.0.1.1   ${SYS_HOSTNAME}.localdomain ${SYS_HOSTNAME}
EOF

# 4. Target Pacman Configuration ([multilib], ParallelDownloads, Color)
echo "-> Configuring target /etc/pacman.conf..."
if grep -q "#\[multilib\]" /etc/pacman.conf; then
    sed -i "/\[multilib\]/,/Include/ s/^#//" /etc/pacman.conf
elif ! grep -q "\[multilib\]" /etc/pacman.conf; then
    cat << 'EOF' >> /etc/pacman.conf

[multilib]
Include = /etc/pacman.d/mirrorlist
EOF
fi
sed -i 's/^#Color/Color/' /etc/pacman.conf || true
sed -i 's/^#ParallelDownloads.*/ParallelDownloads = 10/' /etc/pacman.conf || true
if ! grep -q "^ParallelDownloads" /etc/pacman.conf; then
    sed -i '/\[options\]/a ParallelDownloads = 10' /etc/pacman.conf || true
fi

echo "-> Synchronizing package databases..."
pacman -Sy --noconfirm

# 5. User Creation & Privileges
echo "-> Creating primary user '$SYS_USER'..."
for grp in wheel libvirt kvm docker video input audio; do
    groupadd -f "$grp"
done

if ! id "$SYS_USER" >/dev/null 2>&1; then
    useradd -m -G wheel,libvirt,kvm,docker,video,input -s /bin/zsh "$SYS_USER"
else
    usermod -aG wheel,libvirt,kvm,docker,video,input -s /bin/zsh "$SYS_USER"
fi

# Enable sudo for wheel group with password prompt
echo "-> Granting sudo permissions to %wheel group..."
mkdir -p /etc/sudoers.d
echo "%wheel ALL=(ALL:ALL) ALL" > /etc/sudoers.d/10-wheel
chmod 440 /etc/sudoers.d/10-wheel
visudo -cf /etc/sudoers.d/10-wheel

# Set Passwords
echo "-> Setting user and root passwords..."
echo "${SYS_USER}:${SYS_USER_PASS}" | chpasswd
echo "root:${SYS_ROOT_PASS}" | chpasswd

# 6. Hardware Probing & Driver Selection
echo "-> Detecting hardware platform..."
CPU_VENDOR="Generic"
CPU_MODEL=$(lscpu 2>/dev/null | grep "Model name:" | sed 's/Model name:[ \t]*//' || echo "x86_64 CPU")
if grep -q "AuthenticAMD" /proc/cpuinfo; then
    CPU_VENDOR="AMD"
    echo "-> AMD CPU detected. Installing amd-ucode..."
    pacman -S --needed --noconfirm amd-ucode
    mkdir -p /etc/modprobe.d
    echo "options kvm_amd nested=1" > /etc/modprobe.d/kvm.conf
elif grep -q "GenuineIntel" /proc/cpuinfo; then
    CPU_VENDOR="Intel"
    echo "-> Intel CPU detected. Installing intel-ucode..."
    pacman -S --needed --noconfirm intel-ucode
    mkdir -p /etc/modprobe.d
    echo "options kvm_intel nested=1" > /etc/modprobe.d/kvm.conf
fi

IS_VM="false"
VIRT_TYPE=$(systemd-detect-virt 2>/dev/null || echo "none")
if [[ "$VIRT_TYPE" != "none" ]]; then
    IS_VM="true"
    echo "-> Virtual machine detected ($VIRT_TYPE)."
fi

# GPU Detection
GPU_DRIVER="mesa"
GPU_MODEL=$(lspci -k 2>/dev/null | grep -EA3 'VGA|3D|Display' | head -n 1 || echo "Unknown GPU")
echo "-> Detected GPU: $GPU_MODEL"

NVIDIA_DETECTED="false"
if lspci -k 2>/dev/null | grep -Ei 'VGA|3D|Display' | grep -qi 'NVIDIA'; then
    NVIDIA_DETECTED="true"
fi

if [[ "$NVIDIA_DETECTED" == "true" ]]; then
    if lspci -k 2>/dev/null | grep -Ei 'VGA|3D|Display' | grep -qiE 'RTX|GTX 16|TU10|TU11|GA10|AD10'; then
        echo "-> Modern NVIDIA Turing+ GPU detected. Installing nvidia-open-dkms stack..."
        GPU_DRIVER="nvidia-open-dkms"
        pacman -S --needed --noconfirm nvidia-open-dkms nvidia-utils lib32-nvidia-utils egl-wayland linux-headers
    else
        echo -e "\e[1;33m-> NOTE: Detected legacy Maxwell/Pascal NVIDIA GPU.\e[0m"
        echo "   Upstream nvidia-open-dkms supports Turing and newer. For legacy cards,"
        echo "   install 'nvidia-580xx-dkms' from AUR via yay after booting."
        echo "   Falling back safely to open-source mesa/nouveau so the system boots reliably."
        GPU_DRIVER="mesa/nouveau (legacy NVIDIA)"
        pacman -S --needed --noconfirm mesa lib32-mesa
    fi
elif lspci -k 2>/dev/null | grep -Ei 'VGA|3D|Display' | grep -qi 'AMD|Advanced Micro Devices|Radeon'; then
    echo "-> AMD Radeon GPU detected. Installing open-source AMDGPU stack..."
    GPU_DRIVER="amdgpu (vulkan-radeon)"
    pacman -S --needed --noconfirm mesa lib32-mesa vulkan-radeon lib32-vulkan-radeon xf86-video-amdgpu
elif lspci -k 2>/dev/null | grep -Ei 'VGA|3D|Display' | grep -qi 'Intel'; then
    echo "-> Intel Graphics detected. Installing Intel Media & Vulkan stack..."
    GPU_DRIVER="intel (vulkan-intel)"
    pacman -S --needed --noconfirm mesa lib32-mesa vulkan-intel lib32-vulkan-intel intel-media-driver
else
    echo "-> Generic display controller / VM graphics detected. Installing mesa..."
    pacman -S --needed --noconfirm mesa lib32-mesa
fi

if [[ "$IS_VM" == "true" ]]; then
    case "$VIRT_TYPE" in
        kvm|qemu)
            pacman -S --needed --noconfirm qemu-guest-agent || true
            systemctl enable qemu-guest-agent 2>/dev/null || true
            ;;
        oracle)
            pacman -S --needed --noconfirm virtualbox-guest-utils || true
            systemctl enable vboxservice 2>/dev/null || true
            ;;
        vmware)
            pacman -S --needed --noconfirm open-vm-tools || true
            systemctl enable vmtoolsd 2>/dev/null || true
            ;;
    esac
fi

# Bluetooth Probing
BLUETOOTH_PRESENT="false"
if lspci 2>/dev/null | grep -qi 'bluetooth' || lsusb 2>/dev/null | grep -qi 'bluetooth'; then
    BLUETOOTH_PRESENT="true"
fi

# 7. Complete Software Stack Installation
echo "-> Installing complete software ecosystem (Core + Hyprland + Audio + Apps)..."
pacman -S --needed --noconfirm \
    btrfs-progs \
    snapper \
    snap-pac \
    grub-btrfs \
    inotify-tools \
    zram-generator \
    networkmanager \
    network-manager-applet \
    reflector \
    pacman-contrib \
    grub \
    efibootmgr \
    git \
    curl \
    wget \
    openssh \
    man-db \
    man-pages \
    hyprland \
    uwsm \
    waybar \
    rofi \
    hyprlock \
    hypridle \
    hyprpolkitagent \
    swaync \
    cmake \
    meson \
    cpio \
    pkgconf \
    sushi \
    ydotool \
    wtype \
    xdg-desktop-portal-hyprland \
    xdg-desktop-portal-gtk \
    xdg-utils \
    xdg-user-dirs \
    xorg-xwayland \
    qt5-wayland \
    qt6-wayland \
    grim \
    slurp \
    satty \
    wl-clipboard \
    cliphist \
    nwg-look \
    pipewire \
    pipewire-pulse \
    pipewire-alsa \
    pipewire-jack \
    wireplumber \
    pavucontrol \
    brightnessctl \
    swayosd \
    playerctl \
    power-profiles-daemon \
    gst-plugins-good \
    gst-plugins-bad \
    gst-plugins-ugly \
    chromium \
    thunar \
    tumbler \
    ffmpegthumbnailer \
    gvfs \
    gvfs-mtp \
    udisks2 \
    ntfs-3g \
    file-roller \
    unzip \
    7zip \
    alacritty \
    mpv \
    imv \
    zathura \
    zathura-pdf-mupdf \
    flatpak \
    papirus-icon-theme \
    adw-gtk-theme \
    gnome-themes-extra \
    gsettings-desktop-schemas \
    python-gobject \
    qt5ct \
    qt6ct \
    noto-fonts \
    noto-fonts-cjk \
    noto-fonts-emoji \
    ttf-jetbrains-mono-nerd \
    ttf-liberation \
    otf-font-awesome \
    ttf-firacode-nerd \
    fontconfig \
    qt6-svg \
    qt6-virtualkeyboard \
    qt6-multimedia \
    qt6-multimedia-ffmpeg \
    qt6-declarative \
    qt6-5compat \
    code \
    awww \
    swaybg \
    jq \
    zsh \
    neovim \
    btop \
    fastfetch \
    eza \
    bat \
    fzf \
    zoxide \
    ripgrep \
    fd \
    tealdeer \
    sddm \
    qemu-desktop \
    libvirt \
    virt-manager \
    virt-viewer \
    dnsmasq \
    iptables \
    edk2-ovmf \
    swtpm \
    openbsd-netcat \
    dmidecode \
    virtiofsd \
    firewalld \
    docker \
    docker-compose \
    freerdp \
    bluez \
    bluez-utils \
    blueman

# 8. Configure mkinitcpio
echo "-> Configuring /etc/mkinitcpio.conf..."
if [[ "$GPU_DRIVER" == "nvidia-open-dkms" ]]; then
    sed -i 's/^MODULES=.*/MODULES=(btrfs nvidia nvidia_modeset nvidia_uvm nvidia_drm)/' /etc/mkinitcpio.conf
else
    sed -i 's/^MODULES=.*/MODULES=(btrfs)/' /etc/mkinitcpio.conf
fi
mkinitcpio -P

# 9. Snapper & grub-btrfs Configuration (Run BEFORE grub-mkconfig!)
echo "-> Initializing Snapper root config and linking @snapshots subvolume..."
# Clean any auto-created snapshots directory/subvolume
umount /.snapshots 2>/dev/null || true
rm -rf /.snapshots
snapper --no-dbus -c root create-config /
btrfs subvolume delete /.snapshots 2>/dev/null || true
rm -rf /.snapshots
mkdir -p /.snapshots
mount -a || true
chmod 750 /.snapshots

# Set Snapper timeline retention limits
sed -i 's/^TIMELINE_LIMIT_HOURLY=.*/TIMELINE_LIMIT_HOURLY="5"/' /etc/snapper/configs/root
sed -i 's/^TIMELINE_LIMIT_DAILY=.*/TIMELINE_LIMIT_DAILY="7"/' /etc/snapper/configs/root
sed -i 's/^TIMELINE_LIMIT_WEEKLY=.*/TIMELINE_LIMIT_WEEKLY="2"/' /etc/snapper/configs/root
sed -i 's/^TIMELINE_LIMIT_MONTHLY=.*/TIMELINE_LIMIT_MONTHLY="0"/' /etc/snapper/configs/root
sed -i 's/^TIMELINE_LIMIT_YEARLY=.*/TIMELINE_LIMIT_YEARLY="0"/' /etc/snapper/configs/root
sed -i "s/^ALLOW_USERS=.*/ALLOW_USERS=\"${SYS_USER}\"/" /etc/snapper/configs/root
sed -i 's/^SYNC_ACL=.*/SYNC_ACL="yes"/' /etc/snapper/configs/root

# 10. Configure and Install GRUB UEFI
echo "-> Installing and configuring GRUB bootloader..."
grub-install --target=x86_64-efi --efi-directory=/boot/efi --bootloader-id=GRUB --recheck

if [[ "$GPU_DRIVER" == "nvidia-open-dkms" ]]; then
    sed -i 's/^GRUB_CMDLINE_LINUX_DEFAULT="\(.*\)"/GRUB_CMDLINE_LINUX_DEFAULT="\1 nvidia_drm.modeset=1"/' /etc/default/grub
fi

if [[ "$IS_VM" == "true" ]]; then
    echo "-> Configuring serial console for VM diagnostics..."
    sed -i 's/^GRUB_CMDLINE_LINUX_DEFAULT="\(.*\)"/GRUB_CMDLINE_LINUX_DEFAULT="\1 console=tty0 console=ttyS0,115200"/' /etc/default/grub
    echo 'GRUB_TERMINAL="console serial"' >> /etc/default/grub
    echo 'GRUB_SERIAL_COMMAND="serial --speed=115200 --unit=0 --word=8 --parity=no --stop=1"' >> /etc/default/grub
fi

grub-mkconfig -o /boot/grub/grub.cfg

# 11. Virtualization & Firewall Configuration
echo "-> Configuring KVM / Libvirt permissions and default network..."
sed -i 's/^#unix_sock_group = "libvirt"/unix_sock_group = "libvirt"/' /etc/libvirt/libvirtd.conf 2>/dev/null || true
sed -i 's/^#unix_sock_rw_perms = "0770"/unix_sock_rw_perms = "0770"/' /etc/libvirt/libvirtd.conf 2>/dev/null || true

# Set user and group in qemu.conf
sed -i "s/^#user = \"root\"/user = \"$SYS_USER\"/" /etc/libvirt/qemu.conf 2>/dev/null || true
sed -i 's/^#group = \"root\"/group = \"libvirt\"/' /etc/libvirt/qemu.conf 2>/dev/null || true

# Autostart default NAT network
mkdir -p /etc/libvirt/qemu/networks/autostart
ln -sf /etc/libvirt/qemu/networks/default.xml /etc/libvirt/qemu/networks/autostart/default.xml 2>/dev/null || true

# Network firewall backend
mkdir -p /etc/libvirt
cat << 'EOF' > /etc/libvirt/network.conf
firewall_backend = "iptables"
EOF

# Ensure virbr0 / libvirt and docker coexist cleanly in firewalld
echo "-> Configuring firewalld zones for KVM (virbr0) and Docker (docker0)..."
# Ensure UFW is disabled and masked to prevent dual firewall conflicts
systemctl disable ufw.service 2>/dev/null || true
systemctl mask ufw.service 2>/dev/null || true

mkdir -p /etc/firewalld/zones
cat << 'EOF' > /etc/firewalld/zones/libvirt.xml
<?xml version="1.0" encoding="utf-8"?>
<zone target="ACCEPT">
  <short>libvirt</short>
  <description>Zone for libvirt virtual machine traffic</description>
  <interface name="virbr0"/>
  <forward/>
</zone>
EOF

cat << 'EOF' > /etc/firewalld/zones/trusted.xml
<?xml version="1.0" encoding="utf-8"?>
<zone target="ACCEPT">
  <short>Trusted</short>
  <description>All network connections are accepted.</description>
  <interface name="docker0"/>
</zone>
EOF

# 12. Optional Chaotic-AUR Binary Cache + AUR Helper (yay-bin)
echo "-> Configuring optional Chaotic-AUR binary cache for faster AUR installs..."
if ! grep -q '^\[chaotic-aur\]' /etc/pacman.conf; then
    if pacman-key --recv-key 3056513887B78AEB --keyserver keyserver.ubuntu.com >/dev/null 2>&1 \
        && pacman-key --lsign-key 3056513887B78AEB >/dev/null 2>&1 \
        && pacman -U --noconfirm 'https://cdn-mirror.chaotic.cx/chaotic-aur/chaotic-keyring.pkg.tar.zst' >/dev/null 2>&1 \
        && pacman -U --noconfirm 'https://cdn-mirror.chaotic.cx/chaotic-aur/chaotic-mirrorlist.pkg.tar.zst' >/dev/null 2>&1; then
        printf '\n[chaotic-aur]\nInclude = /etc/pacman.d/chaotic-mirrorlist\n' >> /etc/pacman.conf
        pacman -Sy --noconfirm >/dev/null 2>&1 || true
        pacman -S --needed --noconfirm nordic-theme waypaper oh-my-posh-bin btrfs-assistant 2>/dev/null || true
    else
        echo "Warning: Chaotic-AUR unavailable, falling back to AUR source builds via yay."
    fi
fi

echo "-> Granting temporary NOPASSWD sudo for AUR builds..."
echo "${SYS_USER} ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/99-temp-aur-build
chmod 440 /etc/sudoers.d/99-temp-aur-build

echo "-> Compiling and installing yay-bin as user '$SYS_USER'..."
su - "$SYS_USER" -c "
    git clone https://aur.archlinux.org/yay-bin.git /tmp/yay-bin
    cd /tmp/yay-bin
    makepkg -si --noconfirm
    rm -rf /tmp/yay-bin
" || true

# Install remaining AUR aesthetic packages via yay (fast no-op if already cached from Chaotic-AUR)
echo "-> Installing AUR packages (btrfs-assistant, oh-my-posh-bin, waypaper, nordic-theme)..."
su - "$SYS_USER" -c "yay -S --needed --noconfirm btrfs-assistant oh-my-posh-bin waypaper nordic-theme" || true

# Install Layan-white-cursors (no-border white cursor) directly from upstream
echo "-> Installing Layan-white-cursors theme..."
CURSOR_TMP_DIR=$(mktemp -d)
if git clone --depth=1 https://github.com/vinceliuice/Layan-cursors.git "$CURSOR_TMP_DIR" 2>/dev/null; then
    mkdir -p /usr/share/icons/Layan-white-cursors /usr/share/icons/default
    cp -r "$CURSOR_TMP_DIR/dist-white/." /usr/share/icons/Layan-white-cursors/
    cat << 'EOF' > /usr/share/icons/default/index.theme
[Icon Theme]
Inherits=Layan-white-cursors
EOF
fi
rm -rf "$CURSOR_TMP_DIR"

rm -f /etc/sudoers.d/99-temp-aur-build

if ! command -v oh-my-posh >/dev/null 2>&1; then
    echo "-> Installing Oh My Posh via official binary..."
    curl -fsSL https://ohmyposh.dev/install.sh | bash -s -- -d /usr/local/bin || true
fi

# 13. Install Antigravity CLI (agy) as non-root user
echo "-> Installing Antigravity CLI (agy) for user '$SYS_USER'..."
su - "$SYS_USER" -c "
    curl -fsSL https://antigravity.google/cli/install.sh | bash
" || true

# 14. Deploy Helper Scripts and Desktop entries
echo "-> Installing helper scripts and desktop entries..."
install -m 755 "${STAGE_DIR}/scripts/windows-vm" /usr/local/bin/windows-vm
install -m 755 "${STAGE_DIR}/scripts/bing-wallpaper" /usr/local/bin/bing-wallpaper
install -m 755 "${STAGE_DIR}/scripts/powermenu" /usr/local/bin/powermenu
install -m 755 "${STAGE_DIR}/scripts/volume-popup" /usr/local/bin/volume-popup
install -m 755 "${STAGE_DIR}/scripts/time-machine" /usr/local/bin/time-machine
install -m 755 "${STAGE_DIR}/scripts/desktop-xray" /usr/local/bin/desktop-xray
install -m 755 "${STAGE_DIR}/scripts/display-settings" /usr/local/bin/display-settings
install -m 644 "${STAGE_DIR}/assets/windows-vm.desktop" /usr/share/applications/windows-vm.desktop
install -m 644 "${STAGE_DIR}/assets/windows-vm-install.desktop" /usr/share/applications/windows-vm-install.desktop

# 15. Configure SDDM Astronaut Theme and User Avatar
echo "-> Installing and configuring Keyitdev/sddm-astronaut-theme..."
mkdir -p /usr/share/sddm/themes
if [ ! -d "/usr/share/sddm/themes/sddm-astronaut-theme" ]; then
    git clone --depth=1 https://github.com/Keyitdev/sddm-astronaut-theme.git /usr/share/sddm/themes/sddm-astronaut-theme 2>/dev/null || true
fi

if [ -d "/usr/share/sddm/themes/sddm-astronaut-theme/Fonts" ]; then
    mkdir -p /usr/share/fonts/sddm-astronaut
    cp -r /usr/share/sddm/themes/sddm-astronaut-theme/Fonts/* /usr/share/fonts/sddm-astronaut/
    fc-cache -fv >/dev/null 2>&1 || true
fi

mkdir -p /etc/sddm.conf.d
cat << 'EOF' > /etc/sddm.conf.d/theme.conf
[Theme]
Current=sddm-astronaut-theme

[General]
InputMethod=qtvirtualkeyboard
EOF

# Install Nordic Arch user avatar for SDDM
mkdir -p /usr/share/sddm/faces
if [ -f "${STAGE_DIR}/assets/face.png" ]; then
    cp "${STAGE_DIR}/assets/face.png" "/usr/share/sddm/faces/${SYS_USER}.face.icon"
    chmod 644 "/usr/share/sddm/faces/${SYS_USER}.face.icon"
fi

# 16. Deploy Dotfiles to Target User & Skeleton
echo "-> Deploying Nordic / OneDark dotfiles..."
USER_HOME="/home/${SYS_USER}"
mkdir -p "${USER_HOME}/.config"
mkdir -p "/etc/skel/.config"

# Copy configs (includes xdg-desktop-portal, chromium-flags.conf, Code - OSS, gtk, qt5ct, qt6ct)
cp -r "${STAGE_DIR}/configs/"* "${USER_HOME}/.config/"
cp "${STAGE_DIR}/configs/.zshrc" "${USER_HOME}/.zshrc"
cp "${STAGE_DIR}/configs/.gtkrc-2.0" "${USER_HOME}/.gtkrc-2.0"

# Also populate /etc/skel
cp -r "${STAGE_DIR}/configs/"* /etc/skel/.config/
cp "${STAGE_DIR}/configs/.zshrc" /etc/skel/.zshrc
cp "${STAGE_DIR}/configs/.gtkrc-2.0" /etc/skel/.gtkrc-2.0

# Install system-wide Nordic palettes for Qt5/Qt6 (zero hardcoded user paths)
install -Dm644 "${STAGE_DIR}/configs/qt5ct/colors/nordic.conf" /usr/share/qt5ct/colors/nordic.conf
install -Dm644 "${STAGE_DIR}/configs/qt6ct/colors/nordic.conf" /usr/share/qt6ct/colors/nordic.conf

# Resolve available dark GTK theme across GTK2/3/4
GTK_ACTIVE_THEME="adw-gtk3-dark"
[[ -d "/usr/share/themes/Nordic" ]] && GTK_ACTIVE_THEME="Nordic"
sed -i "s|^gtk-theme-name=.*|gtk-theme-name=${GTK_ACTIVE_THEME}|" "${USER_HOME}/.config/gtk-3.0/settings.ini" "${USER_HOME}/.config/gtk-4.0/settings.ini" /etc/skel/.config/gtk-3.0/settings.ini /etc/skel/.config/gtk-4.0/settings.ini 2>/dev/null || true
sed -i "s|^gtk-theme-name=.*|gtk-theme-name=\"${GTK_ACTIVE_THEME}\"|" "${USER_HOME}/.gtkrc-2.0" /etc/skel/.gtkrc-2.0 2>/dev/null || true

# User face avatar
if [ -f "${STAGE_DIR}/assets/face.png" ]; then
    cp "${STAGE_DIR}/assets/face.png" "${USER_HOME}/.face.icon"
    cp "${STAGE_DIR}/assets/face.png" "/etc/skel/.face.icon"
fi

# Deploy single canonical wallpaper and Bing wallpaper offline default
mkdir -p /usr/share/backgrounds/arch-hyprland "${USER_HOME}/Pictures/Wallpapers/bing" /etc/skel/Pictures/Wallpapers/bing
if [ -f "${STAGE_DIR}/assets/wallpaper.png" ]; then
    cp "${STAGE_DIR}/assets/wallpaper.png" /usr/share/backgrounds/arch-hyprland/wallpaper.png
    cp "${STAGE_DIR}/assets/wallpaper.png" "${USER_HOME}/Pictures/Wallpapers/bing/default.png"
    cp "${STAGE_DIR}/assets/wallpaper.png" "/etc/skel/Pictures/Wallpapers/bing/default.png"
fi
ln -sf "${USER_HOME}/Pictures/Wallpapers/bing/default.png" "${USER_HOME}/.config/hypr/current-wallpaper.jpg" 2>/dev/null || true
ln -sf "/etc/skel/Pictures/Wallpapers/bing/default.png" "/etc/skel/.config/hypr/current-wallpaper.jpg" 2>/dev/null || true

# User systemd service & timer for bing-wallpaper
mkdir -p "${USER_HOME}/.config/systemd/user/timers.target.wants"
mkdir -p "/etc/skel/.config/systemd/user/timers.target.wants"
cp "${STAGE_DIR}/configs/systemd/user/bing-wallpaper."* "${USER_HOME}/.config/systemd/user/"
cp "${STAGE_DIR}/configs/systemd/user/bing-wallpaper."* "/etc/skel/.config/systemd/user/"
ln -sf "${USER_HOME}/.config/systemd/user/bing-wallpaper.timer" "${USER_HOME}/.config/systemd/user/timers.target.wants/bing-wallpaper.timer" 2>/dev/null || true
ln -sf "/etc/skel/.config/systemd/user/bing-wallpaper.timer" "/etc/skel/.config/systemd/user/timers.target.wants/bing-wallpaper.timer" 2>/dev/null || true

# Ensure all config scripts are executable
find "${USER_HOME}/.config" "/etc/skel/.config" -type f -name "*.sh" -exec chmod 755 {} + 2>/dev/null || true

# Rebuild fontconfig cache cleanly
fc-cache -fv >/dev/null 2>&1 || true

# Hardware cursor and GPU overrides for Hyprland (Lua)
if [[ "$GPU_DRIVER" == "nvidia-open-dkms" ]]; then
    echo "-> Writing NVIDIA overrides to hardware.lua..."
    cat << 'EOF' > "${USER_HOME}/.config/hypr/hardware.lua"
return {
    no_hardware_cursors = true,
    env = {
        LIBVA_DRIVER_NAME = "nvidia",
        __GLX_VENDOR_LIBRARY_NAME = "nvidia",
        NVD_BACKEND = "direct",
    },
}
EOF
    cp "${USER_HOME}/.config/hypr/hardware.lua" /etc/skel/.config/hypr/hardware.lua
elif [[ "$IS_VM" == "true" ]]; then
    echo "-> Enabling no_hardware_cursors in hardware.lua for virtual machine..."
    cat << 'EOF' > "${USER_HOME}/.config/hypr/hardware.lua"
return {
    no_hardware_cursors = true,
    env = {},
}
EOF
    cp "${USER_HOME}/.config/hypr/hardware.lua" /etc/skel/.config/hypr/hardware.lua
fi

# 16. Generate Dynamic GEMINI.md Blueprint & Install arch-troubleshooter Skill
echo "-> Generating ~/.gemini/GEMINI.md blueprint and self-healing skill..."
mkdir -p "${USER_HOME}/.gemini/config/skills/arch-troubleshooter"

if [[ -f "${STAGE_DIR}/.gemini/GEMINI.md.template" ]]; then
    KERNEL_VER=$(uname -r)
    sed \
        -e "s/{{ARCH}}/x86_64/g" \
        -e "s/{{KERNEL_VERSION}}/$KERNEL_VER/g" \
        -e "s/{{CPU_VENDOR}}/$CPU_VENDOR/g" \
        -e "s/{{CPU_MODEL}}/$CPU_MODEL/g" \
        -e "s/{{GPU_MODEL}}/$GPU_MODEL/g" \
        -e "s/{{GPU_DRIVER}}/$GPU_DRIVER/g" \
        -e "s/{{DISK_TYPE}}/$STORAGE_TYPE/g" \
        -e "s|{{TARGET_DISK}}|$TARGET_DISK|g" \
        -e "s|{{MOUNT_OPTS}}|$MOUNT_OPTS|g" \
        "${STAGE_DIR}/.gemini/GEMINI.md.template" > "${USER_HOME}/.gemini/GEMINI.md"
fi

if [[ -f "${STAGE_DIR}/.gemini/config/skills/arch-troubleshooter/SKILL.md" ]]; then
    cp "${STAGE_DIR}/.gemini/config/skills/arch-troubleshooter/SKILL.md" \
       "${USER_HOME}/.gemini/config/skills/arch-troubleshooter/SKILL.md"
fi

# 17. User Directory Structure & Permissions
echo "-> Initializing XDG user directories and setting ownership..."
su - "$SYS_USER" -c "xdg-user-dirs-update" || true
mkdir -p "${USER_HOME}/Pictures/Screenshots"
chown -R "${SYS_USER}:${SYS_USER}" "$USER_HOME"

# 18. Enable Essential System Services
echo "-> Enabling systemd units..."
systemctl enable NetworkManager
systemctl enable sddm
systemctl enable docker
systemctl enable libvirtd.socket
systemctl enable firewalld
systemctl enable paccache.timer
systemctl enable reflector.timer
systemctl enable grub-btrfsd
systemctl enable power-profiles-daemon
systemctl disable sshd.service 2>/dev/null || true

if [[ "$STORAGE_TYPE" == "SSD" ]]; then
    systemctl enable fstrim.timer
fi

if [[ "$BLUETOOTH_PRESENT" == "true" ]]; then
    systemctl enable bluetooth.service
fi

echo -e "\e[1;32m✓ Chroot setup completed successfully.\e[0m"
