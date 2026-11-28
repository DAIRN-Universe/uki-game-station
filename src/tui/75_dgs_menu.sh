# DAIRN GAME STATION retro terminal menu.
DGS_ASSET_ROOT=""
DGS_CONFIG_FILE=""
DGS_LOCALE="en"
DGS_REDUCED_MOTION=0
DGS_COLOR=0
DGS_RESIZED=0
DGS_FRAME=0
DGS_SELECTED=0
DGS_VIEW="main"
DGS_STATUS=""
DGS_SAVED_STTY=""
DGS_PENDING_EXIT=0
DGS_RENDERED_VIEW=""
DGS_BACKGROUND="44"
declare -A DGS_STRINGS=()
declare -A DGS_THEME=()
declare -a DGS_PREVIOUS_FRAME=()
declare -a DGS_FRAME_LINES=()
declare -a DGS_FRAME_WIDTHS=()
declare -a DGS_LOGO=()
declare -a DGS_STEPPE=()
declare -a DGS_SPRITE_IDLE=()
declare -a DGS_SPRITE_BLINK=()
declare -a DGS_SPRITE_FLY=()

dgs_find_assets() {
    local binary_dir
    binary_dir="$(dirname -- "$SELF_BIN")"
    local candidate
    for candidate in \
        "${DGS_ASSET_DIR:-}" \
        "$binary_dir/../share/uki-game-station/dgs" \
        "$binary_dir/../assets/dgs" \
        "$binary_dir/../src/gamectl_runner/assets/dgs" \
        "$binary_dir/../dgs_assets" \
        "${XDG_DATA_HOME:-$HOME/.local/share}/dgs/assets" \
        "/usr/share/uki-game-station/dgs"; do
        [ -n "$candidate" ] && [ -f "$candidate/locales/en.conf" ] || continue
        DGS_ASSET_ROOT="$candidate"
        return 0
    done
    return 1
}

dgs_valid_locale() {
    case "${1:-}" in
        en|ru|kk) return 0 ;;
        *) return 1 ;;
    esac
}

dgs_load_locale() {
    local locale_file="$DGS_ASSET_ROOT/locales/$DGS_LOCALE.conf"
    [ -r "$locale_file" ] || locale_file="$DGS_ASSET_ROOT/locales/en.conf"
    DGS_STRINGS=()
    local key value
    while IFS='=' read -r key value || [ -n "$key$value" ]; do
        [[ "$key" =~ ^[a-z_]+$ ]] || continue
        DGS_STRINGS["$key"]="$value"
    done < "$locale_file"
}

dgs_text() {
    printf '%s' "${DGS_STRINGS[${1:-}]:-${1:-}}"
}

dgs_load_theme() {
    DGS_THEME=()
    local key value colors color_pattern='^[0-9;]+$' theme_file="$DGS_ASSET_ROOT/themes/retro.conf"
    colors="$(tput colors 2>/dev/null || printf '0')"
    if [[ "$colors" =~ ^[0-9]+$ ]] && [ "$colors" -ge 256 ] &&
        [ -r "$DGS_ASSET_ROOT/themes/retro-256.conf" ]; then
        theme_file="$DGS_ASSET_ROOT/themes/retro-256.conf"
    fi
    while IFS='=' read -r key value || [ -n "$key$value" ]; do
        [[ "$key" =~ ^[a-z_0-9]+$ ]] || continue
        case "$key" in
            stars_*) ;;
            *) [[ "$value" =~ $color_pattern ]] || continue ;;
        esac
        DGS_THEME["$key"]="$value"
    done < "$theme_file"
    DGS_BACKGROUND="${DGS_THEME[background]:-44}"
}

dgs_load_visual_assets() {
    DGS_LOGO=()
    DGS_STEPPE=()
    DGS_SPRITE_IDLE=()
    DGS_SPRITE_BLINK=()
    DGS_SPRITE_FLY=()
    [ -r "$DGS_ASSET_ROOT/artwork/dairn-logo.txt" ] &&
        mapfile -t DGS_LOGO < "$DGS_ASSET_ROOT/artwork/dairn-logo.txt"
    [ -r "$DGS_ASSET_ROOT/artwork/great-steppe.txt" ] &&
        mapfile -t DGS_STEPPE < "$DGS_ASSET_ROOT/artwork/great-steppe.txt"
    [ -r "$DGS_ASSET_ROOT/sprites/idle.txt" ] &&
        mapfile -t DGS_SPRITE_IDLE < "$DGS_ASSET_ROOT/sprites/idle.txt"
    [ -r "$DGS_ASSET_ROOT/sprites/blink.txt" ] &&
        mapfile -t DGS_SPRITE_BLINK < "$DGS_ASSET_ROOT/sprites/blink.txt"
    [ -r "$DGS_ASSET_ROOT/sprites/fly.txt" ] &&
        mapfile -t DGS_SPRITE_FLY < "$DGS_ASSET_ROOT/sprites/fly.txt"
    [ "${#DGS_LOGO[@]}" -gt 0 ] || DGS_LOGO=("DAIRN")
    [ "${#DGS_STEPPE[@]}" -gt 0 ] || DGS_STEPPE=("       /\\          /\\" "______/  \\________/  \\______")
    [ "${#DGS_SPRITE_IDLE[@]}" -gt 0 ] || DGS_SPRITE_IDLE=("  /\\   /\\" " /  o o  \\" "(    ^    )" " /|     |\\" "(_|     |_)" )
    [ "${#DGS_SPRITE_BLINK[@]}" -gt 0 ] || DGS_SPRITE_BLINK=("  /\\   /\\" " /  - -  \\" "(    ^    )" " /|     |\\" "(_|     |_)" )
    [ "${#DGS_SPRITE_FLY[@]}" -gt 0 ] || DGS_SPRITE_FLY=(" \\  /\\   /\\  /" "  \\/  o o  \\/" "  /    ^    \\" " /|     |\\" "(_|     |_)" )
}

dgs_load_config() {
    DGS_CONFIG_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/dgs/ui.conf"
    local key value
    if [ -r "$DGS_CONFIG_FILE" ]; then
        while IFS='=' read -r key value || [ -n "$key$value" ]; do
            case "$key" in
                language)
                    if dgs_valid_locale "$value"; then DGS_LOCALE="$value"; fi
                    ;;
                reduced_motion)
                    case "$value" in 0|1) DGS_REDUCED_MOTION="$value" ;; esac
                    ;;
            esac
        done < "$DGS_CONFIG_FILE"
    fi

    if dgs_valid_locale "${DGS_LANG:-}"; then
        DGS_LOCALE="$DGS_LANG"
    elif [ -z "${DGS_LANG:-}" ]; then
        case "${LC_ALL:-${LC_MESSAGES:-${LANG:-}}}" in
            ru*|RU*) DGS_LOCALE=ru ;;
            kk*|KK*) DGS_LOCALE=kk ;;
        esac
    fi
    [ "${DGS_REDUCED_MOTION:-0}" = 1 ] && DGS_REDUCED_MOTION=1
}

dgs_save_config() {
    local config_dir temp_file
    config_dir="$(dirname -- "$DGS_CONFIG_FILE")"
    if ! mkdir -p "$config_dir" 2>/dev/null; then
        DGS_STATUS="$(dgs_text settings_save_error)"
        return 1
    fi
    temp_file="$(mktemp "$DGS_CONFIG_FILE.tmp.XXXXXX" 2>/dev/null)" || {
        DGS_STATUS="$(dgs_text settings_save_error)"
        return 1
    }
    if ! (umask 077; printf 'language=%s\nreduced_motion=%s\n' \
        "$DGS_LOCALE" "$DGS_REDUCED_MOTION" > "$temp_file") ||
        ! mv -f -- "$temp_file" "$DGS_CONFIG_FILE"; then
        rm -f -- "$temp_file"
        DGS_STATUS="$(dgs_text settings_save_error)"
        return 1
    fi
    DGS_STATUS="$(dgs_text settings_saved)"
    return 0
}

dgs_terminal_size() {
    local columns lines
    columns="$(tput cols 2>/dev/null || printf '%s' "${COLUMNS:-80}")"
    lines="$(tput lines 2>/dev/null || printf '%s' "${LINES:-24}")"
    [[ "$columns" =~ ^[0-9]+$ ]] && [ "$columns" -gt 0 ] || columns=80
    [[ "$lines" =~ ^[0-9]+$ ]] && [ "$lines" -gt 0 ] || lines=24
    DGS_COLUMNS="$columns"
    DGS_LINES="$lines"
}

dgs_color() {
    [ "$DGS_COLOR" -eq 1 ] || return 0
    case "${1:-accent}" in
        reset) printf '\033[39m\033[%sm' "$DGS_BACKGROUND" ;;
        background) printf '\033[%sm' "$DGS_BACKGROUND" ;;
        *) printf '\033[%sm' "${DGS_THEME[${1:-accent}]:-39}" ;;
    esac
}

dgs_read_key() {
    local key second third
    DGS_KEY=""
    if [ "$DGS_REDUCED_MOTION" -eq 1 ]; then
        IFS= read -r -s -N 1 key || return 1
    else
        IFS= read -r -s -N 1 -t 0.12 key || return 1
    fi
    if [ "$key" = $'\033' ]; then
        if IFS= read -r -s -N 1 -t 0.04 second; then
            if [[ "$second" == '[' || "$second" == 'O' ]] &&
                IFS= read -r -s -N 1 -t 0.04 third; then
                case "$third" in
                    A) DGS_KEY=up ;;
                    B) DGS_KEY=down ;;
                    C) DGS_KEY=right ;;
                    D) DGS_KEY=left ;;
                esac
            fi
        else
            DGS_KEY=escape
        fi
    elif [ "$key" = $'\r' ] || [ "$key" = $'\n' ]; then
        DGS_KEY=enter
    fi
    return 0
}

dgs_cycle_language() {
    case "$DGS_LOCALE" in
        en) DGS_LOCALE=ru ;;
        ru) DGS_LOCALE=kk ;;
        kk) DGS_LOCALE=en ;;
    esac
    dgs_load_locale
    dgs_save_config || true
}

dgs_suspend() {
    printf '\033[0m\033[?25h'
    stty echo icanon 2>/dev/null || true
    exit_tui_screen
}

dgs_resume() {
    DGS_SAVED_STTY="$(stty -g 2>/dev/null || true)"
    enter_tui_screen
    if ! stty -echo -icanon min 1 time 0 2>/dev/null; then
        DGS_STATUS="$(dgs_text terminal_input_error)"
        return 1
    fi
    printf '\033[?25l'
    dgs_install_signal_traps
    DGS_RESIZED=1
    return 0
}

dgs_signal_exit() {
    local exit_code="${1:-143}"
    trap - EXIT INT TERM WINCH
    printf '\033[0m\033[?25h'
    exit_tui_screen
    if [ -n "$DGS_SAVED_STTY" ]; then
        stty "$DGS_SAVED_STTY" 2>/dev/null || stty echo icanon 2>/dev/null || true
    else
        stty echo icanon 2>/dev/null || true
    fi
    exit "$exit_code"
}

dgs_install_signal_traps() {
    trap 'DGS_PENDING_EXIT=130' INT
    trap 'DGS_PENDING_EXIT=143' TERM
    trap 'DGS_RESIZED=1' WINCH
}

dgs_open_existing() {
    local destination="$1" rc=0
    if ! command -v fzf >/dev/null 2>&1; then
        DGS_STATUS="$(dgs_text fzf_required)"
        return 0
    fi
    dgs_suspend
    case "$destination" in
        library) library_menu true || rc=$? ;;
        dashboard) dashboard_menu || rc=$? ;;
    esac
    dgs_resume || return $?
    flush_tty_input
    if [ "$rc" -ne 0 ]; then DGS_STATUS="$(dgs_text destination_error)"; fi
    return 0
}

dgs_main_key() {
    case "$DGS_KEY" in
        up) DGS_SELECTED=$(( (DGS_SELECTED + 4) % 5 )); DGS_STATUS="" ;;
        down) DGS_SELECTED=$(( (DGS_SELECTED + 1) % 5 )); DGS_STATUS="" ;;
        escape) return 1 ;;
        enter)
            case "$DGS_SELECTED" in
                0) dgs_open_existing library ;;
                1) dgs_open_existing dashboard ;;
                2) DGS_VIEW=monitor ;;
                3) DGS_VIEW=settings; DGS_SELECTED=0 ;;
                4) return 1 ;;
            esac
            ;;
    esac
    return 0
}

dgs_settings_key() {
    case "$DGS_KEY" in
        up) DGS_SELECTED=$(( (DGS_SELECTED + 2) % 3 )) ;;
        down) DGS_SELECTED=$(( (DGS_SELECTED + 1) % 3 )) ;;
        escape) DGS_VIEW=main; DGS_SELECTED=0 ;;
        enter|left|right)
            case "$DGS_SELECTED" in
                0) dgs_cycle_language ;;
                1)
                    if [ "$DGS_REDUCED_MOTION" -eq 1 ]; then DGS_REDUCED_MOTION=0
                    else DGS_REDUCED_MOTION=1
                    fi
                    dgs_save_config || true
                    ;;
                2) DGS_VIEW=main; DGS_SELECTED=0 ;;
            esac
            ;;
    esac
    return 0
}

dgs_monitor_key() {
    case "$DGS_KEY" in
        escape|enter|left|right|up|down) DGS_VIEW=main; DGS_SELECTED=2 ;;
    esac
    return 0
}

dgs_menu() {
    if [ ! -t 0 ] || [ ! -t 1 ]; then
        printf '[ERROR] DAIRN GAME STATION requires an interactive terminal (TTY).\n' >&2
        return 1
    fi
    if ! dgs_find_assets; then
        printf '[ERROR] DAIRN GAME STATION assets were not found.\n' >&2
        return 1
    fi
    dgs_load_config
    dgs_load_locale
    dgs_load_theme
    dgs_load_visual_assets
    if [ -t 1 ] && [ "${TERM:-dumb}" != "dumb" ] && [ -z "${NO_COLOR:-}" ]; then
        DGS_COLOR=1
    fi
    DGS_VIEW=main
    DGS_SELECTED=0
    DGS_STATUS=""
    DGS_FRAME=0
    DGS_PENDING_EXIT=0
    DGS_RESIZED=1
    DGS_RENDERED_VIEW=""
    DGS_PREVIOUS_FRAME=()
    DGS_SAVED_STTY="$(stty -g 2>/dev/null || true)"
    enter_tui_screen
    if [ "${GAMECTL_IN_ALT_SCREEN:-0}" -ne 1 ] ||
        ! stty -echo -icanon min 1 time 0 2>/dev/null; then
        printf '\033[0m\033[?25h'
        exit_tui_screen
        printf '[ERROR] Could not configure terminal input for DAIRN GAME STATION.\n' >&2
        return 1
    fi
    dgs_install_signal_traps
    printf '\033[?25l'

    local menu_rc=0
    while true; do
        dgs_render
        dgs_read_key || true
        if [ "$DGS_PENDING_EXIT" -ne 0 ]; then
            dgs_signal_exit "$DGS_PENDING_EXIT"
        fi
        if [ "$DGS_RESIZED" -eq 1 ]; then
            stty -echo -icanon min 1 time 0 2>/dev/null || true
        fi
        if [ -n "$DGS_KEY" ]; then
            case "$DGS_VIEW" in
                main) dgs_main_key || { menu_rc=0; break; } ;;
                settings) dgs_settings_key ;;
                monitor) dgs_monitor_key ;;
            esac
        fi
        if [ "$DGS_REDUCED_MOTION" -eq 0 ]; then DGS_FRAME=$((DGS_FRAME + 1)); fi
    done
    trap - INT TERM WINCH
    printf '\033[0m\033[?25h'
    exit_tui_screen
    DGS_SAVED_STTY=""
    return "$menu_rc"
}