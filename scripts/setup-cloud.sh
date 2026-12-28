#!/usr/bin/env bash
set -e

sudo apt-get update
sudo apt-get install -y \
  --no-install-recommends \
  qemu-system-x86 \
  qemu-utils \
  novnc \
  websockify \
  wget

sudo apt-get clean

mkdir -p "$HOME/os-testing"

echo "Cloud environment ready!"
