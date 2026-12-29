#!/usr/bin/env bash
set -euo pipefail

# Fast HTTPS mirrors + disable pacman sandbox/CheckSpace quirks inside Docker
cat << 'MIR_EOF' > /etc/pacman.d/mirrorlist
Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch
Server = https://mirror.rackspace.com/archlinux/$repo/os/$arch
MIR_EOF

sed -i 's/^CheckSpace/#CheckSpace/' /etc/pacman.conf
sed -i 's/^#DisableSandbox/DisableSandbox/' /etc/pacman.conf
grep -q '^DisableSandbox' /etc/pacman.conf || sed -i '/^\[options\]/a DisableSandbox' /etc/pacman.conf

pacman-key --init
pacman-key --populate archlinux
pacman -Syu --noconfirm archiso

rm -rf /tmp/archiso /tmp/archiso-work
cp -r /usr/share/archiso/configs/releng /tmp/archiso

# Apply Docker-safe pacman.conf tweaks to the archiso profile
sed -i 's/^CheckSpace/#CheckSpace/' /tmp/archiso/pacman.conf
sed -i 's/^#DisableSandbox/DisableSandbox/' /tmp/archiso/pacman.conf
grep -q '^DisableSandbox' /tmp/archiso/pacman.conf || sed -i '/^\[options\]/a DisableSandbox' /tmp/archiso/pacman.conf

# Append desktop, audio, and open-source gaming packages (verify each exists first)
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
  gamescope
  gamemode
  mangohud
  zram-generator
  ttf-dejavu
  adwaita-icon-theme
)

for pkg in "${EXTRA_PKGS[@]}"; do
  if pacman -Si "$pkg" >/dev/null 2>&1; then
    echo "$pkg" >> /tmp/archiso/packages.x86_64
  else
    echo "WARNING: package not found in repos, skipping: $pkg"
  fi
done

# Copy repo overlay scripts (gaming-session, switch-mode, etc.)
AIROOT=/tmp/archiso/airootfs
if [ -d /workspace/overlay ]; then
  cp -a /workspace/overlay/. "$AIROOT/"
fi
mkdir -p "$AIROOT/usr/local/bin"
chmod 755 "$AIROOT/usr/local/bin/"* 2>/dev/null || true

# Create gamer user (autologin + wheel + video + audio) via sysusers.d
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

# One-shot boot script + service to set password "gamer", fix home perms, and brand OS
cat << 'INIT_EOF' > "$AIROOT/usr/local/bin/gaming-os-init"
#!/bin/sh
echo "gamer:gamer" | chpasswd
chown -R gamer:gamer /home/gamer
sed -i 's/^NAME=.*/NAME="GamingOS Lite"/' /usr/lib/os-release
sed -i 's/^PRETTY_NAME=.*/PRETTY_NAME="GamingOS Lite (Arch XFCE)"/' /usr/lib/os-release
touch /var/lib/gaming-os-init-done
INIT_EOF
chmod 755 "$AIROOT/usr/local/bin/gaming-os-init"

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
LDM_EOF
ln -sf /usr/lib/systemd/system/lightdm.service "$AIROOT/etc/systemd/system/display-manager.service"
ln -sf /usr/lib/systemd/system/graphical.target "$AIROOT/etc/systemd/system/default.target"

# zRAM + low-latency sysctl tweaks for 4 GB RAM PCs
mkdir -p "$AIROOT/etc/systemd/zram-generator.conf.d" "$AIROOT/etc/sysctl.d"
printf '[zram0]\nzram-size = min(ram, 4096)\ncompression-algorithm = zstd\n' > "$AIROOT/etc/systemd/zram-generator.conf.d/99-gaming-lite.conf"
printf 'vm.swappiness = 10\nvm.max_map_count = 2147483642\n' > "$AIROOT/etc/sysctl.d/99-gaming-lite.conf"

# Fast zstd squashfs + custom ISO name/permissions
cat << 'PROF_EOF' >> /tmp/archiso/profiledef.sh
iso_name="gaming-os-lite"
iso_label="GAMINGOS_LITE"
iso_application="GamingOS Lite Live ISO"
airootfs_image_tool_options=('-comp' 'zstd' '-Xcompression-level' '3' '-b' '1M')
file_permissions["/etc/sudoers.d/wheel"]="0:0:440"
file_permissions["/usr/local/bin/gaming-os-init"]="0:0:755"
PROF_EOF

mkarchiso -v -w /tmp/archiso-work -o /out /tmp/archiso
ls -lh /out
