#!/system/bin/sh
# ============================================
# ARCANA v6.3 FINAL - OTAK PINTAR + BANDWIDTH
# pakai: profile.sh balance|performance|gaming|status
# ============================================

DIR=/sdcard/Arcana
LOG=$DIR/arcana.log
PIDF=$DIR/.watcher.pid
STATEF=$DIR/state.txt
LIMITF=$DIR/limit.txt
AGGROF=$DIR/agresivitas.txt

LITTLE=/sys/devices/system/cpu/cpu0/cpufreq
BIG=/sys/devices/system/cpu/cpu4/cpufreq
GPU=/sys/class/kgsl/kgsl-3d0
GDEV=$GPU/devfreq
BAT=/sys/class/power_supply/battery
DF=/sys/class/devfreq

mkdir -p "$DIR"

setv(){ [ -w "$1" ] && { echo "$2" > "$1"; } 2>/dev/null; }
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
  echo "L3 big: $(getv $DF/soc:qcom,l3-cpu4/cur_freq) / $(getv $DF/soc:qcom,l3-cpu4/max_freq)"
  echo "GPUBW : $(getv $DF/soc:qcom,gpubw/cur_freq) / $(getv $DF/soc:qcom,gpubw/max_freq)"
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
    performance) RATE=0;    IOWAIT=1; UMIN=100; BGMAX=10 ;;
    gaming)      RATE=0;    IOWAIT=1; UMIN=100; BGMAX=10 ;;
  esac
  for c in $LITTLE $BIG; do
    setv $c/reflex/rate_limit_us $RATE
    setv $c/reflex/iowait_boost_enable $IOWAIT
    setv $c/schedutil/up_rate_limit_us 0
    setv $c/schedutil/down_rate_limit_us 50000
  done
  setv /dev/cpuset/top-app/uclamp.min $UMIN
  setv /dev/cpuset/top-app/uclamp.max 100
  setv /dev/cpuset/top-app/uclamp.latency_sensitive 1
  setv /dev/cpuset/foreground/uclamp.min $UMIN
  setv /dev/cpuset/background/uclamp.max $BGMAX
  setv /dev/cpuset/system-background/uclamp.max $BGMAX
}

# Jalan tol memori: ini biang geser layar patah
bus_cepat(){
  for d in soc:qcom,cpubw soc:qcom,gpubw soc:qcom,llccbw \
           soc:qcom,l3-cpu4 soc:qcom,l3-cpu0 \
           soc:qcom,memlat-cpu4 soc:qcom,memlat-cpu0 \
           soc:qcom,mincpubw; do
    [ -d "$DF/$d" ] || continue
    MAX=$(getv $DF/$d/max_freq)
    setv $DF/$d/governor performance
    [ -n "$MAX" ] && setv $DF/$d/min_freq $MAX
  done
}

bus_santai(){
  setv $DF/soc:qcom,cpubw/min_freq 8132
  setv $DF/soc:qcom,cpubw/governor bw_hwmon
  setv $DF/soc:qcom,gpubw/min_freq 0
  setv $DF/soc:qcom,gpubw/governor bw_vbif
  setv $DF/soc:qcom,llccbw/min_freq 762
  setv $DF/soc:qcom,llccbw/governor bw_hwmon
  setv $DF/soc:qcom,l3-cpu4/min_freq 300000000
  setv $DF/soc:qcom,l3-cpu4/governor mem_latency
  setv $DF/soc:qcom,l3-cpu0/min_freq 300000000
  setv $DF/soc:qcom,l3-cpu0/governor mem_latency
  setv $DF/soc:qcom,memlat-cpu4/min_freq 762
  setv $DF/soc:qcom,memlat-cpu4/governor mem_latency
  setv $DF/soc:qcom,memlat-cpu0/min_freq 762
  setv $DF/soc:qcom,memlat-cpu0/governor mem_latency
  setv $DF/soc:qcom,mincpubw/min_freq 762
  setv $DF/soc:qcom,mincpubw/governor compute
}

maksimal(){
  bus_cepat
  setv $GPU/force_clk_on 1
  setv $GPU/force_bus_on 1
  setv $GPU/force_rail_on 1
  setv $GPU/throttling 0
  setv $GPU/idle_timer 100000
  setv $GPU/max_gpuclk 710000000
  setv /proc/sys/vm/swappiness 10
  setv /proc/sys/vm/page-cluster 0
  setv /proc/sys/vm/vfs_cache_pressure 50
  setv /proc/sys/vm/dirty_ratio 30
  setv /proc/sys/vm/dirty_background_ratio 10
  setv /proc/sys/vm/min_free_kbytes 65536
  setv /proc/sys/vm/compaction_proactiveness 0
  setv /proc/sys/kernel/sched_boost 1
  setv /proc/sys/kernel/sched_bore 1
  setv /proc/sys/kernel/sched_latency_ns 6000000
  setv /proc/sys/kernel/sched_min_granularity_ns 750000
  setv /proc/sys/kernel/sched_wakeup_granularity_ns 1000000
  setv /proc/sys/kernel/sched_migration_cost_ns 5000000
  for q in /sys/block/sd*/queue /sys/block/mmc*/queue; do
    [ -d "$q" ] || continue
    setv $q/read_ahead_kb 2048
    setv $q/nr_requests 256
  done
  (fstrim -v /data >> "$LOG" 2>&1) &
}

# ===== OTAK PINTAR =====
BIG_STEPS="1766400 1881600 1996800 2092800 2208000 2323200 2400000 2476800 2553600 2649600 2726400 2803200"
GPU_STEPS="257000000 342000000 430000000 520000000 596000000 670000000 710000000"
ambil_step(){ echo $1 | cut -d' ' -f$2; }

watcher(){
  GOV=$(pick_gov)
  IDX=8; EMA=0; BUTUH_LALU=0; TAHAN_TURUN=0
  CPU_LALU=""; IDLE_LALU=""; BT_LALU=0; LAJU=0
  LOAD=0; GBUSY=0; PUTARAN=0; GAME=0; APP=""
  while true; do
    PUTARAN=$((PUTARAN+1))
    BT=$(getv $BAT/temp); [ -z "$BT" ] && BT=0
    BATT=$(getv $BAT/capacity); [ -z "$BATT" ] && BATT=100
    STATE=$(getv "$STATEF")
    LIMIT=$(getv "$LIMITF" | tr -dc '0-9'); [ -z "$LIMIT" ] && LIMIT=490
    AGGRO=$(getv "$AGGROF")

    if [ $((PUTARAN % 20)) -eq 0 ]; then
      APP=$(dumpsys window windows 2>/dev/null | grep -m1 'mCurrentFocus' | sed 's/.*u0 //;s#/.*##')
      case "$APP" in
        com.tencent.ig|com.pubg*|com.mobile.legends|com.dts.freefire*|com.miHoYo*|com.HoYoverse*|com.activision*|com.roblox*|com.proximabeta*|com.kurogame*|com.netease*)
          GAME=1 ;;
        *) GAME=0 ;;
      esac
    fi

    if [ $((PUTARAN % 20)) -eq 0 ]; then
      [ "$BT_LALU" -gt 0 ] && LAJU=$((BT-BT_LALU))
      BT_LALU=$BT
    fi

    case "$STATE" in
      balance)
        BIG_MIN=825600;  BIG_MAX=1996800
        LIT_MIN=576000;  LIT_MAX=1420800
        GPU_MIN=257000000; GPU_MAX=430000000
        CPU_GOV=$GOV; GPU_GOV=msm-adreno-tz; SWAP=60; BOOST=0
        ;;
      performance)
        case "$AGGRO" in
          santai) LANTAI=5; TAHAN=20;  BIG_MIN=1766400; GPU_MIN=430000000 ;;
          galak)  LANTAI=9; TAHAN=100; BIG_MIN=2208000; GPU_MIN=596000000 ;;
          *)      LANTAI=7; TAHAN=50;  BIG_MIN=1996800; GPU_MIN=520000000 ;;
        esac
        if [ "$GAME" -eq 1 ]; then
          LANTAI=11; BIG_MIN=2553600; GPU_MIN=670000000
        fi

        set -- $(awk '/^cpu[4-7] /{t+=$2+$3+$4+$5+$6+$7+$8; i+=$5} END{print t, i}' /proc/stat)
        TOTAL=$1; IDLE=$2
        if [ -n "$CPU_LALU" ] && [ -n "$TOTAL" ]; then
          DT=$((TOTAL-CPU_LALU)); DI=$((IDLE-IDLE_LALU))
          [ $DT -gt 0 ] && LOAD=$(( (DT-DI)*100/DT )) || LOAD=0
        else LOAD=50; fi
        CPU_LALU=$TOTAL; IDLE_LALU=$IDLE

        GBUSY=$(getv $GPU/gpu_busy_percentage | tr -dc '0-9')
        [ -z "$GBUSY" ] && GBUSY=0
        BUTUH=$LOAD; [ "$GBUSY" -gt "$BUTUH" ] && BUTUH=$GBUSY

        EMA=$(( (EMA*3 + BUTUH) / 4 ))
        LONJAK=$((BUTUH-BUTUH_LALU))
        BUTUH_LALU=$BUTUH

        if   [ "$EMA" -ge 70 ] || [ "$BUTUH" -ge 85 ]; then TARGET=12
        elif [ "$EMA" -ge 55 ] || [ "$BUTUH" -ge 70 ]; then TARGET=11
        elif [ "$EMA" -ge 45 ] || [ "$BUTUH" -ge 60 ]; then TARGET=10
        elif [ "$EMA" -ge 35 ]; then TARGET=9
        elif [ "$EMA" -ge 25 ]; then TARGET=8
        elif [ "$EMA" -ge 15 ]; then TARGET=7
        else TARGET=$LANTAI; fi

        [ "$LONJAK" -ge 20 ] && TARGET=12
        [ "$GAME" -eq 1 ] && [ "$BUTUH" -ge 40 ] && TARGET=12

        SISA=$((LIMIT-BT))
        if [ "$BT" -ge "$LIMIT" ]; then
          [ "$TARGET" -gt 9 ] && TARGET=9
        elif [ "$SISA" -le 15 ] && [ "$LAJU" -ge 3 ]; then
          [ "$TARGET" -gt 10 ] && TARGET=10
        elif [ "$SISA" -le 30 ] && [ "$LAJU" -ge 5 ]; then
          [ "$TARGET" -gt 11 ] && TARGET=11
        fi

        if [ "$BATT" -le 20 ] && [ "$GAME" -eq 0 ]; then
          [ "$TARGET" -gt 8 ] && TARGET=8
        fi

        [ "$TARGET" -lt "$LANTAI" ] && TARGET=$LANTAI
        [ "$BT" -ge "$LIMIT" ] && [ "$TARGET" -gt 9 ] && TARGET=9

        if [ "$TARGET" -gt "$IDX" ]; then
          IDX=$TARGET; TAHAN_TURUN=0
        elif [ "$TARGET" -lt "$IDX" ]; then
          TAHAN_TURUN=$((TAHAN_TURUN+1))
          if [ "$TAHAN_TURUN" -ge "$TAHAN" ]; then
            IDX=$((IDX-1)); TAHAN_TURUN=0
          fi
        else
          TAHAN_TURUN=0
        fi

        GIDX=$(( (IDX+1)/2 )); [ $GIDX -gt 7 ] && GIDX=7; [ $GIDX -lt 1 ] && GIDX=1
        BIG_MAX=$(ambil_step "$BIG_STEPS" $IDX)
        [ "$BIG_MIN" -gt "$BIG_MAX" ] && BIG_MIN=$BIG_MAX
        LIT_MIN=1411200; LIT_MAX=1766400
        GPU_MAX=$(ambil_step "$GPU_STEPS" $GIDX)
        [ "$GPU_MIN" -gt "$GPU_MAX" ] && GPU_MIN=$GPU_MAX
        CPU_GOV=$GOV; GPU_GOV=performance; SWAP=10; BOOST=1
        ;;
      gaming)
        BIG_MIN=2803200; BIG_MAX=2803200
        LIT_MIN=1766400; LIT_MAX=1766400
        GPU_MIN=710000000; GPU_MAX=710000000
        CPU_GOV=performance; GPU_GOV=performance; SWAP=10; BOOST=1
        ;;
      *) exit 0 ;;
    esac

    ASLI="$(getv $BIG/scaling_min_freq) $(getv $BIG/scaling_max_freq) $(getv $LITTLE/scaling_min_freq) $(getv $LITTLE/scaling_max_freq) $(getv $GDEV/min_freq) $(getv $GDEV/max_freq)"
    NOW="$BIG_MIN $BIG_MAX $LIT_MIN $LIT_MAX $GPU_MIN $GPU_MAX"
    [ "$ASLI" != "$NOW" ] && set_freq $BIG_MIN $BIG_MAX $LIT_MIN $LIT_MAX $GPU_MIN $GPU_MAX

    [ "$(getv $BIG/scaling_governor)" != "$CPU_GOV" ] && setv $BIG/scaling_governor $CPU_GOV
    [ "$(getv $LITTLE/scaling_governor)" != "$CPU_GOV" ] && setv $LITTLE/scaling_governor $CPU_GOV
    [ "$(getv $GDEV/governor)" != "$GPU_GOV" ] && setv $GDEV/governor $GPU_GOV
    [ "$(getv /proc/sys/vm/swappiness)" != "$SWAP" ] && setv /proc/sys/vm/swappiness $SWAP
    [ "$(getv /proc/sys/kernel/sched_boost)" != "$BOOST" ] && setv /proc/sys/kernel/sched_boost $BOOST

    if [ $((PUTARAN % 10)) -eq 0 ]; then
      echo "$(date +%H:%M:%S) $STATE bt=$BT laju=$LAJU load=$LOAD gbusy=$GBUSY ema=$EMA idx=$IDX game=$GAME app=$APP cpu=$(getv $BIG/scaling_cur_freq) max=$(getv $BIG/scaling_max_freq) gpu=$(getv $GPU/gpuclk) l3=$(getv $DF/soc:qcom,l3-cpu4/cur_freq)" >> "$LOG"
    fi
    sleep 0.1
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
  setv /dev/cpuset/top-app/cpus 4-7
  setv /dev/cpuset/foreground/cpus 0-7
  setv /dev/cpuset/background/cpus 0-3
  setv /dev/cpuset/system-background/cpus 0-3
  setv /proc/sys/kernel/sched_bore 1
}

case "$1" in
  balance)
    stop_watcher; GOV=$(pick_gov); bus_santai
    setv /dev/cpuset/top-app/cpus 0-7
    setv /dev/cpuset/foreground/cpus 0-7
    setv /dev/cpuset/background/cpus 0-3
    setv /dev/cpuset/system-background/cpus 0-3
    setv $BIG/scaling_governor $GOV
    setv $LITTLE/scaling_governor $GOV
    setv $GDEV/governor msm-adreno-tz
    setv $GPU/force_clk_on 0
    setv $GPU/force_bus_on 0
    setv $GPU/force_rail_on 0
    setv $GPU/throttling 1
    set_freq 825600 1996800 576000 1420800 257000000 430000000
    tune balance
    setv /proc/sys/vm/swappiness 60
    setv /proc/sys/kernel/sched_boost 0
    echo "balance" > "$STATEF"
    start_watcher; detail balance
    ;;
  performance)
    stop_watcher; GOV=$(pick_gov); common; maksimal
    setv $BIG/scaling_governor $GOV
    setv $LITTLE/scaling_governor $GOV
    setv $GDEV/governor performance
    set_freq 2208000 2803200 1411200 1766400 596000000 710000000
    tune performance
    echo "performance" > "$STATEF"
    start_watcher; detail performance
    ;;
  gaming)
    stop_watcher; common; maksimal
    setv $BIG/scaling_governor performance
    setv $LITTLE/scaling_governor performance
    setv $GDEV/governor performance
    set_freq 2803200 2803200 1766400 1766400 710000000 710000000
    tune gaming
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
