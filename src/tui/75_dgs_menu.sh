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
declare -A DGS_STRINGS=()
declare -A DGS_THEME=()
declare -a DGS_PREVIOUS_FRAME=()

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
    local key value color_pattern='^[0-9;]+$' theme_file="$DGS_ASSET_ROOT/themes/retro.conf"
    while IFS='=' read -r key value || [ -n "$key$value" ]; do
        [[ "$key" =~ ^[a-z_]+$ ]] || continue
        [[ "$value" =~ $color_pattern ]] || continue
        DGS_THEME["$key"]="$value"
    done < "$theme_file"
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
    [[ "$columns" =~ ^[0-9]+$ ]] && [ "$columns" -ge 20 ] || columns=80
    [[ "$lines" =~ ^[0-9]+$ ]] && [ "$lines" -ge 10 ] || lines=24
    DGS_COLUMNS="$columns"
    DGS_LINES="$lines"
}

dgs_color() {
    [ "$DGS_COLOR" -eq 1 ] && printf '\033[%sm' "${DGS_THEME[${1:-accent}]:-36}"
}

dgs_center() {
    local text="${1:-}" width="${2:-$DGS_COLUMNS}"
    local padding=$(( (width - ${#text}) / 2 ))
    [ "$padding" -lt 0 ] && padding=0
    printf '%*s%s\n' "$padding" '' "$text"
}

dgs_draw_sprite() {
    local pose="${1:-idle}" movement="${2:-0}" line padding max_padding
    local sprite_file="$DGS_ASSET_ROOT/sprites/$pose.txt"
    local -a sprite=()
    mapfile -t sprite < "$sprite_file"
    padding=$(( (DGS_COLUMNS - 20) / 2 + movement ))
    max_padding=$((DGS_COLUMNS - 20))
    [ "$max_padding" -lt 0 ] && max_padding=0
    [ "$padding" -lt 0 ] && padding=0
    [ "$padding" -gt "$max_padding" ] && padding="$max_padding"
    for line in "${sprite[@]}"; do
        printf '%*s' "$padding" ''
        dgs_color sprite
        printf '%s' "$line"
        dgs_color reset
        printf '\n'
    done
}

dgs_draw_background() {
    local frame_key="sky_$((DGS_FRAME % 3 + 1))"
    local sky="${DGS_THEME[$frame_key]:-*    .      +    .     *}"
    dgs_color background
    dgs_center "$sky"
    dgs_color reset
    printf '\n'
}

dgs_draw_menu_items() {
    local -a labels=("$(dgs_text menu_collection)" "$(dgs_text menu_games)" \
        "$(dgs_text menu_monitor)" "$(dgs_text menu_settings)" "$(dgs_text menu_exit)")
    local i cursor
    for i in "${!labels[@]}"; do
        if [ "$i" -eq "$DGS_SELECTED" ]; then
            cursor='>'
            if [ "$DGS_REDUCED_MOTION" -eq 0 ] && [ $((DGS_FRAME % 2)) -eq 1 ]; then
                cursor='>>'
            fi
            dgs_color selected
            printf '   %-2s %d. %s' "$cursor" "$((i + 1))" "${labels[$i]}"
            dgs_color reset
            printf '\n'
        else
            dgs_color menu
            printf '     %d. %s\n' "$((i + 1))" "${labels[$i]}"
            dgs_color reset
        fi
    done
}

dgs_draw_settings() {
    local motion
    if [ "$DGS_REDUCED_MOTION" -eq 1 ]; then
        motion="$(dgs_text value_on)"
    else
        motion="$(dgs_text value_off)"
    fi
    printf '\n'
    dgs_center "$(dgs_text settings_title)"
    printf '\n'
    if [ "$DGS_SELECTED" -eq 0 ]; then dgs_color selected; fi
    printf '   %s: %s\n' "$(dgs_text settings_language)" "$(dgs_text "language_$DGS_LOCALE")"
    dgs_color reset
    if [ "$DGS_SELECTED" -eq 1 ]; then dgs_color selected; fi
    printf '   %s: %s\n' "$(dgs_text settings_motion)" "$motion"
    dgs_color reset
    if [ "$DGS_SELECTED" -eq 2 ]; then dgs_color selected; fi
    printf '   %s\n' "$(dgs_text settings_back)"
    dgs_color reset
    printf '\n'
    dgs_center "$(dgs_text settings_hint)"
}

dgs_draw_monitor() {
    printf '\n'
    dgs_center "$(dgs_text monitor_title)"
    printf '\n'
    dgs_center "$(dgs_text monitor_cpu)"
    dgs_center "$(dgs_text monitor_memory)"
    dgs_center "$(dgs_text monitor_gpu)"
    printf '\n'
    dgs_center "$(dgs_text monitor_deferred)"
    dgs_center "$(dgs_text press_return)"
}

dgs_render_content() {
    dgs_draw_background
    dgs_color logo
    if [ "$DGS_REDUCED_MOTION" -eq 0 ] && [ $((DGS_FRAME % 2)) -eq 1 ]; then
        dgs_center 'D A I R N   G A M E   S T A T I O N'
    else
        dgs_center 'DAIRN GAME STATION'
    fi
    dgs_color reset
    dgs_center "$(dgs_text subtitle)"
    printf '\n'

    local pose=idle sprite_movement=0 flight_frame=$((DGS_FRAME % 97))
    if [ "$DGS_REDUCED_MOTION" -eq 0 ] && [ "$flight_frame" -ge 88 ]; then
        pose=fly
        sprite_movement=$(((flight_frame - 88) * 4))
    elif [ "$DGS_REDUCED_MOTION" -eq 0 ] && [ $((DGS_FRAME % 19)) -eq 18 ]; then
        pose=blink
    fi
    dgs_draw_sprite "$pose" "$sprite_movement"

    case "$DGS_VIEW" in
        main)
            dgs_draw_menu_items
            printf '\n'
            dgs_center "$(dgs_text controls)"
            ;;
        settings) dgs_draw_settings ;;
        monitor) dgs_draw_monitor ;;
    esac
    if [ -n "$DGS_STATUS" ]; then
        printf '\n'
        dgs_color status
        dgs_center "$DGS_STATUS"
        dgs_color reset
    fi
}

dgs_render() {
    dgs_terminal_size
    local frame force_redraw=0 updates="" i row_count
    local -a current_frame=()
    if [ "$DGS_RESIZED" -eq 1 ]; then
        force_redraw=1
        DGS_RESIZED=0
    fi
    if [ "${#DGS_PREVIOUS_FRAME[@]}" -eq 0 ] ||
        [ "$DGS_RENDERED_VIEW" != "$DGS_VIEW" ]; then
        force_redraw=1
    fi

    frame="$(dgs_render_content)"
    mapfile -t current_frame <<< "$frame"
    row_count="${#current_frame[@]}"
    if [ "${#DGS_PREVIOUS_FRAME[@]}" -gt "$row_count" ]; then
        row_count="${#DGS_PREVIOUS_FRAME[@]}"
    fi

    if [ "$force_redraw" -eq 1 ]; then
        printf '\033[H\033[2J%s' "$frame"
    else
        for ((i = 0; i < row_count; i++)); do
            if [ "$i" -ge "${#current_frame[@]}" ]; then
                printf -v updates '%s\033[%d;1H\033[K' "$updates" "$((i + 1))"
            elif [ "$i" -ge "${#DGS_PREVIOUS_FRAME[@]}" ] ||
                [ "${current_frame[$i]}" != "${DGS_PREVIOUS_FRAME[$i]}" ]; then
                printf -v updates '%s\033[%d;1H%s\033[K' \
                    "$updates" "$((i + 1))" "${current_frame[$i]}"
            fi
        done
        [ -n "$updates" ] && printf '%s' "$updates"
    fi
    DGS_PREVIOUS_FRAME=("${current_frame[@]}")
    DGS_RENDERED_VIEW="$DGS_VIEW"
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
    dgs_install_signal_traps
    DGS_RESIZED=1
    return 0
}

dgs_signal_exit() {
    local exit_code="${1:-143}"
    trap - EXIT INT TERM WINCH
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
        exit_tui_screen
        printf '[ERROR] Could not configure terminal input for DAIRN GAME STATION.\n' >&2
        return 1
    fi
    dgs_install_signal_traps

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
    exit_tui_screen
    DGS_SAVED_STTY=""
    return "$menu_rc"
}