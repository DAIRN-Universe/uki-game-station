# DGS read-only system telemetry helpers.
dgs_telemetry_number() {
    [[ "${1:-}" =~ ^[0-9]+$ ]]
}

dgs_telemetry_trim() {
    local value="${1:-}"
    value="${value#"${value%%[![:space:]]*}"}"
    value="${value%"${value##*[![:space:]]}"}"
    printf '%s' "$value"
}

dgs_telemetry_cpu() {
    local previous_total="${1:-}" previous_idle="${2:-}"
    local cpu user nice system idle iowait irq softirq steal rest total idle_total delta_total delta_idle percent value
    cpu="${DGS_PROC_STAT:-/proc/stat}"
    [ -r "$cpu" ] || { printf 'N/A\tN/A\tN/A'; return; }
    read -r cpu user nice system idle iowait irq softirq steal rest < "$cpu" || {
        printf 'N/A\tN/A\tN/A'
        return
    }
    for value in "$user" "$nice" "$system" "$idle" "${iowait:-0}" "${irq:-0}" "${softirq:-0}" "${steal:-0}"; do
        dgs_telemetry_number "$value" || { printf 'N/A\tN/A\tN/A'; return; }
    done
    total=$((user + nice + system + idle + iowait + irq + softirq + steal))
    idle_total=$((idle + iowait))
    percent=N/A
    if dgs_telemetry_number "$previous_total" && dgs_telemetry_number "$previous_idle" &&
        [ "$total" -gt "$previous_total" ]; then
        delta_total=$((total - previous_total))
        delta_idle=$((idle_total - previous_idle))
        [ "$delta_idle" -ge 0 ] || delta_idle=0
        percent=$(( (delta_total - delta_idle) * 100 / delta_total ))
        [ "$percent" -ge 0 ] || percent=0
        [ "$percent" -le 100 ] || percent=100
    fi
    printf '%s\t%s\t%s' "$percent" "$total" "$idle_total"
}

dgs_telemetry_memory() {
    local file="${DGS_MEMINFO:-/proc/meminfo}" key value unit total= available= used percent
    [ -r "$file" ] || { printf 'N/A\tN/A\tN/A'; return; }
    while read -r key value unit _; do
        case "$key" in
            MemTotal:) dgs_telemetry_number "$value" && total="$value" ;;
            MemAvailable:) dgs_telemetry_number "$value" && available="$value" ;;
        esac
    done < "$file"
    if ! dgs_telemetry_number "$total" || ! dgs_telemetry_number "$available" ||
        [ "$total" -le 0 ] || [ "$available" -gt "$total" ]; then
        printf 'N/A\tN/A\tN/A'
        return
    fi
    used=$((total - available))
    percent=$((used * 100 / total))
    printf '%s\t%s\t%s' "$((used / 1024))" "$((total / 1024))" "$percent"
}

dgs_telemetry_cpu_temperature() {
    local root="${DGS_HWMON_ROOT:-/sys/class/hwmon}" directory name input label value best=-1 type zone
    for directory in "$root"/hwmon*; do
        [ -d "$directory" ] || continue
        name=""
        [ -r "$directory/name" ] && read -r name < "$directory/name"
        name="${name,,}"
        case "$name" in
            coretemp|k10temp|cpu_thermal|cpu-thermal|zenpower) ;;
            *) continue ;;
        esac
        for input in "$directory"/temp*_input; do
            [ -r "$input" ] || continue
            label="${input%_input}_label"
            if [ -r "$label" ]; then
                read -r label < "$label"
                label="${label,,}"
                case "$label" in *cpu*|*package*|*core*|tdie|tctl) ;; *) continue ;; esac
            fi
            read -r value < "$input"
            dgs_telemetry_number "$value" && [ "$value" -ge 0 ] && [ "$value" -le 150000 ] || continue
            [ "$value" -gt "$best" ] && best="$value"
        done
    done
    if [ "$best" -lt 0 ]; then
        local thermal_root="${DGS_THERMAL_ROOT:-/sys/class/thermal}"
        for zone in "$thermal_root"/thermal_zone*; do
            [ -r "$zone/type" ] && [ -r "$zone/temp" ] || continue
            read -r type < "$zone/type"
            type="${type,,}"
            case "$type" in *cpu*|*package*|*processor*|x86_pkg_temp) ;; *) continue ;; esac
            read -r value < "$zone/temp"
            dgs_telemetry_number "$value" && [ "$value" -ge 0 ] && [ "$value" -le 150000 ] || continue
            [ "$value" -gt "$best" ] && best="$value"
        done
    fi
    if [ "$best" -lt 0 ]; then printf 'N/A'; else printf '%s C' "$((best / 1000))"; fi
}

dgs_telemetry_cpu_name() {
    local file="${DGS_CPUINFO:-/proc/cpuinfo}" key value
    if [ -r "$file" ]; then
        while IFS=: read -r key value; do
            key="$(dgs_telemetry_trim "$key")"
            case "$key" in
                'model name'|'Hardware'|'Processor')
                    value="$(dgs_telemetry_trim "$value")"
                    value="${value//$'\t'/ }"
                    value="${value//=/ }"
                    printf '%s' "${value:0:48}"
                    return
                    ;;
            esac
        done < "$file"
    fi
    uname -m 2>/dev/null || printf 'CPU'
}

dgs_telemetry_intel_gpu() {
    local root="${DGS_DRM_ROOT:-/sys/class/drm}" card vendor busy
    for card in "$root"/card[0-9]*; do
        [ -r "$card/device/vendor" ] && [ -r "$card/device/gpu_busy_percent" ] || continue
        read -r vendor < "$card/device/vendor"
        [ "${vendor,,}" = 0x8086 ] || continue
        read -r busy < "$card/device/gpu_busy_percent"
        dgs_telemetry_number "$busy" && [ "$busy" -le 100 ] || continue
        printf '%s%%' "$busy"
        return
    done
    printf 'N/A'
}

dgs_telemetry_collect() {
    local previous_total="${1:-}" previous_idle="${2:-}" cpu_values memory_values
    local cpu_percent cpu_total cpu_idle mem_used mem_total mem_percent cpu_name cpu_temp intel_gpu
    local gpu_output="" timeout_value=1s line name util used total temp extra
    local index=0 value
    local -a gpu_names=() gpu_utils=() gpu_used=() gpu_totals=() gpu_temps=()

    cpu_values="$(dgs_telemetry_cpu "$previous_total" "$previous_idle")"
    IFS=$'\t' read -r cpu_percent cpu_total cpu_idle <<< "$cpu_values"
    memory_values="$(dgs_telemetry_memory)"
    IFS=$'\t' read -r mem_used mem_total mem_percent <<< "$memory_values"
    cpu_name="$(dgs_telemetry_cpu_name)"
    cpu_temp="$(dgs_telemetry_cpu_temperature)"
    intel_gpu="$(dgs_telemetry_intel_gpu)"

    if command -v nvidia-smi >/dev/null 2>&1 && command -v timeout >/dev/null 2>&1; then
        if gpu_output="$(timeout --signal=TERM --kill-after=0.2s "$timeout_value" \
            nvidia-smi --query-gpu=name,utilization.gpu,memory.used,memory.total,temperature.gpu \
            --format=csv,noheader,nounits 2>/dev/null)"; then
            while IFS=',' read -r name util used total temp extra; do
                name="$(dgs_telemetry_trim "$name")"
                [ -n "$name" ] || continue
                name="${name//$'\t'/ }"
                name="${name//=/ }"
                util="$(dgs_telemetry_trim "$util")"
                used="$(dgs_telemetry_trim "$used")"
                total="$(dgs_telemetry_trim "$total")"
                temp="$(dgs_telemetry_trim "$temp")"
                dgs_telemetry_number "$util" && [ "$util" -le 100 ] || util=N/A
                dgs_telemetry_number "$used" || used=N/A
                dgs_telemetry_number "$total" || total=N/A
                dgs_telemetry_number "$temp" && [ "$temp" -le 150 ] || temp=N/A
                index=$((index + 1))
                gpu_names[$index]="${name:0:48}"
                gpu_utils[$index]="$util"
                gpu_used[$index]="$used"
                gpu_totals[$index]="$total"
                gpu_temps[$index]="$temp"
            done <<< "$gpu_output"
        fi
    fi

    printf 'CPU_PERCENT=%s\nCPU_TOTAL=%s\nCPU_IDLE=%s\nCPU_NAME=%s\nCPU_TEMP=%s\n' \
        "$cpu_percent" "$cpu_total" "$cpu_idle" "$cpu_name" "$cpu_temp"
    printf 'MEM_USED=%s\nMEM_TOTAL=%s\nMEM_PERCENT=%s\nGPU_COUNT=%s\nINTEL_GPU=%s\n' \
        "$mem_used" "$mem_total" "$mem_percent" "$index" "$intel_gpu"
    for ((value = 1; value <= index; value++)); do
        printf 'GPU_%s_NAME=%s\nGPU_%s_UTIL=%s\nGPU_%s_VRAM_USED=%s\nGPU_%s_VRAM_TOTAL=%s\nGPU_%s_TEMP=%s\n' \
            "$value" "${gpu_names[$value]}" "$value" "${gpu_utils[$value]}" \
            "$value" "${gpu_used[$value]}" "$value" "${gpu_totals[$value]}" "$value" "${gpu_temps[$value]}"
    done
}