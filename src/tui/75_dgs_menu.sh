# DAIRN GAME STATION terminal menu.
DGS_ASSET_ROOT=""
DGS_CONFIG_FILE=""
DGS_LOCALE="en"
DGS_REDUCED_MOTION_OVERRIDE="${DGS_REDUCED_MOTION:-}"
DGS_REDUCED_MOTION=0
DGS_COLOR=0
DGS_RESIZED=0
DGS_SELECTED=0
DGS_VIEW="main"
DGS_STATUS=""
DGS_SAVED_STTY=""
DGS_PENDING_EXIT=0
DGS_RENDERED_VIEW=""
DGS_SAMPLE_INTERVAL=2
DGS_WARN_CPU=85
DGS_WARN_MEMORY=90
DGS_WARN_GPU=95
DGS_WARN_VRAM=90
DGS_WARN_CPU_TEMP=85
DGS_WARN_GPU_TEMP=85
DGS_CPU_PERCENT=N/A
DGS_CPU_TOTAL=N/A
DGS_CPU_IDLE=N/A
DGS_CPU_NAME=N/A
DGS_CPU_TEMP=N/A
DGS_MEM_USED=N/A
DGS_MEM_TOTAL=N/A
DGS_MEM_PERCENT=N/A
DGS_GPU_COUNT=0
DGS_INTEL_GPU=N/A
DGS_SESSION=TTY
DGS_SAMPLE_DIR=""
DGS_PROBE_PID=""
DGS_PROBE_STARTED=0
DGS_LAST_SAMPLE_AT=-1
DGS_NEXT_SAMPLE_AT=0
DGS_CPU_PREV_TOTAL=""
DGS_CPU_PREV_IDLE=""
DGS_TELEMETRY_STALE=0
declare -A DGS_STRINGS=()
declare -A DGS_THEME=()
declare -a DGS_PREVIOUS_FRAME=()
declare -a DGS_FRAME_LINES=()
declare -a DGS_FRAME_WIDTHS=()
declare -a DGS_GPU_NAMES=()
declare -a DGS_GPU_UTILS=()
declare -a DGS_GPU_USED=()
declare -a DGS_GPU_TOTAL=()
declare -a DGS_GPU_TEMPS=()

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
    local colors
    colors="$(tput colors 2>/dev/null || printf '0')"
    DGS_THEME=([title]='1;36' [border]='36' [menu]='39' [selected]='1;32'
        [monitor]='36' [good]='32' [warning]='33' [status]='31' [hint]='90')
    if [[ "$colors" =~ ^[0-9]+$ ]] && [ "$colors" -ge 8 ] &&
        [ "${TERM:-dumb}" != dumb ] && [ -z "${NO_COLOR:-}" ]; then
        DGS_COLOR=1
    else
        DGS_COLOR=0
    fi
}

dgs_load_visual_assets() {
    return 0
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
                sample_interval)
                    if [[ "$value" =~ ^[0-9]+$ ]] && [ "$value" -ge 1 ] && [ "$value" -le 60 ]; then
                        DGS_SAMPLE_INTERVAL="$value"
                    fi
                    ;;
                warn_cpu)
                    if [[ "$value" =~ ^[0-9]+$ ]] && [ "$value" -ge 1 ] && [ "$value" -le 100 ]; then
                        DGS_WARN_CPU="$value"
                    fi
                    ;;
                warn_memory)
                    if [[ "$value" =~ ^[0-9]+$ ]] && [ "$value" -ge 1 ] && [ "$value" -le 100 ]; then
                        DGS_WARN_MEMORY="$value"
                    fi
                    ;;
                warn_gpu)
                    if [[ "$value" =~ ^[0-9]+$ ]] && [ "$value" -ge 1 ] && [ "$value" -le 100 ]; then
                        DGS_WARN_GPU="$value"
                    fi
                    ;;
                warn_vram)
                    if [[ "$value" =~ ^[0-9]+$ ]] && [ "$value" -ge 1 ] && [ "$value" -le 100 ]; then
                        DGS_WARN_VRAM="$value"
                    fi
                    ;;
                warn_cpu_temp)
                    if [[ "$value" =~ ^[0-9]+$ ]] && [ "$value" -ge 1 ] && [ "$value" -le 120 ]; then
                        DGS_WARN_CPU_TEMP="$value"
                    fi
                    ;;
                warn_gpu_temp)
                    if [[ "$value" =~ ^[0-9]+$ ]] && [ "$value" -ge 1 ] && [ "$value" -le 120 ]; then
                        DGS_WARN_GPU_TEMP="$value"
                    fi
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
    case "$DGS_REDUCED_MOTION_OVERRIDE" in
        0|1) DGS_REDUCED_MOTION="$DGS_REDUCED_MOTION_OVERRIDE" ;;
    esac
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
    if ! (umask 077; printf 'language=%s\nreduced_motion=%s\nsample_interval=%s\nwarn_cpu=%s\nwarn_memory=%s\nwarn_gpu=%s\nwarn_vram=%s\nwarn_cpu_temp=%s\nwarn_gpu_temp=%s\n' \
        "$DGS_LOCALE" "$DGS_REDUCED_MOTION" "$DGS_SAMPLE_INTERVAL" "$DGS_WARN_CPU" "$DGS_WARN_MEMORY" \
        "$DGS_WARN_GPU" "$DGS_WARN_VRAM" "$DGS_WARN_CPU_TEMP" "$DGS_WARN_GPU_TEMP" > "$temp_file") ||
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
        reset) printf '\033[0m' ;;
        *) printf '\033[%sm' "${DGS_THEME[${1:-accent}]:-39}" ;;
    esac
}

dgs_read_key() {
    local key second third
    DGS_KEY=""
    IFS= read -r -s -N 1 -t 0.12 key || return 1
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

dgs_start_probe() {
    [ -n "$DGS_SAMPLE_DIR" ] || return 0
    if [ -n "$DGS_PROBE_PID" ] && kill -0 "$DGS_PROBE_PID" 2>/dev/null; then
        return 0
    fi
    rm -f -- "$DGS_SAMPLE_DIR/result" "$DGS_SAMPLE_DIR/result.tmp"
    (
        dgs_telemetry_collect "$DGS_CPU_PREV_TOTAL" "$DGS_CPU_PREV_IDLE" > "$DGS_SAMPLE_DIR/result.tmp" &&
            mv -f -- "$DGS_SAMPLE_DIR/result.tmp" "$DGS_SAMPLE_DIR/result"
    ) >/dev/null 2>&1 &
    DGS_PROBE_PID=$!
    DGS_PROBE_STARTED=$SECONDS
}

dgs_apply_probe() {
    local key value number field
    DGS_GPU_NAMES=()
    DGS_GPU_UTILS=()
    DGS_GPU_USED=()
    DGS_GPU_TOTAL=()
    DGS_GPU_TEMPS=()
    while IFS='=' read -r key value; do
        case "$key" in
            CPU_PERCENT) DGS_CPU_PERCENT="$value" ;;
            CPU_TOTAL) DGS_CPU_TOTAL="$value" ;;
            CPU_IDLE) DGS_CPU_IDLE="$value" ;;
            CPU_NAME) DGS_CPU_NAME="$value" ;;
            CPU_TEMP) DGS_CPU_TEMP="$value" ;;
            MEM_USED) DGS_MEM_USED="$value" ;;
            MEM_TOTAL) DGS_MEM_TOTAL="$value" ;;
            MEM_PERCENT) DGS_MEM_PERCENT="$value" ;;
            GPU_COUNT) DGS_GPU_COUNT="$value" ;;
            INTEL_GPU) DGS_INTEL_GPU="$value" ;;
            GPU_*_NAME|GPU_*_UTIL|GPU_*_VRAM_USED|GPU_*_VRAM_TOTAL|GPU_*_TEMP)
                [[ "$key" =~ ^GPU_([0-9]+)_(NAME|UTIL|VRAM_USED|VRAM_TOTAL|TEMP)$ ]] || continue
                number="${BASH_REMATCH[1]}"
                field="${BASH_REMATCH[2]}"
                case "$field" in
                    NAME) DGS_GPU_NAMES[$number]="$value" ;;
                    UTIL) DGS_GPU_UTILS[$number]="$value" ;;
                    VRAM_USED) DGS_GPU_USED[$number]="$value" ;;
                    VRAM_TOTAL) DGS_GPU_TOTAL[$number]="$value" ;;
                    TEMP) DGS_GPU_TEMPS[$number]="$value" ;;
                esac
                ;;
        esac
    done < "$DGS_SAMPLE_DIR/result"
    if dgs_telemetry_number "$DGS_CPU_TOTAL" && dgs_telemetry_number "$DGS_CPU_IDLE"; then
        DGS_CPU_PREV_TOTAL="$DGS_CPU_TOTAL"
        DGS_CPU_PREV_IDLE="$DGS_CPU_IDLE"
    fi
    DGS_LAST_SAMPLE_AT=$SECONDS
    DGS_NEXT_SAMPLE_AT=$((DGS_LAST_SAMPLE_AT + DGS_SAMPLE_INTERVAL))
    DGS_TELEMETRY_STALE=0
    rm -f -- "$DGS_SAMPLE_DIR/result"
}

dgs_refresh_telemetry() {
    local now=$SECONDS stale_after=$((DGS_SAMPLE_INTERVAL * 2))
    if [ -n "$DGS_SAMPLE_DIR" ] && [ -f "$DGS_SAMPLE_DIR/result" ]; then
        dgs_apply_probe
        if [ -n "$DGS_PROBE_PID" ]; then
            wait "$DGS_PROBE_PID" 2>/dev/null || true
            DGS_PROBE_PID=""
        fi
    elif [ -n "$DGS_PROBE_PID" ] && ! kill -0 "$DGS_PROBE_PID" 2>/dev/null; then
        wait "$DGS_PROBE_PID" 2>/dev/null || true
        DGS_PROBE_PID=""
        DGS_NEXT_SAMPLE_AT=$((now + 1))
    fi
    if [ -n "$DGS_PROBE_PID" ] && [ $((now - DGS_PROBE_STARTED)) -gt "$stale_after" ]; then
        DGS_TELEMETRY_STALE=1
    elif [ "$DGS_LAST_SAMPLE_AT" -ge 0 ] &&
        [ $((now - DGS_LAST_SAMPLE_AT)) -gt "$stale_after" ]; then
        DGS_TELEMETRY_STALE=1
    fi
    if [ -z "$DGS_PROBE_PID" ] && [ "$now" -ge "$DGS_NEXT_SAMPLE_AT" ]; then
        dgs_start_probe
    fi
}

dgs_start_monitoring() {
    DGS_SAMPLE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/dgs-monitor.XXXXXX" 2>/dev/null)" || {
        DGS_STATUS="${DGS_STRINGS[monitor_temp_error]:-Telemetry unavailable}"
        return 1
    }
    DGS_PROBE_PID=""
    DGS_LAST_SAMPLE_AT=-1
    DGS_NEXT_SAMPLE_AT=0
    DGS_CPU_PREV_TOTAL=""
    DGS_CPU_PREV_IDLE=""
    DGS_SESSION="${XDG_SESSION_TYPE:-TTY}"
    [ -n "${SSH_CONNECTION:-}" ] && DGS_SESSION=SSH
    dgs_refresh_telemetry
}

dgs_stop_monitoring() {
    if [ -n "$DGS_PROBE_PID" ]; then
        wait "$DGS_PROBE_PID" 2>/dev/null || true
        DGS_PROBE_PID=""
    fi
    if [ -n "$DGS_SAMPLE_DIR" ] && [ -d "$DGS_SAMPLE_DIR" ]; then
        rm -f -- "$DGS_SAMPLE_DIR/result" "$DGS_SAMPLE_DIR/result.tmp"
        rmdir -- "$DGS_SAMPLE_DIR" 2>/dev/null || true
    fi
    DGS_SAMPLE_DIR=""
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
    dgs_stop_monitoring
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
        up) DGS_SELECTED=$(( (DGS_SELECTED + 9) % 10 )) ;;
        down) DGS_SELECTED=$(( (DGS_SELECTED + 1) % 10 )) ;;
        escape) DGS_VIEW=main; DGS_SELECTED=0 ;;
        enter|left|right)
            case "$DGS_SELECTED" in
                0) dgs_cycle_language ;;
                1)
                    case "$DGS_SAMPLE_INTERVAL:$DGS_KEY" in
                        1:right|1:enter) DGS_SAMPLE_INTERVAL=2 ;;
                        1:left) DGS_SAMPLE_INTERVAL=10 ;;
                        2:right|2:enter) DGS_SAMPLE_INTERVAL=5 ;;
                        2:left) DGS_SAMPLE_INTERVAL=1 ;;
                        5:right|5:enter) DGS_SAMPLE_INTERVAL=10 ;;
                        5:left) DGS_SAMPLE_INTERVAL=2 ;;
                        10:left) DGS_SAMPLE_INTERVAL=5 ;;
                        10:right|10:enter) DGS_SAMPLE_INTERVAL=1 ;;
                        *) DGS_SAMPLE_INTERVAL=2 ;;
                    esac
                    DGS_NEXT_SAMPLE_AT=0
                    ;;
                2)
                    if [ "$DGS_KEY" = left ]; then DGS_WARN_CPU=$((DGS_WARN_CPU - 5))
                    else DGS_WARN_CPU=$((DGS_WARN_CPU + 5))
                    fi
                    [ "$DGS_WARN_CPU" -ge 5 ] || DGS_WARN_CPU=5
                    [ "$DGS_WARN_CPU" -le 100 ] || DGS_WARN_CPU=100
                    ;;
                3)
                    if [ "$DGS_KEY" = left ]; then DGS_WARN_MEMORY=$((DGS_WARN_MEMORY - 5))
                    else DGS_WARN_MEMORY=$((DGS_WARN_MEMORY + 5))
                    fi
                    [ "$DGS_WARN_MEMORY" -ge 5 ] || DGS_WARN_MEMORY=5
                    [ "$DGS_WARN_MEMORY" -le 100 ] || DGS_WARN_MEMORY=100
                    ;;
                4)
                    if [ "$DGS_KEY" = left ]; then DGS_WARN_GPU=$((DGS_WARN_GPU - 5))
                    else DGS_WARN_GPU=$((DGS_WARN_GPU + 5))
                    fi
                    [ "$DGS_WARN_GPU" -ge 5 ] || DGS_WARN_GPU=5
                    [ "$DGS_WARN_GPU" -le 100 ] || DGS_WARN_GPU=100
                    ;;
                5)
                    if [ "$DGS_KEY" = left ]; then DGS_WARN_VRAM=$((DGS_WARN_VRAM - 5))
                    else DGS_WARN_VRAM=$((DGS_WARN_VRAM + 5))
                    fi
                    [ "$DGS_WARN_VRAM" -ge 5 ] || DGS_WARN_VRAM=5
                    [ "$DGS_WARN_VRAM" -le 100 ] || DGS_WARN_VRAM=100
                    ;;
                6)
                    if [ "$DGS_KEY" = left ]; then DGS_WARN_CPU_TEMP=$((DGS_WARN_CPU_TEMP - 5))
                    else DGS_WARN_CPU_TEMP=$((DGS_WARN_CPU_TEMP + 5))
                    fi
                    [ "$DGS_WARN_CPU_TEMP" -ge 40 ] || DGS_WARN_CPU_TEMP=40
                    [ "$DGS_WARN_CPU_TEMP" -le 120 ] || DGS_WARN_CPU_TEMP=120
                    ;;
                7)
                    if [ "$DGS_KEY" = left ]; then DGS_WARN_GPU_TEMP=$((DGS_WARN_GPU_TEMP - 5))
                    else DGS_WARN_GPU_TEMP=$((DGS_WARN_GPU_TEMP + 5))
                    fi
                    [ "$DGS_WARN_GPU_TEMP" -ge 40 ] || DGS_WARN_GPU_TEMP=40
                    [ "$DGS_WARN_GPU_TEMP" -le 120 ] || DGS_WARN_GPU_TEMP=120
                    ;;
                8) DGS_REDUCED_MOTION=$((1 - DGS_REDUCED_MOTION)) ;;
                9) DGS_VIEW=main; DGS_SELECTED=0; return 0 ;;
            esac
            dgs_save_config || true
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
    DGS_VIEW=main
    DGS_SELECTED=0
    DGS_STATUS=""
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
    dgs_start_monitoring || true

    local menu_rc=0
    while true; do
        dgs_refresh_telemetry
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
    done
    trap - INT TERM WINCH
    dgs_stop_monitoring
    printf '\033[0m\033[?25h'
    exit_tui_screen
    DGS_SAVED_STTY=""
    return "$menu_rc"
}