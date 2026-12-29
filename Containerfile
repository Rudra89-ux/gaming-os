FROM quay.io/fedora/fedora-bootc:latest

# Install minimal XFCE desktop, audio, and open-source gaming stack
RUN dnf -y install --setopt=install_weak_deps=False --skip-unavailable \
    xorg-x11-server-Xorg \
    xorg-x11-drv-libinput \
    xorg-x11-xinit \
    xfwm4 \
    xfce4-session \
    xfce4-panel \
    xfdesktop \
    xfce4-settings \
    xfce4-terminal \
    thunar \
    lightdm \
    lightdm-gtk \
    dejavu-sans-fonts \
    adwaita-icon-theme \
    pipewire \
    wireplumber \
    pipewire-pulseaudio \
    pipewire-alsa \
    mesa-dri-drivers \
    mesa-vulkan-drivers \
    vulkan-loader \
    gamescope \
    gamemode \
    mangohud \
    zram-generator-defaults \
    NetworkManager-wifi \
    && dnf clean all

# Copy your Gaming Mode session and mode-switcher scripts
COPY overlay/ /
RUN chmod +x /usr/local/bin/gaming-session /usr/local/bin/switch-mode

# Boot straight into GUI (LightDM + XFCE)
RUN systemctl set-default graphical.target \
    && systemctl enable lightdm.service

# Custom OS branding
RUN sed -i 's/^NAME=.*/NAME="GamingOS Lite"/' /usr/lib/os-release \
    && sed -i 's/^PRETTY_NAME=.*/PRETTY_NAME="GamingOS Lite (bootc XFCE)"/' /usr/lib/os-release

# Auto-login the "gamer" user (created by config.toml) into XFCE
RUN sed -i 's/^#autologin-user=.*/autologin-user=gamer/' /etc/lightdm/lightdm.conf \
    && sed -i 's/^#autologin-user-timeout=.*/autologin-user-timeout=0/' /etc/lightdm/lightdm.conf \
    && sed -i 's/^#user-session=.*/user-session=xfce/' /etc/lightdm/lightdm.conf

# Passwordless sudo for wheel group (makes switch-mode seamless)
RUN echo "%wheel ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/wheel-nopasswd \
    && chmod 440 /etc/sudoers.d/wheel-nopasswd

# zRAM and gaming sysctl tweaks for 4 GB RAM machines
RUN mkdir -p /etc/systemd/zram-generator.conf.d /etc/sysctl.d \
    && printf '[zram0]\nzram-size = min(ram, 4096)\ncompression-algorithm = zstd\n' > /etc/systemd/zram-generator.conf.d/99-gaming-lite.conf \
    && printf 'vm.swappiness = 10\nvm.max_map_count = 2147483642\n' > /etc/sysctl.d/99-gaming-lite.conf

RUN bootc container lint || true
