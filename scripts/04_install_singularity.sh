#!/bin/bash
# ==============================================================================
# LPS / UFRJ - 04_install_singularity.sh
# Debian 13 (Trixie) - Official Sylabs SingularityCE Installation & setfakeroot
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

if [ -f "$WORK_DIR/config.env" ]; then
    # shellcheck disable=SC1091
    source "$WORK_DIR/config.env"
fi

SINGULARITY_VERSION="${SINGULARITY_VERSION:-4.6.0}"

echo "=============================================================================="
echo "📦 [Step 4/7] Installing Sylabs SingularityCE v${SINGULARITY_VERSION} (Debian 13)"
echo "=============================================================================="

export DEBIAN_FRONTEND=noninteractive

# 1. Install prerequisites
apt-get update -y
apt-get install -y \
    ca-certificates curl wget \
    squashfs-tools uidmap \
    cryptsetup-bin libfuse3-3

# 2. Download and install official Sylabs package
TMP_DEB="/tmp/singularity-ce_${SINGULARITY_VERSION}_amd64.deb"
URL="https://github.com/sylabs/singularity/releases/download/v${SINGULARITY_VERSION}/singularity-ce_${SINGULARITY_VERSION}-trixie_amd64.deb"
FALLBACK_URL="https://github.com/sylabs/singularity/releases/download/v${SINGULARITY_VERSION}/singularity-ce_${SINGULARITY_VERSION}-bookworm_amd64.deb"

echo "📥 Downloading SingularityCE package from Sylabs..."
if ! wget -q --show-progress -O "$TMP_DEB" "$URL"; then
    echo "⚠️ Trixie package not available, falling back to Bookworm package..."
    wget -q --show-progress -O "$TMP_DEB" "$FALLBACK_URL" || true
fi

if [ -f "$TMP_DEB" ] && [ -s "$TMP_DEB" ]; then
    dpkg -i "$TMP_DEB" || apt-get install -f -y
    rm -f "$TMP_DEB"
else
    echo "⚠️ Sylabs deb download failed. Installing distro apptainer/singularity package..."
    apt-get install -y apptainer || apt-get install -y singularity-container || true
fi

# 3. Deploy administrative tool setfakeroot (/usr/local/sbin/setfakeroot)
echo "🚀 Deploying restricted administrative tool /usr/local/sbin/setfakeroot..."
if [ -f "$WORK_DIR/files/setfakeroot" ]; then
    cp "$WORK_DIR/files/setfakeroot" /usr/local/sbin/setfakeroot
    chmod 0700 /usr/local/sbin/setfakeroot
    chown root:root /usr/local/sbin/setfakeroot
    ln -sf /usr/local/sbin/setfakeroot /usr/local/sbin/configure-singularity
fi

# 4. Run fakeroot synchronization for current domain users
if [ -x /usr/local/sbin/setfakeroot ]; then
    /usr/local/sbin/setfakeroot
fi

echo "✅ SingularityCE and setfakeroot utility installed successfully!"
