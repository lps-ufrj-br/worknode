#!/bin/bash
# ==============================================================================
# LPS / UFRJ - 03_install_slurmd.sh
# Debian 13 (Trixie) - SLURM Worker Daemon (slurmd), CGroups v2 & Passwordless SSH
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

if [ -f "$WORK_DIR/config.env" ]; then
    # shellcheck disable=SC1091
    source "$WORK_DIR/config.env"
fi

SLURM_BUILD_DIR="${SLURM_BUILD_DIR:-/mnt/market_place/slurm_build}"
SLURM_VERSION="${SLURM_VERSION:-24.11.1}"
SLURM_SRC_DIR="${SLURM_SRC_DIR:-${SLURM_BUILD_DIR}/slurm-${SLURM_VERSION}}"

echo "=============================================================================="
echo "⚡ [Step 3/7] Installing SLURM Worker Daemon (slurmd) & CGroups v2"
echo "=============================================================================="

export DEBIAN_FRONTEND=noninteractive

# 1. Install Munge
echo "🔐 Installing Munge packages..."
apt-get update -y
apt-get install -y munge libmunge-dev libmunge2

if [ ! -f "$SLURM_BUILD_DIR/munge.key" ] && [ ! -f /.dockerenv ]; then
    echo "🔄 $SLURM_BUILD_DIR/munge.key not visible yet. Attempting to mount NFS shares..."
    mount -a 2>/dev/null || true
fi

if [ -f "$SLURM_BUILD_DIR/munge.key" ]; then
    echo "🔑 Copying cluster munge.key from $SLURM_BUILD_DIR..."
    cp "$SLURM_BUILD_DIR/munge.key" /etc/munge/munge.key
    chown munge:munge /etc/munge/munge.key
    chmod 400 /etc/munge/munge.key
    if [ ! -f /.dockerenv ]; then
        systemctl enable munge || true
        systemctl restart munge || true
    fi
else
    echo "=============================================================================="
    echo "⚠️  WARNING: $SLURM_BUILD_DIR/munge.key was NOT found!"
    echo "    A temporary local key will be kept, which WILL FAIL authentication"
    echo "    against slurm-server until you copy the master key:"
    echo "      sudo cp $SLURM_BUILD_DIR/munge.key /etc/munge/munge.key"
    echo "      sudo chown munge:munge /etc/munge/munge.key && sudo chmod 400 /etc/munge/munge.key"
    echo "      sudo systemctl restart munge slurmd"
    echo "=============================================================================="
    if [ ! -f /etc/munge/munge.key ]; then
        mungekey --force 2>/dev/null || munge -n 2>/dev/null || true
    fi
    chown munge:munge /etc/munge/munge.key 2>/dev/null || true
    chmod 400 /etc/munge/munge.key 2>/dev/null || true
fi

# 2. Install SLURM Packages
echo "📦 Installing SLURM packages..."
SLURM_PKG=$(find "$SLURM_BUILD_DIR" -maxdepth 1 -name "slurm-*.deb" 2>/dev/null | head -n 1 || true)
if [ -n "$SLURM_PKG" ] && [ -f "$SLURM_PKG" ]; then
    echo "   Using custom package from marketplace: $SLURM_PKG"
    dpkg -i --force-overwrite "$SLURM_PKG" || apt-get install -f -y
else
    echo "   Marketplace package not found. Installing official Debian slurm-wlm packages..."
    apt-get install -y slurmd slurm-client
fi

# 3. Create slurm user and working directories
if ! id "slurm" &>/dev/null; then
    useradd -r -s /bin/false slurm || true
fi
mkdir -p /etc/slurm /var/spool/slurm/d /var/log/slurm
chown -R slurm:slurm /var/spool/slurm /var/log/slurm

# 4. Deploy SLURM Configurations & CGroups v2
echo "⚙️ Configuring /etc/slurm configs (slurm.conf, cgroup.conf, gres.conf)..."
if [ -f "$SLURM_BUILD_DIR/slurm.conf" ]; then
    ln -sf "$SLURM_BUILD_DIR/slurm.conf" /etc/slurm/slurm.conf
fi

if [ -f "$WORK_DIR/files/slurm/cgroup.conf" ]; then
    cp "$WORK_DIR/files/slurm/cgroup.conf" /etc/slurm/cgroup.conf
fi

if [ -f "$WORK_DIR/files/slurm/gres.conf" ]; then
    cp "$WORK_DIR/files/slurm/gres.conf" /etc/slurm/gres.conf
fi

# 5. Configure Passwordless SSH for Active Jobs (pam_slurm_adopt)
echo "🔓 Configuring Passwordless SSH access for active SLURM jobs..."
PAM_SSHD="/etc/pam.d/sshd"

# Look for pam_slurm_adopt.so or pam_slurm.so from build or system
PAM_SLURM_LIB=$(find /usr/lib /lib /mnt/market_place/slurm_build -name "pam_slurm_adopt.so" 2>/dev/null | head -n 1 || true)
if [ -z "$PAM_SLURM_LIB" ]; then
    PAM_SLURM_LIB=$(find /usr/lib /lib /mnt/market_place/slurm_build -name "pam_slurm.so" 2>/dev/null | head -n 1 || true)
fi

if [ -n "$PAM_SLURM_LIB" ] && [ -f "$PAM_SLURM_LIB" ]; then
    mkdir -p /lib/x86_64-linux-gnu/security
    cp "$PAM_SLURM_LIB" /lib/x86_64-linux-gnu/security/pam_slurm_adopt.so 2>/dev/null || true
fi

if [ -f "$PAM_SSHD" ]; then
    # Remove any previous/misplaced pam_slurm_adopt or pam_localuser entries so updates stay idempotent
    sed -i '/pam_slurm_adopt/d; /pam_localuser/d' "$PAM_SSHD"

    # Allow local admin users (root, cluster) cleanly via pam_localuser.so,
    # and enforce active SLURM job adoption for domain/LDAP users via pam_slurm_adopt.so
    if grep -q "^@include common-account" "$PAM_SSHD"; then
        sed -i '/^@include common-account/a account sufficient pam_localuser.so\naccount required   pam_slurm_adopt.so action_unknown=deny action_adopt_failure=deny' "$PAM_SSHD"
    else
        cat << 'EOF' >> "$PAM_SSHD"
account sufficient pam_localuser.so
account required   pam_slurm_adopt.so action_unknown=deny action_adopt_failure=deny
EOF
    fi
    echo "   + Configured pam_localuser + pam_slurm_adopt in $PAM_SSHD"
fi

# 6. Deploy slurmd systemd service
if [ -f "$WORK_DIR/files/slurm/slurmd.service" ]; then
    cp "$WORK_DIR/files/slurm/slurmd.service" /etc/systemd/system/slurmd.service
    if [ ! -f /.dockerenv ]; then
        systemctl daemon-reload || true
        systemctl enable slurmd || true
        systemctl restart slurmd || true
    fi
fi

# 7. Install sjstat utility
if [ -f "$SLURM_SRC_DIR/contribs/sjstat" ]; then
    cp "$SLURM_SRC_DIR/contribs/sjstat" /usr/bin/sjstat
    chmod +x /usr/bin/sjstat
elif [ -f "$SLURM_BUILD_DIR/sjstat" ]; then
    cp "$SLURM_BUILD_DIR/sjstat" /usr/bin/sjstat
    chmod +x /usr/bin/sjstat
fi

echo "✅ SLURM worker daemon (slurmd) & passwordless job SSH configured successfully!"
