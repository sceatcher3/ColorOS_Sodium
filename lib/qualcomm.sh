#!/system/bin/sh
# Qualcomm-specific runtime tweaks (from IMS_VAROS/X)

sodium_qcom_qlm() {
  [ "$SODIUM_LOOP" = "0" ] || return 0
  [ "${STOP_QLM:-1}" = "1" ] && sodium_service_stop vendor.qlm-service
  return 0
}

sodium_qcom_walt() {
  local dir=/proc/sys/walt p i
  [ -d "$dir" ] || return 0
  p="$dir/input_boost"
  if [ -d "$p" ]; then
    sodium_set_tree 0 "$p"
  elif [ -e "$p" ]; then
    sodium_set 0 "$p"
  fi
  [ -e "$dir/input_boost/input_boost_freq" ] && sodium_set '0 0 0 0 0 0 0 0' "$dir/input_boost/input_boost_freq"
  [ -e "$dir/input_boost_freq" ] && sodium_set '0 0 0 0 0 0 0 0' "$dir/input_boost_freq"
  for i in "$dir"/cluster*; do
    [ -e "$i/smart_freq/ipc_freq_levels" ] || continue
    sodium_set '2147483647 2147483647 2147483647 2147483647 2147483647' "$i/smart_freq/ipc_freq_levels"
  done
  return 0
}

sodium_qcom_msm_performance() {
  local d1=/sys/kernel/msm_performance/parameters d2=/sys/module/msm_performance/parameters d=""
  [ -d "$d1" ] && d="$d1"
  [ -z "$d" ] && [ -d "$d2" ] && d="$d2"
  [ -n "$d" ] || return 0
  sodium_set '0:0 1:0 2:0 3:0 4:0 5:0 6:0 7:0' "$d/cpu_min_freq"
  sodium_set '0:2147483647 1:2147483647 2:2147483647 3:2147483647 4:2147483647 5:2147483647 6:2147483647 7:2147483647' "$d/cpu_max_freq"
  sodium_set 0 "$d/core_ctl_register"
  sodium_set 0 "$d/evnt_gplaf_pid"
  return 0
}

sodium_qcom_kgsl3d0() {
  local d1=/sys/class/kgsl/kgsl-3d0
  local d21="$d1/devfreq" d22="$d1/gmu/dcvs_tunables" d2=""
  local n minlevel maxfreq minfreq
  [ -d "$d1" ] || return 0
  [ -d "$d21" ] && d2="$d21"
  [ -z "$d2" ] && [ -d "$d22" ] && d2="$d22"
  [ -n "$d2" ] || return 0
  sodium_set 1 "$d1/pwrscale"
  sodium_set 1 "$d1/bus_split"
  sodium_set 1 "$d1/gmu_ab"
  sodium_set 1 "$d1/l3_vote"
  sodium_set 0 "$d1/acd"
  sodium_set 0 "$d1/bcl"
  sodium_set 0 "$d1/clx"
  sodium_set 0 "$d1/lm"
  sodium_set 0 "$d1/throttling"
  sodium_set 0 "$d1/force_bus_on"
  sodium_set 0 "$d1/force_clk_on"
  sodium_set 0 "$d1/force_no_nap"
  sodium_set 0 "$d1/force_rail_on"
  sodium_set 1 "$d1/lpac"
  sodium_set 0 "$d1/preemption"
  sodium_set 1 "$d1/ifpc"
  sodium_set 1 "$d1/hwcg"
  sodium_set 1 "$d1/gpu_llc_slice_enable"
  sodium_set 1 "$d1/gpuhtw_llc_slice_enable"
  chmod 0444 /sys/kernel/gpu/gpu_max_clock /sys/kernel/gpu/gpu_min_clock 2>/dev/null
  n=$(cat "$d1/num_pwrlevels" 2>/dev/null | tr -dc '0-9')
  if [ -n "$n" ] && [ "$n" -gt 1 ] 2>/dev/null; then
    minlevel=$((n - 1))
    sodium_set "$minlevel" "$d1/default_pwrlevel"
    sodium_set "$minlevel" "$d1/min_pwrlevel"
    sodium_set 0 "$d1/max_pwrlevel"
    sodium_set 0 "$d1/thermal_pwrlevel"
  fi
  sodium_set 100 "$d2/mod_percent"
  sodium_set 9999000000 "$d2/max_freq"
  sodium_set 0 "$d2/min_freq"
  sodium_set 9999 "$d2/max_freq_mhz"
  sodium_set 0 "$d2/min_freq_mhz"
  sodium_set 100000 "$d2/bus_max_freq_mhz"
  sodium_set 0 "$d2/bus_min_freq_mhz"
  if [ -r "$d1/freq_table_mhz" ]; then
    maxfreq=$(sodium_num_selector "${Kgsl3d0_Max_Freq:-Max}" "$d1/freq_table_mhz")
    minfreq=$(sodium_num_selector "${Kgsl3d0_Min_Freq:-Min}" "$d1/freq_table_mhz")
    [ -n "$maxfreq" ] && sodium_set "$maxfreq" "$d1/max_clock_mhz"
    [ -n "$minfreq" ] && sodium_set "$minfreq" "$d1/min_clock_mhz"
  fi
  return 0
}

sodium_qcom_ufs() {
  local cd type
  for cd in /sys/class/thermal/cooling_device*; do
    [ -r "$cd/type" ] || continue
    type=$(cat "$cd/type" 2>/dev/null)
    case "$type" in
      ufs) sodium_set 1 "$cd/cur_state" ;;
    esac
  done
  return 0
}

sodium_apply_qualcomm() {
  [ "$ENABLE_QUALCOMM_MISC" = "1" ] || return 0
  sodium_is_qcom || return 0
  sodium_qcom_qlm
  sodium_qcom_walt
  sodium_qcom_msm_performance
  sodium_qcom_kgsl3d0
  sodium_qcom_ufs
  return 0
}

