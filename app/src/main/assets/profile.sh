#!/system/bin/sh
MODE=$1
BIG=/sys/devices/system/cpu/cpufreq/policy4
LIT=/sys/devices/system/cpu/cpufreq/policy0
GPU=/sys/class/kgsl/kgsl-3d0/devfreq
KGSL=/sys/class/kgsl/kgsl-3d0

setv(){ chmod 644 "$1" 2>/dev/null; echo "$2" > "$1" 2>/dev/null; }

stop_watcher(){
  [ -f /data/local/tmp/arcana.pid ] && kill $(cat /data/local/tmp/arcana.pid) 2>/dev/null
  rm -f /data/local/tmp/arcana.pid
}

show_info(){
  echo "CPU big: $(cat $BIG/scaling_min_freq) - $(cat $BIG/scaling_max_freq)"
  echo "Governor: $(cat $BIG/scaling_governor)"
  echo "GPU: $(cat $GPU/min_freq) - $(cat $GPU/max_freq) ($(cat $GPU/governor))"
  echo "top-app cpus: $(cat /dev/cpuset/top-app/cpus)"
  echo "swappiness: $(cat /proc/sys/vm/swappiness)"
}

gpu_standby_off(){
  setv $KGSL/force_clk_on 0
  setv $KGSL/force_bus_on 0
  setv $KGSL/force_rail_on 0
  setv $KGSL/bus_split 1
  setv $GPU/governor msm-adreno-tz
  for d in /sys/class/devfreq/*bus* /sys/class/devfreq/*llcc* /sys/class/devfreq/*memlat*; do
    chmod 644 "$d/governor" 2>/dev/null; echo simple_ondemand > "$d/governor" 2>/dev/null
  done
  setv /dev/cpuset/top-app/cpus 0-7
}

case "$MODE" in
balance)
  stop_watcher
  gpu_standby_off
  setv $BIG/scaling_governor schedutil
  setv $BIG/scaling_min_freq 825600
  setv $BIG/scaling_max_freq 2092800
  setv $LIT/scaling_governor schedutil
  setv $LIT/scaling_min_freq 300000
  setv $LIT/scaling_max_freq 1420800
  setv $GPU/min_freq 257000000
  setv $GPU/max_freq 430000000
  setv /proc/sys/vm/swappiness 60
  setv /proc/sys/vm/vfs_cache_pressure 100
  show_info
  echo "Mode BALANCE aktif"
  ;;
performance)
  stop_watcher
  gpu_standby_off
  setv $BIG/scaling_governor performance
  setv $BIG/scaling_min_freq 1209600
  setv $BIG/scaling_max_freq 2553600
  setv $LIT/scaling_governor performance
  setv $LIT/scaling_min_freq 748800
  setv $LIT/scaling_max_freq 1766400
  setv $GPU/min_freq 430000000
  setv $GPU/max_freq 647000000
  setv /proc/sys/vm/swappiness 30
  setv /proc/sys/vm/vfs_cache_pressure 75
  show_info
  echo "Mode PERFORMANCE aktif"
  ;;
gaming)
  stop_watcher
  setv $BIG/scaling_governor performance
  setv $BIG/scaling_min_freq 1612800
  setv $BIG/scaling_max_freq 2803200
  setv $LIT/scaling_governor performance
  setv $LIT/scaling_min_freq 1056000
  setv $LIT/scaling_max_freq 1766400
  setv $GPU/governor performance
  setv $GPU/min_freq 585600000
  setv $GPU/max_freq 710400000
  setv $KGSL/force_clk_on 1
  setv $KGSL/force_bus_on 1
  setv $KGSL/force_rail_on 1
  setv $KGSL/bus_split 0
  for d in /sys/class/devfreq/*bus* /sys/class/devfreq/*llcc* /sys/class/devfreq/*memlat*; do
    chmod 644 "$d/governor" 2>/dev/null; echo performance > "$d/governor" 2>/dev/null
  done
  setv /dev/cpuset/top-app/cpus 4-7
  setv /proc/sys/vm/swappiness 10
  setv /proc/sys/vm/vfs_cache_pressure 50
  (
    while true; do
      T=$(cat /sys/class/thermal/thermal_zone0/temp)
      [ "$T" -gt 1000 ] && T=$((T/1000))
      if [ "$T" -ge 76 ]; then
        echo 2246400 > $BIG/scaling_max_freq
        echo 647000000 > $GPU/max_freq
      elif [ "$T" -ge 72 ]; then
        echo 2553600 > $BIG/scaling_max_freq
        echo 710400000 > $GPU/max_freq
      else
        echo 2803200 > $BIG/scaling_max_freq
        echo 710400000 > $GPU/max_freq
      fi
      sleep 3
    done
  ) &
  echo $! > /data/local/tmp/arcana.pid
  show_info
  echo "Mode GAMING aktif"
  ;;
esac
