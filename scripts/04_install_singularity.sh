#!/bin/bash
# ==============================================================================
# LPS / UFRJ - 04_install_singularity.sh
# Debian 13 (Trixie) - Singularity / Apptainer Installation & setfakeroot
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

if [ -f "$WORK_DIR/config.env" ]; then
    # shellcheck disable=SC1091
    source "$WORK_DIR/config.env"
fi

SINGULARITY_VERSION="${SINGULARITY_VERSION:-4.2.1}"

echo "=============================================================================="
echo "📦 [Step 4/7] Installing Singularity / Apptainer (Debian 13)"
echo "=============================================================================="

export DEBIAN_FRONTEND=noninteractive

# 1. Install prerequisites (Debian 13 Trixie uses libfuse3-4 or fuse3 instead of libfuse3-3)
echo "📦 Installing container and FUSE prerequisites..."
apt-get update -y
apt-get install -y \
    ca-certificates curl wget \
    squashfs-tools uidmap \
    cryptsetup-bin fuse3 \
    || apt-get install -y ca-certificates curl wget squashfs-tools uidmap

# Install libfuse3-4 if present in Trixie, fallback to libfuse3-3 on older releases
apt-get install -y libfuse3-4 2>/dev/null || apt-get install -y libfuse3-3 2>/dev/null || true

# 2. Prefer distribution package if available (apptainer / singularity-container)
INSTALLED=false

echo "🔍 Checking for native distribution packages..."
if apt-get install -y apptainer 2>/dev/null; then
    echo "✔ Native Apptainer installed successfully via apt."
    INSTALLED=true
elif apt-get install -y singularity-container 2>/dev/null; then
    echo "✔ Native singularity-container installed successfully via apt."
    INSTALLED=true
fi

# 3. Fallback to Sylabs GitHub Release if native package not installed
if [ "$INSTALLED" = "false" ]; then
    TMP_DEB="/tmp/singularity-ce_${SINGULARITY_VERSION}_amd64.deb"
    URL="https://github.com/sylabs/singularity/releases/download/v${SINGULARITY_VERSION}/singularity-ce_${SINGULARITY_VERSION}-bookworm_amd64.deb"

    echo "📥 Downloading SingularityCE package from Sylabs releases..."
    if wget -q --show-progress -O "$TMP_DEB" "$URL"; then
        if [ -s "$TMP_DEB" ]; then
            dpkg -i "$TMP_DEB" || apt-get install -f -y || true
            rm -f "$TMP_DEB"
            INSTALLED=true
        fi
    fi
fi

# Ensure 'singularity' command points to apptainer if apptainer was installed
if command -v apptainer &>/dev/null && ! command -v singularity &>/dev/null; then
    ln -sf "$(command -v apptainer)" /usr/local/bin/singularity
fi

# 4. Deploy administrative tool setfakeroot (/usr/local/sbin/setfakeroot)
echo "🚀 Deploying restricted administrative tool /usr/local/sbin/setfakeroot..."
if [ -f "$WORK_DIR/files/setfakeroot" ]; then
    cp "$WORK_DIR/files/setfakeroot" /usr/local/sbin/setfakeroot
    chmod 0700 /usr/local/sbin/setfakeroot
    chown root:root /usr/local/sbin/setfakeroot
    ln -sf /usr/local/sbin/setfakeroot /usr/local/sbin/configure-singularity
fi

# 5. Run fakeroot synchronization for current domain users
if [ -x /usr/local/sbin/setfakeroot ]; then
    /usr/local/sbin/setfakeroot || true
fi

echo "✅ Singularity / Apptainer and setfakeroot utility installed successfully!"
