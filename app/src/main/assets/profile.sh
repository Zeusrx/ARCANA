
#!/system/bin/sh
# ==========================================================
# ARCANA v7.3 - ADAPTIVE ENGINE
# Device reference : POCO F1 / beryllium
# Kernel           : Auto detect
# ROM              : MIUI / AOSP / Custom ROM
# Root             : Existing APK root execution
#
# Commands:
# balance | performance | gaming | status | stop
#
# CPU/GPU caps are adaptive.
# Native thermal protection is never disabled.
# ==========================================================

DIR="/sdcard/Arcana"
LOG="$DIR/arcana.log"
PIDF="$DIR/.watcher.pid"
STATEF="$DIR/state.txt"

BAT="/sys/class/power_supply/battery"
CPU="/sys/devices/system/cpu"

INTERVAL=9

mkdir -p "$DIR"

# ----------------------------------------------------------
# BASIC FUNCTIONS
# ----------------------------------------------------------

getv() {
    [ -r "$1" ] && cat "$1" 2>/dev/null
}

setv() {
    [ -e "$1" ] || return 1
    [ -w "$1" ] || return 1
    printf '%s\n' "$2" > "$1" 2>/dev/null
}

is_number() {
    case "$1" in
        ''|*[!0-9]*) return 1 ;;
        *) return 0 ;;
    esac
}

log() {
    echo "[$(date '+%H:%M:%S')] $*" >> "$LOG"
}

root_check() {
    [ "$(id -u 2>/dev/null)" = "0" ]
}

# ----------------------------------------------------------
# CPU DETECTION
# ----------------------------------------------------------

cpu_policies() {
    for P in "$CPU"/cpufreq/policy*; do
        [ -d "$P" ] && echo "$P"
    done
}

cpu_hardware_max() {
    V=$(getv "$1/cpuinfo_max_freq")
    is_number "$V" || V=$(getv "$1/scaling_max_freq")
    echo "$V"
}

cpu_hardware_min() {
    V=$(getv "$1/cpuinfo_min_freq")
    is_number "$V" || V=$(getv "$1/scaling_min_freq")
    echo "$V"
}

# ----------------------------------------------------------
# GPU DETECTION
# ----------------------------------------------------------

GPU_DEV=""
GPU_MAX_NODE=""
GPU_HW_MAX=""

detect_gpu() {
    GPU_DEV=""
    GPU_MAX_NODE=""
    GPU_HW_MAX=""

    for P in \
        /sys/class/kgsl/kgsl-3d0/devfreq \
        /sys/class/devfreq/*kgsl* \
        /sys/class/devfreq/*gpu*; do

        [ -d "$P" ] || continue
        [ -e "$P/max_freq" ] || continue

        GPU_DEV="$P"
        GPU_MAX_NODE="$P/max_freq"

        break
    done

    [ -n "$GPU_DEV" ] || return 1

    LIST=$(getv "$GPU_DEV/available_frequencies")

    if [ -n "$LIST" ]; then
        GPU_HW_MAX=$(echo "$LIST" | tr ' ' '\n' | sort -n | tail -n 1)
    fi

    if ! is_number "$GPU_HW_MAX"; then
        GPU_HW_MAX=$(getv /sys/class/kgsl/kgsl-3d0/max_gpuclk)
    fi

    is_number "$GPU_HW_MAX"
}

gpu_available() {
    [ -n "$GPU_DEV" ] || return
    getv "$GPU_DEV/available_frequencies"
}

# ----------------------------------------------------------
# FREQUENCY SELECTION
# ----------------------------------------------------------

frequency_at_percent() {
    LIST="$1"
    PERCENT="$2"

    [ -n "$LIST" ] || return 1

    SORTED=$(echo "$LIST" | tr ' ' '\n' | sort -n)

    set -- $SORTED
    COUNT=$#

    [ "$COUNT" -gt 0 ] || return 1

    INDEX=$(( (COUNT - 1) * PERCENT / 100 + 1 ))

    N=1

    for F in "$@"; do
        if [ "$N" -eq "$INDEX" ]; then
            echo "$F"
            return
        fi

        N=$((N + 1))
    done
}

# ----------------------------------------------------------
# CPU CONTROLLER
# ----------------------------------------------------------

set_cpu_cap() {
    PERCENT="$1"

    for P in $(cpu_policies); do

        HW_MAX=$(cpu_hardware_max "$P")
        HW_MIN=$(cpu_hardware_min "$P")

        is_number "$HW_MAX" || continue
        is_number "$HW_MIN" || HW_MIN=0

        CAP=$((HW_MAX * PERCENT / 100))

        [ "$CAP" -lt "$HW_MIN" ] && CAP="$HW_MIN"
        [ "$CAP" -gt "$HW_MAX" ] && CAP="$HW_MAX"

        CURRENT=$(getv "$P/scaling_max_freq")

        if [ "$CURRENT" != "$CAP" ]; then
            setv "$P/scaling_max_freq" "$CAP"
        fi
    done
}

# ----------------------------------------------------------
# GPU CONTROLLER
# ----------------------------------------------------------

set_gpu_cap() {
    PERCENT="$1"

    detect_gpu || return 0

    LIST=$(gpu_available)

    if [ -n "$LIST" ]; then
        CAP=$(frequency_at_percent "$LIST" "$PERCENT")
    else
        is_number "$GPU_HW_MAX" || return 0
        CAP=$((GPU_HW_MAX * PERCENT / 100))
    fi

    is_number "$CAP" || return 0

    CURRENT_MIN=$(getv "$GPU_DEV/min_freq")

    if is_number "$CURRENT_MIN" &&
       [ "$CAP" -lt "$CURRENT_MIN" ]; then
        CAP="$CURRENT_MIN"
    fi

    setv "$GPU_MAX_NODE" "$CAP"
}

# ----------------------------------------------------------
# GOVERNOR DETECTION
# Leave existing kernel governor unchanged.
# ----------------------------------------------------------

show_governors() {
    for P in $(cpu_policies); do
        echo "$(basename "$P"): $(getv "$P/scaling_governor")"
    done
}

# ----------------------------------------------------------
# BATTERY TEMPERATURE
# ----------------------------------------------------------

battery_temp() {
    T=$(getv "$BAT/temp")

    is_number "$T" || {
        echo 0
        return
    }

    if [ "$T" -gt 1000 ]; then
        T=$((T / 100))
    fi

    echo "$T"
}

# ----------------------------------------------------------
# THERMAL ZONE DETECTION
# ----------------------------------------------------------

thermal_max() {
    MAX=0

    for Z in /sys/class/thermal/thermal_zone*; do
        [ -d "$Z" ] || continue

        T=$(getv "$Z/temp")
        is_number "$T" || continue

        if [ "$T" -gt 10000 ]; then
            T=$((T / 1000))
        elif [ "$T" -gt 200 ]; then
            T=$((T / 10))
        fi

        [ "$T" -gt "$MAX" ] && MAX="$T"
    done

    echo "$MAX"
}

# ----------------------------------------------------------
# ADAPTIVE PROFILE CONFIGURATION
# ----------------------------------------------------------

base_profile() {
    case "$1" in

        balance)
            CPU_CAP=80
            GPU_CAP=75
            ;;

        performance)
            CPU_CAP=95
            GPU_CAP=90
            ;;

        gaming)
            CPU_CAP=90
            GPU_CAP=85
            ;;

        *)
            CPU_CAP=0
            GPU_CAP=0
            return 1
            ;;
    esac

    return 0
}

# ----------------------------------------------------------
# THERMAL ADAPTATION
# ----------------------------------------------------------

thermal_adjust() {
    BT="$1"
    TT="$2"

    # Battery temperature is expressed in 0.1 C.
    # Progressively reduce frequency caps.

    if [ "$BT" -ge 500 ]; then
        CPU_CAP=45
        GPU_CAP=40

    elif [ "$BT" -ge 490 ]; then
        CPU_CAP=55
        GPU_CAP=50

    elif [ "$BT" -ge 470 ]; then
        [ "$CPU_CAP" -gt 65 ] && CPU_CAP=65
        [ "$GPU_CAP" -gt 60 ] && GPU_CAP=60

    elif [ "$BT" -ge 450 ]; then
        [ "$CPU_CAP" -gt 75 ] && CPU_CAP=75
        [ "$GPU_CAP" -gt 70 ] && GPU_CAP=70

    elif [ "$BT" -ge 430 ]; then
        [ "$CPU_CAP" -gt 85 ] && CPU_CAP=85
        [ "$GPU_CAP" -gt 80 ] && GPU_CAP=80
    fi

    # Additional protection from reported thermal zones.

    if [ "$TT" -ge 85 ]; then
        [ "$CPU_CAP" -gt 50 ] && CPU_CAP=50
        [ "$GPU_CAP" -gt 45 ] && GPU_CAP=45

    elif [ "$TT" -ge 80 ]; then
        [ "$CPU_CAP" -gt 65 ] && CPU_CAP=65
        [ "$GPU_CAP" -gt 60 ] && GPU_CAP=60

    elif [ "$TT" -ge 75 ]; then
        [ "$CPU_CAP" -gt 80 ] && CPU_CAP=80
        [ "$GPU_CAP" -gt 75 ] && GPU_CAP=75
    fi
}

# ----------------------------------------------------------
# APPLY PROFILE
# ----------------------------------------------------------

apply_profile() {
    MODE=$(getv "$STATEF")

    base_profile "$MODE" || return 1

    BT=$(battery_temp)
    TT=$(thermal_max)

    thermal_adjust "$BT" "$TT"

    set_cpu_cap "$CPU_CAP"
    set_gpu_cap "$GPU_CAP"

    log "$MODE CPU=${CPU_CAP}% GPU=${GPU_CAP}% BAT=${BT} TT=${TT}"
}

# ----------------------------------------------------------
# WATCHER MANAGEMENT
# ----------------------------------------------------------

stop_watcher() {
    if [ -f "$PIDF" ]; then
        OLD_PID=$(getv "$PIDF")

        if is_number "$OLD_PID"; then
            kill "$OLD_PID" 2>/dev/null
        fi

        rm -f "$PIDF"
    fi
}

watcher() {
    log "Watcher started"

    while [ -f "$PIDF" ]; do

        MODE=$(getv "$STATEF")

        case "$MODE" in
            balance|performance|gaming)
                apply_profile
                ;;
            *)
                break
                ;;
        esac

        sleep "$INTERVAL"
    done

    log "Watcher stopped"
}

start_watcher() {
    if [ -f "$PIDF" ]; then
        OLD_PID=$(getv "$PIDF")

        if is_number "$OLD_PID" && kill -0 "$OLD_PID" 2>/dev/null; then
            return
        fi
    fi

    rm -f "$PIDF"

    watcher </dev/null >/dev/null 2>&1 &

    echo $! > "$PIDF"
}

# ----------------------------------------------------------
# PROFILE ACTIVATION
# ----------------------------------------------------------

activate_profile() {
    MODE="$1"

    stop_watcher

    echo "$MODE" > "$STATEF"

    apply_profile

    start_watcher

    echo "================================"
    echo " ARCANA v7.3"
    echo "================================"
    echo "Mode     : $MODE"
    echo "CPU cap  : $CPU_CAP%"
    echo "GPU cap  : $GPU_CAP%"
    echo "Battery  : $(battery_temp) / 10 C"
    echo "================================"

    log "Profile activated: $MODE"
}

# ----------------------------------------------------------
# RESTORE DEFAULT FREQUENCY LIMITS
# ----------------------------------------------------------

restore_defaults() {
    for P in $(cpu_policies); do

        HW_MAX=$(cpu_hardware_max "$P")

        is_number "$HW_MAX" || continue

        setv "$P/scaling_max_freq" "$HW_MAX"
    done

    if detect_gpu; then

        if [ -n "$(gpu_available)" ]; then
            setv "$GPU_MAX_NODE" "$GPU_HW_MAX"

        elif is_number "$GPU_HW_MAX"; then
            setv "$GPU_MAX_NODE" "$GPU_HW_MAX"
        fi
    fi
}

# ----------------------------------------------------------
# STATUS
# ----------------------------------------------------------

show_status() {
    echo "================================"
    echo " ARCANA v7.3 STATUS"
    echo "================================"

    echo "Profile : $(getv "$STATEF")"
    echo "Kernel  : $(uname -r)"
    echo "Device  : $(getprop ro.product.device)"
    echo "ROM     : $(getprop ro.build.display.id)"
    echo "Battery : $(battery_temp) / 10 C"
    echo "Thermal : $(thermal_max) C"

    echo ""
    echo "CPU POLICIES"

    for P in $(cpu_policies); do
        echo "-----------------------------"
        echo "Policy : $(basename "$P")"
        echo "Governor : $(getv "$P/scaling_governor")"
        echo "Current : $(getv "$P/scaling_cur_freq")"
        echo "Minimum : $(getv "$P/scaling_min_freq")"
        echo "Maximum : $(getv "$P/scaling_max_freq")"
        echo "Hardware max : $(cpu_hardware_max "$P")"
    done

    echo ""
    echo "GPU"

    if detect_gpu; then
        echo "Path : $GPU_DEV"
        echo "Current : $(getv "$GPU_DEV/cur_freq")"
        echo "Maximum : $(getv "$GPU_MAX_NODE")"
        echo "Hardware max : $GPU_HW_MAX"
    else
        echo "GPU devfreq node unavailable"
    fi

    echo ""
    echo "Watcher :"

    if [ -f "$PIDF" ]; then
        echo "Active"
    else
        echo "Inactive"
    fi

    echo "================================"
}

# ----------------------------------------------------------
# DIAGNOSTIC
# ----------------------------------------------------------

diagnostic() {
    echo "================================"
    echo " ARCANA v7.3 DIAGNOSTIC"
    echo "================================"

    echo "Device : $(getprop ro.product.device)"
    echo "Kernel : $(uname -r)"
    echo "ROM : $(getprop ro.build.display.id)"
    echo "Root UID : $(id -u)"

    echo ""
    echo "CPU POLICIES"

    for P in $(cpu_policies); do
        echo "-----------------------------"
        echo "$P"
        echo "Available governors:"
        echo "$(getv "$P/scaling_available_governors")"
        echo "Available frequencies:"
        echo "$(getv "$P/scaling_available_frequencies")"
    done

    echo ""
    echo "GPU"

    detect_gpu
    echo "Path: $GPU_DEV"
    echo "Available: $(gpu_available)"
    echo "Hardware max: $GPU_HW_MAX"

    echo ""
    echo "BATTERY: $(battery_temp)"
    echo "THERMAL: $(thermal_max)"

    echo "================================"
}

# ----------------------------------------------------------
# MAIN
# ----------------------------------------------------------

if ! root_check; then
    echo "ARCANA: Root permission required"
    exit 1
fi

case "$1" in

    balance)
        activate_profile balance
        ;;

    performance)
        activate_profile performance
        ;;

    gaming)
        activate_profile gaming
        ;;

    status)
        show_status
        ;;

    diagnostic)
        diagnostic
        ;;

    stop)
        stop_watcher
        rm -f "$STATEF"
        restore_defaults
        log "ARCANA stopped"
        echo "ARCANA stopped"
        ;;

    *)
        echo "ARCANA v7.3"
        echo "balance"
        echo "performance"
        echo "gaming"
        echo "status"
        echo "diagnostic"
        echo "stop"
        ;;

esac

exit 0
