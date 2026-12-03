#!/usr/bin/env bash
set -euo pipefail

REPO_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
BOTTLE_CFG="$REPO_DIR/bottles/reason14-bottle.yml"

BOTTLE_NAME="${REASON_BOTTLE:-Reason14}"
PREFIX_OVERRIDE="${REASON_PREFIX:-}"
INSTALLER_PATH=""
CHECK_ONLY=0
NO_WRAPPERS=0

usage() {
    cat <<EOF
Usage: $(basename "$0") [options]

Options:
  --bottle NAME        Bottle name to create or use (default: Reason14)
  --prefix PATH        Use an existing Wine/Bottles prefix instead of importing the bottle config
  --installer PATH     Run the Reason 14 Windows installer inside the prefix
  --check              Check system requirements and exit
  --no-wrappers        Skip installing ~/.local/bin launchers and .desktop files
  -h, --help           Show this help message
EOF
}

while [[ $# -gt 0 ]]; do
    case "$1" in
        --bottle)
            BOTTLE_NAME="$2"
            shift 2
            ;;
        --prefix)
            PREFIX_OVERRIDE="$2"
            shift 2
            ;;
        --installer)
            INSTALLER_PATH="$2"
            shift 2
            ;;
        --check)
            CHECK_ONLY=1
            shift
            ;;
        --no-wrappers)
            NO_WRAPPERS=1
            shift
            ;;
        -h|--help)
            usage
            exit 0
            ;;
        *)
            echo "Unknown option: $1" >&2
            usage >&2
            exit 1
            ;;
    esac
done

source "$REPO_DIR/scripts/find-prefix.sh"

has_flatpak_bottles() {
    command -v flatpak >/dev/null 2>&1 && flatpak info com.usebottles.bottles >/dev/null 2>&1
}

find_named_bottle_dir() {
    local name="$1"
    local roots=(
        "${HOME}/.var/app/com.usebottles.bottles/data/bottles/bottles"
        "${HOME}/.local/share/bottles/bottles"
    )
    local root resolved
    for root in "${roots[@]}"; do
        [[ -e "$root/$name" ]] || continue
        resolved="$(resolve_bottle_dir "$root/$name")" && {
            printf '%s\n' "$resolved"
            return 0
        }
    done
    return 1
}

check_environment() {
    local ok=0
    echo "== System checks =="

    if command -v wine >/dev/null 2>&1; then
        echo "  wine: $(wine --version)"
    else
        echo "  wine: MISSING (install wine-staging 10+ / 11+)"
        ok=1
    fi

    if command -v yabridgectl >/dev/null 2>&1; then
        echo "  yabridgectl: $(yabridgectl --version)"
        if command -v pacman >/dev/null 2>&1; then
            if pacman -Q yabridge >/dev/null 2>&1 && ! pacman -Q yabridge-wine10-git >/dev/null 2>&1; then
                echo "  WARNING: stock Arch yabridge is installed; Wine 10+/11+ needs yabridge-wine10-git + yabridgectl-wine10-git (new-wine10-embedding)"
            fi
        fi
    else
        echo "  yabridgectl: MISSING (install yabridge from the new-wine10-embedding branch)"
        ok=1
    fi

    if command -v python3 >/dev/null 2>&1; then
        echo "  python3: $(python3 --version)"
    else
        echo "  python3: MISSING (needed for ReasonableCompanion)"
    fi

    if has_flatpak_bottles; then
        echo "  bottles: Flatpak (com.usebottles.bottles)"
    elif command -v bottles-cli >/dev/null 2>&1 || command -v bottles >/dev/null 2>&1; then
        echo "  bottles: native"
    else
        echo "  bottles: not found (install com.usebottles.bottles or pass --prefix PATH)"
    fi

    if id -nG "$USER" | grep -qw realtime; then
        echo "  realtime group: yes (ulimit -r = $(ulimit -r))"
    else
        echo "  WARNING: $USER is not in the 'realtime' group (install realtime-privileges, run 'sudo gpasswd -a $USER realtime', then log back in)"
    fi

    if [[ -n "${WINEPREFIX:-}" ]]; then
        echo "  WARNING: WINEPREFIX is set globally ($WINEPREFIX). Unset it from ~/.bashrc and ~/.config/environment.d/ so yabridge uses the Reason bottle automatically."
    fi

    return "$ok"
}

import_bottle_config() {
    local name="$1"
    local cfg_to_import="$BOTTLE_CFG"
    local tmp_cfg=""

    if [[ "$name" != "Reason14" ]]; then
        tmp_cfg="$(mktemp "$REPO_DIR/bottles/.reason14-XXXXXX.yml")"
        python3 - "$BOTTLE_CFG" "$tmp_cfg" "$name" <<'PY'
import re, sys
src, dst, name = sys.argv[1], sys.argv[2], sys.argv[3]
with open(src, "r", encoding="utf-8") as f:
    text = f.read()
text = re.sub(r"^Name:\s*.*$", f"Name: {name}", text, count=1, flags=re.MULTILINE)
text = re.sub(r"^Path:\s*.*$", f"Path: {name}", text, count=1, flags=re.MULTILINE)
with open(dst, "w", encoding="utf-8") as f:
    f.write(text)
PY
        cfg_to_import="$tmp_cfg"
    fi

    cleanup_tmp() {
        [[ -n "$tmp_cfg" && -f "$tmp_cfg" ]] && rm -f "$tmp_cfg"
    }
    trap cleanup_tmp RETURN

    if has_flatpak_bottles; then
        echo "== Importing Bottles configuration ($name) =="
        flatpak run \
            --filesystem="$REPO_DIR/bottles:ro" \
            --command=python3 \
            com.usebottles.bottles \
            -c '
import sys
sys.path.insert(0, "/app/share/bottles")
from bottles.backend.managers.backup import BackupManager
res = BackupManager.import_backup("config", sys.argv[1])
if not res.ok:
    raise SystemExit(res.message or "Bottles config import failed")
print("Imported bottle:", sys.argv[2])
' "$cfg_to_import" "$name"
        [[ -n "$tmp_cfg" && -f "$tmp_cfg" ]] && rm -f "$tmp_cfg"
        trap - RETURN
        return 0
    fi

    if python3 -c "import bottles" >/dev/null 2>&1; then
        echo "== Importing Bottles configuration ($name) =="
        python3 - "$cfg_to_import" "$name" <<'PY'
import sys
from bottles.backend.managers.backup import BackupManager
res = BackupManager.import_backup("config", sys.argv[1])
if not res.ok:
    raise SystemExit(res.message or "Bottles config import failed")
print("Imported bottle:", sys.argv[2])
PY
        [[ -n "$tmp_cfg" && -f "$tmp_cfg" ]] && rm -f "$tmp_cfg"
        trap - RETURN
        return 0
    fi

    [[ -n "$tmp_cfg" && -f "$tmp_cfg" ]] && rm -f "$tmp_cfg"
    trap - RETURN
    echo "Automatic import requires Flatpak Bottles (com.usebottles.bottles) or python-bottles." >&2
    echo "In Bottles GUI, open the top-right menu -> Import -> Import a Bottle backup -> Configuration, and select:" >&2
    echo "  $BOTTLE_CFG" >&2
    return 1
}

install_wrappers() {
    local bin_dir="${HOME}/.local/bin"
    local app_dir="${HOME}/.local/share/applications"
    mkdir -p "$bin_dir" "$app_dir"

    chmod +x "$REPO_DIR/scripts/find-prefix.sh" "$REPO_DIR/scripts/reason14" "$REPO_DIR/scripts/reason-companion" \
        "$REPO_DIR/reasonable-companion/download_packs.py" "$REPO_DIR/reasonable-companion/reasonable_companion_gui.py"

    ln -sfn "$REPO_DIR/scripts/reason14" "$bin_dir/reason14"
    ln -sfn "$REPO_DIR/scripts/reason-companion" "$bin_dir/reason-companion"

    cat > "$bin_dir/reasonable-companion" <<EOF
#!/usr/bin/env bash
exec python3 "$REPO_DIR/reasonable-companion/download_packs.py" "\$@"
EOF
    chmod +x "$bin_dir/reasonable-companion"

    cat > "$bin_dir/reasonable-companion-gui" <<EOF
#!/usr/bin/env bash
exec python3 "$REPO_DIR/reasonable-companion/reasonable_companion_gui.py" "\$@"
EOF
    chmod +x "$bin_dir/reasonable-companion-gui"

    cat > "$app_dir/reason-14.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Reason 14
Comment=Reason 14 DAW
Exec=$bin_dir/reason14 %f
Terminal=false
Categories=AudioVideo;Audio;Music;
StartupWMClass=reason.exe
EOF

    cat > "$app_dir/reason-companion.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Reason Companion
Comment=Reason Companion
Exec=$bin_dir/reason-companion
Terminal=false
Categories=AudioVideo;Audio;Music;
StartupWMClass=reason companion.exe
EOF

    cat > "$app_dir/reasonable-companion.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Reasonable Companion
Comment=Download Reason sound packs
Exec=$bin_dir/reasonable-companion-gui
Terminal=false
Categories=AudioVideo;Audio;Music;
EOF

    echo "== Installed launchers in $bin_dir and desktop files in $app_dir =="
    case ":$PATH:" in
        *":$bin_dir:"*) ;;
        *) echo "  Add $bin_dir to PATH in ~/.bashrc or ~/.profile if needed." ;;
    esac
}

check_environment || {
    echo "Install missing required tools above and re-run." >&2
    exit 1
}

if [[ "$CHECK_ONLY" -eq 1 ]]; then
    exit 0
fi

PREFIX=""
if [[ -n "$PREFIX_OVERRIDE" ]]; then
    if [[ ! -d "$PREFIX_OVERRIDE/drive_c" ]]; then
        echo "Prefix does not contain drive_c: $PREFIX_OVERRIDE" >&2
        exit 1
    fi
    PREFIX="$(readlink -f "$PREFIX_OVERRIDE")"
else
    if ! PREFIX="$(find_named_bottle_dir "$BOTTLE_NAME")"; then
        import_bottle_config "$BOTTLE_NAME"
        PREFIX="$(find_named_bottle_dir "$BOTTLE_NAME")" || {
            echo "Bottle created, but its folder could not be located automatically. Pass --prefix PATH." >&2
            exit 1
        }
    else
        echo "== Using existing bottle '$BOTTLE_NAME' at $PREFIX =="
    fi
fi

configure_yabridge_toml() {
    local bridge_dir="${HOME}/.vst3/yabridge"
    local toml_file="$bridge_dir/yabridge.toml"
    [[ -d "$bridge_dir" ]] || return 0

    if [[ -f "$toml_file" ]] && grep -qF '["Reason Rack Plugin.so"]' "$toml_file"; then
        return 0
    fi

    echo "== Configuring yabridge scaling workaround in $toml_file =="
    if [[ -f "$toml_file" && -s "$toml_file" ]]; then
        printf '\n' >> "$toml_file"
    fi
    cat >> "$toml_file" <<'EOF'
["Reason Rack Plugin.so"]
editor_disable_host_scaling = true
EOF
}

if [[ -n "$INSTALLER_PATH" ]]; then
    if [[ ! -f "$INSTALLER_PATH" ]]; then
        echo "Installer not found: $INSTALLER_PATH" >&2
        exit 1
    fi
    echo "== Preparing prefix for host Wine ($(wine --version)) =="
    WINEPREFIX="$PREFIX" WINEDLLOVERRIDES="mscoree,mshtml=" WINEDEBUG=-all wineboot -u
    WINEPREFIX="$PREFIX" wineserver -w || true
    echo "== Running Reason 14 installer in $PREFIX =="
    WINEPREFIX="$PREFIX" wine "$INSTALLER_PATH"
    WINEPREFIX="$PREFIX" wineserver -w || true
fi

VST3_DIR="$PREFIX/drive_c/Program Files/Common Files/VST3"
if [[ -d "$VST3_DIR/Reason Rack Plugin.vst3" ]]; then
    echo "== Updating prefix for host Wine ($(wine --version)) =="
    WINEPREFIX="$PREFIX" WINEDLLOVERRIDES="mscoree,mshtml=" WINEDEBUG=-all wineboot -u
    WINEPREFIX="$PREFIX" wineserver -w

    echo "== Syncing yabridge =="
    if ! yabridgectl list 2>/dev/null | grep -qxF "$VST3_DIR"; then
        yabridgectl add "$VST3_DIR"
    fi
    yabridgectl sync
    configure_yabridge_toml
else
    echo
    echo "Reason Rack Plugin.vst3 is not installed in this prefix yet."
    echo "Next:"
    echo "  1. Download Install Reason 14.exe from Reason Studios."
    echo "  2. Run it inside the bottle:"
    echo "       WINEPREFIX=\"$PREFIX\" wine ~/Downloads/Install\\ Reason\\ 14.exe"
    echo "     Or re-run: $0 --prefix \"$PREFIX\" --installer ~/Downloads/Install\\ Reason\\ 14.exe"
fi

if [[ "$NO_WRAPPERS" -eq 0 ]]; then
    install_wrappers
fi

echo
echo "Next steps:"
echo "  - Run 'reason-companion' to sign in and install Rack Extensions."
echo "  - Run 'reasonable-companion-gui' (or 'reasonable-companion --wine-prefix \"$PREFIX\"') to batch-download sound packs."
echo "  - In your DAW, add ~/.vst3 and rescan plugins."
