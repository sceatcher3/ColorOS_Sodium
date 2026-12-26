#!/system/bin/sh
# Qualcomm runtime tweaks.
sodium_qcom_qlm() { [ "$SODIUM_LOOP" = 0 ] && [ "${STOP_QLM:-1}" = 1 ] && sodium_service_stop vendor.qlm-service; return 0; }
sodium_qcom_walt() {
  local dir=/proc/sys/walt p i f
  [ -d "$dir" ] || return 0
  p="$dir/input_boost"
  if [ -d "$p" ]; then
    if [ -z "$SODIUM_WALT_SCANNED" ]; then
      SODIUM_WALT_TREE=""; f="$SODIUM_STATE_DIR/tmp/walt.$$"
      [ -d "$SODIUM_STATE_DIR/tmp" ] || mkdir -p "$SODIUM_STATE_DIR/tmp" 2>/dev/null
      find "$p" -type f 2>/dev/null > "$f"
      while IFS= read -r i; do [ -n "$i" ] && SODIUM_WALT_TREE="${SODIUM_WALT_TREE}${i}
"; done < "$f"
      rm -f "$f"; SODIUM_WALT_SCANNED=1
    fi
    while IFS= read -r f; do [ -n "$f" ] && sodium_set 0 "$f"; done <<EOF
$SODIUM_WALT_TREE
EOF
  elif [ -e "$p" ]; then sodium_set 0 "$p"; fi
  local freq='0 0 0 0 0 0 0 0' lvl='2147483647 2147483647 2147483647 2147483647 2147483647'
  [ -e "$dir/input_boost/input_boost_freq" ] && sodium_set "$freq" "$dir/input_boost/input_boost_freq"
  [ -e "$dir/input_boost_freq" ] && sodium_set "$freq" "$dir/input_boost_freq"
  for i in "$dir"/cluster*; do [ -e "$i/smart_freq/ipc_freq_levels" ] && sodium_set "$lvl" "$i/smart_freq/ipc_freq_levels"; done
  return 0
}
sodium_qcom_msm_performance() {
  local d=""
  [ -d /sys/kernel/msm_performance/parameters ] && d=/sys/kernel/msm_performance/parameters
  [ -z "$d" ] && [ -d /sys/module/msm_performance/parameters ] && d=/sys/module/msm_performance/parameters
  [ -n "$d" ] || return 0
  sodium_set '0:0 1:0 2:0 3:0 4:0 5:0 6:0 7:0' "$d/cpu_min_freq"
  sodium_set '0:2147483647 1:2147483647 2:2147483647 3:2147483647 4:2147483647 5:2147483647 6:2147483647 7:2147483647' "$d/cpu_max_freq"
  sodium_set 0 "$d/core_ctl_register"; sodium_set 0 "$d/evnt_gplaf_pid"; return 0
}
sodium_qcom_kgsl3d0() {
  local d1=/sys/class/kgsl/kgsl-3d0 d21=/sys/class/kgsl/kgsl-3d0/devfreq d22=/sys/class/kgsl/kgsl-3d0/gmu/dcvs_tunables d2=""
  local n minlevel item path val
  [ -d "$d1" ] || return 0
  [ -d "$d21" ] && d2="$d21"; [ -z "$d2" ] && [ -d "$d22" ] && d2="$d22"; [ -n "$d2" ] || return 0
  for item in "pwrscale|1" "bus_split|1" "gmu_ab|1" "l3_vote|1" "acd|0" "bcl|0" "clx|0" "lm|0" \
      "throttling|0" "force_bus_on|0" "force_clk_on|0" "force_no_nap|0" "force_rail_on|0" \
      "lpac|1" "preemption|0" "ifpc|1" "hwcg|1" "gpu_llc_slice_enable|1" "gpuhtw_llc_slice_enable|1"; do
    path=${item%%|*}; val=${item#*|}; sodium_set "$val" "$d1/$path"
  done
  [ "$SODIUM_LOOP" = 0 ] && chmod 0444 /sys/kernel/gpu/gpu_max_clock /sys/kernel/gpu/gpu_min_clock 2>/dev/null
  n=""; IFS= read -r n 2>/dev/null < "$d1/num_pwrlevels"; n=${n%%[!0-9]*}
  if [ -n "$n" ] && [ "$n" -gt 1 ] 2>/dev/null; then
    minlevel=$((n - 1))
    sodium_set "$minlevel" "$d1/default_pwrlevel"; sodium_set "$minlevel" "$d1/min_pwrlevel"
    sodium_set 0 "$d1/max_pwrlevel"; sodium_set 0 "$d1/thermal_pwrlevel"
  fi
  for item in "mod_percent|100" "max_freq|9999000000" "min_freq|0" "max_freq_mhz|9999" \
      "min_freq_mhz|0" "bus_max_freq_mhz|100000" "bus_min_freq_mhz|0"; do
    path=${item%%|*}; val=${item#*|}; sodium_set "$val" "$d2/$path"
  done
  if [ -r "$d1/freq_table_mhz" ]; then
    if [ -z "$SODIUM_GPU_SCANNED" ]; then
      SODIUM_GPU_MAX=""; SODIUM_GPU_MIN=""
      sodium_num_selector "${Kgsl3d0_Max_Freq:-Max}" "$d1/freq_table_mhz" && SODIUM_GPU_MAX=$REPLY
      sodium_num_selector "${Kgsl3d0_Min_Freq:-Min}" "$d1/freq_table_mhz" && SODIUM_GPU_MIN=$REPLY
      SODIUM_GPU_SCANNED=1
    fi
    [ -n "$SODIUM_GPU_MAX" ] && sodium_set "$SODIUM_GPU_MAX" "$d1/max_clock_mhz"
    [ -n "$SODIUM_GPU_MIN" ] && sodium_set "$SODIUM_GPU_MIN" "$d1/min_clock_mhz"
  fi
  return 0
}
sodium_qcom_ufs() {
  local cd type
  for cd in /sys/class/thermal/cooling_device*; do type=""; IFS= read -r type 2>/dev/null < "$cd/type"; [ "$type" = ufs ] && sodium_set 1 "$cd/cur_state"; done
  return 0
}
sodium_apply_qualcomm() {
  [ "$ENABLE_QUALCOMM_MISC" = 1 ] || return 0; sodium_is_qcom || return 0
  sodium_qcom_qlm; sodium_qcom_walt; sodium_qcom_msm_performance; sodium_qcom_kgsl3d0; sodium_qcom_ufs; return 0
}
