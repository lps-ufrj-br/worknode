# Worknode - SLURM Compute Node (Debian 13 Trixie)

[![Debian 13](https://img.shields.io/badge/Debian-13%20Trixie-A81D33?style=flat&logo=debian&logoColor=white)](https://www.debian.org/)
[![Slurm](https://img.shields.io/badge/Slurm-slurmd%20worker-00599C?style=flat)](https://slurm.schedmd.com/)
[![CGroups v2](https://img.shields.io/badge/Linux-CGroups%20v2-FCC624?style=flat&logo=linux&logoColor=black)](https://docs.kernel.org/admin-guide/cgroup-v2.html)
[![Singularity](https://img.shields.io/badge/Container-SingularityCE-1E88E5?style=flat)](https://sylabs.io/singularity/)
[![Docker](https://img.shields.io/badge/Container-Docker%20CE-2496ED?style=flat&logo=docker&logoColor=white)](https://www.docker.com/)

This repository contains modular scripts and an orchestrating **Makefile** for installing, provisioning, and reconfiguring **SLURM Compute Worker Nodes (`caloba10` through `caloba99`)** on **Debian 13 (Trixie)** within the private computation subnet (`10.1.1.0/24`).

Unlike legacy nodes, all scripts and configurations have been modernized for:
* **Passwordless SSH for Active Jobs:** Adopts incoming SSH sessions seamlessly via `pam_slurm_adopt` and GSSAPI credential delegation without asking for passwords.
* **Administrative Reconfiguration Utility (`setnode`):** Restricted CLI tool (`/usr/local/sbin/setnode`) allowing `root` or `cluster` to safely change the node hostname and IP address at any time.
* **Modern Resource Constraints:** Slurm cgroups v2 (`cgroup/v2`) enforcing memory, core, and swap limits.
* **Zero Debconf Dialogs:** 100% non-interactive installation for Kerberos and LDAP.
* **Official Sylabs SingularityCE:** Pre-built `.deb` package with automated fakeroot mapping for LDAP users.

---

## 📁 Repository Structure

```text
worknode/
├── Makefile                        # Main orchestration targets with interactive prompts
├── README.md                       # Comprehensive documentation and manual guide
├── PROPOSTA.md                     # Technical specification and tasks
├── config.env                      # Local node environment variables
├── .gitignore                      # Git ignored patterns
├── scripts/
│   ├── 01_setup_network.sh         # Private static network 10.1.1.x, hostname & setnode
│   ├── 02_install_base.sh          # Sysctl, resilient NFS mounts, silent Kerberos/LDAP & SSHD
│   ├── 03_install_slurmd.sh        # slurmd daemon, munge key, cgroups v2 & pam_slurm_adopt
│   ├── 04_install_singularity.sh   # Sylabs SingularityCE & domain fakeroot
│   ├── 05_install_docker.sh        # Docker CE, log rotation & startup cleanup service
│   ├── 06_install_cuda.sh          # NVIDIA drivers & CUDA Toolkit (optional if GPU)
│   └── 07_configure_gpu_toolkit.sh # NVIDIA Container Toolkit for Docker (optional if GPU)
├── files/
│   ├── setnode                     # Restricted administrative IP & hostname changer
│   ├── 60-lps-sshd.conf            # SSH server drop-in (/etc/ssh/sshd_config.d/)
│   ├── timesyncd.conf              # NTP configuration
│   ├── krb5.conf                   # Kerberos client template
│   ├── nslcd.conf                  # LDAP client template
│   └── slurm/
│       ├── slurmd.service          # Systemd unit for slurmd worker
│       ├── cgroup.conf             # Resource isolation via CGroups v2
│       └── gres.conf               # Generic Resources for GPU autodetection
└── tests/
    └── test_in_docker.sh           # Automated Docker validation in Debian 13 (Trixie)
```

---

## 🛠️ Makefile Commands

You can run the full automated setup or execute individual phases:

```bash
# Display help and all available targets
make help

# Run complete interactive installation (steps 1 through 7, handling GPU detection)
sudo make install

# Or execute specific steps individually:
sudo make network           # [Step 1] Configure static networking 10.1.1.x and hostname
sudo make base              # [Step 2] Install base utilities, NFS shares, Kerberos & LDAP
sudo make slurmd            # [Step 3] Install SLURM worker daemon, cgroups & pam_slurm_adopt
sudo make singularity       # [Step 4] Install Sylabs SingularityCE & domain fakeroot
sudo make docker            # [Step 5] Install Docker CE & maintenance cleanup
sudo make cuda              # [Step 6] Install NVIDIA Drivers & CUDA Toolkit (optional)
sudo make gpu-toolkit       # [Step 7] Configure NVIDIA Container Toolkit for Docker (optional)

# 🔧 Administrative Utilities:
sudo setnode                # Safely change node Hostname and IP address (root/cluster only)
sudo setfakeroot            # Re-sync Singularity fakeroot mappings for LDAP users (root/cluster only)
sudo setdockeruser <user>   # Add user to the 'docker' group (root/cluster only)
sudo make reboot            # Reboot the machine to apply kernel and service updates

# 🧪 Docker Validation (Debian 13 amd64 container simulation)
make test-all               # Run automated validation matrix across all steps
make test-step STEP=03      # Validate specific step (e.g. slurmd setup)
make test-shell             # Open interactive shell inside Debian 13 container
```

---

## ⚙️ Configuration (`config.env`)

The [`config.env`](config.env) file sets default parameters for the compute node:

```bash
NODE_HOSTNAME="caloba10"
NODE_IP="10.1.1.10"
NETMASK="24"
GATEWAY="10.1.1.1"
DOMAIN="lps.ufrj.br"
ADMIN_USER="cluster"
SLURM_BUILD_DIR="/mnt/market_place/slurm_build"
SLURM_VERSION="24.11.1"
SINGULARITY_VERSION="4.6.0"
CUDA_VERSION="12-6"
```

> **Tip:** When executing `sudo make install` or `sudo make network`, you will be prompted for hostname, IP, gateway, etc., with these defaults pre-filled (press <kbd>Enter</kbd> to accept).

---

## 🔓 Passwordless SSH for Active Jobs (`pam_slurm_adopt`)

In traditional clusters, connecting to a compute worker (`ssh calobaXX`) asks for a password every time. In this Debian 13 worknode:
1. **Seamless Adoption:** When a user allocates a node with `salloc` or `sbatch` from `login.lps.ufrj.br`, the SLURM controller assigns the node to that user's job.
2. **PAM Adoption Module:** The `/etc/pam.d/sshd` configuration contains:
   ```text
   account sufficient pam_slurm_adopt.so action_unknown=deny action_adopt_failure=deny
   ```
3. When the user types `ssh calobaXX`, the session is **adopted directly into the SLURM job without prompting for a password**!
4. **Access Control:** If a user tries to SSH into a node where they do **not** have an active job allocation, the connection is denied, ensuring dedicated resource isolation.

---

## 🛠️ Administrative Utilities: `setnode` and `setfakeroot`

Both tools are installed in `/usr/local/sbin/` with strict `0700` (`rwx------ root:root`) permissions, ensuring only `root` and `cluster` (via `sudo`) can execute them.

### 1. `setnode` (Change Hostname & IP):
```bash
# Interactive mode (prompts with current settings as defaults):
sudo setnode

# Direct CLI parameters:
sudo setnode caloba15 10.1.1.15
sudo setnode --hostname caloba15 --ip 10.1.1.15
```

### 2. `setfakeroot` / `configure-singularity` (LDAP Fakeroot Sync):
When new researchers or students are added to the central LDAP directory, run this command on the compute node (or fan it out via Ansible `play vm`) to instantly allocate subuid/subgid ranges and enable unprivileged container builds:
```bash
sudo setfakeroot
# Or alias:
sudo configure-singularity
# Or via Makefile:
sudo make setfakeroot
```

### 3. `setdockeruser` / `add-docker-user` (Docker Group Membership):
Grants specific users (local or LDAP domain accounts) permission to run Docker containers:
```bash
# Add a single user:
sudo setdockeruser joao.pinto

# Add multiple users:
sudo setdockeruser user1 user2 user3

# List current docker group members:
sudo setdockeruser --list

# Remove a user:
sudo setdockeruser --remove joao.pinto
```

---

## 📖 Manual Step-by-Step Installation Guide

For administrators performing the installation manually, this section documents each step in detail:

### Step 1: Network & Identity Configuration
- Auto-detects physical Ethernet interface.
- Applies static IP (`10.1.1.x/24`), gateway (`10.1.1.1`), and search domain (`lps.ufrj.br`) in `/etc/network/interfaces`.
- Configures `cluster ALL=(ALL:ALL) NOPASSWD: ALL` in `/etc/sudoers.d/cluster`.
- Deploys `/usr/local/sbin/setnode`.

### Step 2: System Hardening, NFS & Authentication
- Kernel OOM reboot constraints (`vm.panic_on_oom=1`, `kernel.panic=10`).
- Mounts `/home`, `/mnt/market_place`, and `/mnt/shared/storage03/projects` using `_netdev,nofail,bg,intr`.
- Debconf preseeding for silent installation of `krb5-user`, `libpam-krb5`, `libnss-ldapd`, `nslcd`.
- Enables `pam_mkhomedir.so`.

### Step 3: SLURM Worker Daemon (`slurmd`) & CGroups v2
- Synchronizes `munge.key` (mode `0400`, owner `munge:munge`).
- Installs `slurmd` package and links `/etc/slurm/slurm.conf` to `/mnt/market_place/slurm_build/slurm.conf`.
- Deploys `cgroup.conf` with `CgroupPlugin=cgroup/v2` to constrain CPU and memory.
- Enables `pam_slurm_adopt.so` in `/etc/pam.d/sshd` for passwordless access to active jobs.
- Starts and enables `slurmd.service`.

### Step 4: Sylabs SingularityCE & Domain Fakeroot
- Downloads and installs official Sylabs `.deb` package.
- Maps subuids/subgids for all LDAP domain users (`UID >= 1000`) in `/etc/subuid` and `/etc/subgid`.
- Configures `singularity config fakeroot --add <user>`.

### Step 5: Docker CE & Startup Cleanup
- Installs upstream Docker CE engine.
- Configures log rotation (`max-size: 50m`, `max-file: 3`) in `/etc/docker/daemon.json`.
- Registers `docker-reboot-clean.service` to prune dangling resources on boot.

### Steps 6 & 7: NVIDIA Drivers, CUDA & Container Toolkit (Conditional)
- Detects NVIDIA GPU via `lspci`.
- Blacklists nouveau driver, installs driver and CUDA Toolkit 12.6.
- Installs `nvidia-container-toolkit` and configures Docker runtime for GPU passthrough (`--gpus all`).
