#!/system/bin/sh
# MediaTek runtime tweaks.
sodium_mtk_restart_powerhal() {
  local svc
  [ "$SODIUM_LOOP" = 0 ] && [ "${MTK_RESTART_POWERHAL:-1}" = 1 ] || return 0
  for svc in power-hal-1-0 vendor.mtkpower-service.mediatek vendor.mtkpower_applist-default; do
    stop "$svc" >/dev/null 2>&1 && start "$svc" >/dev/null 2>&1
  done
  return 0
}

sodium_mtk_fpsgo() {
  local kdir=/sys/kernel/fpsgo mdir="" m gbe="" f
  for m in /sys/module/fbt_cpu/parameters /sys/module/mtk_fpsgo/parameters /sys/module/mtk_fpsgo_v3/parameters /sys/module/mtk_fpsgo_v8/parameters; do [ -e "$m" ] && mdir="$m"; done
  for gbe in /sys/kernel/gbe /sys/kernel/fpsgo/gbe; do [ -e "$gbe" ] && break; gbe=""; done
  [ -e "$kdir" ] || [ -n "$mdir" ] || return 0
  if [ "$SODIUM_LOOP" = 0 ] && [ "${MTK_FPSGO_WIPE:-1}" = 1 ]; then
    [ -d "$kdir" ] && sodium_set_tree 0 "$kdir"; [ -n "$mdir" ] && [ -d "$mdir" ] && sodium_set_tree 0 "$mdir"
  fi
  [ -f "$kdir" ] && sodium_set 0 "$kdir"; [ -n "$mdir" ] && [ -f "$mdir" ] && sodium_set 0 "$mdir"
  [ -e "$kdir/common/force_onoff" ] && sodium_set 0 "$kdir/common/force_onoff"
  [ -e "$kdir/common/fpsgo_enable" ] && sodium_set 0 "$kdir/common/fpsgo_enable"
  [ -e "$kdir/fbt/jank_cpu_mask" ] && sodium_set 0xFFF "$kdir/fbt/jank_cpu_mask"; [ -e "$kdir/fbt/enable_ceiling" ] && sodium_set 0 "$kdir/fbt/enable_ceiling"
  if [ -n "$gbe" ]; then
    if [ -d "$gbe" ]; then [ "$SODIUM_LOOP" = 0 ] && sodium_set_tree 0 "$gbe"; else sodium_set 0 "$gbe"; fi
    [ -e "$gbe/gbe_enable1" ] && sodium_set 0 "$gbe/gbe_enable1"; [ -e "$gbe/gbe_enable2" ] && sodium_set 0 "$gbe/gbe_enable2"
  fi
  [ -e /proc/tchbst/user/usrtch ] && sodium_set 'enable 0' /proc/tchbst/user/usrtch 1
  [ "$SODIUM_LOOP" = 0 ] && for f in fpsgo gbe xgf touch_boost; do sodium_service_stop "$f"; done
  return 0
}

sodium_mtk_magt() {
  local d=/sys/module/mtk_perf_ioctl_magt/parameters
  if [ -d "$d" ]; then [ "$SODIUM_LOOP" = 0 ] && sodium_set_tree -1 "$d"
  elif [ -e "$d" ]; then sodium_set -1 "$d"; fi
  [ "$SODIUM_LOOP" = 0 ] && sodium_service_stop magt
  return 0
}

sodium_mtk_core_ctl() {
  [ -e /sys/module/mtk_core_ctl/parameters/policy_enable ] && sodium_set 0 /sys/module/mtk_core_ctl/parameters/policy_enable
  sodium_apply_core_ctl; return 0
}

sodium_mtk_gpu() {
  local kdir=/sys/kernel/ged/hal mdir=/sys/module/ged/parameters f1 f2 val i on="${Force_LB_Enable:-0}"
  [ -e "$mdir" ] || mdir=/sys/module/sspm_v3/holders/ged/parameters
  [ "${GPU:-1}" = 1 ] || return 0
  [ -e "$mdir/is_GED_KPI_enabled" ] && sodium_set "${GED_KPI_Enable:-1}" "$mdir/is_GED_KPI_enabled"
  [ "${FastDVFS_Modern_Disable:-0}" = 1 ] && [ -e "$kdir/eb_dvfs_policy" ] && sodium_set 0 "$kdir/eb_dvfs_policy"
  if [ "${FastDVFS_Old_Disable:-0}" = 1 ]; then
    [ -e "$kdir/fastdvfs_mode" ] && sodium_set 0 "$kdir/fastdvfs_mode"
    [ -e /proc/fastdvfs_proc ] && sodium_set 0 /proc/fastdvfs_proc
  fi
  [ "${DCS_Disable:-0}" = 1 ] && [ -e "$kdir/dcs_mode" ] && sodium_set 0 "$kdir/dcs_mode"
  [ "${SmartBoost_Disable:-0}" = 1 ] && [ -e "$mdir/ged_smart_boost" ] && sodium_set 0 "$mdir/ged_smart_boost"
  if [ "${InputBoost_Disable:-0}" = 1 ]; then
    [ -e "$kdir/gpu_boost_level" ] && sodium_set 0 "$kdir/gpu_boost_level"
    for i in boost_gpu_enable enable_gpu_boost ged_boost_enable; do [ -e "$mdir/$i" ] && sodium_set 0 "$mdir/$i"; done
  fi
  [ -e "$kdir/custom_upbound_gpu_freq" ] && sodium_set "${Custom_Max_Freq:-0}" "$kdir/custom_upbound_gpu_freq"
  [ -e "$kdir/custom_boost_gpu_freq" ] && sodium_set "${Custom_Min_Freq:-99}" "$kdir/custom_boost_gpu_freq"
  f1="$mdir/g_fb_dvfs_threshold"; f2="$kdir/force_loading_base"
  if [ -e "$f1" ]; then if [ "$on" = 1 ]; then sodium_set 1000 "$f1"; else sodium_set 80 "$f1"; fi
  elif [ -e "$f2" ]; then if [ "$on" = 1 ]; then sodium_set 1 "$f2"; else sodium_set 0 "$f2"; fi; fi
  if [ -e "$mdir/g_gpu_timer_based_emu" ]; then
    if [ "${LB_Old_Enable:-0}" = 0 ]; then sodium_set 0 "$mdir/g_gpu_timer_based_emu"; else sodium_set 1 "$mdir/g_gpu_timer_based_emu"; fi
  fi
  val=$(( ${LB_New_Margin_StaticMargin:-15} | (${LB_New_Margin_DynEnable:-0} << 8) | (${LB_New_Margin_DynUsePipeTime:-0} << 9) | (${LB_New_Margin_DynPerfMode:-0} << 10) | (${LB_New_Margin_DynFixTargetFPS30:-0} << 11) | (${LB_New_Margin_DynMinMargin:-0} << 16) | (${LB_New_Margin_DynStepSize:-0} << 24) ))
  [ -e "$kdir/timer_base_dvfs_margin" ] && sodium_set "$val" "$kdir/timer_base_dvfs_margin"
  val=$(( (${LB_New_UltraStep_Bit8_15:-0} << 8) | ${LB_New_UltraStep_Bit0_7:-0} ))
  [ -e "$kdir/loading_base_dvfs_step" ] && sodium_set "$val" "$kdir/loading_base_dvfs_step"
  if [ "$val" = 0 ]; then case "${SODIUM_SOC:-}" in mt6895|mt6983) [ -e "$kdir/loading_window_size" ] && sodium_set 0 "$kdir/loading_window_size" ;; esac; fi
  val=${FB_Margin:-315}
  if { [ "$val" -ge 401 ] && [ "$val" -le 499 ]; } || { [ "$val" -ge 501 ] && [ "$val" -le 599 ]; }; then
    val=$(( ${FB_Margin:-315} | (${FB_Margin_MinStep:-0} << 10) | (${FB_Margin_MinMargin:-0} << 16) ))
  fi
  [ -e "$kdir/dvfs_margin_value" ] && sodium_set "$val" "$kdir/dvfs_margin_value"
  [ -e "$kdir/default_fps_margin_support" ] && sodium_set 1 "$kdir/default_fps_margin_support"
  [ -e "$kdir/dvfs_loading_mode" ] && sodium_set "${LoadingMode:-0}" "$kdir/dvfs_loading_mode"
  [ -e "$kdir/dvfs_workload_mode" ] && sodium_set "${WorkloadMode:-0}" "$kdir/dvfs_workload_mode"
  return 0
}

sodium_mtk_gpt() {
  local gpt=/sys/kernel/thermal/gpt
  [ "$SODIUM_LOOP" = 0 ] && [ -e "$gpt" ] || return 0
  if [ "${GPT_Enable:-0}" = 1 ]; then
    sodium_set 'enable' "$gpt" 1
    sodium_set "gpt 1 ${GPT_Thrm1:-85000 7}" "$gpt" 1; sodium_set "gpt 2 ${GPT_Thrm2:-90000 12}" "$gpt" 1
  else sodium_set 'disable' "$gpt" 1; fi
  return 0
}

sodium_mtk_refresh_cpufreq() {
  local policy avail min max cpus n=0
  SODIUM_POLICY_CACHE=""; SODIUM_C0MIN=""; SODIUM_C0MAX=""; SODIUM_C1MIN=""; SODIUM_C1MAX=""; SODIUM_C2MIN=""; SODIUM_C2MAX=""
  for policy in /sys/devices/system/cpu/cpufreq/policy*; do
    avail="$policy/scaling_available_frequencies"; [ -r "$avail" ] || continue
    sodium_num_selector Min "$avail" || continue; min=$REPLY
    sodium_num_selector Max "$avail" || continue; max=$REPLY
    cpus=""; IFS= read -r cpus 2>/dev/null < "$policy/related_cpus"
    SODIUM_POLICY_CACHE="${SODIUM_POLICY_CACHE}${policy}|${min}|${max}|${cpus}
"
    case "$n" in 0) SODIUM_C0MIN=$min; SODIUM_C0MAX=$max ;; 1) SODIUM_C1MIN=$min; SODIUM_C1MAX=$max ;; 2) SODIUM_C2MIN=$min; SODIUM_C2MAX=$max ;; esac
    n=$((n + 1))
  done
  SODIUM_CPUFREQ_SCANNED=1; return 0
}

sodium_mtk_cpufreq_lite() {
  local policy min max cpus cpu node
  while IFS='|' read -r policy min max cpus; do
    [ -n "$policy" ] || continue
    for cpu in $cpus; do for node in /proc/cpudvfs/cpufreq_debug /proc/cpuhvfs/cpufreq_debug; do
      [ -e "$node" ] && sodium_set "$cpu $min $max" "$node" 1; done; done
  done <<EOF
$SODIUM_POLICY_CACHE
EOF
  return 0
}

sodium_mtk_perfmgr() {
  [ -e /proc/perfmgr/tchbst/user/usrtch ] && sodium_set 'enable 0' /proc/perfmgr/tchbst/user/usrtch 1
  [ "$SODIUM_LOOP" = 0 ] && [ -d /proc/perfmgr ] && chmod 0444 /proc/perfmgr/global_reclaim 2>/dev/null
  return 0
}

sodium_mtk_powerhal_cpu_ctrl() {
  local d=/proc/powerhal_cpu_ctrl cpuid spec
  [ -d "$d" ] || return 0
  spec="$SODIUM_C0MIN $SODIUM_C0MAX $SODIUM_C1MIN $SODIUM_C1MAX $SODIUM_C2MIN $SODIUM_C2MAX"
  if [ -e "$d/enable_cpu_timing_hint" ]; then
    sodium_set 0 "$d/enable_cpu_timing_hint"
    cpuid=0; while [ "$cpuid" -le 7 ]; do sodium_set "$cpuid 0 0" "$d/perfserv_freq" 1; cpuid=$((cpuid + 1)); done
  elif [ -e "$d/adpf_enable" ] && [ -e "$d/sf_hint_low_power_enabled" ]; then
    sodium_set 0 "$d/adpf_enable"; sodium_set 0 "$d/sf_hint_low_power_enabled"; sodium_set "$spec" "$d/perfserv_freq" 1
  elif [ -e "$d/adpf_enable" ]; then
    sodium_set 0 "$d/adpf_enable"
    cpuid=0; while [ "$cpuid" -le 7 ]; do sodium_set "$cpuid 0 0" "$d/perfserv_freq" 1; cpuid=$((cpuid + 1)); done
  else sodium_set "$spec" "$d/perfserv_freq" 1; fi
  return 0
}

sodium_mtk_game() {
  local edir=/sys/module/mtk_game/parameters cdir=/sys/kernel/game list rows="" line tgid
  if [ -d "$edir" ]; then [ "$SODIUM_LOOP" = 0 ] && sodium_set_tree 0 "$edir"
  elif [ -e "$edir" ]; then sodium_set 0 "$edir"; fi
  if [ -d "$cdir" ]; then [ "$SODIUM_LOOP" = 0 ] && sodium_set_tree 0 "$cdir"
  elif [ -e "$cdir" ]; then sodium_set 0 "$cdir"; fi
  list="$cdir/loom_enable_by_process"
  if [ -r "$list" ]; then
    while IFS= read -r line || [ -n "$line" ]; do rows="${rows}${line}
"; done 2>/dev/null < "$list"
    while IFS= read -r tgid; do case "$tgid" in ''|*[!0-9]*) continue ;; esac; sodium_set "$tgid 0" "$list" 1; done <<EOF
$rows
EOF
  fi
  [ -e "$list" ] && sodium_set '0 0' "$list" 1
  [ -e "$cdir/loom_task_cfg" ] && sodium_set '0 0 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1' "$cdir/loom_task_cfg" 1
  return 0
}

sodium_mtk_misc_limiters() {
  local d=/sys/kernel/thermal i item path rest val force sbe=""
  sodium_mtk_cpufreq_lite; sodium_mtk_perfmgr; sodium_mtk_powerhal_cpu_ctrl; sodium_mtk_game
  if [ -d "$d" ]; then
    [ -e "$d/max_ttj" ] && sodium_set "MAX_TTJ 105000 105000 105000" "$d/max_ttj" 1
    [ -e "$d/min_ttj" ] && sodium_set "MIN_TTJ 105000" "$d/min_ttj" 1
    [ -e "$d/ttj" ] && sodium_set "TTJ 105000 105000 105000" "$d/ttj" 1
    [ -e "$d/sports_mode" ] && sodium_set 0 "$d/sports_mode"; [ -e "$d/cg_policy_mode" ] && sodium_set 0 "$d/cg_policy_mode"
  fi
  [ "$SODIUM_LOOP" = 0 ] && sodium_service_stop frs
  for item in \
    "/sys/kernel/pelt_hint/common/gai_cpu_boost_enable|0|" "/sys/kernel/pelt_hint/gai_cpu_boost_enable|0|" \
    "/sys/devices/platform/cpu_power_throttling/boot_notify|1|" "/sys/devices/platform/gpu_power_throttling/boot_notify|1|" \
    "/sys/devices/platform/cpu-power-throttling/boot_notify|1|" "/sys/devices/platform/gpu-power-throttling/boot_notify|1|" \
    "/proc/mtk_batoc_throttling/battery_oc_protect_ut|Utest 0|1" "/proc/mtk_batoc_throttling/battery_oc_protect_stop|stop 1|1" \
    "/sys/kernel/debug/bp_thl/bp_thl_ut|0|" "/sys/devices/platform/low_battery_throttling/low_battery_protect_ut|Utest 0|1" \
    "/sys/devices/platform/low_battery_throttling/low_battery_protect_stop|stop 1|1" "/sys/devices/platform/low-battery-throttling/low_battery_protect_ut|Utest 0|1" \
    "/sys/devices/platform/low-battery-throttling/low_battery_protect_stop|stop 1|1" "/sys/devices/platform/bp_thl/bp_thl_ut|Utest 0|1" \
    "/sys/devices/platform/bp_thl/bp_thl_stop|stop 1|1" "/sys/class/cg_ppt/cg_ppt/mode|2|" "/sys/devices/system/cpu/sched_ctl/fake_cpuinfo_max_freq_cpu|-1|" \
    "/proc/cpu_loading/onoff|0|" "/proc/touch_boost/enable|0|" "/proc/touch_boost/tb_enable|0|" \
    "/proc/mtk_lpm/cpuidle/enable|1|" "/proc/mtk_lpm/cpuidle/cpu_ret_en|1|" "/proc/mtk_lpm/cpuidle/cpu_pf_en|0|" \
    "/sys/kernel/jank_detection/jank_detection|0x18|" "/proc/hps/enabled|0|" "/proc/mtk_scheduler/control_idle_util_enable|0|"
  do path=${item%%|*}; rest=${item#*|}; val=${rest%%|*}; force=${rest#*|}
    if [ -n "$force" ]; then sodium_set "$val" "$path" 1; else sodium_set "$val" "$path"; fi; done
  [ "$SODIUM_LOOP" = 0 ] && sodium_service_stop touch_boost
  for i in /sys/module/mtk_sbe/parameters /sys/module/sbe/parameters; do [ -e "$i" ] && sbe="$i"; done
  if [ -n "$sbe" ]; then
    if [ -d "$sbe" ]; then [ "$SODIUM_LOOP" = 0 ] && sodium_set_tree 0 "$sbe"; else sodium_set 0 "$sbe"; fi
    [ -e "$sbe/sbe_affinity_task" ] && sodium_set 255 "$sbe/sbe_affinity_task"
  fi
  for i in /sys/module/task_turbo/parameters /sys/module/vip_engine/parameters; do
    if [ -d "$i" ]; then [ "$SODIUM_LOOP" = 0 ] && sodium_set_tree 0 "$i"
    elif [ -e "$i" ]; then sodium_set 0 "$i"; fi
  done
  return 0
}

sodium_mtk_d1x00() {
  case "${ENABLE_LEGACY_D1X00:-auto}" in 0|off|false) return 0 ;; esac
  case "${SODIUM_SOC:-}" in mt6891|mt6893|mt6889) ;; *) return 0 ;; esac
  local c0=/sys/devices/system/cpu/cpu0/core_ctl c1=/sys/devices/system/cpu/cpu4/core_ctl c2=/sys/devices/system/cpu/cpu7/core_ctl
  local i row idx v
  sodium_set 4 "$c0/max_cpus"; sodium_set 4 "$c0/min_cpus"; sodium_set 0 "$c0/enable"
  sodium_set 3 "$c1/max_cpus"; sodium_set 3 "$c1/min_cpus"; sodium_set 0 "$c1/enable"
  sodium_set 1 "$c2/max_cpus"; sodium_set 1 "$c2/min_cpus"; sodium_set 0 "$c2/enable"
  sodium_set -1 /sys/kernel/fpsgo/fbt/thrm_limit_cpu; sodium_set -1 /sys/kernel/fpsgo/fbt/thrm_sub_cpu
  if [ "$SODIUM_LOOP" = 0 ]; then
    chmod 000 /sys/devices/system/cpu/sched/set_sched_isolation 2>/dev/null
    for i in 0 1 2 3 4 5 6 7; do [ -e /sys/devices/system/cpu/sched/set_sched_deisolation ] && sodium_set "$i" /sys/devices/system/cpu/sched/set_sched_deisolation 1; done
    for i in 3 4 5 6; do [ -e /proc/gpufreq/gpufreq_limit_table ] && sodium_set "$i 0 0" /proc/gpufreq/gpufreq_limit_table 1; done
    for i in hard_userlimit_cpu_freq hard_userlimit_freq_limit_by_others; do
      if [ -e "/proc/ppm/policy/$i" ]; then
        sodium_set '0 -1' "/proc/ppm/policy/$i" 1; sodium_set '1 -1' "/proc/ppm/policy/$i" 1
        chmod 0444 "/proc/ppm/policy/$i" 2>/dev/null
      fi
    done
    [ -e /proc/ppm/enabled ] && sodium_set 1 /proc/ppm/enabled 1
    if [ -r /proc/ppm/policy_status ]; then
      while IFS= read -r row || [ -n "$row" ]; do
        case "$row" in *PPM_POLICY_HARD_USER_LIMIT*) v=1 ;; *) v=0 ;; esac
        idx=""; case "$row" in \[*\]) idx=${row#\[}; idx=${idx%%\]*} ;; esac
        case "$idx" in ''|*[!0-9]*) ;; *) sodium_set "$idx $v" /proc/ppm/policy_status 1 ;; esac
      done 2>/dev/null < /proc/ppm/policy_status
    fi
  fi
  [ -e /sys/kernel/fpsgo/fbt/thrm_temp_th ] && sodium_set 100 /sys/kernel/fpsgo/fbt/thrm_temp_th
  return 0
}

sodium_apply_mtk() {
  [ "$ENABLE_MTK_MISC" = 1 ] || return 0; sodium_is_qcom && return 0; sodium_init_platform
  if [ "$SODIUM_LOOP" = 0 ] || [ -z "$SODIUM_CPUFREQ_SCANNED" ]; then sodium_mtk_refresh_cpufreq; fi
  sodium_mtk_restart_powerhal; sodium_mtk_fpsgo; sodium_mtk_magt; sodium_mtk_core_ctl
  sodium_mtk_gpu; sodium_mtk_gpt; sodium_mtk_misc_limiters; sodium_mtk_d1x00
  return 0
}
