#!/system/bin/sh
BIG=/sys/devices/system/cpu/cpufreq/policy4
LITTLE=/sys/devices/system/cpu/cpufreq/policy0
GPU=/sys/class/kgsl/kgsl-3d0/devfreq
KGSL=/sys/class/kgsl/kgsl-3d0
PIDFILE=/data/local/tmp/arcana_guard.pid

kunci(){
  chmod 644 $1 2>/dev/null
  echo $2 > $1 2>/dev/null
  chmod 444 $1 2>/dev/null
}
tulis(){
  [ -e $1 ] && echo $2 > $1 2>/dev/null
}
matiin_penjaga(){
  [ -f $PIDFILE ] && kill $(cat $PIDFILE) 2>/dev/null
  rm -f $PIDFILE
}

case "$1" in
  balance)
    matiin_penjaga
    kunci $BIG/scaling_governor schedutil
    kunci $BIG/scaling_min_freq 825600
    kunci $BIG/scaling_max_freq 2246400
    kunci $LITTLE/scaling_governor schedutil
    kunci $LITTLE/scaling_min_freq 576000
    kunci $LITTLE/scaling_max_freq 1766400
    echo 257000000 > $GPU/min_freq
    echo 430000000 > $GPU/max_freq
    tulis $GPU/governor msm-adreno-tz
    tulis $KGSL/force_bus_on 0
    tulis $KGSL/force_rail_on 0
    tulis $KGSL/idle_timer 10000
    tulis /dev/cpuset/top-app/cpus 0-7
    tulis /proc/sys/vm/swappiness 60
    tulis /proc/sys/vm/vfs_cache_pressure 100
    for b in /sys/block/sd*/queue /sys/block/mmcblk*/queue; do
      tulis $b/read_ahead_kb 512
    done
    start vendor.thermal-engine 2>/dev/null
    start thermal-engine 2>/dev/null
    ;;
  performance)
    matiin_penjaga
    kunci $BIG/scaling_governor schedutil
    kunci $BIG/scaling_max_freq 2803200
    kunci $BIG/scaling_min_freq 1766400
    kunci $LITTLE/scaling_governor schedutil
    kunci $LITTLE/scaling_max_freq 1766400
    kunci $LITTLE/scaling_min_freq 1113600
    echo 710000000 > $GPU/max_freq
    echo 430000000 > $GPU/min_freq
    tulis $GPU/governor msm-adreno-tz
    tulis $KGSL/force_bus_on 0
    tulis $KGSL/force_rail_on 0
    tulis /dev/cpuset/top-app/cpus 0-7
    tulis /proc/sys/vm/swappiness 30
    start vendor.thermal-engine 2>/dev/null
    start thermal-engine 2>/dev/null
    ;;
  gaming)
    matiin_penjaga
    kunci $BIG/scaling_governor performance
    kunci $BIG/scaling_max_freq 2803200
    kunci $BIG/scaling_min_freq 2553600
    kunci $LITTLE/scaling_governor performance
    kunci $LITTLE/scaling_max_freq 1766400
    kunci $LITTLE/scaling_min_freq 1478400
    kunci $BIG/scaling_min_freq 2553600
    echo 780000000 > $GPU/max_freq
    echo 596000000 > $GPU/min_freq
    tulis $KGSL/force_bus_on 1
    tulis $KGSL/force_rail_on 1
    tulis $KGSL/force_clk_on 1
    tulis $KGSL/idle_timer 100000
    for d in /sys/class/devfreq/*cpubw* /sys/class/devfreq/*memlat*; do
      [ -d "$d" ] && tulis $d/governor performance
    done
    tulis /dev/cpuset/top-app/cpus 4-7
    tulis /proc/sys/kernel/sched_boost 1
    tulis /sys/module/cpu_boost/parameters/input_boost_ms 200
    tulis /sys/module/cpu_boost/parameters/input_boost_freq "0:1478400 4:2553600"
    tulis /sys/kernel/msm_performance/parameters/touchboost 1
    tulis /proc/sys/vm/swappiness 10
    tulis /proc/sys/vm/vfs_cache_pressure 50
    tulis /proc/sys/vm/dirty_ratio 20
    for b in /sys/block/sd*/queue /sys/block/mmcblk*/queue; do
      tulis $b/read_ahead_kb 2048
      tulis $b/nr_requests 256
    done
    stop vendor.thermal-engine 2>/dev/null
    stop thermal-engine 2>/dev/null
    (
      LEVEL=0
      while true; do
        MAX=0
        for z in /sys/class/thermal/thermal_zone*/temp; do
          T=$(cat $z 2>/dev/null)
          [ "$T" -gt "$MAX" ] 2>/dev/null && [ "$T" -lt 120000 ] && MAX=$T
        done
        if [ "$MAX" -gt 95000 ] && [ "$LEVEL" -lt 2 ]; then
          chmod 644 $BIG/scaling_min_freq $BIG/scaling_max_freq
          echo 2246400 > $BIG/scaling_min_freq
          echo 2246400 > $BIG/scaling_max_freq
          chmod 444 $BIG/scaling_min_freq $BIG/scaling_max_freq
          echo 710000000 > $GPU/max_freq
          LEVEL=2
        elif [ "$MAX" -gt 90000 ] && [ "$LEVEL" -lt 1 ]; then
          chmod 644 $BIG/scaling_max_freq
          echo 2553600 > $BIG/scaling_max_freq
          chmod 444 $BIG/scaling_max_freq
          LEVEL=1
        elif [ "$MAX" -lt 85000 ] && [ "$LEVEL" -gt 0 ]; then
          chmod 644 $BIG/scaling_min_freq $BIG/scaling_max_freq
          echo 2803200 > $BIG/scaling_max_freq
          echo 2553600 > $BIG/scaling_min_freq
          chmod 444 $BIG/scaling_min_freq $BIG/scaling_max_freq
          echo 780000000 > $GPU/max_freq
          LEVEL=0
        elif [ "$MAX" -lt 88000 ] && [ "$LEVEL" -eq 2 ]; then
          chmod 644 $BIG/scaling_min_freq $BIG/scaling_max_freq
          echo 2553600 > $BIG/scaling_max_freq
          echo 2553600 > $BIG/scaling_min_freq
          chmod 444 $BIG/scaling_min_freq $BIG/scaling_max_freq
          echo 780000000 > $GPU/max_freq
          LEVEL=1
        fi
        sleep 5
      done
    ) > /dev/null 2>&1 &
    echo $! > $PIDFILE
    ;;
esac

sleep 1
echo "CPU big: $(cat $BIG/scaling_min_freq) - $(cat $BIG/scaling_max_freq)"
echo "Governor: $(cat $BIG/scaling_governor)"
echo "GPU: $(cat $GPU/min_freq) - $(cat $GPU/max_freq) ($(cat $GPU/governor))"
echo "top-app cpus: $(cat /dev/cpuset/top-app/cpus 2>/dev/null)"
echo "swappiness: $(cat /proc/sys/vm/swappiness)"
