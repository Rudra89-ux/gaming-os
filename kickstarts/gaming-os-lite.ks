# Fedora 45 Gaming OS - Lite Edition (XFCE + Gamescope)
lang en_US.UTF-8
keyboard us
timezone UTC
authselect select minimal
selinux --permissive
firewall --enabled
services --enabled=NetworkManager,lightdm,fstrim.timer --disabled=cups,ModemManager,bluetooth

# Bootloader & Live rootfs sizing
bootloader --location=mbr
zerombr
clearpart --all --initlabel
part / --size 8192 --fstype ext4

# Fedora 45 Repositories
url --mirrorlist=https://mirrors.fedoraproject.org/mirrorlist?repo=fedora-45&arch=x86_64
repo --name=updates --mirrorlist=https://mirrors.fedoraproject.org/mirrorlist?repo=updates-released-f45&arch=x86_64

# Live user (auto-login for live ISO; installer creates real user on disk)
user --name=liveuser --groups=wheel,video,audio --plaintext --password=""
rootpw --lock
shutdown

%packages --excludedocs
# Core & Live Installer
@core
@standard
@hardware-support
kernel
dracut-live
anaconda-live
squashfs-tools
zram-generator-defaults
NetworkManager-wifi

# Lightweight Desktop (XFCE + LightDM)
@base-x
@xfce-desktop-environment
lightdm
lightdm-gtk
pipewire
wireplumber
pipewire-pulseaudio
pipewire-alsa

# Gaming Stack (Base Open-Source Layer)
mesa-dri-drivers
mesa-vulkan-drivers
vulkan-loader
gamescope
gamemode
mangohud
wine
winetricks

# Strip XFCE bloat to save RAM & ISO size
-claws-mail
-pidgin
-abiword
-gnumeric
-pragha
-asunder
-parole
-xfburn
-geany
-orca
-speech-dispatcher
%end

%post --nochroot --erroronfail
# Copy custom session scripts & configs from repo overlay into the image
cp -a /workspace/overlay/* "$INSTALL_ROOT/"
%end

%post --erroronfail
chmod +x /usr/local/bin/gaming-session /usr/local/bin/switch-mode

# Custom OS branding (replace with your chosen OS name later)
sed -i 's/^NAME=.*/NAME="GamingOS Lite"/' /usr/lib/os-release
sed -i 's/^PRETTY_NAME=.*/PRETTY_NAME="GamingOS Lite 45 (XFCE)"/' /usr/lib/os-release

# Configure LightDM auto-login for Live ISO into XFCE (switchable to gaming-mode)
sed -i 's/^#autologin-user=.*/autologin-user=liveuser/' /etc/lightdm/lightdm.conf
sed -i 's/^#autologin-user-timeout=.*/autologin-user-timeout=0/' /etc/lightdm/lightdm.conf
sed -i 's/^#user-session=.*/user-session=xfce/' /etc/lightdm/lightdm.conf

# Passwordless sudo for liveuser during live session
echo "liveuser ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/liveuser
chmod 440 /etc/sudoers.d/liveuser

# Aggressive zRAM for 4 GB RAM machines (zstd swap in RAM)
mkdir -p /etc/systemd/zram-generator.conf.d
cat << 'EOF' > /etc/systemd/zram-generator.conf.d/99-gaming-lite.conf
[zram0]
zram-size = min(ram, 4096)
compression-algorithm = zstd
EOF

# Low-latency sysctl tweaks for gaming
cat << 'EOF' > /etc/sysctl.d/99-gaming-lite.conf
vm.swappiness = 10
vm.max_map_count = 2147483642
EOF

# Show desktop installer shortcut on Live Desktop
mkdir -p /home/liveuser/Desktop
if [ -f /usr/share/applications/liveinst.desktop ]; then
  cp /usr/share/applications/liveinst.desktop /home/liveuser/Desktop/
  chmod +x /home/liveuser/Desktop/liveinst.desktop
fi
chown -R liveuser:liveuser /home/liveuser
%end
