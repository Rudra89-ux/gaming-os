#!/usr/bin/env bash
set -e

cd "$HOME/os-testing"

if [ ! -f fedora-disk.qcow2 ]; then
    qemu-img create -f qcow2 fedora-disk.qcow2 25G
fi

BOOT_ARGS=(-boot c)

if [ "${1:-}" = "install" ]; then
    BOOT_ARGS=(-cdrom fedora-xfce.iso -boot d)
fi

sudo qemu-system-x86_64 \
    -enable-kvm \
    -cpu host \
    -smp 2 \
    -m 3072 \
    -drive file=fedora-disk.qcow2,format=qcow2,if=virtio \
    "${BOOT_ARGS[@]}" \
    -nic user,model=virtio-net-pci,hostfwd=tcp:127.0.0.1:2223-:22 \
    -vga virtio \
    -audiodev none,id=noaudio \
    -vnc 127.0.0.1:0 \
    -monitor none
