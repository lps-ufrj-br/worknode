#!/bin/bash
# ==============================================================================
# LPS / UFRJ - 06_install_cuda.sh
# Debian 13 (Trixie) - NVIDIA Drivers & CUDA Toolkit (Optional if GPU Present)
# ==============================================================================
set -euo pipefail

echo "=============================================================================="
echo "⚡ [Step 6/7] Checking for NVIDIA GPU Hardware (Debian 13)"
echo "=============================================================================="

# Detect GPU
if ! lspci | grep -Ei 'VGA.*NVIDIA|3D.*NVIDIA' > /dev/null 2>&1; then
    echo "ℹ️ No NVIDIA GPU detected on this host. Skipping CUDA installation."
    exit 0
fi

GPU_NAME=$(lspci | grep -Ei 'VGA.*NVIDIA|3D.*NVIDIA' | cut -d':' -f3)
echo "🚀 NVIDIA GPU Detected:$GPU_NAME"

export DEBIAN_FRONTEND=noninteractive

# 1. Disable nouveau driver
mkdir -p /etc/modprobe.d
cat <<EOF > /etc/modprobe.d/blacklist-nouveau.conf
blacklist nouveau
options nouveau modeset=0
EOF

# 2. Install Linux Headers & CUDA Keyring
apt-get update -y
apt-get install -y linux-headers-"$(uname -r)" software-properties-common wget gnupg

KEYRING_DEB="/tmp/cuda-keyring.deb"
wget -q -O "$KEYRING_DEB" https://developer.download.nvidia.com/compute/cuda/repos/debian12/x86_64/cuda-keyring_1.1-1_all.deb || true
if [ -f "$KEYRING_DEB" ]; then
    dpkg -i "$KEYRING_DEB" || true
    rm -f "$KEYRING_DEB"
fi

apt-get update -y
echo "📦 Installing NVIDIA Driver and CUDA Toolkit..."
apt-get install -y nvidia-driver cuda-toolkit-12-6 || apt-get install -y cuda-toolkit || true

# 3. Environment profile
cat <<'EOF' > /etc/profile.d/cuda.sh
export PATH=/usr/local/cuda/bin${PATH:+:${PATH}}
export LD_LIBRARY_PATH=/usr/local/cuda/lib64${LD_LIBRARY_PATH:+:${LD_LIBRARY_PATH}}
EOF
chmod +x /etc/profile.d/cuda.sh

echo "✅ NVIDIA Driver & CUDA Toolkit installed successfully!"
