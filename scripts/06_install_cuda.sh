#!/bin/bash
# ==============================================================================
# LPS / UFRJ - 06_install_cuda.sh
# Debian 13 (Trixie) - NVIDIA Drivers & CUDA Toolkit
# Usage: ./06_install_cuda.sh [--force|-f]
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

if [ -f "$WORK_DIR/config.env" ]; then
    # shellcheck disable=SC1091
    source "$WORK_DIR/config.env"
fi

FORCE_INSTALL="${FORCE_CUDA:-false}"
CUDA_VERSION="${CUDA_VERSION:-12-6}"

for arg in "$@"; do
    case "$arg" in
        --force|-f)
            FORCE_INSTALL=true
            ;;
    esac
done

echo "=============================================================================="
echo "⚡ [Step 6/7] Checking for NVIDIA GPU Hardware (Debian 13)"
echo "=============================================================================="

# Detect GPU or check for forced installation
if ! lspci 2>/dev/null | grep -Ei 'VGA.*NVIDIA|3D.*NVIDIA' > /dev/null 2>&1; then
    if [ "$FORCE_INSTALL" = "true" ]; then
        echo "⚠️ No NVIDIA GPU detected via lspci, but FORCE installation is ENABLED (--force)."
        echo "Proceeding with driver and CUDA toolkit installation..."
    else
        echo "ℹ️ No NVIDIA GPU detected on this host. Skipping CUDA installation."
        echo "   (Tip: pass '--force' or '-f' or set FORCE_CUDA=true in config.env to force install)"
        exit 0
    fi
else
    GPU_NAME=$(lspci | grep -Ei 'VGA.*NVIDIA|3D.*NVIDIA' | cut -d':' -f3)
    echo "🚀 NVIDIA GPU Detected:$GPU_NAME"
fi

export DEBIAN_FRONTEND=noninteractive

# 1. Disable nouveau driver
echo "🚫 Blacklisting nouveau kernel module..."
mkdir -p /etc/modprobe.d
cat <<EOF > /etc/modprobe.d/blacklist-nouveau.conf
blacklist nouveau
options nouveau modeset=0
EOF

# 2. Ensure Debian 13 contrib, non-free, and non-free-firmware components are enabled
echo "📚 Ensuring Debian contrib & non-free APT components are enabled..."
if [ -f /etc/apt/sources.list.d/debian.sources ]; then
    sed -i -E 's/^Components:.*/Components: main contrib non-free non-free-firmware/' /etc/apt/sources.list.d/debian.sources
fi
if [ -f /etc/apt/sources.list ]; then
    sed -i -E '/^deb(-src)? .*debian\.org/ { /contrib/! s/$/ contrib/; /non-free-firmware/! s/$/ non-free-firmware/; /non-free($|[[:space:]])/! s/$/ non-free/; }' /etc/apt/sources.list
fi

# 3. Install Linux Headers, DKMS & Build Prerequisites (no software-properties-common on Debian 13)
echo "🔧 Installing kernel headers and build prerequisites..."
apt-get update -y
apt-get install -y build-essential dkms wget curl gnupg ca-certificates
if ! apt-get install -y "linux-headers-$(uname -r)" 2>/dev/null; then
    echo "⚠️ Kernel headers for $(uname -r) not found in APT; falling back to linux-headers-amd64..."
    apt-get install -y linux-headers-amd64 || true
fi

# 4. Add official NVIDIA CUDA repository for Debian 13 (Trixie)
echo "🔑 Configuring official NVIDIA CUDA Debian 13 repository..."
KEYRING_DEB="/tmp/cuda-keyring.deb"
rm -f /etc/apt/sources.list.d/cuda-debian12-x86_64.list 2>/dev/null || true
wget -q -O "$KEYRING_DEB" https://developer.download.nvidia.com/compute/cuda/repos/debian13/x86_64/cuda-keyring_1.1-1_all.deb
dpkg -i "$KEYRING_DEB"
rm -f "$KEYRING_DEB"

apt-get update -y

# 5. Install NVIDIA Driver (nvidia-open for Turing/RTX 20xx+ on Debian 13, fallback to cuda-drivers/nvidia-driver)
echo "📦 Installing NVIDIA Driver and CUDA Toolkit..."
if apt-cache show nvidia-open >/dev/null 2>&1; then
    apt-get install -y nvidia-open
elif apt-cache show cuda-drivers >/dev/null 2>&1; then
    apt-get install -y cuda-drivers
else
    apt-get install -y nvidia-driver
fi

if apt-cache show "cuda-toolkit-${CUDA_VERSION}" >/dev/null 2>&1; then
    apt-get install -y "cuda-toolkit-${CUDA_VERSION}"
else
    apt-get install -y cuda-toolkit
fi

# 6. Rebuild initramfs so nouveau stays blacklisted on boot
if [ ! -f /.dockerenv ] && command -v update-initramfs >/dev/null 2>&1; then
    echo "🔄 Updating initramfs..."
    update-initramfs -u || true
fi

# 7. Environment profile
cat <<'EOF' > /etc/profile.d/cuda.sh
export PATH=/usr/local/cuda/bin${PATH:+:${PATH}}
export LD_LIBRARY_PATH=/usr/local/cuda/lib64${LD_LIBRARY_PATH:+:${LD_LIBRARY_PATH}}
EOF
chmod +x /etc/profile.d/cuda.sh

echo "✅ NVIDIA Driver & CUDA Toolkit installed successfully! Reboot to load the NVIDIA kernel module."
