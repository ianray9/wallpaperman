#!/usr/bin/env bash

VERSION="1.2.0"

CONFIG_DIR="$HOME/.config/wallpaperman"
CONFIG_FILE="$CONFIG_DIR/config"

DEFAULT_WALLPAPER_DIR="$HOME/Pictures/wallpapers"
DEFAULT_LINK_DIR="$HOME/.config/hypr/wallpapers"
DEFAULT_PREVIEW_SIZE="60x30"

REMOVE_OPTION="__WALLPAPERMAN_REMOVE__"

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
    echo "Arch Linux:"
    echo "  sudo pacman -S hyprland hyprpaper fzf chafa jq"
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
declare -A REMOVE

for monitor in "${SELECTED_MONITORS[@]}"; do

    echo
    echo "Choose wallpaper for $monitor"

    choice=()

    mapfile -d '' -t choice < <(
        {
            printf '%s\0' "$REMOVE_OPTION"
            printf '%s\0' "${WALLPAPERS[@]}"
        } |
        fzf \
            --read0 \
            --print0 \
            --prompt="$monitor > " \
            --height=90% \
            --border \
            --border-label=" Wallpaper Library " \
            --reverse \
            --info=inline-right \
            --header=" ↑↓ Navigate  •  Enter Select  •  Esc Cancel " \
            --pointer="▶" \
            --preview-window='right,60%,border-left' \
            --preview="if [[ '{}' == '$REMOVE_OPTION' ]]; then echo 'Remove this monitor wallpaper'; echo; echo 'Use the default Hyprland wallpaper'; else chafa --format symbols --size $PREVIEW_SIZE --animate off -- {}; fi" \
            --with-nth=1
    ) || true

    if [[ ${#choice[@]} -eq 0 ]]; then
        echo
        echo "Selection cancelled."
        echo "Existing wallpapers unchanged."
        exit 0
    fi

    if [[ "${choice[0]}" == "$REMOVE_OPTION" ]]; then
        REMOVE["$monitor"]=1
    else
        SELECTED["$monitor"]="${choice[0]}"
    fi

done

echo
echo "Updating wallpaper links..."
echo

for monitor in "${SELECTED_MONITORS[@]}"; do

    TARGET="$LINK_DIR/$monitor.png"
    TEMP="$LINK_DIR/.$monitor.png.tmp"

    rm -f -- "$TEMP"

    if [[ "${REMOVE[$monitor]:-0}" == "1" ]]; then

        if [[ -L "$TARGET" ]]; then
            rm -- "$TARGET"
            echo "$monitor: Wallpaper symlink removed."
        elif [[ -e "$TARGET" ]]; then
            echo "$monitor: Existing non-symlink file preserved."
        else
            echo "$monitor: No wallpaper symlink to remove."
        fi

        continue
    fi

    if [[ -e "$TARGET" && ! -L "$TARGET" ]]; then
        echo "Error: $TARGET exists and is not a symlink."
        echo "Refusing to overwrite it."
        exit 1
    fi

    ln -s -- "${SELECTED[$monitor]}" "$TEMP"

    mv -Tf -- "$TEMP" "$TARGET"

    echo "$monitor -> ${SELECTED[$monitor]}"

done

echo
echo "Applying wallpaper changes..."
echo

restart_hyprpaper() {

    pkill -x hyprpaper 2>/dev/null

    for _ in {1..20}; do
        pgrep -x hyprpaper >/dev/null || break
        sleep 0.1
    done

    if ! hyprctl dispatch exec hyprpaper >/dev/null 2>&1; then
        setsid -f hyprpaper >/dev/null 2>&1
    fi
}

if [[ ${#REMOVE[@]} -gt 0 ]]; then

    restart_hyprpaper
    echo "Hyprpaper restarted."

else

    for monitor in "${SELECTED_MONITORS[@]}"; do

        if hyprctl hyprpaper wallpaper \
            "$monitor,$LINK_DIR/$monitor.png"; then

            echo "$monitor: Wallpaper applied."

        else
            echo "Warning: Could not update $monitor."
            echo "Check that Hyprpaper is running."
        fi

    done

fi

echo
echo "Wallpapers Updated"
echo

for monitor in "${SELECTED_MONITORS[@]}"; do

    if [[ "${REMOVE[$monitor]:-0}" == "1" ]]; then
        echo "$monitor: Default wallpaper requested"
    else
        echo "$monitor: ${SELECTED[$monitor]}"
    fi

done

echo
echo "Configuration: $CONFIG_FILE"
echo "Wallpaper links: $LINK_DIR"
echo
