#!/usr/bin/env bash
set -euo pipefail

# Resolve a bottle folder or placeholder.yml to its real directory path.
resolve_bottle_dir() {
    local candidate="$1"
    local target
    if [[ -f "$candidate/placeholder.yml" ]]; then
        target=$(sed -n 's/^Path:[[:space:]]*//p' "$candidate/placeholder.yml" | head -n1 | tr -d "\"'")
        [[ -n "$target" ]] && candidate="$target"
    fi
    if [[ -d "$candidate/drive_c" ]]; then
        readlink -f "$candidate"
        return 0
    fi
    return 1
}

# Locate a Reason 14 Wine/Bottles prefix and print its path.
find_reason_prefix() {
    if [[ -n "${REASON_PREFIX:-}" && -d "${REASON_PREFIX}/drive_c" ]]; then
        readlink -f "$REASON_PREFIX"
        return 0
    fi

    local roots=(
        "${HOME}/.var/app/com.usebottles.bottles/data/bottles/bottles"
        "${HOME}/.local/share/bottles/bottles"
    )
    local preferred="${REASON_BOTTLE:-Reason14}"
    local root entry resolved

    # First pass: look for a prefix that already has Reason 14 installed.
    for root in "${roots[@]}"; do
        [[ -d "$root" ]] || continue
        for entry in "$root/$preferred" "$root"/*; do
            [[ -e "$entry" ]] || continue
            resolved="$(resolve_bottle_dir "$entry")" || continue
            if [[ -f "$resolved/drive_c/Program Files/Propellerhead/Reason 14/Reason.exe" ]]; then
                printf '%s\n' "$resolved"
                return 0
            fi
        done
    done

    if [[ -f "${HOME}/.wine/drive_c/Program Files/Propellerhead/Reason 14/Reason.exe" ]]; then
        readlink -f "${HOME}/.wine"
        return 0
    fi

    # Second pass: fall back to the named bottle even before Reason 14 is installed.
    for root in "${roots[@]}"; do
        [[ -d "$root" ]] || continue
        if [[ -e "$root/$preferred" ]]; then
            resolved="$(resolve_bottle_dir "$root/$preferred")" && {
                printf '%s\n' "$resolved"
                return 0
            }
        fi
    done

    return 1
}
