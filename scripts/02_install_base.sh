#!/bin/bash
# ==============================================================================
# LPS / UFRJ - 02_install_base.sh
# Debian 13 (Trixie) - Base Utilities, NFS Shares, Kerberos & LDAP
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

if [ -f "$WORK_DIR/config.env" ]; then
    # shellcheck disable=SC1091
    source "$WORK_DIR/config.env"
fi

KERBEROS_REALM="${KERBEROS_REALM:-LPS.UFRJ.BR}"
KERBEROS_SERVER="${KERBEROS_SERVER:-auth-server.lps.ufrj.br}"
LDAP_SERVER="${LDAP_SERVER:-ldap://auth-server.lps.ufrj.br}"
LDAP_BASE_DN="${LDAP_BASE_DN:-dc=lps,dc=ufrj,dc=br}"
NFS_MARKETPLACE="${NFS_MARKETPLACE:-10.1.1.202:/volume1/market_place}"
NFS_PROJECTS="${NFS_PROJECTS:-10.1.1.204:/shares/projects}"
NFS_HOMES="${NFS_HOMES:-10.1.1.202:/volume1/homes}"

echo "=============================================================================="
echo "📦 [Step 2/7] Installing Base Utilities, NFS & Authentication (Debian 13)"
echo "=============================================================================="

export DEBIAN_FRONTEND=noninteractive

# 1. Kernel panic constraints
echo "⚙️ Configuring kernel constraints..."
if ! grep -q "vm.panic_on_oom" /etc/sysctl.conf 2>/dev/null; then
    cat << 'EOF' >> /etc/sysctl.conf
vm.panic_on_oom=1
kernel.panic=10
EOF
fi
sysctl -p 2>/dev/null || true

# 2. Package updates and essential utilities
echo "🔄 Updating package index and installing base packages..."
apt-get update -y
apt-get install -y \
    locales \
    nfs-common \
    htop screen tmux rsync curl wget vim git pciutils \
    libpam-mkhomedir debconf-utils \
    python3 python3-pip python3-venv python-is-python3

# Configure and generate UTF-8 locales to prevent SSH setlocale warnings
echo "🌐 Configuring system locales (en_US.UTF-8, pt_BR.UTF-8)..."
sed -i 's/^# *\(en_US.UTF-8 UTF-8\)/\1/' /etc/locale.gen 2>/dev/null || true
sed -i 's/^# *\(pt_BR.UTF-8 UTF-8\)/\1/' /etc/locale.gen 2>/dev/null || true
locale-gen 2>/dev/null || true
update-locale LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8 2>/dev/null || true

# 3. Resilient NFS Mounts in /etc/fstab
echo "💾 Configuring NFS mounts with boot hang protection (_netdev,nofail,nolock)..."
mkdir -p /mnt/market_place
mkdir -p /mnt/shared/storage03/projects
mkdir -p /home

add_fstab_entry() {
    local share="$1"
    local mountpoint="$2"
    if ! grep -qs "$mountpoint" /etc/fstab; then
        echo "$share $mountpoint nfs _netdev,nofail,nolock,timeo=14,retrans=2,rsize=32768,wsize=32768,bg,intr,sync 0 0" >> /etc/fstab
        echo "   + Added $mountpoint"
    fi
}

add_fstab_entry "$NFS_MARKETPLACE" "/mnt/market_place"
add_fstab_entry "$NFS_PROJECTS" "/mnt/shared/storage03/projects"
add_fstab_entry "$NFS_HOMES" "/home"

mount -a 2>/dev/null || true

# Configure short systemd timeout for unmounting network shares during shutdown/reboot
mkdir -p /etc/systemd/system.conf.d
cat << 'EOF' > /etc/systemd/system.conf.d/50-nfs-shutdown.conf
[Manager]
DefaultTimeoutStopSec=10s
EOF
systemctl daemon-reload 2>/dev/null || true

# 4. Silent Debconf Preseeding for Kerberos & LDAP
echo "🤫 Preseeding Debconf for silent non-interactive installation..."
cat <<EOF | debconf-set-selections
krb5-config krb5-config/default_realm string $KERBEROS_REALM
krb5-config krb5-config/kerberos_servers string $KERBEROS_SERVER
krb5-config krb5-config/admin_server string $KERBEROS_SERVER
nslcd nslcd/ldap-uris string $LDAP_SERVER
nslcd nslcd/ldap-base string $LDAP_BASE_DN
libpam-runtime libpam-runtime/profiles multiselect unix, krb5, ldap, mkhomedir
EOF

apt-get install -y -o Dpkg::Options::="--force-confdef" -o Dpkg::Options::="--force-confold" \
    krb5-user libpam-krb5 libnss-ldapd nslcd

# 5. Deploy configuration templates
echo "📄 Deploying Kerberos & LDAP configuration templates..."
if [ -f "$WORK_DIR/files/krb5.conf" ]; then
    cp "$WORK_DIR/files/krb5.conf" /etc/krb5.conf
fi

if [ -f "$WORK_DIR/files/nslcd.conf" ]; then
    cp "$WORK_DIR/files/nslcd.conf" /etc/nslcd.conf
    chmod 0640 /etc/nslcd.conf || true
fi

# 6. Ensure PAM automatic home directory creation
if ! grep -q "pam_mkhomedir.so" /etc/pam.d/common-session; then
    echo "session required pam_mkhomedir.so skel=/etc/skel/ umask=022" >> /etc/pam.d/common-session
fi

# 7. Configure Drop-in SSHD
echo "🔒 Deploying SSH drop-in configuration with GSSAPI delegation..."
mkdir -p /etc/ssh/sshd_config.d
if [ -f "$WORK_DIR/files/60-lps-sshd.conf" ]; then
    cp "$WORK_DIR/files/60-lps-sshd.conf" /etc/ssh/sshd_config.d/60-lps-sshd.conf
fi

# 8. Configure NTP/systemd-timesyncd
echo "⏰ Configuring time synchronization..."
if [ -f "$WORK_DIR/files/timesyncd.conf" ]; then
    mkdir -p /etc/systemd
    cp "$WORK_DIR/files/timesyncd.conf" /etc/systemd/timesyncd.conf
fi

if [ ! -f /.dockerenv ]; then
    systemctl restart nslcd || true
    systemctl restart ssh || systemctl restart sshd || true
fi

echo "✅ Base utilities, NFS, Kerberos, and LDAP installation completed successfully!"
