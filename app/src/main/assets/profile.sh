#!/system/bin/sh
# ============================================
# ARCANA - Poco F1 (beryllium)
# pakai: profile.sh balance|performance|gaming|status
# ============================================

DIR=/sdcard/Arcana
LOG=$DIR/arcana.log
PIDF=$DIR/.watcher.pid
STATEF=$DIR/state.txt

LITTLE=/sys/devices/system/cpu/cpu0/cpufreq
BIG=/sys/devices/system/cpu/cpu4/cpufreq
GPU=/sys/class/kgsl/kgsl-3d0
GDEV=$GPU/devfreq
BAT=/sys/class/power_supply/battery

mkdir -p "$DIR"

setv(){ [ -e "$1" ] && echo "$2" > "$1" 2>/dev/null; }
getv(){ cat "$1" 2>/dev/null; }

# ---------- deteksi governor terbaik yang ada ----------
pick_gov(){
  AVAIL=$(getv $BIG/scaling_available_governors)
  case " $AVAIL " in
    *" reflex "*)    echo reflex ;;
    *" walt "*)      echo walt ;;
    *" schedutil "*) echo schedutil ;;
    *)               echo performance ;;
  esac
}

# ---------- verifikasi mode beneran aktif ----------
mode_active(){
  STATE=$(getv "$STATEF")
  GOV=$(getv $BIG/scaling_governor)
  case "$STATE" in
    balance|performance)
      case "$GOV" in
        reflex|walt|schedutil|performance) OK=1 ;;
        *)                                 OK=0 ;;
      esac
      ;;
    gaming)
      [ "$GOV" = "performance" ] && OK=1 || OK=0
      ;;
    *) OK=0 ;;
  esac
  if [ "$OK" = "1" ]; then
    echo "$(echo $STATE | tr a-z A-Z) AKTIF • GOV $GOV"
  else
    echo "$(echo $STATE | tr a-z A-Z) BELUM NERAP • GOV $GOV"
  fi
}

# ---------- watcher: log + rem suhu baterai ----------
stop_watcher(){
  [ -f "$PIDF" ] && kill $(cat "$PIDF") 2>/dev/null
  rm -f "$PIDF"
}

watcher(){
  while true; do
    T=$(getv /sys/class/thermal/thermal_zone0/temp)
    [ -n "$T" ] && [ "$T" -gt 1000 ] && T=$((T/1000))
    BT=$(( $(getv $BAT/temp) / 10 ))
    STATE=$(getv "$STATEF")

    # plafon GPU ngikut mode
    case "$STATE" in
      performance) GPU_MAX=596000000 ;;
      *)           GPU_MAX=710000000 ;;
    esac

    # batas lu: 47 gas, 48 rem dikit, 49 rem dalam, 50 jangan sampai
    if [ "$BT" -ge 49 ]; then
      setv $BIG/scaling_max_freq 2323200
      setv $GDEV/max_freq 430000000
    elif [ "$BT" -ge 48 ]; then
      setv $BIG/scaling_max_freq 2553600
      setv $GDEV/max_freq 596000000
    else
      setv $BIG/scaling_max_freq 2803200
      setv $GDEV/max_freq $GPU_MAX
    fi

    echo "$(date +%H:%M:%S) $STATE T=$T gov=$(getv $BIG/scaling_governor) cpu=$(getv $BIG/scaling_cur_freq) max=$(getv $BIG/scaling_max_freq) gpu=$(getv $GPU/gpuclk) gpugov=$(getv $GDEV/governor) bt=$BT" >> "$LOG"
    sleep 3
  done
}

start_watcher(){
  watcher &
  echo $! > "$PIDF"
}

# ---------- setting bersama ----------
common(){
  setv /dev/cpuset/top-app/cpus 0-7
  setv /dev/cpuset/foreground/cpus 0-7
  setv /dev/cpuset/background/cpus 0-3
  setv /dev/cpuset/system-background/cpus 0-3
  setv /proc/sys/kernel/sched_bore 1
}

case "$1" in

  balance)
    stop_watcher
    GOV=$(pick_gov)
    common
    setv $BIG/scaling_governor $GOV
    setv $LITTLE/scaling_governor $GOV
    setv $BIG/scaling_min_freq 825600
    setv $BIG/scaling_max_freq 2803200
    setv $LITTLE/scaling_min_freq 576000
    setv $LITTLE/scaling_max_freq 1766400
    setv $GDEV/governor msm-adreno-tz
    setv $GDEV/min_freq 257000000
    setv $GDEV/max_freq 430000000
    setv /proc/sys/vm/swappiness 60
    setv /proc/sys/vm/vfs_cache_pressure 100
    setv /proc/sys/kernel/sched_boost 0
    for q in /sys/block/*/queue/scheduler; do
      setv "$q" mq-deadline
    done
    echo "balance" > "$STATEF"
    echo "Arcana BALANCE gov=$GOV"
    mode_active
    ;;

  performance)
    stop_watcher
    GOV=$(pick_gov)
    common
    setv $BIG/scaling_governor $GOV
    setv $LITTLE/scaling_governor $GOV
    setv $BIG/scaling_min_freq 1056000
    setv $BIG/scaling_max_freq 2803200
    setv $LITTLE/scaling_min_freq 748800
    setv $LITTLE/scaling_max_freq 1766400
    setv $GDEV/governor msm-adreno-tz
    setv $GDEV/min_freq 342000000
    setv $GDEV/max_freq 596000000
    setv /proc/sys/vm/swappiness 30
    setv /proc/sys/vm/vfs_cache_pressure 75
    setv /proc/sys/kernel/sched_boost 1
    for q in /sys/block/*/queue/scheduler; do
      setv "$q" mq-deadline
    done
    for r in /sys/block/*/queue/read_ahead_kb; do
      setv "$r" 256
    done
    echo "performance" > "$STATEF"
    start_watcher
    echo "Arcana PERFORMANCE gov=$GOV, watcher+log jalan"
    mode_active
    ;;

  gaming)
    stop_watcher
    common
    setv $BIG/scaling_governor performance
    setv $LITTLE/scaling_governor performance
    setv $BIG/scaling_min_freq 2803200
    setv $BIG/scaling_max_freq 2803200
    setv $LITTLE/scaling_min_freq 1766400
    setv $LITTLE/scaling_max_freq 1766400
    setv $GDEV/governor performance
    setv $GDEV/min_freq 710000000
    setv $GDEV/max_freq 710000000
    setv /proc/sys/vm/swappiness 10
    setv /proc/sys/vm/vfs_cache_pressure 50
    setv /proc/sys/kernel/sched_boost 1
    for q in /sys/block/*/queue/scheduler; do
      setv "$q" mq-deadline
    done
    for r in /sys/block/*/queue/read_ahead_kb; do
      setv "$r" 512
    done
    echo "gaming" > "$STATEF"
    start_watcher
    echo "Arcana GAMING performance, watcher+log jalan"
    mode_active
    ;;

  status)
    echo "state      : $(getv $STATEF)"
    mode_active
    echo "gov big    : $(getv $BIG/scaling_governor)"
    echo "cpu big    : $(getv $BIG/scaling_cur_freq) / max $(getv $BIG/scaling_max_freq)"
    echo "gov little : $(getv $LITTLE/scaling_governor)"
    echo "gpu        : $(getv $GPU/gpuclk) gov $(getv $GDEV/governor)"
    echo "baterai    : $(getv $BAT/capacity)% suhu $(( $(getv $BAT/temp) / 10 ))C"
    echo "swappiness : $(getv /proc/sys/vm/swappiness)"
    echo "top-app    : $(getv /dev/cpuset/top-app/cpus)"
    ;;

  *)
    echo "pakai: profile.sh balance|performance|gaming|status"
    ;;
esac
