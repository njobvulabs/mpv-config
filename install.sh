#!/bin/bash

# MPV Configuration Installer
# Bundles all scripts locally — no internet needed after clone.
# Existing files are preserved (not overwritten) so customizations survive.
#
# Usage:
#   git clone https://github.com/njobvulabs/mpv-config /tmp/mpv-config
#   bash /tmp/mpv-config/install.sh
#
# Or if already cloned directly to ~/.config/mpv:
#   bash ~/.config/mpv/install.sh

set -e

MPV_DIR="${HOME}/.config/mpv"
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BIN_DIR="${HOME}/.local/bin"
APPLICATIONS_DIR="${HOME}/.local/share/applications"

echo "=== MPV Config Installer ==="
echo ""

# If source is different from destination, copy new files over
if [ "$SCRIPT_DIR" != "$MPV_DIR" ]; then
    echo "Installing from ${SCRIPT_DIR}..."
    echo "(Existing files will NOT be overwritten.)"
    echo ""

    mkdir -p "$MPV_DIR"/{scripts,script-opts,script-modules,fonts}
    mkdir -p "$MPV_DIR/script-modules/file-browser"
    mkdir -p "$MPV_DIR/script-modules/file-browser-addons"

    cp -n "$SCRIPT_DIR/mpv.conf" "$MPV_DIR/mpv.conf" 2>/dev/null || true
    cp -n "$SCRIPT_DIR/input.conf" "$MPV_DIR/input.conf" 2>/dev/null || true

    [ -d "$SCRIPT_DIR/scripts" ] && cp -rn "$SCRIPT_DIR/scripts/"* "$MPV_DIR/scripts/" 2>/dev/null || true
    [ -d "$SCRIPT_DIR/script-opts" ] && cp -rn "$SCRIPT_DIR/script-opts/"* "$MPV_DIR/script-opts/" 2>/dev/null || true
    [ -d "$SCRIPT_DIR/script-modules" ] && cp -rn "$SCRIPT_DIR/script-modules/"* "$MPV_DIR/script-modules/" 2>/dev/null || true
    [ -d "$SCRIPT_DIR/fonts" ] && cp -rn "$SCRIPT_DIR/fonts/"* "$MPV_DIR/fonts/" 2>/dev/null || true

    echo "Files copied (skipped existing)."
else
    echo "Files already in ${MPV_DIR} (running from clone location)."
fi

mkdir -p "$BIN_DIR" "$APPLICATIONS_DIR"

if [ -f "$SCRIPT_DIR/bin/mpv-single" ] && [ ! -f "$BIN_DIR/mpv-single" ]; then
    install -m 755 "$SCRIPT_DIR/bin/mpv-single" "$BIN_DIR/mpv-single"
fi

if [ -f "$SCRIPT_DIR/mpv.desktop" ] && [ ! -f "$APPLICATIONS_DIR/mpv.desktop" ]; then
    install -m 644 "$SCRIPT_DIR/mpv.desktop" "$APPLICATIONS_DIR/mpv.desktop"
fi

if command -v update-desktop-database >/dev/null 2>&1; then
    update-desktop-database "$APPLICATIONS_DIR" 2>/dev/null || true
fi

if command -v xdg-mime >/dev/null 2>&1 && [ -f "$APPLICATIONS_DIR/mpv.desktop" ]; then
    MIME_TYPES="$(grep '^MimeType=' "$APPLICATIONS_DIR/mpv.desktop" | cut -d= -f2 | tr ';' ' ')"
    if [ -f "$HOME/.config/mimeapps.list" ]; then
        EXTRA_MIME_TYPES="$(awk -F= '/^\[Default Applications\]/{section=1; next} /^\[/{section=0} section && /^(audio|video)\// {print $1}' "$HOME/.config/mimeapps.list" | tr '\n' ' ')"
        MIME_TYPES="$MIME_TYPES $EXTRA_MIME_TYPES"
    fi
    read -ra MIME_TYPE_LIST <<< "$(printf '%s\n' $MIME_TYPES | awk 'NF && !seen[$0]++')"
    if [ ${#MIME_TYPE_LIST[@]} -gt 0 ]; then
        xdg-mime default mpv.desktop "${MIME_TYPE_LIST[@]}"
    fi
else
    echo "Warning: xdg-mime not found; xdg-mime default call skipped."
fi

if [ -f "$APPLICATIONS_DIR/mpv.desktop" ] && [ -f "$HOME/.config/mimeapps.list" ] && command -v python3 >/dev/null 2>&1; then
    python3 - "$HOME/.config/mimeapps.list" <<'PY'
import sys
from pathlib import Path

path = Path(sys.argv[1])
lines = path.read_text().splitlines(keepends=True)
section = None
for index, line in enumerate(lines):
    if "mpv-single.desktop" in line:
        line = line.replace("mpv-single.desktop", "mpv.desktop")
        lines[index] = line
    stripped = line.strip()
    if stripped.startswith("["):
        section = stripped
        continue
    if section == "[Default Applications]" and line.lstrip().startswith(("audio/", "video/")) and "=" in line:
        mime = line.split("=", 1)[0]
        lines[index] = "{}=mpv.desktop\n".format(mime)
path.write_text("".join(lines))
PY
fi

# Verify all expected files are present
echo ""
echo "Verifying installation..."
MISSING=()
for dir in scripts script-opts script-modules fonts; do
    [ -d "$MPV_DIR/$dir" ] || MISSING+=("Missing directory: $dir/")
done

EXPECTED_SCRIPTS=(
    modernz.lua thumbfast.lua pause_indicator_lite.lua autoload.lua
    sponsorblock_minimal.lua celebi.lua file-browser.lua playlistmanager.lua
    pip_lite.lua ytdlautoformat.lua boxtowide.lua clipshot.lua evafast.lua
    equalizer.lua playlist_ui.lua aspect_ratio.lua
)
for s in "${EXPECTED_SCRIPTS[@]}"; do
    [ -f "$MPV_DIR/scripts/$s" ] || MISSING+=("Missing script: scripts/$s")
done

for f in mpv.conf input.conf script-opts/modernz.conf script-opts/thumbfast.conf script-opts/pip_lite.conf script-opts/celebi.conf; do
    [ -f "$MPV_DIR/$f" ] || MISSING+=("Missing config: $f")
done

[ -x "$BIN_DIR/mpv-single" ] || MISSING+=("Missing launcher: ~/.local/bin/mpv-single")
[ -f "$APPLICATIONS_DIR/mpv.desktop" ] || MISSING+=("Missing desktop entry: ~/.local/share/applications/mpv.desktop")

if [ ${#MISSING[@]} -gt 0 ]; then
    echo "Warning: some files are missing:"
    for m in "${MISSING[@]}"; do
        echo "  - $m"
    done
    echo "Re-clone the repo and run again."
    exit 1
fi

echo "All ${#EXPECTED_SCRIPTS[@]} scripts present."
echo ""
echo "=== Installation Complete ==="
echo ""
echo "Restart mpv to apply changes."
echo ""
echo "Key bindings:"
echo "  SPACE     Pause/Resume"
echo "  s/S       Stop/Quit"
echo "  n/p       Next/Previous"
echo "  UP/DOWN   Volume"
echo "  m         Mute"
echo "  f         Fullscreen"
echo "  a         Audio track"
echo "  j         Subtitle"
echo "  F1        File browser"
echo "  Ctrl+p    Playlist browser"
echo "  Shift+o   Legacy playlist manager"
echo "  Alt+p     Picture-in-Picture"
echo "  e         Smart seek"
echo "  Ctrl+e    Equalizer menu"
echo "  Shift+e   Next equalizer preset"
echo "  Ctrl+t    Aspect ratio menu"
echo "  Alt+a     Next aspect ratio"
echo ""
echo "File manager media opens in one mpv window via mpv-single."
echo ""
