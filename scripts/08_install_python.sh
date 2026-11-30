#!/bin/bash
# ==============================================================================
# LPS / UFRJ - install_python310.sh
# Debian 13 (Trixie) / Debian 12 (Bookworm) - Python 3.10 Installation
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

if [ -f "$WORK_DIR/config.env" ]; then
    # shellcheck disable=SC1091
    source "$WORK_DIR/config.env"
fi

PYTHON_TARGET_VERSION="${PYTHON_TARGET_VERSION:-3.10.16}"
PYTHON_MAJOR_MINOR="3.10"

echo "=============================================================================="
echo "🐍 Installing Python ${PYTHON_MAJOR_MINOR} (${PYTHON_TARGET_VERSION})..."
echo "=============================================================================="

export DEBIAN_FRONTEND=noninteractive

# 1. Check if python3.10 is already available and working
if command -v python3.10 >/dev/null 2>&1; then
    CURRENT_VER=$(python3.10 --version 2>&1 || true)
    echo "✔ Python 3.10 is already installed: ${CURRENT_VER}"
    exit 0
fi

# 2. Try native APT or repository first
echo "🔍 Checking for native python3.10 APT package..."
apt-get update -y
if apt-get install -y python3.10 python3.10-venv python3.10-dev 2>/dev/null; then
    echo "✔ Python 3.10 installed successfully via APT."
    exit 0
fi

# 3. Compile optimized standalone Python 3.10 from source
echo "📦 Native package not available in current Debian suite. Compiling Python ${PYTHON_TARGET_VERSION} from source..."

echo "   + Installing build prerequisites..."
apt-get install -y --no-install-recommends \
    build-essential \
    zlib1g-dev \
    libncurses5-dev \
    libgdbm-dev \
    libnss3-dev \
    libssl-dev \
    libreadline-dev \
    libffi-dev \
    libsqlite3-dev \
    libbz2-dev \
    liblzma-dev \
    tk-dev \
    wget \
    ca-certificates

BUILD_DIR="/tmp/python_build_$$"
mkdir -p "$BUILD_DIR"
cd "$BUILD_DIR"

TARBALL="Python-${PYTHON_TARGET_VERSION}.tar.xz"
URL="https://www.python.org/ftp/python/${PYTHON_TARGET_VERSION}/${TARBALL}"

echo "   + Downloading ${URL}..."
wget --quiet --show-progress "$URL"

echo "   + Extracting ${TARBALL}..."
tar -xf "$TARBALL"
cd "Python-${PYTHON_TARGET_VERSION}"

echo "   + Configuring build (--enable-optimizations --enable-shared)..."
./configure \
    --enable-optimizations \
    --enable-shared \
    --prefix=/usr/local \
    LDFLAGS="-Wl,-rpath=/usr/local/lib" >/dev/null

echo "   + Compiling Python with $(nproc) parallel jobs..."
make -j"$(nproc)" >/dev/null

echo "   + Installing via altinstall (preserving system default python3)..."
make altinstall >/dev/null

# Clean up build artifacts
cd /
rm -rf "$BUILD_DIR"

# 4. Verify installation and ensure pip is ready
if command -v /usr/local/bin/python3.10 >/dev/null 2>&1; then
    ln -sf /usr/local/bin/python3.10 /usr/bin/python3.10 || true
    echo "✔ Ensuring pip is installed for Python 3.10..."
    /usr/local/bin/python3.10 -m ensurepip --upgrade 2>/dev/null || true
    INSTALLED_VER=$(python3.10 --version 2>&1)
    echo "🎉 Python 3.10 successfully installed: ${INSTALLED_VER}"
else
    echo "❌ Failed to install Python 3.10." >&2
    exit 1
fi
