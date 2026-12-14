#!/usr/bin/env bash

VERSION="1.0.0"

CONFIG_DIR="$HOME/.config/wallpaperman"
CONFIG_FILE="$CONFIG_DIR/config"

DEFAULT_WALLPAPER_DIR="$HOME/Pictures/wallpapers"
DEFAULT_LINK_DIR="$HOME/.config/hypr/wallpapers"
DEFAULT_PREVIEW_SIZE="60x30"

show_help() {
    cat <<EOF
wallpaperman v$VERSION

Interactive multi-monitor wallpaper manager for Hyprland.

Usage:
    wallpaperman              Launch wallpaper manager
    wallpaperman --setup      Reconfigure settings
    wallpaperman --help       Show help
    wallpaperman --version    Show version

Configuration:
    $CONFIG_FILE
EOF
}

case "${1:-}" in
    --help|-h)
        show_help
        exit 0
        ;;
    --version|-v)
        echo "wallpaperman v$VERSION"
        exit 0
        ;;
    --setup)
        rm -f -- "$CONFIG_FILE"
        ;;
    "")
        ;;
    *)
        echo "Unknown option: $1"
        show_help
        exit 1
        ;;
esac

DEPENDENCIES=("fzf" "chafa" "jq" "hyprctl")

MISSING=()

for cmd in "${DEPENDENCIES[@]}"; do
    if ! command -v "$cmd" >/dev/null 2>&1; then
        MISSING+=("$cmd")
    fi
done

if [[ ${#MISSING[@]} -gt 0 ]]; then
    echo "Missing dependencies:"
    printf '  - %s\n' "${MISSING[@]}"
    echo
    echo "Arch Linux installation:"
    echo "  sudo pacman -S fzf chafa jq hyprland"
    exit 1
fi

expand_path() {
    case "$1" in
        "~")
            printf '%s\n' "$HOME"
            ;;
        "~/"*)
            printf '%s/%s\n' "$HOME" "${1#~/}"
            ;;
        *)
            printf '%s\n' "$1"
            ;;
    esac
}

load_config() {

    WALLPAPER_DIR=""
    LINK_DIR=""
    PREVIEW_SIZE=""

    [[ -f "$CONFIG_FILE" ]] || return 1

    while IFS='=' read -r key value || [[ -n "${key:-}" ]]; do

        case "$key" in
            WALLPAPER_DIR)
                WALLPAPER_DIR="$value"
                ;;
            LINK_DIR)
                LINK_DIR="$value"
                ;;
            PREVIEW_SIZE)
                PREVIEW_SIZE="$value"
                ;;
        esac

    done < "$CONFIG_FILE"

    [[ -n "$WALLPAPER_DIR" ]] || return 1
    [[ -n "$LINK_DIR" ]] || return 1
    [[ -n "$PREVIEW_SIZE" ]] || return 1

    WALLPAPER_DIR="$(expand_path "$WALLPAPER_DIR")"
    LINK_DIR="$(expand_path "$LINK_DIR")"

    [[ -d "$WALLPAPER_DIR" ]] || return 1
    [[ "$PREVIEW_SIZE" =~ ^[0-9]+x[0-9]+$ ]] || return 1

    return 0
}

setup_config() {

    echo
    echo "WALLPAPERMAN SETUP"
    echo
    echo "Configure your wallpaper manager."
    echo

    # Wallpaper directory
    while true; do

        read -r -p "Wallpaper directory [$DEFAULT_WALLPAPER_DIR]: " input

        WALLPAPER_DIR="$(expand_path "${input:-$DEFAULT_WALLPAPER_DIR}")"

        if [[ -d "$WALLPAPER_DIR" ]]; then
            break
        fi

        echo "Directory does not exist: $WALLPAPER_DIR"

        read -r -p "Create this directory? [Y/n]: " create

        if [[ "$create" =~ ^([Yy]|[Yy][Ee][Ss]|)$ ]]; then
            if mkdir -p -- "$WALLPAPER_DIR"; then
                break
            fi
        fi

        echo "Please choose another directory."
    done

    # Symlink directory
    read -r -p "Symlink directory [$DEFAULT_LINK_DIR]: " input

    LINK_DIR="$(expand_path "${input:-$DEFAULT_LINK_DIR}")"

    if ! mkdir -p -- "$LINK_DIR"; then
        echo "Error: Could not create link directory."
        exit 1
    fi

    read -r -p "Preview size [$DEFAULT_PREVIEW_SIZE]: " input

    PREVIEW_SIZE="${input:-$DEFAULT_PREVIEW_SIZE}"

    if [[ ! "$PREVIEW_SIZE" =~ ^[0-9]+x[0-9]+$ ]]; then
        echo "Invalid preview size. Using default."
        PREVIEW_SIZE="$DEFAULT_PREVIEW_SIZE"
    fi

    mkdir -p "$CONFIG_DIR"

    local temp_config
    temp_config="$(mktemp "$CONFIG_DIR/.config.XXXXXX")"

    {
        printf 'WALLPAPER_DIR=%s\n' "$WALLPAPER_DIR"
        printf 'LINK_DIR=%s\n' "$LINK_DIR"
        printf 'PREVIEW_SIZE=%s\n' "$PREVIEW_SIZE"
    } > "$temp_config"

    chmod 600 "$temp_config"
    mv -f -- "$temp_config" "$CONFIG_FILE"

    echo
    echo "Configuration saved!"
    echo "Location: $CONFIG_FILE"
    echo
}

if ! load_config; then
    echo "No valid configuration found."
    setup_config

    if ! load_config; then
        echo "Error: Configuration is invalid."
        exit 1
    fi
fi

mkdir -p "$LINK_DIR"

if ! hyprctl monitors -j >/dev/null 2>&1; then
    echo "Error: Could not communicate with Hyprland."
    echo "Run wallpaperman inside a Hyprland session."
    exit 1
fi

mapfile -t MONITORS < <(
    hyprctl monitors -j | jq -r '.[].name'
)

if [[ ${#MONITORS[@]} -eq 0 ]]; then
    echo "No connected monitors detected."
    exit 1
fi

mapfile -d '' -t WALLPAPERS < <(
    find "$WALLPAPER_DIR" -type f \
        \( -iname '*.jpg' \
        -o -iname '*.jpeg' \
        -o -iname '*.png' \
        -o -iname '*.webp' \
        -o -iname '*.avif' \
        -o -iname '*.gif' \) \
        -print0 |
    sort -z
)

if [[ ${#WALLPAPERS[@]} -eq 0 ]]; then
    echo "No supported wallpapers found."
    echo "Directory: $WALLPAPER_DIR"
    exit 1
fi

echo
echo "WALLPAPERMAN v$VERSION"
echo
echo "Wallpaper library: $WALLPAPER_DIR"
echo "Output directory:  $LINK_DIR"
echo
echo "Detected monitors:"
printf '  - %s\n' "${MONITORS[@]}"
echo
echo "Found ${#WALLPAPERS[@]} wallpapers."
echo

echo "Select monitors to configure."
echo "Use TAB to select multiple monitors."
echo

mapfile -t SELECTED_MONITORS < <(
    printf '%s\n' "${MONITORS[@]}" |
    fzf \
        --multi \
        --height=70% \
        --border \
        --border-label=" Select Monitors " \
        --reverse \
        --prompt="Monitors > " \
        --header=" TAB: Select  •  ENTER: Confirm  •  ESC: Cancel "
) || true

if [[ ${#SELECTED_MONITORS[@]} -eq 0 ]]; then
    echo "No monitors selected. Exiting."
    exit 0
fi

declare -A SELECTED

for monitor in "${SELECTED_MONITORS[@]}"; do

    echo
    echo "Choose wallpaper for $monitor"

    mapfile -d '' -t choice < <(
        printf '%s\0' "${WALLPAPERS[@]}" |
        fzf \
            --read0 \
            --print0 \
            --prompt="$monitor > " \
            --height=90% \
            --border \
            --border-label=" Wallpaper Library " \
            --reverse \
            --info=inline-right \
            --header=" ↑↓ Navigate  •  ENTER Select  •  ESC Cancel " \
            --pointer="▶" \
            --preview-window='right,60%,border-left' \
            --preview="chafa --format symbols --size $PREVIEW_SIZE --animate off -- {}"
    ) || true

    if [[ ${#choice[@]} -eq 0 ]]; then
        echo
        echo "Selection cancelled."
        echo "Existing wallpapers unchanged."
        exit 0
    fi

    SELECTED["$monitor"]="${choice[0]}"

done

echo
echo "Updating wallpaper links..."
echo

for monitor in "${SELECTED_MONITORS[@]}"; do

    TARGET="$LINK_DIR/$monitor.png"
    TEMP="$LINK_DIR/.$monitor.png.tmp"

    rm -f -- "$TEMP"

    ln -s -- "${SELECTED[$monitor]}" "$TEMP"

    mv -Tf -- "$TEMP" "$TARGET"

    echo "$monitor -> ${SELECTED[$monitor]}"

done

echo
echo "Applying wallpapers through Hyprpaper..."
echo

for monitor in "${SELECTED_MONITORS[@]}"; do

    if ! hyprctl hyprpaper wallpaper \
        "$monitor,$LINK_DIR/$monitor.png"; then

        echo "Warning: Could not update $monitor."
        echo "Check that Hyprpaper is running."
    fi

done

echo
echo "WALLPAPERS UPDATED!"
echo

for monitor in "${SELECTED_MONITORS[@]}"; do
    echo "$monitor: ${SELECTED[$monitor]}"
done

echo
echo "Configuration: $CONFIG_FILE"
echo "Wallpaper links: $LINK_DIR"
echo

