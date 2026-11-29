#!/bin/bash
# ==============================================================================
# LPS / UFRJ - 04_install_singularity.sh
# Debian 13 (Trixie) - Download, Compile & Install SingularityCE from Source
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

if [ -f "$WORK_DIR/config.env" ]; then
    # shellcheck disable=SC1091
    source "$WORK_DIR/config.env"
fi

SINGULARITY_VERSION="${SINGULARITY_VERSION:-4.6.0}"
GO_VERSION="${GO_VERSION:-1.25.1}"

echo "=============================================================================="
echo "📦 [Step 4/7] Compiling & Installing SingularityCE v${SINGULARITY_VERSION} from Source"
echo "=============================================================================="

export DEBIAN_FRONTEND=noninteractive

# 1. Install build dependencies and libraries
echo "🔧 Installing build dependencies and libraries..."
apt-get update -y
apt-get install -y \
    build-essential \
    autoconf \
    automake \
    libtool \
    libseccomp-dev \
    libfuse3-dev \
    pkg-config \
    uidmap \
    squashfs-tools \
    squashfs-tools-ng \
    cryptsetup \
    git \
    wget \
    curl \
    tar \
    zlib1g-dev \
    libglib2.0-dev \
    fuse3 \
    fuse2fs || {
        echo "⚠️ Fallback: installing libfuse-dev if libfuse3-dev is alternative..."
        apt-get install -y libfuse-dev || true
    }

# Install libsubid-dev if available in Debian 13
apt-get install -y libsubid-dev 2>/dev/null || true

# 2. Install modern Go (Golang) compiler (at least v1.25 required by Singularity v4.6+)
NEED_GO=true
if command -v go &>/dev/null; then
    CURRENT_GO=$(go version | awk '{print $3}' | sed 's/go//')
    # Compare major/minor version
    CURRENT_MAJOR=$(echo "$CURRENT_GO" | cut -d'.' -f1)
    CURRENT_MINOR=$(echo "$CURRENT_GO" | cut -d'.' -f2)
    REQ_MAJOR=1
    REQ_MINOR=25
    if [ "$CURRENT_MAJOR" -gt "$REQ_MAJOR" ] || { [ "$CURRENT_MAJOR" -eq "$REQ_MAJOR" ] && [ "$CURRENT_MINOR" -ge "$REQ_MINOR" ]; }; then
        echo "✔ Existing Go ($CURRENT_GO) satisfies requirement (>= 1.25)."
        NEED_GO=false
    fi
fi

if [ "$NEED_GO" = "true" ]; then
    echo "🐹 Installing official Go compiler (v${GO_VERSION})..."
    GO_TAR="go${GO_VERSION}.linux-amd64.tar.gz"
    wget -q --show-progress -O "/tmp/${GO_TAR}" "https://dl.google.com/go/${GO_TAR}"
    rm -rf /usr/local/go
    tar -C /usr/local -xzf "/tmp/${GO_TAR}"
    rm -f "/tmp/${GO_TAR}"

    # Create global symlinks in /usr/bin so sudo and all subshells find Go
    ln -sf /usr/local/go/bin/go /usr/bin/go
    ln -sf /usr/local/go/bin/gofmt /usr/bin/gofmt
fi

export PATH="/usr/local/go/bin:${PATH}"
echo "✔ Using Go: $(go version)"

# 3. Download official SingularityCE release tarball
BUILD_DIR="/tmp/singularity_build"
mkdir -p "$BUILD_DIR"
cd "$BUILD_DIR"

TARBALL="singularity-ce-${SINGULARITY_VERSION}.tar.gz"
URL="https://github.com/sylabs/singularity/releases/download/v${SINGULARITY_VERSION}/${TARBALL}"

echo "📥 Downloading SingularityCE source tarball from ${URL}..."
wget -q --show-progress -O "$TARBALL" "$URL"
tar -xzf "$TARBALL"
cd "singularity-ce-${SINGULARITY_VERSION}"

# 4. Configure, compile, and install
echo "⚙️ Configuring build (mconfig)..."
export PATH="/usr/local/go/bin:${PATH}"
./mconfig --prefix=/usr/local

echo "🔨 Compiling SingularityCE (this may take 2-4 minutes)..."
make -C ./builddir -j"$(nproc)"

echo "📥 Installing SingularityCE binaries to /usr/local..."
make -C ./builddir install

# Clean temporary build directory
cd "$SCRIPT_DIR"
rm -rf "$BUILD_DIR"

# 5. Verify Singularity binary
if command -v singularity &>/dev/null; then
    echo "✔ Singularity installed successfully: $(singularity --version)"
else
    echo "❌ Error: singularity command not found in PATH."
    exit 1
fi

# 6. Deploy administrative tool setfakeroot (/usr/local/sbin/setfakeroot)
echo "🚀 Deploying restricted administrative tool /usr/local/sbin/setfakeroot..."
if [ -f "$WORK_DIR/files/setfakeroot" ]; then
    cp "$WORK_DIR/files/setfakeroot" /usr/local/sbin/setfakeroot
    chmod 0700 /usr/local/sbin/setfakeroot
    chown root:root /usr/local/sbin/setfakeroot
    ln -sf /usr/local/sbin/setfakeroot /usr/local/sbin/configure-singularity
fi

# 7. Run fakeroot synchronization for current domain users
if [ -x /usr/local/sbin/setfakeroot ]; then
    /usr/local/sbin/setfakeroot || true
fi

echo "✅ SingularityCE v${SINGULARITY_VERSION} compiled and configured successfully!"
