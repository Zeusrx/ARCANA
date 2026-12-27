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

set_rates(){
  setv $BIG/schedutil/up_rate_limit_us $1
  setv $BIG/schedutil/down_rate_limit_us $2
  setv $LIT/schedutil/up_rate_limit_us $1
  setv $LIT/schedutil/down_rate_limit_us $2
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
  setv $LIT/scaling_governor schedutil
  set_rates 4000 1000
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
  setv $BIG/scaling_governor schedutil
  setv $LIT/scaling_governor schedutil
  set_rates 500 20000
  setv $GPU/min_freq 430000000
  setv $GPU/max_freq 647000000
  setv /proc/sys/vm/swappiness 30
  setv /proc/sys/vm/vfs_cache_pressure 75
  show_info
  echo "Mode PERFORMANCE aktif"
  ;;
gaming)
  stop_watcher
  setv $BIG/scaling_governor schedutil
  setv $LIT/scaling_governor schedutil
  set_rates 500 20000
  setv $BIG/scaling_governor performance
  setv $LIT/scaling_governor performance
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
      CUR=$(cat $BIG/scaling_governor)
      if [ "$T" -ge 76 ]; then
        if [ "$CUR" != "schedutil" ]; then
          echo schedutil > $BIG/scaling_governor
          echo schedutil > $LIT/scaling_governor
          echo 4000 > $BIG/schedutil/up_rate_limit_us
          echo 1000 > $BIG/schedutil/down_rate_limit_us
          echo 4000 > $LIT/schedutil/up_rate_limit_us
          echo 1000 > $LIT/schedutil/down_rate_limit_us
        fi
        echo 647000000 > $GPU/max_freq
      elif [ "$T" -ge 72 ]; then
        if [ "$CUR" != "schedutil" ]; then
          echo schedutil > $BIG/scaling_governor
          echo schedutil > $LIT/scaling_governor
          echo 500 > $BIG/schedutil/up_rate_limit_us
          echo 20000 > $BIG/schedutil/down_rate_limit_us
          echo 500 > $LIT/schedutil/up_rate_limit_us
          echo 20000 > $LIT/schedutil/down_rate_limit_us
        fi
        echo 710400000 > $GPU/max_freq
      else
        if [ "$CUR" != "performance" ]; then
          echo performance > $BIG/scaling_governor
          echo performance > $LIT/scaling_governor
        fi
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
