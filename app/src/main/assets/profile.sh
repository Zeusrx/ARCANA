#!/system/bin/sh
# ============================================
# ARCANA v7.2 DRAFT
# Target: baterai 47.5 - 48.5 C
# Naik pelan, turun lebih pelan
# Hanya untuk beryllium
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

pick_gov(){
  AVAIL=$(getv $BIG/scaling_available_governors)
  case " $AVAIL " in
    *" reflex "*)    echo reflex ;;
    *" walt "*)      echo walt ;;
    *" schedutil "*) echo schedutil ;;
    *)               echo performance ;;
  esac
}

stop_watcher(){
  [ -f "$PIDF" ] && kill -9 $(cat "$PIDF") 2>/dev/null
  rm -f "$PIDF"
}

buka_kunci(){
  chmod 644 $BIG/scaling_min_freq $BIG/scaling_max_freq \
            $LITTLE/scaling_min_freq $LITTLE/scaling_max_freq \
            $GDEV/min_freq $GDEV/max_freq 2>/dev/null
}

kunci(){
  chmod 444 $BIG/scaling_min_freq $BIG/scaling_max_freq \
            $LITTLE/scaling_min_freq $LITTLE/scaling_max_freq \
            $GDEV/min_freq $GDEV/max_freq 2>/dev/null
}

set_freq(){
  buka_kunci
  setv $BIG/scaling_min_freq 825600
  setv $LITTLE/scaling_min_freq 576000
  setv $GDEV/min_freq 257000000
  setv $BIG/scaling_max_freq $2
  setv $LITTLE/scaling_max_freq $4
  setv $GDEV/max_freq $6
  setv $BIG/scaling_min_freq $1
  setv $LITTLE/scaling_min_freq $3
  setv $GDEV/min_freq $5
  kunci
}

tune(){
  case "$1" in
    balance)
      RATE=2000; IOWAIT=0; UMIN=50
      CPUBW=8132;  LLCC=2597; MINCPU=762;  ADRENO=1
      ;;
    performance)
      RATE=500;  IOWAIT=1; UMIN=90
      CPUBW=9155;  LLCC=3879; MINCPU=2597; ADRENO=2
      ;;
    gaming)
      RATE=500;  IOWAIT=1; UMIN=100
      CPUBW=12298; LLCC=4943; MINCPU=3879; ADRENO=3
      ;;
  esac

  for c in $LITTLE $BIG; do
    setv $c/reflex/rate_limit_us $RATE
    setv $c/reflex/iowait_boost_enable $IOWAIT
    setv $c/schedutil/up_rate_limit_us 0
    setv $c/schedutil/down_rate_limit_us 20000
  done

  setv /dev/cpuset/top-app/uclamp.min $UMIN
  setv /dev/cpuset/top-app/uclamp.latency_sensitive 1
  setv /sys/class/devfreq/soc:qcom,cpubw/min_freq $CPUBW
  setv /sys/class/devfreq/soc:qcom,llccbw/min_freq $LLCC
  setv /sys/class/devfreq/soc:qcom,mincpubw/min_freq $MINCPU
  setv $GDEV/adrenoboost $ADRENO
}

bersihin(){
  # JANGAN tiap start!
  # Hanya manual
  am kill-all 2>/dev/null
  setv /proc/sys/vm/compact_memory 1
}

BIG_STEPS="1766400 1996800 2169600 2246400 2323200 2400000 2476800 2553600 2649600 2803200"
GPU_STEPS="257000000 345000000 430000000 520000000 596000000 670000000 710000000"

step_ke(){
  i=0
  for s in $1; do
    [ "$i" -eq "$2" ] && { echo "$s"; return; }
    i=$((i + 1))
  done
}

watcher(){
  GOV=$(pick_gov)
  BIDX=4
  GIDX=3
  HITUNG=0
  BT_LALU=0

  while true; do
    T=$(getv /sys/class/thermal/thermal_zone0/temp)
    [ -z "$T" ] && T=0
    [ "$T" -gt 1000 ] && T=$((T/1000))

    BT=$(getv $BAT/temp)
    [ -z "$BT" ] && BT=0

    STATE=$(getv "$STATEF")

    case "$STATE" in
      balance)
        BIG_MIN=825600;  BIG_MAX=1996800
        LIT_MIN=576000;  LIT_MAX=1420800
        GPU_MIN=257000000; GPU_MAX=430000000
        CPU_GOV=$GOV; GPU_GOV=msm-adreno-tz
        SWAP=60; BOOST=0
        ;;

      performance)
        # Target: 475 - 485
        if   [ "$BT" -lt 465 ]; then
          BTGT=7; GTGT=5
        elif [ "$BT" -lt 475 ]; then
          BTGT=6; GTGT=4
        elif [ "$BT" -lt 485 ]; then
          BTGT=5; GTGT=3
        elif [ "$BT" -lt 490 ]; then
          BTGT=4; GTGT=2
        elif [ "$BT" -lt 495 ]; then
          BTGT=3; GTGT=1
        else
          BTGT=2; GTGT=0
        fi

        # SoC guard
        if [ "$T" -ge 85 ]; then
          BTGT=2; GTGT=0
        elif [ "$T" -ge 80 ]; then
          [ "$BTGT" -gt 3 ] && BTGT=3
          [ "$GTGT" -gt 1 ] && GTGT=1
        fi

        # Charging: jangan nambah beban
        if [ "$(getv $BAT/status)" = "Charging" ]; then
          [ "$BTGT" -gt 4 ] && BTGT=4
          [ "$GTGT" -gt 2 ] && GTGT=2
        fi

        HITUNG=$((HITUNG + 1))

        # Naik: tiap 9 detik
        if [ "$BIDX" -lt "$BTGT" ]; then
          [ $((HITUNG % 3)) -eq 0 ] && BIDX=$((BIDX + 1))
        fi

        # Turun: tiap 15 detik
        if [ "$BIDX" -gt "$BTGT" ]; then
          [ $((HITUNG % 5)) -eq 0 ] && BIDX=$((BIDX - 1))
        fi

        if [ "$GIDX" -lt "$GTGT" ]; then
          [ $((HITUNG % 3)) -eq 0 ] && GIDX=$((GIDX + 1))
        fi

        if [ "$GIDX" -gt "$GTGT" ]; then
          [ $((HITUNG % 5)) -eq 0 ] && GIDX=$((GIDX - 1))
        fi

        BIG_MIN=1766400
        BIG_MAX=$(step_ke "$BIG_STEPS" $BIDX)
        LIT_MIN=1113600
        LIT_MAX=1766400
        GPU_MIN=430000000
        GPU_MAX=$(step_ke "$GPU_STEPS" $GIDX)

        CPU_GOV=$GOV
        GPU_GOV=performance
        SWAP=5
        BOOST=1
        UMIN=90
        ;;

      gaming)
        # JANGAN LOCK FULL DULU
        BIG_MIN=2169600
        BIG_MAX=2476800
        LIT_MIN=1113600
        LIT_MAX=1766400
        GPU_MIN=430000000
        GPU_MAX=596000000
        CPU_GOV=$GOV
        GPU_GOV=performance
        SWAP=5
        BOOST=1
        ;;

      *)
        exit 0
        ;;
    esac

    BT_LALU=$BT

    [ "$BIG_MIN" -gt "$BIG_MAX" ] && BIG_MIN=$BIG_MAX
    [ "$GPU_MIN" -gt "$GPU_MAX" ] && GPU_MIN=$GPU_MAX

    ASLI="$(getv $BIG/scaling_min_freq) $(getv $BIG/scaling_max_freq) $(getv $LITTLE/scaling_min_freq) $(getv $LITTLE/scaling_max_freq) $(getv $GDEV/min_freq) $(getv $GDEV/max_freq)"
    NOW="$BIG_MIN $BIG_MAX $LIT_MIN $LIT_MAX $GPU_MIN $GPU_MAX"

    [ "$ASLI" != "$NOW" ] && set_freq $BIG_MIN $BIG_MAX $LIT_MIN $LIT_MAX $GPU_MIN $GPU_MAX

    [ "$(getv $BIG/scaling_governor)" != "$CPU_GOV" ] && setv $BIG/scaling_governor $CPU_GOV
    [ "$(getv $LITTLE/scaling_governor)" != "$CPU_GOV" ] && setv $LITTLE/scaling_governor $CPU_GOV
    [ "$(getv $GDEV/governor)" != "$GPU_GOV" ] && setv $GDEV/governor $GPU_GOV

    [ "$(getv /proc/sys/vm/swappiness)" != "$SWAP" ] && setv /proc/sys/vm/swappiness $SWAP
    [ "$(getv /proc/sys/kernel/sched_boost)" != "$BOOST" ] && setv /proc/sys/kernel/sched_boost $BOOST

    echo "$(date +%H:%M:%S) $STATE T=$T gov=$(getv $BIG/scaling_governor) cpu=$(getv $BIG/scaling_cur_freq) min=$(getv $BIG/scaling_min_freq) max=$(getv $BIG/scaling_max_freq) gpu=$(getv $GPU/gpuclk) gpugov=$(getv $GDEV/governor) bt=$BT bidx=$BIDX gidx=$GIDX" >> "$LOG"

    sleep 3
  done
}

start_watcher(){
  if [ -f "$LOG" ] && [ "$(wc -c < "$LOG")" -gt 1048576 ]; then
    tail -500 "$LOG" > "$LOG.tmp" && mv "$LOG.tmp" "$LOG"
  fi
  watcher &
  echo $! > "$PIDF"
}

common(){
  setv /dev/cpuset/top-app/cpus 0-7
  setv /dev/cpuset/foreground/cpus 0-7
  setv /dev/cpuset/background/cpus 0-3
  setv /dev/cpuset/system-background/cpus 0-3
}

case "$1" in

  balance)
    stop_watcher
    GOV=$(pick_gov)
    common
    setv $BIG/scaling_governor $GOV
    setv $LITTLE/scaling_governor $GOV
    setv $GDEV/governor msm-adreno-tz
    set_freq 825600 1996800 576000 1420800 257000000 430000000
    tune balance
    setv /proc/sys/vm/swappiness 60
    setv /proc/sys/vm/vfs_cache_pressure 100
    setv /proc/sys/vm/watermark_scale_factor 10
    setv /proc/sys/vm/extra_free_kbytes 32768
    setv /proc/sys/kernel/sched_boost 0
    for q in /sys/block/*/queue/scheduler; do setv "$q" mq-deadline; done
    echo "balance" > "$STATEF"
    start_watcher
    ;;

  performance)
    stop_watcher
    GOV=$(pick_gov)
    common
    setv $BIG/scaling_governor $GOV
    setv $LITTLE/scaling_governor $GOV
    setv $GDEV/governor performance
    set_freq 1766400 2476800 1113600 1766400 430000000 596000000
    tune performance
    setv /proc/sys/vm/swappiness 5
    setv /proc/sys/vm/vfs_cache_pressure 50
    setv /proc/sys/vm/watermark_scale_factor 50
    setv /proc/sys/vm/extra_free_kbytes 98304
    setv /proc/sys/kernel/sched_boost 1
    for q in /sys/block/*/queue/scheduler; do setv "$q" mq-deadline; done
    for r in /sys/block/*/queue/read_ahead_kb; do setv "$r" 512; done
    echo "performance" > "$STATEF"
    start_watcher
    ;;

  gaming)
    stop_watcher
    common
    setv $BIG/scaling_governor $GOV
    setv $LITTLE/scaling_governor $GOV
    setv $GDEV/governor performance
    set_freq 2169600 2476800 1113600 1766400 430000000 596000000
    tune gaming
    setv /proc/sys/vm/swappiness 5
    setv /proc/sys/vm/vfs_cache_pressure 50
    setv /proc/sys/vm/watermark_scale_factor 50
    setv /proc/sys/vm/extra_free_kbytes 98304
    setv /proc/sys/kernel/sched_boost 1
    for q in /sys/block/*/queue/scheduler; do setv "$q" mq-deadline; done
    for r in /sys/block/*/queue/read_ahead_kb; do setv "$r" 512; done
    echo "gaming" > "$STATEF"
    start_watcher
    ;;

  status)
    echo "state      : $(getv $STATEF)"
    echo "cpu big    : $(getv $BIG/scaling_cur_freq) / max $(getv $BIG/scaling_max_freq)"
    echo "gpu        : $(getv $GPU/gpuclk) gov $(getv $GDEV/governor)"
    BT=$(getv $BAT/temp); [ -z "$BT" ] && BT=0
    echo "baterai    : $(getv $BAT/capacity)% suhu $(( BT / 10 ))C"
    ;;

  *)
    echo "pakai: profile.sh balance|performance|gaming|status"
    ;;
esac
