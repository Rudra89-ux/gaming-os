#!/usr/bin/env bash
set -euo pipefail

# Fast HTTPS mirrors + Docker-safe pacman config + multilib enabled
cat << 'MIR_EOF' > /etc/pacman.d/mirrorlist
Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch
Server = https://mirror.rackspace.com/archlinux/$repo/os/$arch
MIR_EOF

enable_pacman_opts() {
  local conf="$1"
  sed -i 's/^CheckSpace/#CheckSpace/' "$conf"
  sed -i 's/^#DisableSandbox/DisableSandbox/' "$conf"
  grep -q '^DisableSandbox' "$conf" || sed -i '/^\[options\]/a DisableSandbox' "$conf"
  sed -i '/^#\[multilib\]/,+1 s/^#//' "$conf"
  if ! grep -q '^\[multilib\]' "$conf"; then
    printf '\n[multilib]\nInclude = /etc/pacman.d/mirrorlist\n' >> "$conf"
  fi
}

enable_pacman_opts /etc/pacman.conf

pacman-key --init
pacman-key --populate archlinux
pacman -Syu --noconfirm archiso

rm -rf /tmp/archiso /tmp/archiso-work
cp -r /usr/share/archiso/configs/releng /tmp/archiso
enable_pacman_opts /tmp/archiso/pacman.conf

# Core Desktop, Gaming Mode UI, Dark Branding, and 64/32-bit Compatibility Stack
EXTRA_PKGS=(
  sudo
  xorg-server
  xorg-xinit
  xf86-input-libinput
  xfwm4
  xfce4-session
  xfce4-panel
  xfdesktop
  xfce4-settings
  xfce4-terminal
  xfce4-appfinder
  thunar
  lightdm
  lightdm-gtk-greeter
  pipewire
  pipewire-pulse
  pipewire-alsa
  wireplumber
  mesa
  vulkan-radeon
  vulkan-intel
  vulkan-swrast
  vulkan-icd-loader
  lib32-mesa
  lib32-vulkan-radeon
  lib32-vulkan-intel
  lib32-vulkan-icd-loader
  lib32-alsa-plugins
  lib32-libpulse
  gamescope
  gamemode
  lib32-gamemode
  mangohud
  lib32-mangohud
  wine
  winetricks
  vkd3d
  lib32-vkd3d
  steam
  python
  python-gobject
  gtk3
  curl
  jq
  cabextract
  unzip
  zram-generator
  ttf-dejavu
  inter-font
  arc-gtk-theme
  papirus-icon-theme
  adwaita-icon-theme
)

for pkg in "${EXTRA_PKGS[@]}"; do
  if pacman -Si "$pkg" >/dev/null 2>&1; then
    echo "$pkg" >> /tmp/archiso/packages.x86_64
  else
    echo "WARNING: package not found in repos, skipping: $pkg"
  fi
done

# Copy repo overlay (UI, scripts, dark XFCE config, wallpaper, desktop entries)
AIROOT=/tmp/archiso/airootfs
if [ -d /workspace/overlay ]; then
  cp -a /workspace/overlay/. "$AIROOT/"
fi
mkdir -p "$AIROOT/usr/local/bin"

# Custom hostname & clean /etc/hosts (replaces "archiso")
echo "gamingos-lite" > "$AIROOT/etc/hostname"
cat << 'HOST_EOF' > "$AIROOT/etc/hosts"
127.0.0.1   localhost
::1         localhost
127.0.1.1   gamingos-lite.localdomain gamingos-lite
HOST_EOF

# Create gamer user (autologin + wheel + video + audio)
mkdir -p "$AIROOT/etc/sysusers.d" "$AIROOT/etc/tmpfiles.d" "$AIROOT/home/gamer"
cat << 'SYS_EOF' > "$AIROOT/etc/sysusers.d/gamer.conf"
u gamer 1000 "Gamer" /home/gamer /bin/bash
g autologin -
m gamer autologin
m gamer wheel
m gamer video
m gamer audio
SYS_EOF
echo "d /home/gamer 0750 gamer gamer -" > "$AIROOT/etc/tmpfiles.d/gamer.conf"

# Passwordless sudo for wheel
mkdir -p "$AIROOT/etc/sudoers.d"
echo "%wheel ALL=(ALL:ALL) NOPASSWD: ALL" > "$AIROOT/etc/sudoers.d/wheel"

# One-shot boot init: password, home permissions, desktop launcher exec bit, OS branding
cat << 'INIT_EOF' > "$AIROOT/usr/local/bin/gaming-os-init"
#!/bin/sh
echo "gamer:gamer" | chpasswd
chown -R gamer:gamer /home/gamer
chmod 755 /home/gamer/Desktop/*.desktop 2>/dev/null || true
sed -i 's/^NAME=.*/NAME="GamingOS Lite"/' /usr/lib/os-release
sed -i 's/^PRETTY_NAME=.*/PRETTY_NAME="GamingOS Lite (Arch XFCE)"/' /usr/lib/os-release
touch /var/lib/gaming-os-init-done
INIT_EOF

mkdir -p "$AIROOT/etc/systemd/system/multi-user.target.wants"
cat << 'SVC_EOF' > "$AIROOT/etc/systemd/system/gaming-user-setup.service"
[Unit]
Description=Initialize GamingOS Lite live user and branding
Before=display-manager.service
ConditionPathExists=!/var/lib/gaming-os-init-done

[Service]
Type=oneshot
ExecStart=/usr/local/bin/gaming-os-init
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
SVC_EOF
ln -sf /etc/systemd/system/gaming-user-setup.service \
  "$AIROOT/etc/systemd/system/multi-user.target.wants/gaming-user-setup.service"

# LightDM auto-login into XFCE + graphical boot target
mkdir -p "$AIROOT/etc/lightdm/lightdm.conf.d"
cat << 'LDM_EOF' > "$AIROOT/etc/lightdm/lightdm.conf.d/10-gaming-os.conf"
[Seat:*]
autologin-user=gamer
autologin-user-timeout=0
user-session=xfce
autologin-session=xfce
LDM_EOF
ln -sf /usr/lib/systemd/system/lightdm.service "$AIROOT/etc/systemd/system/display-manager.service"
ln -sf /usr/lib/systemd/system/graphical.target "$AIROOT/etc/systemd/system/default.target"

# Trim slow live-boot wait service (~8s saved)
ln -sf /dev/null "$AIROOT/etc/systemd/system/systemd-time-wait-sync.service"

# zRAM + low-latency sysctl tweaks for 4 GB RAM machines
mkdir -p "$AIROOT/etc/systemd/zram-generator.conf.d" "$AIROOT/etc/sysctl.d"
printf '[zram0]\nzram-size = min(ram, 4096)\ncompression-algorithm = zstd\n' > "$AIROOT/etc/systemd/zram-generator.conf.d/99-gaming-lite.conf"
printf 'vm.swappiness = 10\nvm.max_map_count = 2147483642\n' > "$AIROOT/etc/sysctl.d/99-gaming-lite.conf"

# Fast zstd squashfs + locked permissions for every custom script
cat << 'PROF_EOF' >> /tmp/archiso/profiledef.sh
iso_name="gaming-os-lite"
iso_label="GAMINGOS_LITE"
iso_application="GamingOS Lite Live ISO"
airootfs_image_tool_options=('-comp' 'zstd' '-Xcompression-level' '3' '-b' '1M')
file_permissions["/etc/sudoers.d/wheel"]="0:0:440"
file_permissions["/usr/local/bin/gaming-os-init"]="0:0:755"
file_permissions["/usr/local/bin/gaming-session"]="0:0:755"
file_permissions["/usr/local/bin/gaming-session-compat"]="0:0:755"
file_permissions["/usr/local/bin/switch-mode"]="0:0:755"
file_permissions["/usr/local/bin/gamingos-shell"]="0:0:755"
file_permissions["/usr/local/bin/gamingos-compat"]="0:0:755"
PROF_EOF

mkarchiso -v -w /tmp/archiso-work -o /out /tmp/archiso
ls -lh /out
