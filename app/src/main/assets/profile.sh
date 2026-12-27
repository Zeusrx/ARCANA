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

set_gpu(){
  setv $GPU/min_freq 257000000
  setv $GPU/max_freq $2
  setv $GPU/min_freq $1
}

bus_perf(){
  for n in "soc:qcom,cpubw" "soc:qcom,llccbw" "soc:qcom,mincpubw" "soc:qcom,kgsl-busmon" "soc:qcom,memlat-cpu0" "soc:qcom,memlat-cpu4"; do
    setv "/sys/class/devfreq/$n/governor" performance
  done
}

bus_stock(){
  for n in "soc:qcom,cpubw" "soc:qcom,llccbw" "soc:qcom,mincpubw"; do
    setv "/sys/class/devfreq/$n/governor" bw_hwmon
  done
  setv "/sys/class/devfreq/soc:qcom,kgsl-busmon/governor" simple_ondemand
  setv "/sys/class/devfreq/soc:qcom,memlat-cpu0/governor" mem_latency
  setv "/sys/class/devfreq/soc:qcom,memlat-cpu4/governor" mem_latency
}

gpu_standby_off(){
  setv $KGSL/force_bus_on 0
  setv $KGSL/bus_split 1
  setv $KGSL/min_pwrlevel 7
  setv $KGSL/max_pwrlevel 0
  setv $KGSL/force_clk_on 0
  setv $KGSL/idle_timer 80
  setv $GPU/governor msm-adreno-tz
  bus_stock
  setv /dev/cpuset/top-app/cpus 0-7
}

case "$MODE" in
status)
  GOV=$(cat $BIG/scaling_governor)
  T=$(cat /sys/class/thermal/thermal_zone23/temp)
  [ "$T" -gt 1000 ] && T=$((T/1000))
  if [ -f /data/local/tmp/arcana.pid ] && kill -0 $(cat /data/local/tmp/arcana.pid) 2>/dev/null; then W=hidup; else W=mati; fi
  if [ "$W" = "hidup" ] && [ "$GOV" = "performance" ]; then
    echo "GAMING AKTIF ${T}C"
  elif [ "$W" = "hidup" ] && [ "$T" -ge 88 ]; then
    echo "GAMING - HOT ${T}C, watcher nurunin"
  elif [ "$W" = "hidup" ]; then
    echo "GAMING - watcher hidup ${T}C gov $GOV"
  else
    echo "WATCHER MATI - GOV $GOV"
  fi
  ;;
balance)
  stop_watcher
  gpu_standby_off
  setv $BIG/scaling_governor schedutil
  setv $LIT/scaling_governor schedutil
  set_rates 4000 1000
  set_gpu 257000000 430000000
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
  set_gpu 430000000 647000000
  setv /proc/sys/vm/swappiness 30
  setv /proc/sys/vm/vfs_cache_pressure 75
  show_info
  echo "Mode PERFORMANCE aktif"
  ;;
gaming)
  stop_watcher
  > /storage/emulated/0/arcana.log
  setv $BIG/scaling_governor schedutil
  setv $LIT/scaling_governor schedutil
  set_rates 500 20000
  setv $BIG/scaling_governor performance
  setv $LIT/scaling_governor performance
  setv $BIG/scaling_max_freq 2803200
  setv $GPU/governor performance
  set_gpu 585600000 710400000
  setv $KGSL/min_pwrlevel 0
  setv $KGSL/max_pwrlevel 0
  setv $KGSL/force_clk_on 1
  setv $KGSL/idle_timer 100000
  setv $KGSL/force_bus_on 1
  setv $KGSL/bus_split 0
  bus_perf
  setv /dev/cpuset/top-app/cpus 4-7
  setv /proc/sys/vm/swappiness 10
  setv /proc/sys/vm/vfs_cache_pressure 50
  nohup sh -c '
    trap "" HUP
    BIG=/sys/devices/system/cpu/cpufreq/policy4
    LIT=/sys/devices/system/cpu/cpufreq/policy0
    GPU=/sys/class/kgsl/kgsl-3d0/devfreq
    KGSL=/sys/class/kgsl/kgsl-3d0
    while true; do
      T=$(cat /sys/class/thermal/thermal_zone23/temp)
      [ "$T" -gt 1000 ] && T=$((T/1000))
      if [ "$T" -ge 88 ]; then
        echo schedutil > $BIG/scaling_governor
        echo schedutil > $LIT/scaling_governor
        echo 500 > $BIG/schedutil/up_rate_limit_us
        echo 20000 > $BIG/schedutil/down_rate_limit_us
        echo 500 > $LIT/schedutil/up_rate_limit_us
        echo 20000 > $LIT/schedutil/down_rate_limit_us
        echo 647000000 > $GPU/max_freq
      else
        echo performance > $BIG/scaling_governor
        echo performance > $LIT/scaling_governor
        echo 2803200 > $BIG/scaling_max_freq
        echo performance > $GPU/governor
        echo 710400000 > $GPU/max_freq
        echo 585600000 > $GPU/min_freq
        echo 0 > $KGSL/min_pwrlevel
        echo 0 > $KGSL/max_pwrlevel
        echo 1 > $KGSL/force_clk_on
      fi
      echo "$(date +%H:%M:%S) T=$T gov=$(cat $BIG/scaling_governor) cpu=$(cat $BIG/scaling_cur_freq) max=$(cat $BIG/scaling_max_freq) gpu=$(cat $GPU/cur_freq) gpugov=$(cat $GPU/governor)" >> /storage/emulated/0/arcana.log
      sleep 3
    done
  ' >/dev/null 2>&1 &
  echo $! > /data/local/tmp/arcana.pid
  show_info
  echo "Mode GAMING aktif, watcher PID $(cat /data/local/tmp/arcana.pid)"
  ;;
esac
