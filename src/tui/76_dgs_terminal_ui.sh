# Minimal DGS terminal renderer with responsive layouts and dirty-row updates.
dgs_frame_init() {
    local row
    DGS_FRAME_LINES=()
    DGS_FRAME_WIDTHS=()
    for ((row = 0; row < DGS_LINES; row++)); do
        DGS_FRAME_LINES[$row]=""
        DGS_FRAME_WIDTHS[$row]=0
    done
}

dgs_frame_put() {
    local row="$1" column="$2" color="$3" text="$4"
    local current available padding="" segment="" text_width
    [[ "$row" =~ ^[0-9]+$ && "$column" =~ ^[0-9]+$ ]] || return 0
    [ "$row" -lt "$DGS_LINES" ] && [ "$column" -lt "$DGS_COLUMNS" ] || return 0
    current="${DGS_FRAME_WIDTHS[$row]:-0}"
    [ "$column" -ge "$current" ] || return 0
    available=$((DGS_COLUMNS - column - 1))
    if [ "$DGS_COLUMNS" -ge 80 ] && [ "$DGS_LINES" -ge 20 ] &&
        [ "$row" -gt 0 ] && [ "$row" -lt "$((DGS_LINES-2))" ]; then
        available=$((available - 1))
    fi
    [ "$available" -gt 0 ] || return 0
    text_width="${#text}"
    if [ "$text_width" -gt "$available" ]; then
        text="${text:0:available}"
        text_width="$available"
    fi
    if [ "$column" -gt "$current" ]; then
        printf -v padding '%*s' "$((column - current))" ''
    fi
    if [ "$DGS_COLOR" -eq 1 ]; then
        printf -v segment '\033[%sm%s\033[0m' "${DGS_THEME[$color]:-39}" "$text"
    else
        segment="$text"
    fi
    DGS_FRAME_LINES[$row]+="$padding$segment"
    DGS_FRAME_WIDTHS[$row]=$((column + text_width))
}

dgs_draw_menu_items() {
    local top="$1" column="$2" width="${3:-0}" i cursor item color
    local -a labels=("${DGS_STRINGS[menu_collection]:-GAME COLLECTION}"
        "${DGS_STRINGS[menu_dashboard]:-GAMECTL DASHBOARD}"
        "${DGS_STRINGS[menu_monitor]:-SYSTEM MONITOR}"
        "${DGS_STRINGS[menu_settings]:-SETTINGS}"
        "${DGS_STRINGS[menu_exit]:-EXIT}")
    for i in "${!labels[@]}"; do
        cursor=' '
        color=menu
        if [ "$i" -eq "$DGS_SELECTED" ]; then
            cursor='>'
            color=selected
        fi
        printf -v item ' %-2s %02d. %s' "$cursor" "$((i + 1))" "${labels[$i]}"
        if [ "$width" -gt 0 ]; then
            printf -v item '%-*s' "$width" "${item:0:width}"
        fi
        dgs_frame_put "$((top + i))" "$column" "$color" "$item"
    done
}

dgs_draw_settings() {
    local top="$1" column="$2" i text color language_key motion
    local -a labels=(settings_language settings_interval settings_cpu_warn settings_memory_warn
        settings_gpu_warn settings_vram_warn settings_cpu_temp_warn settings_gpu_temp_warn settings_motion settings_back)
    language_key="language_$DGS_LOCALE"
    for i in "${!labels[@]}"; do
        color=menu
        [ "$i" -eq "$DGS_SELECTED" ] && color=selected
        case "$i" in
            0) text="${DGS_STRINGS[${labels[$i]}]:-Language}: ${DGS_STRINGS[$language_key]:-English}" ;;
            1) text="${DGS_STRINGS[${labels[$i]}]:-Refresh interval}: ${DGS_SAMPLE_INTERVAL}s" ;;
            2) text="${DGS_STRINGS[${labels[$i]}]:-CPU warning}: ${DGS_WARN_CPU}%" ;;
            3) text="${DGS_STRINGS[${labels[$i]}]:-Memory warning}: ${DGS_WARN_MEMORY}%" ;;
            4) text="${DGS_STRINGS[${labels[$i]}]:-GPU warning}: ${DGS_WARN_GPU}%" ;;
            5) text="${DGS_STRINGS[${labels[$i]}]:-VRAM warning}: ${DGS_WARN_VRAM}%" ;;
            6) text="${DGS_STRINGS[${labels[$i]}]:-CPU temperature warning}: ${DGS_WARN_CPU_TEMP} C" ;;
            7) text="${DGS_STRINGS[${labels[$i]}]:-GPU temperature warning}: ${DGS_WARN_GPU_TEMP} C" ;;
            8)
                motion="${DGS_STRINGS[value_off]:-OFF}"
                [ "$DGS_REDUCED_MOTION" -eq 1 ] && motion="${DGS_STRINGS[value_on]:-ON}"
                text="${DGS_STRINGS[${labels[$i]}]:-Reduced motion}: $motion"
                ;;
            9) text="${DGS_STRINGS[${labels[$i]}]:-Return to menu}" ;;
        esac
        [ "$i" -eq "$DGS_SELECTED" ] && text="> $text"
        dgs_frame_put "$((top + i))" "$column" "$color" "$text"
    done
}

dgs_metric_color() {
    local value="${1:-N/A}" threshold="${2:-0}"
    if ! dgs_telemetry_number "$value"; then
        printf 'unknown'
    elif [ "$value" -ge "$threshold" ]; then
        printf 'warning'
    else
        printf 'good'
    fi
}

dgs_metric_status() {
    local value="${1:-N/A}" threshold="${2:-0}"
    if ! dgs_telemetry_number "$value"; then
        printf 'N/A'
    elif [ "$value" -ge "$threshold" ]; then
        printf 'WARN'
    else
        printf 'OK'
    fi
}

dgs_progress_bar() {
    local value="${1:-N/A}" width="${2:-10}" filled i
    if ! dgs_telemetry_number "$value" || [ "$value" -gt 100 ]; then
        printf '['
        for ((i = 0; i < width; i++)); do printf '-'; done
        printf '] N/A '
        return 0
    fi
    filled=$(( (value * width + 50) / 100 ))
    printf '['
    for ((i = 0; i < width; i++)); do
        if [ "$i" -lt "$filled" ]; then printf '#'; else printf '-'; fi
    done
    printf '] %3d%%' "$value"
}

dgs_ratio_percent() {
    local used="${1:-N/A}" total="${2:-N/A}"
    if dgs_telemetry_number "$used" && dgs_telemetry_number "$total" &&
        [ "$total" -gt 0 ] && [ "$used" -le "$total" ]; then
        printf '%s' "$((used * 100 / total))"
    else
        printf 'N/A'
    fi
}

dgs_temperature_reading() {
    local temperature="${1:-N/A}" trend="${2:-N/A}"
    if dgs_telemetry_number "${temperature%% *}"; then
        if [[ "$temperature" == *' '* ]]; then
            printf '%s %s' "$temperature" "${trend:-?}"
        else
            printf '%s C %s' "$temperature" "${trend:-?}"
        fi
    else
        printf 'N/A'
    fi
}

dgs_operation_spinner() {
    local frame="${DGS_SPINNER_FRAME:-0}"
    local -a frames=('|' '/' '-' $'\\')
    [[ "${DGS_PROBE_PID:-}" =~ ^[0-9]+$ ]] || return 0
    kill -0 "$DGS_PROBE_PID" 2>/dev/null || return 0
    if [ "${DGS_REDUCED_MOTION:-0}" -eq 1 ]; then
        printf '*'
        return 0
    fi
    [[ "$frame" =~ ^[0-3]$ ]] || frame=0
    printf '%s' "${frames[$frame]}"
}

dgs_draw_monitor() {
    local top="$1" column="$2" row="$1" i color max_row gpu_temp spinner sample_text
    local cpu_percent="$DGS_CPU_PERCENT" memory_percent="$DGS_MEM_PERCENT"
    max_row=$((DGS_LINES - 3))
    dgs_frame_put "$row" "$column" title "${DGS_STRINGS[label_cpu]:-CPU}: ${DGS_CPU_NAME:-N/A}"
    row=$((row + 1))
    color="$(dgs_metric_color "$cpu_percent" "$DGS_WARN_CPU")"
    dgs_frame_put "$row" "$column" "$color" \
        "${DGS_STRINGS[label_load]:-Load}: $(dgs_progress_bar "$cpu_percent") [$(dgs_metric_status "$cpu_percent" "$DGS_WARN_CPU")]"
    row=$((row + 1))
    color="$(dgs_metric_color "${DGS_CPU_TEMP%% *}" "$DGS_WARN_CPU_TEMP")"
    dgs_frame_put "$row" "$column" "$color" \
        "${DGS_STRINGS[label_cpu_temp]:-CPU temperature}: $(dgs_temperature_reading "$DGS_CPU_TEMP" "$DGS_CPU_TEMP_TREND") [$(dgs_metric_status "${DGS_CPU_TEMP%% *}" "$DGS_WARN_CPU_TEMP")]"
    row=$((row + 1))
    color="$(dgs_metric_color "$memory_percent" "$DGS_WARN_MEMORY")"
    dgs_frame_put "$row" "$column" "$color" \
        "${DGS_STRINGS[label_memory]:-Memory}: $(dgs_progress_bar "$memory_percent") ${DGS_MEM_USED:-N/A}/${DGS_MEM_TOTAL:-N/A} MiB [$(dgs_metric_status "$memory_percent" "$DGS_WARN_MEMORY")]"
    if [ "$DGS_GPU_COUNT" -eq 0 ] && [ "$row" -lt "$max_row" ]; then
        row=$((row + 1))
        dgs_frame_put "$row" "$column" monitor "${DGS_STRINGS[label_gpu]:-GPU}: N/A"
    fi

    for ((i = 1; i <= DGS_GPU_COUNT && row < max_row; i++)); do
        row=$((row + 1))
        color="$(dgs_metric_color "${DGS_GPU_UTILS[$i]:-N/A}" "$DGS_WARN_GPU")"
        dgs_frame_put "$row" "$column" title "${DGS_STRINGS[label_gpu]:-GPU} $i: ${DGS_GPU_NAMES[$i]:-N/A}"
        if [ "$((row + 3))" -le "$max_row" ]; then
            row=$((row + 1))
            dgs_frame_put "$row" "$column" "$color" \
                "${DGS_STRINGS[label_gpu_usage]:-Usage}: $(dgs_progress_bar "${DGS_GPU_UTILS[$i]:-N/A}") [$(dgs_metric_status "${DGS_GPU_UTILS[$i]:-N/A}" "$DGS_WARN_GPU")]"
            row=$((row + 1))
            local vram_percent
            vram_percent="$(dgs_ratio_percent "${DGS_GPU_USED[$i]:-N/A}" "${DGS_GPU_TOTAL[$i]:-N/A}")"
            color="$(dgs_metric_color "$vram_percent" "$DGS_WARN_VRAM")"
            dgs_frame_put "$row" "$column" "$color" \
                "${DGS_STRINGS[label_vram]:-VRAM}: $(dgs_progress_bar "$vram_percent") ${DGS_GPU_USED[$i]:-N/A}/${DGS_GPU_TOTAL[$i]:-N/A} MiB [$(dgs_metric_status "$vram_percent" "$DGS_WARN_VRAM")]"
            row=$((row + 1))
            gpu_temp="${DGS_GPU_TEMPS[$i]:-N/A}"
            color="$(dgs_metric_color "$gpu_temp" "$DGS_WARN_GPU_TEMP")"
            dgs_frame_put "$row" "$column" "$color" \
                "${DGS_STRINGS[label_gpu_temp]:-GPU temperature}: $(dgs_temperature_reading "$gpu_temp" "${DGS_GPU_TEMP_TRENDS[$i]:-N/A}") [$(dgs_metric_status "$gpu_temp" "$DGS_WARN_GPU_TEMP")]"
        fi
    done
    row=$((row + 1))
    if [ "$row" -le "$max_row" ]; then
        dgs_frame_put "$row" "$column" monitor "${DGS_STRINGS[label_intel_gpu]:-Intel GPU usage}: $DGS_INTEL_GPU"
        row=$((row + 1))
    fi
    if [ "$row" -le "$max_row" ]; then
        dgs_frame_put "$row" "$column" monitor "${DGS_STRINGS[label_session]:-Session}: $DGS_SESSION"
        row=$((row + 1))
    fi
    if [ "$row" -le "$max_row" ]; then
        sample_text="${DGS_STRINGS[label_sample]:-Sampling}: ${DGS_SAMPLE_INTERVAL}s"
        spinner="$(dgs_operation_spinner)"
        [ -n "$spinner" ] && sample_text+=" | ${DGS_STRINGS[status_probe]:-Probe} $spinner"
        dgs_frame_put "$row" "$column" hint "$sample_text"
    fi
}

# Functional borders follow gamectl's rounded cockpit style.
# Keep a plain ASCII fallback for Linux console and non-UTF-8 locales.
dgs_frame_chrome() {
    local split="$1" row width padding inner prefix suffix line used
    local tl='+' tr='+' bl='+' br='+' h='-' v='|' tm='+' bm='+'
    case "${LC_ALL:-${LC_CTYPE:-${LANG:-C}}}:${TERM:-dumb}" in
        *[Uu][Tt][Ff]*:linux|*[Uu][Tt][Ff]*:dumb) ;;
        *[Uu][Tt][Ff]*:*) tl='╭'; tr='╮'; bl='╰'; br='╯'; h='─'; v='│'; tm='┬'; bm='┴' ;;
    esac
    [ "$DGS_COLUMNS" -ge 80 ] && [ "$DGS_LINES" -ge 20 ] || return 0
    width=$((DGS_COLUMNS - 1))
    # Existing content begins at column 2. Replace its first padding cell
    # with a border and reserve the final cell for the right-hand border.
    for ((row=1; row<DGS_LINES-2; row++)); do
        used="${DGS_FRAME_WIDTHS[$row]}"
        line="${DGS_FRAME_LINES[$row]}"
        [ "$used" -le "$((width-1))" ] || continue
        if [ "$used" -eq 0 ]; then
            line=' '; used=1
        fi
        [ "${line:0:1}" = ' ' ] || continue
        printf -v padding '%*s' "$((width-used-1))" ''
        prefix="$v"; suffix="$v"
        if [ "$DGS_COLOR" -eq 1 ]; then
            printf -v prefix '\033[%sm%s\033[0m' "${DGS_THEME[border]}" "$v"
            suffix="$prefix"
        fi
        DGS_FRAME_LINES[$row]="$prefix${line:1}$padding$suffix"
        DGS_FRAME_WIDTHS[$row]="$width"
    done
    printf -v inner '%*s' "$((width-2))" ''
    inner="${inner// /$h}"
    if [ "$split" -gt 0 ]; then
        inner="${inner:0:split-1}$bm${inner:split}"
    fi
    dgs_frame_put "$((DGS_LINES-2))" 0 border "$bl$inner$br"
    # Header is a labeled border; no large decorative ASCII logo.
    local title=' DAIRN GAME STATION ' top_inner
    case "$DGS_VIEW" in
        monitor) title=" ${DGS_STRINGS[monitor_title]:-SYSTEM MONITOR} " ;;
        settings) title=" ${DGS_STRINGS[settings_title]:-SETTINGS} " ;;
    esac
    printf -v top_inner '%*s' "$((width-2-${#title}))" ''
    top_inner="${top_inner// /$h}"
    DGS_FRAME_LINES[0]=""; DGS_FRAME_WIDTHS[0]=0
    dgs_frame_put 0 0 border "$tl$h"
    dgs_frame_put 0 2 title "$title"
    dgs_frame_put 0 "$((2+${#title}))" border "${top_inner:1}$tr"
}

dgs_render_content() {
    local i footer_row gpu_percent vram_percent spinner sample_text split=0 divider='|'
    dgs_frame_init
    footer_row=$((DGS_LINES - 1))
    if [ "$DGS_VIEW" = main ]; then
        dgs_frame_put 0 2 title 'DAIRN GAME STATION'
        if [ "$DGS_COLUMNS" -ge 80 ] && [ "$DGS_LINES" -ge 20 ]; then
            split=32
            case "${LC_ALL:-${LC_CTYPE:-${LANG:-C}}}:${TERM:-dumb}" in
                *[Uu][Tt][Ff]*:linux|*[Uu][Tt][Ff]*:dumb) ;;
                *[Uu][Tt][Ff]*:*) divider='│' ;;
            esac
            dgs_frame_put 2 2 title "${DGS_STRINGS[menu_title]:-MENU}"
            dgs_draw_menu_items 3 2 28
            for ((i=1; i<DGS_LINES-2; i++)); do
                dgs_frame_put "$i" "$split" border "$divider"
            done
            dgs_frame_put 2 34 title "${DGS_STRINGS[monitor_title]:-SYSTEM MONITOR}"
            dgs_draw_monitor 3 34
        else
            dgs_frame_put 1 2 monitor \
                "${DGS_STRINGS[label_cpu_short]:-CPU}: $(dgs_progress_bar "$DGS_CPU_PERCENT" 6) ${DGS_STRINGS[label_memory_short]:-RAM}: $(dgs_progress_bar "$DGS_MEM_PERCENT" 6)"
            dgs_frame_put 2 2 border "${DGS_STRINGS[menu_title]:-MENU}"
            dgs_draw_menu_items 3 2
            dgs_frame_put 9 2 title "${DGS_STRINGS[monitor_title]:-SYSTEM MONITOR}"
            dgs_frame_put 10 2 monitor \
                "${DGS_STRINGS[label_cpu_temp]:-CPU temperature}: $(dgs_temperature_reading "$DGS_CPU_TEMP" "$DGS_CPU_TEMP_TREND")"
            if [ "$DGS_GPU_COUNT" -gt 0 ]; then
                gpu_percent="${DGS_GPU_UTILS[1]:-N/A}"
                vram_percent="$(dgs_ratio_percent "${DGS_GPU_USED[1]:-N/A}" "${DGS_GPU_TOTAL[1]:-N/A}")"
                dgs_frame_put 11 2 monitor \
                    "${DGS_STRINGS[label_gpu]:-GPU}: $(dgs_progress_bar "$gpu_percent" 6) ${DGS_STRINGS[label_vram]:-VRAM}: $(dgs_progress_bar "$vram_percent" 6)"
                dgs_frame_put 12 2 monitor \
                    "${DGS_STRINGS[label_gpu_temp]:-GPU temperature}: $(dgs_temperature_reading "${DGS_GPU_TEMPS[1]:-N/A}" "${DGS_GPU_TEMP_TRENDS[1]:-N/A}")"
            else
                dgs_frame_put 11 2 monitor \
                    "${DGS_STRINGS[label_gpu]:-GPU}: $(dgs_progress_bar N/A 6) ${DGS_STRINGS[label_vram]:-VRAM}: $(dgs_progress_bar N/A 6)"
                dgs_frame_put 12 2 monitor "${DGS_STRINGS[label_gpu_temp]:-GPU temperature}: N/A"
            fi
            sample_text="${DGS_STRINGS[label_sample]:-Sampling}: ${DGS_SAMPLE_INTERVAL}s"
            spinner="$(dgs_operation_spinner)"
            [ -n "$spinner" ] && sample_text+=" | ${DGS_STRINGS[status_probe]:-Probe} $spinner"
            dgs_frame_put 13 2 hint "$sample_text"
        fi
        if [ "$DGS_TELEMETRY_STALE" -eq 1 ]; then
            dgs_frame_put "$footer_row" 2 warning "${DGS_STRINGS[status_stale]:-STALE DATA}"
        else
            dgs_frame_put "$footer_row" 2 hint "${DGS_STRINGS[controls]:-ARROWS: MOVE    ENTER: SELECT    ESC: EXIT}"
        fi
    elif [ "$DGS_VIEW" = monitor ]; then
        dgs_frame_put 0 2 title "${DGS_STRINGS[monitor_title]:-SYSTEM MONITOR}"
        dgs_draw_monitor 2 2
        if [ "$DGS_TELEMETRY_STALE" -eq 1 ]; then
            dgs_frame_put "$((DGS_LINES - 2))" 2 warning "${DGS_STRINGS[status_stale]:-STALE DATA}"
        fi
        dgs_frame_put "$footer_row" 2 hint "${DGS_STRINGS[press_return]:-ENTER OR ESC: RETURN}"
    else
        dgs_frame_put 0 2 title "${DGS_STRINGS[settings_title]:-SETTINGS}"
        dgs_draw_settings 2 2
        dgs_frame_put "$footer_row" 2 hint "${DGS_STRINGS[settings_hint]:-ARROWS: CHANGE    ESC: RETURN}"
    fi
    if [ -n "$DGS_STATUS" ]; then
        i=$((DGS_LINES - 2))
        if [ "$DGS_COLUMNS" -ge 80 ] && [ "$DGS_LINES" -ge 20 ]; then
            i=$((DGS_LINES - 3))
            DGS_FRAME_LINES[$i]=""; DGS_FRAME_WIDTHS[$i]=0
        fi
        dgs_frame_put "$i" 2 status "$DGS_STATUS"
    fi
    dgs_frame_chrome "$split"
}

dgs_render() {
    local force_redraw=0 updates="" frame_output="" i row_count
    local -a current_frame=()
    if [ "$DGS_RESIZED" -eq 1 ] || [ -z "${DGS_COLUMNS:-}" ]; then
        dgs_terminal_size
        force_redraw=1
        DGS_RESIZED=0
    fi
    if [ "${#DGS_PREVIOUS_FRAME[@]}" -eq 0 ] ||
        [ "$DGS_RENDERED_VIEW" != "$DGS_VIEW" ]; then
        force_redraw=1
    fi
    dgs_render_content
    current_frame=("${DGS_FRAME_LINES[@]}")
    row_count="${#current_frame[@]}"
    if [ "${#DGS_PREVIOUS_FRAME[@]}" -gt "$row_count" ]; then
        row_count="${#DGS_PREVIOUS_FRAME[@]}"
    fi
    if [ "$force_redraw" -eq 1 ]; then
        for ((i = 0; i < ${#current_frame[@]}; i++)); do
            [ "$i" -gt 0 ] && frame_output+=$'\n'
            frame_output+="${current_frame[$i]:- }"
        done
        printf '\033[0m\033[2J\033[H%s\033[0m\033[?25l' "$frame_output"
    else
        for ((i = 0; i < row_count; i++)); do
            if [ "$i" -ge "${#current_frame[@]}" ]; then
                printf -v updates '%s\033[%d;1H\033[0m\033[K' "$updates" "$((i + 1))"
            elif [ "$i" -ge "${#DGS_PREVIOUS_FRAME[@]}" ] ||
                [ "${current_frame[$i]}" != "${DGS_PREVIOUS_FRAME[$i]}" ]; then
                printf -v updates '%s\033[%d;1H\033[0m%s\033[K' \
                    "$updates" "$((i + 1))" "${current_frame[$i]:- }"
            fi
        done
        [ -n "$updates" ] && printf '%s' "$updates"
    fi
    DGS_PREVIOUS_FRAME=("${current_frame[@]}")
    DGS_RENDERED_VIEW="$DGS_VIEW"
}
