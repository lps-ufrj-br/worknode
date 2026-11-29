#!/bin/bash
# ==============================================================================
# LPS / UFRJ - 07_configure_gpu_toolkit.sh
# Debian 13 (Trixie) - NVIDIA Container Toolkit for Docker
# Usage: ./07_configure_gpu_toolkit.sh [--force|-f]
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

if [ -f "$WORK_DIR/config.env" ]; then
    # shellcheck disable=SC1091
    source "$WORK_DIR/config.env"
fi

FORCE_INSTALL="${FORCE_CUDA:-false}"

for arg in "$@"; do
    case "$arg" in
        --force|-f)
            FORCE_INSTALL=true
            ;;
    esac
done

echo "=============================================================================="
echo "🐳 [Step 7/7] Configuring NVIDIA Container Toolkit for Docker (Debian 13)"
echo "=============================================================================="

if ! lspci 2>/dev/null | grep -Ei 'VGA.*NVIDIA|3D.*NVIDIA' > /dev/null 2>&1; then
    if [ "$FORCE_INSTALL" = "true" ]; then
        echo "⚠️ No NVIDIA GPU detected via lspci, but FORCE installation is ENABLED."
        echo "Proceeding with NVIDIA Container Toolkit setup..."
    else
        echo "ℹ️ No NVIDIA GPU detected on this host. Skipping NVIDIA Container Toolkit."
        echo "   (Tip: pass '--force' or '-f' or set FORCE_CUDA=true in config.env to force install)"
        exit 0
    fi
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
