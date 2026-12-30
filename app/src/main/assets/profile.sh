#!/system/bin/sh
# ============================================
# ARCANA v7.3 - Poco F1 (beryllium)
# basis v7.2 full, bukan generik
# Performance: naik step pelan, target 48-49C
# Gaming: dikunci tetap buat main lama
#   big 1.76-2.40 GHz, GPU max 596
#   nggak naik-turun step, nggak jatuh di late game
# v7.3: + stop (balikin default), diagnostic
# pakai: profile.sh balance|performance|gaming|status|stop|diagnostic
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

detail(){
  echo "CPU big: $(getv $BIG/scaling_min_freq) - $(getv $BIG/scaling_max_freq)"
  echo "CPU little: $(getv $LITTLE/scaling_min_freq) - $(getv $LITTLE/scaling_max_freq)"
  echo "Governor: $(getv $BIG/scaling_governor)"
  echo "GPU: $(getv $GDEV/min_freq) - $(getv $GDEV/max_freq) ($(getv $GDEV/governor))"
  echo "top-app cpus: $(getv /dev/cpuset/top-app/cpus)"
  echo "uclamp.min top: $(getv /dev/cpuset/top-app/uclamp.min)"
  echo "Mode $(echo $1 | tr a-z A-Z) aktif"
}

stop_watcher(){
  [ -f "$PIDF" ] && kill -9 $(cat "$PIDF") 2>/dev/null
  rm -f "$PIDF"
  for p in $(pgrep -f "sh .*/profile.sh" 2>/dev/null); do
    [ "$p" != "$$" ] && [ "$p" != "$PPID" ] && kill -9 $p 2>/dev/null
  done
  for p in $(ps -A 2>/dev/null | grep profile.sh | grep -v grep | awk '{print $2}'); do
    [ "$p" != "$$" ] && [ "$p" != "$PPID" ] && kill -9 $p 2>/dev/null
  done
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
      RATE=2000; IOWAIT=0; UMIN=50;  BGMAX=100
      CPUBW=8132;  LLCC=2597; MINCPU=762;  ADRENO=1
      GPUBW=0;     MEMLAT=762;  BUSON=0
      ;;
    performance)
      RATE=2000; IOWAIT=1; UMIN=90;  BGMAX=50
      CPUBW=9155;  LLCC=3879; MINCPU=2597; ADRENO=2
      GPUBW=2597;  MEMLAT=2597; BUSON=1
      ;;
    gaming)
      RATE=1000; IOWAIT=1; UMIN=100; BGMAX=30
      CPUBW=12298; LLCC=4943; MINCPU=3879; ADRENO=3
      GPUBW=3879;  MEMLAT=3879; BUSON=1
      ;;
  esac
  for c in $LITTLE $BIG; do
    setv $c/reflex/rate_limit_us $RATE
    setv $c/reflex/iowait_boost_enable $IOWAIT
    setv $c/schedutil/up_rate_limit_us 1000
    setv $c/schedutil/down_rate_limit_us 20000
  done
  setv /dev/cpuset/top-app/uclamp.min $UMIN
  setv /dev/cpuset/top-app/uclamp.latency_sensitive 1
  setv /dev/cpuset/background/uclamp.max $BGMAX
  setv /dev/cpuset/system-background/uclamp.max $BGMAX
  setv /sys/class/devfreq/soc:qcom,cpubw/min_freq $CPUBW
  setv /sys/class/devfreq/soc:qcom,llccbw/min_freq $LLCC
  setv /sys/class/devfreq/soc:qcom,mincpubw/min_freq $MINCPU
  setv /sys/class/devfreq/soc:qcom,gpubw/min_freq $GPUBW
  setv /sys/class/devfreq/soc:qcom,memlat-cpu0/min_freq $MEMLAT
  setv /sys/class/devfreq/soc:qcom,memlat-cpu4/min_freq $MEMLAT
  setv $GPU/force_bus_on $BUSON
  setv $GDEV/adrenoboost $ADRENO
}

bersihin(){
  am kill-all 2>/dev/null
  for p in com.miui.gallery com.miui.weather2 \
           com.xiaomi.mi_connect_service \
           com.miui.cloudservice com.miui.cloudbackup \
           com.miui.miservice com.xiaomi.mipicks \
           com.miui.player com.miui.videoplayer \
           com.miui.notes com.miui.calculator \
           com.android.chrome com.mi.globalbrowser; do
    am kill $p 2>/dev/null
  done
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
  BIDX=1
  GIDX=2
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
        if   [ "$BT" -lt 430 ]; then BTGT=7; GTGT=5; UMIN=100
        elif [ "$BT" -lt 450 ]; then BTGT=6; GTGT=4; UMIN=90
        elif [ "$BT" -lt 480 ]; then BTGT=6; GTGT=3; UMIN=90
        elif [ "$BT" -lt 490 ]; then BTGT=5; GTGT=3; UMIN=85
        elif [ "$BT" -lt 495 ]; then BTGT=4; GTGT=2; UMIN=80
        else BTGT=2; GTGT=0; UMIN=80
        fi
        if [ "$BT_LALU" -gt 0 ] && [ $((BT - BT_LALU)) -ge 2 ] && [ "$BTGT" -gt 0 ]; then
          BTGT=$((BTGT - 1))
        fi
        if   [ "$T" -ge 85 ]; then BTGT=2; GTGT=0
        elif [ "$T" -ge 80 ] && [ "$BTGT" -gt 0 ]; then BTGT=$((BTGT - 1))
        fi
        if [ "$(getv $BAT/status)" = "Charging" ] && [ "$BTGT" -gt 0 ]; then
          BTGT=$((BTGT - 1))
        fi

        HITUNG=$((HITUNG + 1))
        if [ "$BIDX" -lt "$BTGT" ] && [ $((HITUNG % 3)) -eq 0 ]; then
          BIDX=$((BIDX + 1))
        elif [ "$BIDX" -gt "$BTGT" ]; then
          if [ "$BT" -ge 495 ] || [ $((HITUNG % 5)) -eq 0 ]; then
            BIDX=$((BIDX - 1))
          fi
        fi
        if [ "$GIDX" -lt "$GTGT" ] && [ $((HITUNG % 3)) -eq 0 ]; then
          GIDX=$((GIDX + 1))
        elif [ "$GIDX" -gt "$GTGT" ]; then
          if [ "$BT" -ge 495 ] || [ $((HITUNG % 10)) -eq 0 ]; then
            GIDX=$((GIDX - 1))
          fi
        fi

        BIG_MIN=1113600; BIG_MAX=$(step_ke "$BIG_STEPS" $BIDX)
        LIT_MIN=825600;  LIT_MAX=1766400
        GPU_MIN=257000000; GPU_MAX=$(step_ke "$GPU_STEPS" $GIDX)
        CPU_GOV=$GOV; GPU_GOV=msm-adreno-tz
        SWAP=5; BOOST=1
        [ "$(getv /dev/cpuset/top-app/uclamp.min)" != "$UMIN.00" ] && \
          setv /dev/cpuset/top-app/uclamp.min $UMIN
        ;;
      gaming)
        BIG_MIN=1766400; BIG_MAX=2400000
        LIT_MIN=825600;  LIT_MAX=1766400
        GPU_MIN=257000000; GPU_MAX=596000000
        CPU_GOV=$GOV; GPU_GOV=msm-adreno-tz
        SWAP=5; BOOST=1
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
  watcher </dev/null >/dev/null 2>&1 &
  echo $! > "$PIDF"
}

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
    detail balance
    ;;

  performance)
    stop_watcher
    GOV=$(pick_gov)
    common
    setv $BIG/scaling_governor $GOV
    setv $LITTLE/scaling_governor $GOV
    setv $GDEV/governor msm-adreno-tz
    set_freq 1113600 1996800 825600 1766400 257000000 430000000
    tune performance
    setv /proc/sys/vm/swappiness 5
    setv /proc/sys/vm/vfs_cache_pressure 50
    setv /proc/sys/vm/watermark_scale_factor 50
    setv /proc/sys/vm/extra_free_kbytes 98304
    setv /proc/sys/kernel/sched_boost 1
    for q in /sys/block/*/queue/scheduler; do setv "$q" mq-deadline; done
    for r in /sys/block/*/queue/read_ahead_kb; do setv "$r" 512; done
    bersihin
    echo "performance" > "$STATEF"
    start_watcher
    detail performance
    ;;

  gaming)
    stop_watcher
    GOV=$(pick_gov)
    common
    setv $BIG/scaling_governor $GOV
    setv $LITTLE/scaling_governor $GOV
    setv $GDEV/governor msm-adreno-tz
    set_freq 1766400 2400000 825600 1766400 257000000 596000000
    tune gaming
    setv /proc/sys/vm/swappiness 5
    setv /proc/sys/vm/vfs_cache_pressure 50
    setv /proc/sys/vm/watermark_scale_factor 50
    setv /proc/sys/vm/extra_free_kbytes 98304
    setv /proc/sys/kernel/sched_boost 1
    for q in /sys/block/*/queue/scheduler; do setv "$q" mq-deadline; done
    for r in /sys/block/*/queue/read_ahead_kb; do setv "$r" 512; done
    bersihin
    echo "gaming" > "$STATEF"
    start_watcher
    detail gaming
    ;;

  status)
    echo "state      : $(getv $STATEF)"
    detail $(getv "$STATEF")
    echo "cpu big    : $(getv $BIG/scaling_cur_freq) / max $(getv $BIG/scaling_max_freq)"
    echo "gpu        : $(getv $GPU/gpuclk) gov $(getv $GDEV/governor)"
    BT=$(getv $BAT/temp); [ -z "$BT" ] && BT=0
    echo "baterai    : $(getv $BAT/capacity)% suhu $(( BT / 10 ))C"
    ;;

  stop)
    stop_watcher
    rm -f "$STATEF"
    GOV=$(pick_gov)
    setv $BIG/scaling_governor $GOV
    setv $LITTLE/scaling_governor $GOV
    setv $GDEV/governor msm-adreno-tz
    BIG_HW=$(getv $BIG/cpuinfo_max_freq);    [ -z "$BIG_HW" ] && BIG_HW=2803200
    LIT_HW=$(getv $LITTLE/cpuinfo_max_freq); [ -z "$LIT_HW" ] && LIT_HW=1766400
    GPU_HW=$(getv $GPU/max_gpuclk);          [ -z "$GPU_HW" ] && GPU_HW=710000000
    set_freq 825600 $BIG_HW 576000 $LIT_HW 257000000 $GPU_HW
    buka_kunci
    tune balance
    setv /proc/sys/vm/swappiness 60
    setv /proc/sys/vm/vfs_cache_pressure 100
    setv /proc/sys/kernel/sched_boost 0
    echo "ARCANA stopped, freq balik default"
    detail stop
    ;;

  diagnostic)
    echo "device     : $(getprop ro.product.device)"
    echo "kernel     : $(uname -r)"
    echo "rom        : $(getprop ro.build.display.id)"
    echo "root uid   : $(id -u)"
    echo "state      : $(getv $STATEF)"
    echo "gov big    : $(getv $BIG/scaling_governor)"
    echo "gov avail  : $(getv $BIG/scaling_available_governors)"
    echo "freq big   : $(getv $BIG/scaling_available_frequencies)"
    echo "freq little: $(getv $LITTLE/scaling_available_frequencies)"
    echo "gpu avail  : $(getv $GDEV/available_frequencies)"
    echo "gpu maxclk : $(getv $GPU/max_gpuclk)"
    BT=$(getv $BAT/temp); [ -z "$BT" ] && BT=0
    echo "baterai    : $(getv $BAT/capacity)% suhu $(( BT / 10 ))C $(getv $BAT/status)"
    echo "thermal0   : $(getv /sys/class/thermal/thermal_zone0/temp)"
    ;;

  *)
    echo "pakai: profile.sh balance|performance|gaming|status|stop|diagnostic"
    ;;
esac
