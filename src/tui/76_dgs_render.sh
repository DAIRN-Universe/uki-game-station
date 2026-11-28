# DGS frame composition and incremental terminal renderer.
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
    local target current available padding="" segment="" text_width
    [[ "$row" =~ ^[0-9]+$ && "$column" =~ ^[0-9]+$ ]] || return 0
    [ "$row" -lt "$DGS_LINES" ] && [ "$column" -lt "$DGS_COLUMNS" ] || return 0
    target="$column"
    current="${DGS_FRAME_WIDTHS[$row]:-0}"
    [ "$target" -ge "$current" ] || return 0
    available=$((DGS_COLUMNS - target - 1))
    [ "$available" -gt 0 ] || return 0
    text_width="${#text}"
    if [ "$text_width" -gt "$available" ]; then
        text="${text:0:available}"
        text_width="$available"
    fi
    if [ "$target" -gt "$current" ]; then
        printf -v padding '%*s' "$((target - current))" ''
    fi
    if [ "$DGS_COLOR" -eq 1 ]; then
        printf -v segment '\033[%sm%s\033[0m\033[%sm' \
            "${DGS_THEME[$color]:-39}" "$text" "$DGS_BACKGROUND"
    else
        segment="$text"
    fi
    DGS_FRAME_LINES[$row]+="$padding$segment"
    DGS_FRAME_WIDTHS[$row]=$((target + text_width))
}

dgs_frame_center() {
    local row="$1" color="$2" text="$3" column
    column=$(( (DGS_COLUMNS - ${#text}) / 2 ))
    [ "$column" -lt 0 ] && column=0
    dgs_frame_put "$row" "$column" "$color" "$text"
}

dgs_draw_stars() {
    local top="$1" first_key second_key second_row
    first_key="stars_$(( (DGS_FRAME / 3) % 3 + 1 ))"
    second_key="stars_$(( (DGS_FRAME / 3 + 1) % 3 + 1 ))"
    second_row=$((top + ${#DGS_LOGO[@]} + 2))
    if [ "$top" -gt 0 ]; then
        dgs_frame_center 0 stars "${DGS_THEME[$first_key]:-*     .       +      .}"
    fi
    if [ "$DGS_LINES" -ge 20 ]; then
        dgs_frame_center "$second_row" stars "${DGS_THEME[$second_key]:-.       +     .       *}"
    fi
}

dgs_draw_logo() {
    local top="$1" i divider_width divider logo_color=logo
    if [ "$DGS_REDUCED_MOTION" -eq 0 ] && [ $(((DGS_FRAME / 4) % 2)) -eq 1 ]; then
        logo_color=logo_glow
    fi
    for i in "${!DGS_LOGO[@]}"; do
        dgs_frame_center "$((top + i))" "$logo_color" "${DGS_LOGO[$i]}"
    done
    dgs_frame_center "$((top + ${#DGS_LOGO[@]}))" tagline 'GAME STATION'
    divider_width=$((DGS_PANEL_WIDTH - 2))
    [ "$divider_width" -gt 0 ] || return 0
    printf -v divider '%*s' "$divider_width" ''
    divider="+${divider// /-}+"
    dgs_frame_center "$((top + ${#DGS_LOGO[@]} + 1))" border "$divider"
}

dgs_draw_sprite() {
    local pose="$1" top="$2" column="$3" movement="$4" i line color
    local -a sprite=()
    case "$pose" in
        blink) sprite=("${DGS_SPRITE_BLINK[@]}") ;;
        fly) sprite=("${DGS_SPRITE_FLY[@]}") ;;
        *) sprite=("${DGS_SPRITE_IDLE[@]}") ;;
    esac
    column=$((column + movement))
    [ "$column" -lt 0 ] && column=0
    for i in "${!sprite[@]}"; do
        line="${sprite[$i]}"
        color=sprite
        [ "$i" -eq 2 ] && color=sprite_accent
        dgs_frame_put "$((top + i))" "$column" "$color" "$line"
    done
}

dgs_draw_menu_items() {
    local top="$1" column="$2" i cursor item color
    local -a labels=("${DGS_STRINGS[menu_collection]:-GAME COLLECTION}"
        "${DGS_STRINGS[menu_games]:-DAIRN GAMES}"
        "${DGS_STRINGS[menu_monitor]:-SYSTEM MONITOR}"
        "${DGS_STRINGS[menu_settings]:-SETTINGS}"
        "${DGS_STRINGS[menu_exit]:-EXIT}")
    for i in "${!labels[@]}"; do
        cursor=' '
        color=menu
        if [ "$i" -eq "$DGS_SELECTED" ]; then
            cursor='>'
            if [ "$DGS_REDUCED_MOTION" -eq 0 ] && [ $((DGS_FRAME % 2)) -eq 1 ]; then
                cursor='>>'
            fi
            color=selected
        fi
        printf -v item ' %-2s %02d. %s' "$cursor" "$((i + 1))" "${labels[$i]}"
        dgs_frame_put "$((top + i))" "$column" "$color" "$item"
    done
}

dgs_draw_settings() {
    local top="$1" column="$2" motion i text color language_key
    local settings_title="${DGS_STRINGS[settings_title]:-SETTINGS}"
    local language_label="${DGS_STRINGS[settings_language]:-Language}"
    local motion_label="${DGS_STRINGS[settings_motion]:-Reduced motion}"
    local back_label="${DGS_STRINGS[settings_back]:-Return to menu}"
    local hint="${DGS_STRINGS[settings_hint]:-ENTER OR LEFT/RIGHT: CHANGE    ESC: RETURN}"
    language_key="language_$DGS_LOCALE"
    if [ "$DGS_REDUCED_MOTION" -eq 1 ]; then
        motion="${DGS_STRINGS[value_on]:-ON}"
    else
        motion="${DGS_STRINGS[value_off]:-OFF}"
    fi
    dgs_frame_put "$top" "$column" title "$settings_title"
    for i in 0 1 2; do
        color=menu
        [ "$i" -eq "$DGS_SELECTED" ] && color=selected
        case "$i" in
            0) text="$language_label: ${DGS_STRINGS[$language_key]:-English}" ;;
            1) text="$motion_label: $motion" ;;
            2) text="$back_label" ;;
        esac
        [ "$i" -eq "$DGS_SELECTED" ] && text="> $text"
        dgs_frame_put "$((top + i + 2))" "$column" "$color" "$text"
    done
    dgs_frame_put "$((top + 5))" "$column" hint "$hint"
}

dgs_draw_monitor() {
    local top="$1" column="$2"
    dgs_frame_put "$top" "$column" title "${DGS_STRINGS[monitor_title]:-SYSTEM MONITOR}"
    dgs_frame_put "$((top + 2))" "$column" monitor "${DGS_STRINGS[monitor_cpu]:-CPU: N/A}"
    dgs_frame_put "$((top + 3))" "$column" monitor "${DGS_STRINGS[monitor_memory]:-MEMORY: N/A}"
    dgs_frame_put "$((top + 4))" "$column" monitor "${DGS_STRINGS[monitor_gpu]:-GPU: N/A}"
    dgs_frame_put "$((top + 6))" "$column" hint \
        "${DGS_STRINGS[monitor_deferred]:-Live hardware monitoring is planned for Phase 3.}"
    dgs_frame_put "$((top + 7))" "$column" hint \
        "${DGS_STRINGS[press_return]:-ENTER OR ESC: RETURN}"
}

dgs_draw_steppe() {
    local top="$1" i
    for i in 0 1 2; do
        [ "$i" -lt "${#DGS_STEPPE[@]}" ] || continue
        dgs_frame_center "$((top + i))" steppe "${DGS_STEPPE[$i]}"
    done
}

dgs_draw_monitor_panel() {
    local top="$1" width="$DGS_PANEL_WIDTH" column left right bottom_dashes border bottom_border values title
    column=$(( (DGS_COLUMNS - width) / 2 ))
    title="${DGS_STRINGS[monitor_title]:-SYSTEM MONITOR}"
    if [ "$width" -lt "$(( ${#title} + 4 ))" ]; then
        dgs_frame_center "$top" title "$title"
    else
        printf -v left '%*s' "$(((width - ${#title} - 4) / 2))" ''
        printf -v right '%*s' "$((width - ${#title} - 4 - ${#left}))" ''
        border="+${left// /-} ${title} ${right// /-}+"
        dgs_frame_put "$top" "$column" border "$border"
    fi
    printf -v bottom_dashes '%*s' "$((width - 2))" ''
    bottom_border="+${bottom_dashes// /-}+"
    values="${DGS_STRINGS[monitor_cpu]:-CPU: N/A} | ${DGS_STRINGS[monitor_memory]:-MEMORY: N/A} | ${DGS_STRINGS[monitor_gpu]:-GPU: N/A}"
    if [ "${#values}" -gt "$width" ]; then values='CPU: N/A | RAM: N/A | GPU: N/A'; fi
    if [ "${#values}" -gt "$width" ]; then values='CPU/RAM/GPU: N/A'; fi
    dgs_frame_center "$((top + 1))" monitor "$values"
    dgs_frame_put "$((top + 2))" "$column" border "$bottom_border"
}

dgs_render_content() {
    local logo_top=0 main_top menu_column sprite_column scene_width scene_left DGS_PANEL_WIDTH
    local pose=idle movement=0 flight_frame=$((DGS_FRAME % 97)) monitor_line
    dgs_frame_init
    DGS_PANEL_WIDTH=$((DGS_COLUMNS - 4))
    [ "$DGS_PANEL_WIDTH" -gt 68 ] && DGS_PANEL_WIDTH=68

    if [ "$DGS_LINES" -lt 14 ] || [ "$DGS_COLUMNS" -lt 30 ]; then
        dgs_frame_center 0 logo 'DAIRN'
        dgs_frame_center 1 tagline 'GAME STATION'
        case "$DGS_VIEW" in
            settings) dgs_draw_settings 2 0 ;;
            monitor) dgs_draw_monitor 2 0 ;;
            *) dgs_draw_menu_items 2 0 ;;
        esac
        if [ "$DGS_LINES" -gt 8 ]; then
            dgs_frame_center "$((DGS_LINES - 1))" monitor \
                "${DGS_STRINGS[monitor_title]:-SYSTEM MONITOR}"
        fi
        return
    fi

    [ "$DGS_LINES" -ge 28 ] && logo_top=1
    dgs_draw_logo "$logo_top"
    dgs_draw_stars "$logo_top"
    main_top=$((logo_top + ${#DGS_LOGO[@]} + 3))
    [ "$DGS_LINES" -lt 20 ] && main_top=$((logo_top + ${#DGS_LOGO[@]} + 2))
    if [ "$DGS_LINES" -ge 28 ] && [ "$DGS_VIEW" = main ]; then
        main_top=$((main_top + (DGS_LINES - 24) / 3))
    fi
    scene_width="$DGS_PANEL_WIDTH"
    scene_left=$(( (DGS_COLUMNS - scene_width) / 2 ))
    if [ "$scene_width" -lt 50 ]; then
        menu_column=$((scene_left + scene_width - 24))
    else
        menu_column=$((scene_left + scene_width / 2 - 5))
    fi
    [ "$menu_column" -lt 0 ] && menu_column=0
    sprite_column=$((scene_left + 1))
    [ "$scene_width" -ge 60 ] && sprite_column=$((scene_left + 5))

    if [ "$DGS_VIEW" != main ]; then
        case "$DGS_VIEW" in
            settings) dgs_draw_settings "$main_top" "$scene_left" ;;
            monitor) dgs_draw_monitor "$main_top" "$scene_left" ;;
        esac
        if [ -n "$DGS_STATUS" ]; then
            dgs_frame_put "$((main_top + 8))" "$scene_left" status "$DGS_STATUS"
        fi
        return 0
    fi

    if [ "$DGS_REDUCED_MOTION" -eq 0 ]; then
        if [ "$flight_frame" -ge 86 ]; then
            pose=fly
            movement=$(( (flight_frame - 86) / 3 - 1 ))
        elif [ $((DGS_FRAME % 23)) -eq 22 ]; then
            pose=blink
        fi
    fi
    [ "$scene_width" -ge 60 ] || movement=0
    if [ "$DGS_COLUMNS" -lt 50 ]; then
        menu_column="$scene_left"
        case "$DGS_VIEW" in
            settings) dgs_draw_settings "$main_top" 0 ;;
            monitor) dgs_draw_monitor "$main_top" 0 ;;
            *) dgs_draw_menu_items "$main_top" "$menu_column" ;;
        esac
    else
        dgs_draw_sprite "$pose" "$main_top" "$sprite_column" "$movement"
        case "$DGS_VIEW" in
            main)
                dgs_draw_menu_items "$main_top" "$menu_column"
                if [ "$DGS_LINES" -ge 20 ]; then
                    dgs_frame_put "$((main_top + 5))" "$sprite_column" sprite_accent \
                        "${DGS_STRINGS[owl_caption]:-UKI THE OWL}"
                    dgs_frame_put "$((main_top + 6))" "$sprite_column" hint \
                        "${DGS_STRINGS[owl_status]:-READY TO PLAY!}"
                fi
                ;;
            settings) dgs_draw_settings "$main_top" "$menu_column" ;;
            monitor) dgs_draw_monitor "$main_top" "$menu_column" ;;
        esac
    fi
    if [ -n "$DGS_STATUS" ] && [ "$((main_top + 6))" -lt "$((DGS_LINES - 5))" ]; then
        dgs_frame_put "$((main_top + 6))" "$menu_column" status "$DGS_STATUS"
    fi
    if [ "$DGS_LINES" -ge 24 ]; then
        dgs_draw_steppe "$((DGS_LINES - 8))"
    fi
    if [ "$DGS_LINES" -ge 20 ]; then
        dgs_draw_monitor_panel "$((DGS_LINES - 5))"
    elif [ "$DGS_LINES" -ge 16 ]; then
        monitor_line="[${DGS_STRINGS[monitor_title]:-SYSTEM MONITOR} | ${DGS_STRINGS[monitor_cpu]:-CPU: N/A}]"
        dgs_frame_center "$((DGS_LINES - 2))" monitor "$monitor_line"
    fi
    if [ "$DGS_LINES" -ge 16 ]; then
        dgs_frame_center "$((DGS_LINES - 1))" hint \
            "${DGS_STRINGS[controls]:-ARROWS: MOVE    ENTER: SELECT    ESC: EXIT}"
    fi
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
        if [ "$DGS_COLOR" -eq 1 ]; then
            printf '\033[0m\033[%sm\033[2J\033[H%s\033[39m\033[%sm\033[?25l' \
                "$DGS_BACKGROUND" "$frame_output" "$DGS_BACKGROUND"
        else
            printf '\033[0m\033[2J\033[H%s\033[?25l' "$frame_output"
        fi
    else
        for ((i = 0; i < row_count; i++)); do
            if [ "$i" -ge "${#current_frame[@]}" ]; then
                if [ "$DGS_COLOR" -eq 1 ]; then
                    printf -v updates '%s\033[%d;1H\033[0m\033[%sm\033[K' \
                        "$updates" "$((i + 1))" "$DGS_BACKGROUND"
                else
                    printf -v updates '%s\033[%d;1H\033[K' "$updates" "$((i + 1))"
                fi
            elif [ "$i" -ge "${#DGS_PREVIOUS_FRAME[@]}" ] ||
                [ "${current_frame[$i]}" != "${DGS_PREVIOUS_FRAME[$i]}" ]; then
                if [ "$DGS_COLOR" -eq 1 ]; then
                    printf -v updates '%s\033[%d;1H\033[0m\033[%sm%s\033[K' \
                        "$updates" "$((i + 1))" "$DGS_BACKGROUND" "${current_frame[$i]:- }"
                else
                    printf -v updates '%s\033[%d;1H%s\033[K' \
                        "$updates" "$((i + 1))" "${current_frame[$i]:- }"
                fi
            fi
        done
        [ -n "$updates" ] && printf '%s' "$updates"
    fi
    DGS_PREVIOUS_FRAME=("${current_frame[@]}")
    DGS_RENDERED_VIEW="$DGS_VIEW"
}
