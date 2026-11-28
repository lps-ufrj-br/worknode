#!/bin/bash
# ==============================================================================
# LPS / UFRJ - 05_install_docker.sh
# Debian 13 (Trixie) - Docker CE, Maintenance Automation & setdockeruser
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"

if [ -f "$WORK_DIR/config.env" ]; then
    # shellcheck disable=SC1091
    source "$WORK_DIR/config.env"
fi

ADMIN_USER="${ADMIN_USER:-cluster}"

echo "=============================================================================="
echo "🐳 [Step 5/7] Installing Docker CE & Cleanup Automation (Debian 13)"
echo "=============================================================================="

export DEBIAN_FRONTEND=noninteractive

# 1. Official Docker Apt Keyring & Repository
apt-get update -y
apt-get install -y ca-certificates curl gnupg

install -m 0755 -d /etc/apt/keyrings
if [ ! -f /etc/apt/keyrings/docker.asc ]; then
    curl -fsSL https://download.docker.com/linux/debian/gpg -o /etc/apt/keyrings/docker.asc
    chmod a+r /etc/apt/keyrings/docker.asc
fi

# Use debian bookworm/trixie repository
DEBIAN_CODENAME=$(grep -oP 'VERSION_CODENAME=\K\w+' /etc/os-release 2>/dev/null || echo "trixie")
if [ "$DEBIAN_CODENAME" = "trixie" ]; then
    REPO_SUITE="bookworm"
else
    REPO_SUITE="$DEBIAN_CODENAME"
fi

cat <<EOF > /etc/apt/sources.list.d/docker.sources
Types: deb
URIs: https://download.docker.com/linux/debian
Suites: $REPO_SUITE
Components: stable
Signed-By: /etc/apt/keyrings/docker.asc
EOF

apt-get update -y
apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin

# 2. Configure Daemon (Log Rotation 50m)
mkdir -p /etc/docker
cat <<EOF > /etc/docker/daemon.json
{
  "log-driver": "json-file",
  "log-opts": {
    "max-size": "50m",
    "max-file": "3"
  }
}
EOF

# 3. Add admin user to docker group
groupadd -f docker
if id "$ADMIN_USER" &>/dev/null; then
    usermod -aG docker "$ADMIN_USER"
fi

# 4. Deploy administrative utility setdockeruser (/usr/local/sbin/setdockeruser)
echo "🚀 Deploying restricted administrative tool /usr/local/sbin/setdockeruser..."
if [ -f "$WORK_DIR/files/setdockeruser" ]; then
    cp "$WORK_DIR/files/setdockeruser" /usr/local/sbin/setdockeruser
    chmod 0700 /usr/local/sbin/setdockeruser
    chown root:root /usr/local/sbin/setdockeruser
    ln -sf /usr/local/sbin/setdockeruser /usr/local/sbin/add-docker-user
fi

# 5. Reboot cleanup service
cat <<EOF > /etc/systemd/system/docker-reboot-clean.service
[Unit]
Description=Clean Docker dangling resources on startup
After=docker.service
Requires=docker.service

[Service]
Type=oneshot
ExecStart=/usr/bin/docker system prune -f

[Install]
WantedBy=multi-user.target
EOF

if [ ! -f /.dockerenv ]; then
    systemctl daemon-reload || true
    systemctl enable docker-reboot-clean.service || true
    systemctl restart docker || true
fi

echo "✅ Docker CE, cleanup service, and setdockeruser utility configured successfully!"
