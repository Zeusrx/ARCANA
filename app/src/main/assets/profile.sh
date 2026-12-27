#!/system/bin/sh
# ============================================
# ARCANA - Poco F1 (beryllium)
# pakai: arcana.sh balance|gaming|status
# ============================================

DIR=/sdcard/Arcana
LOG=$DIR/arcana.log
PIDF=$DIR/.watcher.pid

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
    *" reflex "*)   echo reflex ;;
    *" walt "*)     echo walt ;;
    *" schedutil "*) echo schedutil ;;
    *)              echo performance ;;
  esac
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

    # batas lu: 47 gas, 48 rem dikit, 49 rem dalam, 50 jangan sampai
    if [ "$BT" -ge 49 ]; then
      setv $BIG/scaling_max_freq 2323200
      setv $GDEV/max_freq 596000000
    elif [ "$BT" -ge 48 ]; then
      setv $BIG/scaling_max_freq 2553600
      setv $GDEV/max_freq 670000000
    else
      setv $BIG/scaling_max_freq 2803200
      setv $GDEV/max_freq 710000000
    fi

    echo "$(date +%H:%M:%S) T=$T gov=$(getv $BIG/scaling_governor) cpu=$(getv $BIG/scaling_cur_freq) max=$(getv $BIG/scaling_max_freq) gpu=$(getv $GPU/gpuclk) gpugov=$(getv $GDEV/governor) bt=$BT" >> "$LOG"
    sleep 3
  done
}

# ---------- setting bersama ----------
common(){
  # cpuset: top-app dapat semua core
  setv /dev/cpuset/top-app/cpus 0-7
  setv /dev/cpuset/foreground/cpus 0-7
  setv /dev/cpuset/background/cpus 0-3
  setv /dev/cpuset/system-background/cpus 0-3
  # BORE kalau ada parameternya, agresif dikit
  setv /proc/sys/kernel/sched_bore 1
}

case "$1" in

  balance)
    stop_watcher
    GOV=$(pick_gov)
    common
    # CPU
    setv $BIG/scaling_governor $GOV
    setv $LITTLE/scaling_governor $GOV
    setv $BIG/scaling_min_freq 825600
    setv $BIG/scaling_max_freq 2803200
    setv $LITTLE/scaling_min_freq 576000
    setv $LITTLE/scaling_max_freq 1766400
    # GPU hemat buat UI
    setv $GDEV/governor msm-adreno-tz
    setv $GDEV/min_freq 257000000
    setv $GDEV/max_freq 430000000
    # memory
    setv /proc/sys/vm/swappiness 60
    setv /proc/sys/vm/vfs_cache_pressure 100
    # scheduler santai
    setv /proc/sys/kernel/sched_boost 0
    # IO seimbang
    for q in /sys/block/*/queue/scheduler; do
      setv "$q" mq-deadline
    done
    echo "Arcana BALANCE gov=$GOV"
    ;;

  gaming)
    stop_watcher
    common
    # CPU kunci mentok, sama persis kayak baseline
    setv $BIG/scaling_governor performance
    setv $LITTLE/scaling_governor performance
    setv $BIG/scaling_min_freq 2803200
    setv $BIG/scaling_max_freq 2803200
    setv $LITTLE/scaling_min_freq 1766400
    setv $LITTLE/scaling_max_freq 1766400
    # GPU kunci 710
    setv $GDEV/governor performance
    setv $GDEV/min_freq 710000000
    setv $GDEV/max_freq 710000000
    # memory: jangan swap pas main, cache jangan dibuang
    setv /proc/sys/vm/swappiness 10
    setv /proc/sys/vm/vfs_cache_pressure 50
    # scheduler galak
    setv /proc/sys/kernel/sched_boost 1
    # IO prioritas baca aset, buat streaming map pas naik mobil
    for q in /sys/block/*/queue/scheduler; do
      setv "$q" mq-deadline
    done
    for r in /sys/block/*/queue/read_ahead_kb; do
      setv "$r" 512
    done
    # log + watcher jalan
    watcher &
    echo $! > "$PIDF"
    echo "Arcana GAMING performance, watcher+log jalan"
    ;;

  status)
    echo "gov big    : $(getv $BIG/scaling_governor)"
    echo "cpu big    : $(getv $BIG/scaling_cur_freq) / max $(getv $BIG/scaling_max_freq)"
    echo "gov little : $(getv $LITTLE/scaling_governor)"
    echo "gpu        : $(getv $GPU/gpuclk) gov $(getv $GDEV/governor)"
    echo "baterai    : $(getv $BAT/capacity)% suhu $(( $(getv $BAT/temp) / 10 ))C"
    echo "swappiness : $(getv /proc/sys/vm/swappiness)"
    echo "top-app    : $(getv /dev/cpuset/top-app/cpus)"
    ;;

  *)
    echo "pakai: arcana.sh balance|gaming|status"
    ;;
esac
