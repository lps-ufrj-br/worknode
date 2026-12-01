#!/bin/bash
# ==============================================================================
# LPS / UFRJ - test_in_docker.sh
# Automated Test Runner for Worknode on Debian 13 (Trixie) via Docker
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
DOCKER_IMAGE="${DOCKER_IMAGE:-debian:trixie-slim}"

# Color codes
C_RESET="\033[0m"
C_BOLD="\033[1m"
C_GREEN="\033[32m"
C_RED="\033[31m"
C_YELLOW="\033[33m"
C_CYAN="\033[36m"
C_BLUE="\033[34m"

# ------------------------------------------------------------------------------
# HOST EXECUTION DISPATCHER
# ------------------------------------------------------------------------------
if [ ! -f /.dockerenv ] && [ "${1:-}" != "--inside" ]; then
    TARGET_CMD="${1:-all}"
    shift || true

    echo -e "${C_CYAN}${C_BOLD}==============================================================================${C_RESET}"
    echo -e "${C_CYAN}${C_BOLD}🐳 Launching Worknode Test in Docker ($DOCKER_IMAGE - linux/amd64)${C_RESET}"
    echo -e "${C_CYAN}${C_BOLD}==============================================================================${C_RESET}"

    if [ "$TARGET_CMD" = "shell" ]; then
        exec docker run --rm -it \
            --platform linux/amd64 \
            --privileged \
            -v "$WORK_DIR:/workspace" \
            -w /workspace \
            "$DOCKER_IMAGE" bash -c "
                echo -e '${C_BLUE}ℹ️ Preparing Debian 13 test shell environment...${C_RESET}'
                export DEBIAN_FRONTEND=noninteractive
                apt-get update -qq && apt-get install -qq -y sudo iproute2 procps ca-certificates curl make >/dev/null
                echo -e '${C_GREEN}🚀 Environment ready! You are in Debian 13 (Trixie amd64).${C_RESET}'
                echo -e '💡 Available commands in this workspace:'
                echo -e '   make network | make base | make slurmd | make singularity | make docker | make all\n'
                exec bash
            "
    fi

    exec docker run --rm \
        --platform linux/amd64 \
        --privileged \
        -v "$WORK_DIR:/workspace" \
        -w /workspace \
        "$DOCKER_IMAGE" bash -c "./tests/test_in_docker.sh --inside $TARGET_CMD $*"
fi

# ------------------------------------------------------------------------------
# CONTAINER EXECUTION LOGIC
# ------------------------------------------------------------------------------
if [ "${1:-}" = "--inside" ]; then
    shift
fi

STEP="${1:-all}"

echo -e "${C_BLUE}ℹ️ Preparing Debian 13 testing environment (apt-get update & basic tools)...${C_RESET}"
export DEBIAN_FRONTEND=noninteractive
apt-get update -qq >/dev/null
apt-get install -qq -y sudo iproute2 procps ca-certificates curl make >/dev/null

TEST_RESULTS=()

run_step_01() {
    echo -e "\n${C_BOLD}------------------------------------------------------------------------------${C_RESET}"
    echo -e "${C_BOLD}🧪 Testing Step 01: Network, Hostname & setnode Utility${C_RESET}"
    echo -e "${C_BOLD}------------------------------------------------------------------------------${C_RESET}"
    if ./scripts/01_setup_network.sh 10.1.1.10 caloba10; then
        if [ -f /etc/network/interfaces ] && grep -q "10.1.1.10" /etc/network/interfaces && [ -x /usr/local/sbin/setnode ]; then
            TEST_RESULTS+=("${C_GREEN}[✓] Step 01: Network, Hostname & setnode ............... PASSED${C_RESET}")
            return 0
        fi
    fi
    TEST_RESULTS+=("${C_RED}[✗] Step 01: Network, Hostname & setnode ............... FAILED${C_RESET}")
    return 1
}

run_step_02() {
    echo -e "\n${C_BOLD}------------------------------------------------------------------------------${C_RESET}"
    echo -e "${C_BOLD}🧪 Testing Step 02: Base Utilities, NFS & Authentication${C_RESET}"
    echo -e "${C_BOLD}------------------------------------------------------------------------------${C_RESET}"
    if ./scripts/02_install_base.sh; then
        if grep -q "vm.panic_on_oom" /etc/sysctl.conf && grep -q "/mnt/market_place" /etc/fstab && [ -f /etc/krb5.conf ]; then
            TEST_RESULTS+=("${C_GREEN}[✓] Step 02: Base Utilities & Kerberos/LDAP Config ..... PASSED${C_RESET}")
            return 0
        fi
    fi
    TEST_RESULTS+=("${C_RED}[✗] Step 02: Base Utilities & Kerberos/LDAP Config ..... FAILED${C_RESET}")
    return 1
}

run_step_03() {
    echo -e "\n${C_BOLD}------------------------------------------------------------------------------${C_RESET}"
    echo -e "${C_BOLD}🧪 Testing Step 03: SLURM Worker Daemon (slurmd) & CGroups v2${C_RESET}"
    echo -e "${C_BOLD}------------------------------------------------------------------------------${C_RESET}"
    if ./scripts/03_install_slurmd.sh; then
        if dpkg -s munge &>/dev/null && [ -f /etc/slurm/cgroup.conf ]; then
            TEST_RESULTS+=("${C_GREEN}[✓] Step 03: slurmd, CGroups v2 & Passwordless SSH ..... PASSED${C_RESET}")
            return 0
        fi
    fi
    TEST_RESULTS+=("${C_RED}[✗] Step 03: slurmd, CGroups v2 & Passwordless SSH ..... FAILED${C_RESET}")
    return 1
}

run_step_04() {
    echo -e "\n${C_BOLD}------------------------------------------------------------------------------${C_RESET}"
    echo -e "${C_BOLD}🧪 Testing Step 04: SingularityCE & Fakeroot${C_RESET}"
    echo -e "${C_BOLD}------------------------------------------------------------------------------${C_RESET}"
    if ./scripts/04_install_singularity.sh; then
        TEST_RESULTS+=("${C_GREEN}[✓] Step 04: SingularityCE & Fakeroot .................. PASSED${C_RESET}")
        return 0
    fi
    TEST_RESULTS+=("${C_RED}[✗] Step 04: SingularityCE & Fakeroot .................. FAILED${C_RESET}")
    return 1
}

run_step_05() {
    echo -e "\n${C_BOLD}------------------------------------------------------------------------------${C_RESET}"
    echo -e "${C_BOLD}🧪 Testing Step 05: Docker CE & Cleanup Service${C_RESET}"
    echo -e "${C_BOLD}------------------------------------------------------------------------------${C_RESET}"
    if ./scripts/05_install_docker.sh; then
        if [ -f /etc/docker/daemon.json ]; then
            TEST_RESULTS+=("${C_GREEN}[✓] Step 05: Docker CE & Log Rotation .................. PASSED${C_RESET}")
            return 0
        fi
    fi
    TEST_RESULTS+=("${C_RED}[✗] Step 05: Docker CE & Log Rotation .................. FAILED${C_RESET}")
    return 1
}

run_step_08() {
    echo -e "\n${C_BOLD}------------------------------------------------------------------------------${C_RESET}"
    echo -e "${C_BOLD}🧪 Testing Step 08: Administrative Tools (setnode, setfakeroot, setdockeruser)${C_RESET}"
    echo -e "${C_BOLD}------------------------------------------------------------------------------${C_RESET}"
    if ./scripts/08_setup_tools.sh; then
        if [ -x /usr/local/sbin/setnode ] \
            && [ -x /usr/local/sbin/setfakeroot ] \
            && [ -x /usr/local/sbin/setdockeruser ] \
            && [ -L /usr/local/sbin/configure-singularity ] \
            && [ -L /usr/local/sbin/add-docker-user ]; then
            TEST_RESULTS+=("${C_GREEN}[✓] Step 08: Administrative CLI Tools .................. PASSED${C_RESET}")
            return 0
        fi
    fi
    TEST_RESULTS+=("${C_RED}[✗] Step 08: Administrative CLI Tools .................. FAILED${C_RESET}")
    return 1
}

case "$STEP" in
    01|network)
        run_step_01 || true
        ;;
    02|base)
        run_step_01 || true
        run_step_02 || true
        ;;
    03|slurmd)
        run_step_03 || true
        ;;
    04|singularity)
        run_step_04 || true
        ;;
    05|docker)
        run_step_05 || true
        ;;
    08|tools|setup-tools)
        run_step_08 || true
        ;;
    all)
        run_step_01 || true
        run_step_02 || true
        run_step_03 || true
        run_step_04 || true
        run_step_05 || true
        run_step_08 || true
        ;;
    *)
        echo -e "${C_RED}❌ Unknown test target: $STEP${C_RESET}"
        echo -e "Available targets: 01, 02, 03, 04, 05, 08, all, shell"
        exit 1
        ;;
esac

echo -e "\n${C_BOLD}==============================================================================${C_RESET}"
echo -e "${C_BOLD}📊 DEBIAN 13 TEST EXECUTION SUMMARY${C_RESET}"
echo -e "${C_BOLD}==============================================================================${C_RESET}"
FAIL_COUNT=0
for res in "${TEST_RESULTS[@]}"; do
    echo -e "$res"
    if [[ "$res" == *"FAILED"* ]]; then
        FAIL_COUNT=$((FAIL_COUNT + 1))
    fi
done

if [ $FAIL_COUNT -eq 0 ]; then
    echo -e "\n${C_GREEN}${C_BOLD}🎉 ALL WORKNODE DEBIAN 13 TESTS PASSED!${C_RESET}\n"
    exit 0
else
    echo -e "\n${C_RED}${C_BOLD}❌ SOME TESTS FAILED ($FAIL_COUNT failure(s)).${C_RESET}\n"
    exit 1
fi
