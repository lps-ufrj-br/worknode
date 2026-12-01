# ==============================================================================
# LPS / UFRJ - Makefile for Worknode (SLURM Compute Node) (Debian 13)
# ==============================================================================
.DEFAULT_GOAL := help

SHELL := /bin/bash
SCRIPTS_DIR := scripts
TESTS_DIR := tests
CONFIG_ENV := config.env

# ANSI Color Codes
C_RESET  := \033[0m
C_BOLD   := \033[1m
C_RED    := \033[31m
C_GREEN  := \033[32m
C_YELLOW := \033[33m
C_BLUE   := \033[34m
C_PURPLE := \033[35m
C_CYAN   := \033[36m
C_WHITE  := \033[37m

# Variables from config.env (with fallbacks)
DEFAULT_HOSTNAME ?= $(shell awk -F'[:-]' '/NODE_HOSTNAME=/ {gsub(/["}]/, ""); print $$NF}' $(CONFIG_ENV) 2>/dev/null || echo "caloba10")
DEFAULT_IP       ?= $(shell awk -F'[:-]' '/NODE_IP=/ {gsub(/["}]/, ""); print $$NF}' $(CONFIG_ENV) 2>/dev/null || echo "10.1.1.10")
DEFAULT_GATEWAY  ?= $(shell awk -F'[:-]' '/GATEWAY=/ {gsub(/["}]/, ""); print $$NF}' $(CONFIG_ENV) 2>/dev/null || echo "10.1.1.1")
DEFAULT_NETMASK  ?= $(shell awk -F'[:-]' '/NETMASK=/ {gsub(/["}]/, ""); print $$NF}' $(CONFIG_ENV) 2>/dev/null || echo "24")

NODE_HOSTNAME ?= $(DEFAULT_HOSTNAME)
NODE_IP       ?= $(DEFAULT_IP)
GATEWAY       ?= $(DEFAULT_GATEWAY)
NETMASK       ?= $(DEFAULT_NETMASK)

.PHONY: help
help: ## Display this help menu with instructions and available targets
	@echo "=============================================================================="
	@echo "🛠️  LPS Worknode (Caloba Compute Worker) - Debian 13 Installation & Setup"
	@echo "=============================================================================="
	@echo "🚀 Main Operations:"
	@printf "  $(C_CYAN)%-20s$(C_RESET) %s\n" "install" "Interactive automated installation (steps 1 through 8)"
	@printf "  $(C_CYAN)%-20s$(C_RESET) %s\n" "setup-tools" "Install/update all CLI tools from files/tools/ to /usr/local/sbin"
	@printf "  $(C_CYAN)%-20s$(C_RESET) %s\n" "reboot" "Reboot machine to apply kernel and system service updates"
	@echo ""
	@echo "📋 Step-by-Step Installation:"
	@printf "  $(C_GREEN)%-20s$(C_RESET) %s\n" "[Step 1] network" "Configure static network 10.1.1.x, hostname, and NOPASSWD sudo"
	@printf "  $(C_GREEN)%-20s$(C_RESET) %s\n" "[Step 2] base" "Install base packages, NFS mounts, Kerberos & LDAP"
	@printf "  $(C_GREEN)%-20s$(C_RESET) %s\n" "[Step 3] slurmd" "Install slurmd daemon, cgroups v2 & passwordless SSH for jobs"
	@printf "  $(C_GREEN)%-20s$(C_RESET) %s\n" "[Step 4] singularity" "Install Sylabs SingularityCE and setup LDAP domain fakeroot"
	@printf "  $(C_GREEN)%-20s$(C_RESET) %s\n" "[Step 5] docker" "Install Docker CE, configure log rotation & cleanup service"
	@printf "  $(C_YELLOW)%-20s$(C_RESET) %s\n" "[Step 6] cuda" "Install NVIDIA Drivers & CUDA Toolkit (optional if GPU)"
	@printf "  $(C_YELLOW)%-20s$(C_RESET) %s\n" "[Step 7] gpu-toolkit" "Configure NVIDIA Container Toolkit for Docker (optional if GPU)"
	@printf "  $(C_GREEN)%-20s$(C_RESET) %s\n" "[Step 8] setup-tools" "Deploy/update setnode, setfakeroot, setdockeruser & future tools"
	@echo ""
	@echo "🔧 Administrative Utilities:"
	@printf "  $(C_BLUE)%-20s$(C_RESET) %s\n" "resolv" "Write persistent static /etc/resolv.conf without touching IP/hostname"
	@printf "  $(C_BLUE)%-20s$(C_RESET) %s\n" "setnode" "Run restricted utility to safely reconfigure Hostname and IP"
	@printf "  $(C_BLUE)%-20s$(C_RESET) %s\n" "setfakeroot" "Re-sync Singularity fakeroot mappings for domain users"
	@printf "  $(C_BLUE)%-20s$(C_RESET) %s\n" "setdockeruser" "Manage user access in the docker group (e.g. USER=joao)"
	@echo ""
	@echo "🧪 Docker Validation (Debian 13 amd64):"
	@printf "  $(C_PURPLE)%-20s$(C_RESET) %s\n" "test-all" "Run automated validation matrix across all steps in Debian 13"
	@printf "  $(C_PURPLE)%-20s$(C_RESET) %s\n" "test-step" "Validate a single step in Debian 13 (e.g. make test-step STEP=03)"
	@printf "  $(C_PURPLE)%-20s$(C_RESET) %s\n" "test-shell" "Launch interactive test shell in clean Debian 13 container"
	@echo "=============================================================================="

.PHONY: check-root
check-root:
	@if [ "$$(id -u)" -ne 0 ]; then \
		echo -e "$(C_RED)❌ Error: This target must be executed as root (or via sudo).$(C_RESET)"; \
		exit 1; \
	fi

.PHONY: install
install: check-root ## Run the complete setup sequentially (Steps 1 to 7)
	@echo "=============================================================================="
	@echo "🚀 Starting Full Worknode Setup (Debian 13)"
	@echo "=============================================================================="
	@read -p "[?] Enter Node Hostname [$(DEFAULT_HOSTNAME)]: " in_host; \
	HOST_TO_USE=$${in_host:-$(DEFAULT_HOSTNAME)}; \
	read -p "[?] Enter Node IP Address [$(DEFAULT_IP)]: " in_ip; \
	IP_TO_USE=$${in_ip:-$(DEFAULT_IP)}; \
	read -p "[?] Enter Gateway IP [$(DEFAULT_GATEWAY)]: " in_gw; \
	GW_TO_USE=$${in_gw:-$(DEFAULT_GATEWAY)}; \
	read -p "[?] Enter Subnet Netmask CIDR [$(DEFAULT_NETMASK)]: " in_mask; \
	MASK_TO_USE=$${in_mask:-$(DEFAULT_NETMASK)}; \
	echo ""; \
	echo "------------------------------------------------------------------------------"; \
	echo "📋 Configuration Summary:"; \
	echo "   Hostname     : $$HOST_TO_USE"; \
	echo "   IP / Netmask : $$IP_TO_USE/$$MASK_TO_USE"; \
	echo "   Gateway      : $$GW_TO_USE"; \
	echo "------------------------------------------------------------------------------"; \
	echo ""; \
	NODE_IP="$$IP_TO_USE" NODE_HOSTNAME="$$HOST_TO_USE" GATEWAY="$$GW_TO_USE" NETMASK="$$MASK_TO_USE" \
		./$(SCRIPTS_DIR)/01_setup_network.sh "$$IP_TO_USE" "$$HOST_TO_USE"
	@./$(SCRIPTS_DIR)/02_install_base.sh
	@./$(SCRIPTS_DIR)/03_install_slurmd.sh
	@./$(SCRIPTS_DIR)/04_install_singularity.sh
	@./$(SCRIPTS_DIR)/05_install_docker.sh
	@./$(SCRIPTS_DIR)/06_install_cuda.sh
	@./$(SCRIPTS_DIR)/07_configure_gpu_toolkit.sh
	@./$(SCRIPTS_DIR)/08_setup_tools.sh
	@echo ""
	@echo "=============================================================================="
	@echo "🎉 Worknode installation complete! Please reboot (sudo make reboot)."
	@echo "=============================================================================="

.PHONY: network
network: check-root ## [Step 1] Configure static networking and hostname
	@read -p "[?] Enter Node Hostname [$(DEFAULT_HOSTNAME)]: " in_host; \
	HOST_TO_USE=$${in_host:-$(DEFAULT_HOSTNAME)}; \
	read -p "[?] Enter Node IP Address [$(DEFAULT_IP)]: " in_ip; \
	IP_TO_USE=$${in_ip:-$(DEFAULT_IP)}; \
	./$(SCRIPTS_DIR)/01_setup_network.sh "$$IP_TO_USE" "$$HOST_TO_USE"

.PHONY: base
base: check-root ## [Step 2] Install base utilities, NFS shares, Kerberos & LDAP
	@./$(SCRIPTS_DIR)/02_install_base.sh

.PHONY: slurmd
slurmd: check-root ## [Step 3] Install SLURM worker daemon, cgroups & passwordless SSH
	@./$(SCRIPTS_DIR)/03_install_slurmd.sh

.PHONY: singularity
singularity: check-root ## [Step 4] Install Sylabs SingularityCE & domain fakeroot
	@./$(SCRIPTS_DIR)/04_install_singularity.sh

.PHONY: docker
docker: check-root ## [Step 5] Install Docker CE & maintenance cleanup
	@./$(SCRIPTS_DIR)/05_install_docker.sh

.PHONY: cuda
cuda: check-root ## [Step 6] Install NVIDIA Drivers & CUDA Toolkit (optional, pass FORCE=true to force)
	@if [ "$(FORCE)" = "true" ] || [ "$(FORCE_CUDA)" = "true" ]; then \
		./$(SCRIPTS_DIR)/06_install_cuda.sh --force; \
	else \
		./$(SCRIPTS_DIR)/06_install_cuda.sh; \
	fi

.PHONY: gpu-toolkit
gpu-toolkit: check-root ## [Step 7] Configure NVIDIA Container Toolkit for Docker (pass FORCE=true to force)
	@if [ "$(FORCE)" = "true" ] || [ "$(FORCE_CUDA)" = "true" ]; then \
		./$(SCRIPTS_DIR)/07_configure_gpu_toolkit.sh --force; \
	else \
		./$(SCRIPTS_DIR)/07_configure_gpu_toolkit.sh; \
	fi

# ------------------------------------------------------------------------------
# Administrative Utilities:
# ------------------------------------------------------------------------------
.PHONY: setup-tools resolv setnode setfakeroot fakeroot configure-singularity setdockeruser
setup-tools: check-root ## [Step 8] Deploy/update all CLI tools from files/tools/ to /usr/local/sbin
	@./$(SCRIPTS_DIR)/08_setup_tools.sh

resolv: check-root ## Write persistent static /etc/resolv.conf without touching IP/hostname
	@systemctl stop systemd-resolved systemd-networkd NetworkManager dhcpcd 2>/dev/null || true
	@systemctl disable systemd-resolved systemd-networkd NetworkManager dhcpcd 2>/dev/null || true
	@if [ -f /etc/dhcpcd.conf ] && ! grep -q "^nohook resolv.conf" /etc/dhcpcd.conf; then echo "nohook resolv.conf" >> /etc/dhcpcd.conf; fi
	@chattr -i /etc/resolv.conf 2>/dev/null || true
	@[ -L /etc/resolv.conf ] && rm -f /etc/resolv.conf || true
	@printf "search lps.ufrj.br\nnameserver 146.164.147.2\nnameserver 8.8.8.8\nnameserver 1.1.1.1\n" > /etc/resolv.conf
	@chmod 0644 /etc/resolv.conf
	@chattr +i /etc/resolv.conf 2>/dev/null || true
	@echo "✅ Persistent /etc/resolv.conf configured and locked (chattr +i)."

setnode: check-root ## Run restricted utility to safely reconfigure Hostname and IP
	@if [ ! -x /usr/local/sbin/setnode ]; then ./$(SCRIPTS_DIR)/08_setup_tools.sh; fi
	@/usr/local/sbin/setnode

setfakeroot: check-root ## Synchronize Singularity fakeroot for all domain users
	@if [ ! -x /usr/local/sbin/setfakeroot ]; then ./$(SCRIPTS_DIR)/08_setup_tools.sh; fi
	@/usr/local/sbin/setfakeroot

setdockeruser: check-root ## Add a user to the docker group (e.g. make setdockeruser USER=joao)
	@if [ ! -x /usr/local/sbin/setdockeruser ]; then ./$(SCRIPTS_DIR)/08_setup_tools.sh; fi
	@/usr/local/sbin/setdockeruser $(USER)

fakeroot: setfakeroot ## [ALIAS] Alias for setfakeroot
configure-singularity: setfakeroot ## [ALIAS] Alias for setfakeroot

.PHONY: reboot
reboot: check-root ## Reboot the node to apply updates
	@echo "🔄 Rebooting machine..."
	@reboot

# ------------------------------------------------------------------------------
# Docker Validation Targets (Debian 13 amd64)
# ------------------------------------------------------------------------------
.PHONY: test-shell test-step test-all
test-shell: ## Launch interactive test shell in clean Debian 13 container
	@./$(TESTS_DIR)/test_in_docker.sh shell

test-step: ## Validate a single step in Debian 13 container (e.g. make test-step STEP=03)
	@./$(TESTS_DIR)/test_in_docker.sh $(or $(STEP),all)

test-all: ## Run the full validation matrix in a Debian 13 container
	@./$(TESTS_DIR)/test_in_docker.sh all
