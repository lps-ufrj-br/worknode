#!/bin/bash
# ==============================================================================
# LPS / UFRJ - 07_configure_gpu_toolkit.sh
# Debian 13 (Trixie) - NVIDIA Container Toolkit for Docker
# ==============================================================================
set -euo pipefail

echo "=============================================================================="
echo "🐳 [Step 7/7] Configuring NVIDIA Container Toolkit for Docker (Debian 13)"
echo "=============================================================================="

if ! lspci | grep -Ei 'VGA.*NVIDIA|3D.*NVIDIA' > /dev/null 2>&1; then
    echo "ℹ️ No NVIDIA GPU detected on this host. Skipping NVIDIA Container Toolkit."
    exit 0
fi

export DEBIAN_FRONTEND=noninteractive

# Add NVIDIA Container Toolkit repository
curl -fsSL https://nvidia.github.io/libnvidia-container/gpgkey | gpg --dearmor -o /usr/share/keyrings/nvidia-container-toolkit-keyring.gpg --yes
curl -s -L https://nvidia.github.io/libnvidia-container/stable/deb/nvidia-container-toolkit.list | \
    sed 's#deb https://#deb [signed-by=/usr/share/keyrings/nvidia-container-toolkit-keyring.gpg] https://#g' | \
    tee /etc/apt/sources.list.d/nvidia-container-toolkit.list

apt-get update -y
apt-get install -y nvidia-container-toolkit

# Configure Docker runtime
echo "⚙️ Configuring Docker to use NVIDIA runtime..."
nvidia-ctk runtime configure --runtime=docker || true

if [ ! -f /.dockerenv ]; then
    systemctl restart docker || true
fi

echo "✅ NVIDIA Container Toolkit configured successfully!"
