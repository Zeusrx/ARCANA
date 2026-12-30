#!/system/bin/sh
# ============================================
# ARCANA v3 - OTAK
# pakai: profile.sh balance|performance|gaming|status
# ============================================

DIR=/sdcard/Arcana
LOG=$DIR/arcana.log
PIDF=$DIR/.watcher.pid
STATEF=$DIR/state.txt
LIMITF=$DIR/limit.txt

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
  echo "Mode $(echo $1 | tr a-z A-Z) aktif"
}

stop_watcher(){
  [ -f "$PIDF" ] && kill -9 $(cat "$PIDF") 2>/dev/null
  rm -f "$PIDF"
  for p in $(pgrep -f "sh .*/profile.sh" 2>/dev/null); do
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
    balance)     RATE=2000; IOWAIT=0; UMIN=50;  BGMAX=0  ;;
    performance) RATE=500;  IOWAIT=1; UMIN=90;  BGMAX=50 ;;
    gaming)      RATE=500;  IOWAIT=1; UMIN=100; BGMAX=30 ;;
  esac
  for c in $LITTLE $BIG; do
    setv $c/reflex/rate_limit_us $RATE
    setv $c/reflex/iowait_boost_enable $IOWAIT
    setv $c/schedutil/up_rate_limit_us 0
    setv $c/schedutil/down_rate_limit_us 20000
  done
  setv /dev/cpuset/top-app/uclamp.min $UMIN
  setv /dev/cpuset/top-app/uclamp.latency_sensitive 1
  setv /dev/cpuset/background/uclamp.max $BGMAX
  setv /dev/cpuset/system-background/uclamp.max $BGMAX
}

# ===== OTAK ARCANA =====
BIG_STEPS="1766400 1881600 1996800 2092800 2208000 2323200 2400000 2476800 2553600 2649600 2726400 2803200"
GPU_STEPS="257000000 342000000 430000000 520000000 596000000 670000000 710000000"
ambil_step(){ echo $1 | cut -d' ' -f$2; }

watcher(){
  GOV=$(pick_gov)
  IDX=6
  TURUN=0
  CPU_LALU=""; IDLE_LALU=""
  LOAD=0; GBUSY=0
  while true; do
    BT=$(getv $BAT/temp); [ -z "$BT" ] && BT=0
    STATE=$(getv "$STATEF")
    LIMIT=$(getv "$LIMITF"); [ -z "$LIMIT" ] && LIMIT=490

    case "$STATE" in
      balance)
        BIG_MIN=825600;  BIG_MAX=1996800
        LIT_MIN=576000;  LIT_MAX=1420800
        GPU_MIN=257000000; GPU_MAX=430000000
        CPU_GOV=$GOV; GPU_GOV=msm-adreno-tz
        SWAP=60; BOOST=0
        ;;
      performance)
        set -- $(grep '^cpu ' /proc/stat)
        TOTAL=$(( $2+$3+$4+$5+$6+$7+$8 )); IDLE=$5
        if [ -n "$CPU_LALU" ]; then
          DT=$((TOTAL-CPU_LALU)); DI=$((IDLE-IDLE_LALU))
          [ $DT -gt 0 ] && LOAD=$(( (DT-DI)*100/DT )) || LOAD=0
        else LOAD=50; fi
        CPU_LALU=$TOTAL; IDLE_LALU=$IDLE

        GBUSY=$(getv $GPU/gpu_busy_percentage | tr -dc '0-9')
        [ -z "$GBUSY" ] && GBUSY=0
        BUTUH=$LOAD; [ "$GBUSY" -gt "$BUTUH" ] && BUTUH=$GBUSY

        if   [ "$BUTUH" -ge 75 ] && [ $IDX -lt 12 ]; then IDX=$((IDX+2)); TURUN=0
        elif [ "$BUTUH" -ge 55 ] && [ $IDX -lt 12 ]; then IDX=$((IDX+1)); TURUN=0
        elif [ "$BUTUH" -le 35 ] && [ $IDX -gt 1 ]; then
          TURUN=$((TURUN+1))
          [ $TURUN -ge 2 ] && { IDX=$((IDX-1)); TURUN=0; }
        else TURUN=0; fi
        [ $IDX -gt 12 ] && IDX=12

        if [ "$BT" -ge $LIMIT ] && [ $IDX -gt 1 ]; then IDX=$((IDX-1)); fi

        GIDX=$(( (IDX+1)/2 )); [ $GIDX -gt 7 ] && GIDX=7; [ $GIDX -lt 1 ] && GIDX=1
        BIG_MIN=1766400; BIG_MAX=$(ambil_step "$BIG_STEPS" $IDX)
        LIT_MIN=1113600; LIT_MAX=1766400
        GPU_MIN=430000000; GPU_MAX=$(ambil_step "$GPU_STEPS" $GIDX)
        CPU_GOV=$GOV; GPU_GOV=msm-adreno-tz
        SWAP=30; BOOST=1
        ;;
      gaming)
        BIG_MIN=2803200; BIG_MAX=2803200
        LIT_MIN=1766400; LIT_MAX=1766400
        GPU_MIN=710000000; GPU_MAX=710000000
        CPU_GOV=performance; GPU_GOV=performance
        SWAP=10; BOOST=1
        ;;
      *) exit 0 ;;
    esac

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

    echo "$(date +%H:%M:%S) $STATE bt=$BT load=$LOAD gbusy=$GBUSY idx=$IDX cpu=$(getv $BIG/scaling_cur_freq) max=$(getv $BIG/scaling_max_freq) gpu=$(getv $GPU/gpuclk)" >> "$LOG"
    sleep 1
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
  setv /proc/sys/kernel/sched_bore 1
}

case "$1" in
  balance)
    stop_watcher; GOV=$(pick_gov); common
    setv $BIG/scaling_governor $GOV
    setv $LITTLE/scaling_governor $GOV
    setv $GDEV/governor msm-adreno-tz
    set_freq 825600 1996800 576000 1420800 257000000 430000000
    tune balance
    setv /proc/sys/vm/swappiness 60
    setv /proc/sys/kernel/sched_boost 0
    echo "balance" > "$STATEF"
    start_watcher; detail balance
    ;;
  performance)
    stop_watcher; GOV=$(pick_gov); common
    setv $BIG/scaling_governor $GOV
    setv $LITTLE/scaling_governor $GOV
    setv $GDEV/governor msm-adreno-tz
    set_freq 1766400 2400000 1113600 1766400 430000000 520000000
    tune performance
    setv /proc/sys/vm/swappiness 30
    setv /proc/sys/kernel/sched_boost 1
    echo "performance" > "$STATEF"
    start_watcher; detail performance
    ;;
  gaming)
    stop_watcher; common
    setv $BIG/scaling_governor performance
    setv $LITTLE/scaling_governor performance
    setv $GDEV/governor performance
    set_freq 2803200 2803200 1766400 1766400 710000000 710000000
    tune gaming
    setv /proc/sys/vm/swappiness 10
    setv /proc/sys/kernel/sched_boost 1
    echo "gaming" > "$STATEF"
    start_watcher; detail gaming
    ;;
  status)
    echo "state   : $(getv $STATEF)"
    detail $(getv "$STATEF")
    echo "cpu big : $(getv $BIG/scaling_cur_freq) / max $(getv $BIG/scaling_max_freq)"
    echo "gpu     : $(getv $GPU/gpuclk) gov $(getv $GDEV/governor)"
    BT=$(getv $BAT/temp); [ -z "$BT" ] && BT=0
    echo "baterai : $(getv $BAT/capacity)% suhu $(( BT / 10 ))C"
    ;;
  *)
    echo "pakai: profile.sh balance|performance|gaming|status"
    ;;
esac
