#!/bin/bash
# ==============================================================================
# LPS / UFRJ - 08_setup_tools.sh
# Debian 13 (Trixie) - Deploy / Update Worknode Administrative CLI Tools
# Installs all tools from files/tools/ to /usr/local/sbin (mode 0700, root:root)
# ==============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
WORK_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
TOOLS_SRC_DIR="$WORK_DIR/files/tools"
TOOLS_DST_DIR="/usr/local/sbin"

echo "=============================================================================="
echo "🛠️  [Step 8/8] Installing / Updating Worknode Administrative Tools"
echo "   Source Directory : $TOOLS_SRC_DIR"
echo "   Target Directory : $TOOLS_DST_DIR"
echo "=============================================================================="

if [ "$(id -u)" -ne 0 ]; then
    echo "❌ Error: This script must be run as root (or via sudo)." >&2
    exit 1
fi

if [ ! -d "$TOOLS_SRC_DIR" ]; then
    echo "❌ Error: Tools source directory not found: $TOOLS_SRC_DIR" >&2
    exit 1
fi

mkdir -p "$TOOLS_DST_DIR"

INSTALLED_COUNT=0
for tool_path in "$TOOLS_SRC_DIR"/*; do
    [ -f "$tool_path" ] || continue
    tool_name="$(basename "$tool_path")"
    case "$tool_name" in
        .*|README*|*.md)
            continue
            ;;
    esac

    install -o root -g root -m 0700 "$tool_path" "$TOOLS_DST_DIR/$tool_name"
    echo "   + Installed: $TOOLS_DST_DIR/$tool_name (root:root 0700)"
    INSTALLED_COUNT=$((INSTALLED_COUNT + 1))
done

# Convenience compatibility symlinks
if [ -x "$TOOLS_DST_DIR/setfakeroot" ]; then
    ln -sf "$TOOLS_DST_DIR/setfakeroot" "$TOOLS_DST_DIR/configure-singularity"
    echo "   + Linked   : $TOOLS_DST_DIR/configure-singularity -> setfakeroot"
fi

if [ -x "$TOOLS_DST_DIR/setdockeruser" ]; then
    ln -sf "$TOOLS_DST_DIR/setdockeruser" "$TOOLS_DST_DIR/add-docker-user"
    echo "   + Linked   : $TOOLS_DST_DIR/add-docker-user -> setdockeruser"
fi

if [ "$INSTALLED_COUNT" -eq 0 ]; then
    echo "⚠️ Warning: No tools found in $TOOLS_SRC_DIR."
else
    echo "✅ Successfully deployed $INSTALLED_COUNT administrative tool(s) to $TOOLS_DST_DIR!"
fi
