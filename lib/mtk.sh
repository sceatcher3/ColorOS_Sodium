#!/system/bin/sh
# MediaTek-specific runtime tweaks (IMS_VAROS/Y/Z + Scene ExtremeGT D1x00)

sodium_mtk_restart_powerhal() {
  local svc
  [ "$SODIUM_LOOP" = "0" ] || return 0
  [ "${MTK_RESTART_POWERHAL:-1}" = "1" ] || return 0
  for svc in power-hal-1-0 vendor.mtkpower-service.mediatek vendor.mtkpower_applist-default; do
    if stop "$svc" >/dev/null 2>&1; then
      start "$svc" >/dev/null 2>&1
    fi
  done
  return 0
}

sodium_mtk_fpsgo() {
  local kdir=/sys/kernel/fpsgo mdir="" m gbe="" g
  local gbe1=/sys/kernel/gbe gbe2=/sys/kernel/fpsgo/gbe
  for m in /sys/module/fbt_cpu/parameters /sys/module/mtk_fpsgo/parameters /sys/module/mtk_fpsgo_v3/parameters /sys/module/mtk_fpsgo_v8/parameters; do
    [ -e "$m" ] && mdir="$m"
  done
  [ -e "$gbe1" ] && gbe="$gbe1"
  [ -z "$gbe" ] && [ -e "$gbe2" ] && gbe="$gbe2"
  [ -e "$kdir" ] || [ -n "$mdir" ] || return 0

  if [ "$SODIUM_LOOP" = "0" ] && [ "${MTK_FPSGO_WIPE:-1}" = "1" ]; then
    [ -d "$kdir" ] && sodium_set_tree 0 "$kdir"
    [ -n "$mdir" ] && [ -d "$mdir" ] && sodium_set_tree 0 "$mdir"
  fi
  if [ -f "$kdir" ]; then sodium_set 0 "$kdir"; fi
  if [ -n "$mdir" ] && [ -f "$mdir" ]; then sodium_set 0 "$mdir"; fi
  [ -e "$kdir/common/force_onoff" ] && sodium_set 0 "$kdir/common/force_onoff"
  [ -e "$kdir/common/fpsgo_enable" ] && sodium_set 0 "$kdir/common/fpsgo_enable"
  [ -e "$kdir/fbt/jank_cpu_mask" ] && sodium_set 0xFFF "$kdir/fbt/jank_cpu_mask"
  if [ -n "$gbe" ]; then
    if [ -d "$gbe" ]; then
      [ "$SODIUM_LOOP" = "0" ] && sodium_set_tree 0 "$gbe"
    else
      sodium_set 0 "$gbe"
    fi
    [ -e "$gbe/gbe_enable1" ] && sodium_set 0 "$gbe/gbe_enable1"
    [ -e "$gbe/gbe_enable2" ] && sodium_set 0 "$gbe/gbe_enable2"
  fi
  [ -e /proc/tchbst/user/usrtch ] && sodium_set 'enable 0' /proc/tchbst/user/usrtch 1
  if [ "$SODIUM_LOOP" = "0" ]; then
    for svc in fpsgo gbe xgf touch_boost; do
      sodium_service_stop "$svc"
    done
  fi
  return 0
}

sodium_mtk_magt() {
  local d=/sys/module/mtk_perf_ioctl_magt/parameters
  if [ -d "$d" ]; then
    [ "$SODIUM_LOOP" = "0" ] && sodium_set_tree -1 "$d"
  elif [ -e "$d" ]; then
    sodium_set -1 "$d"
  fi
  [ "$SODIUM_LOOP" = "0" ] && sodium_service_stop magt
  return 0
}

sodium_mtk_core_ctl() {
  [ -e /sys/module/mtk_core_ctl/parameters/policy_enable ] && sodium_set 0 /sys/module/mtk_core_ctl/parameters/policy_enable
  sodium_apply_core_ctl
  return 0
}

sodium_mtk_gpu() {
  local kdir=/sys/kernel/ged/hal mdir=/sys/module/ged/parameters
  local f1 f2 f3 dcs smart input_nodes val i
  [ "${GPU:-1}" = "1" ] || return 0
  [ -e "$mdir/is_GED_KPI_enabled" ] && sodium_set "${GED_KPI_Enable:-1}" "$mdir/is_GED_KPI_enabled"

  f1="$kdir/eb_dvfs_policy"
  if [ -e "$f1" ] && [ "${FastDVFS_Modern_Disable:-0}" = "1" ]; then
    sodium_set 0 "$f1"
  fi
  f1="$kdir/fastdvfs_mode"
  f2=/proc/fastdvfs_proc
  if [ -e "$f1" ] || [ -e "$f2" ]; then
    if [ "${FastDVFS_Old_Disable:-0}" = "1" ]; then
      [ -e "$f1" ] && sodium_set 0 "$f1"
      [ -e "$f2" ] && sodium_set 0 "$f2"
    fi
  fi
  dcs="$kdir/dcs_mode"
  smart="$mdir/ged_smart_boost"
  if [ -e "$dcs" ] && [ "${DCS_Disable:-0}" = "1" ]; then sodium_set 0 "$dcs"; fi
  if [ -e "$smart" ] && [ "${SmartBoost_Disable:-0}" = "1" ]; then sodium_set 0 "$smart"; fi
  if [ "${InputBoost_Disable:-0}" = "1" ]; then
    [ -e "$kdir/gpu_boost_level" ] && sodium_set 0 "$kdir/gpu_boost_level"
    for input_nodes in boost_gpu_enable enable_gpu_boost ged_boost_enable; do
      [ -e "$mdir/$input_nodes" ] && sodium_set 0 "$mdir/$input_nodes"
    done
  fi

  [ -e "$kdir/custom_upbound_gpu_freq" ] && sodium_set "${Custom_Max_Freq:-0}" "$kdir/custom_upbound_gpu_freq"
  [ -e "$kdir/custom_boost_gpu_freq" ] && sodium_set "${Custom_Min_Freq:-99}" "$kdir/custom_boost_gpu_freq"

  f1="$mdir/g_fb_dvfs_threshold"
  f2="$kdir/force_loading_base"
  if [ -e "$f1" ]; then
    if [ "${Force_LB_Enable:-0}" = "1" ]; then sodium_set 1000 "$f1"; else sodium_set 80 "$f1"; fi
  elif [ -e "$f2" ]; then
    if [ "${Force_LB_Enable:-0}" = "1" ]; then sodium_set 1 "$f2"; else sodium_set 0 "$f2"; fi
  fi

  if [ -e "$mdir/g_gpu_timer_based_emu" ]; then
    if [ "${LB_Old_Enable:-0}" = "0" ]; then sodium_set 0 "$mdir/g_gpu_timer_based_emu"; else sodium_set 1 "$mdir/g_gpu_timer_based_emu"; fi
  fi

  val=$(( ${LB_New_Margin_StaticMargin:-15} | (${LB_New_Margin_DynEnable:-0} << 8) | (${LB_New_Margin_DynUsePipeTime:-0} << 9) | (${LB_New_Margin_DynPerfMode:-0} << 10) | (${LB_New_Margin_DynFixTargetFPS30:-0} << 11) | (${LB_New_Margin_DynMinMargin:-0} << 16) | (${LB_New_Margin_DynStepSize:-0} << 24) ))
  [ -e "$kdir/timer_base_dvfs_margin" ] && sodium_set "$val" "$kdir/timer_base_dvfs_margin"

  val=$(( (${LB_New_UltraStep_Bit8_15:-0} << 8) | ${LB_New_UltraStep_Bit0_7:-0} ))
  [ -e "$kdir/loading_base_dvfs_step" ] && sodium_set "$val" "$kdir/loading_base_dvfs_step"
  if [ "$val" = "0" ]; then
    case "$SODIUM_SOC" in
      mt6895|mt6983) [ -e "$kdir/loading_window_size" ] && sodium_set 0 "$kdir/loading_window_size" ;;
    esac
  fi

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
  [ "$SODIUM_LOOP" = "0" ] || return 0
  [ -e "$gpt" ] || return 0
  if [ "${GPT_Enable:-0}" = "1" ]; then
    sodium_set 'enable' "$gpt" 1
    sodium_set "gpt 1 ${GPT_Thrm1:-85000 7}" "$gpt" 1
    sodium_set "gpt 2 ${GPT_Thrm2:-90000 12}" "$gpt" 1
  else
    sodium_set 'disable' "$gpt" 1
  fi
  return 0
}

sodium_mtk_cpufreq_lite() {
  local policy avail min max cpus cpu node
  for policy in /sys/devices/system/cpu/cpufreq/policy*; do
    avail="$policy/scaling_available_frequencies"
    [ -r "$avail" ] || continue
    min=$(sodium_num_selector Min "$avail")
    max=$(sodium_num_selector Max "$avail")
    [ -n "$min" ] && [ -n "$max" ] || continue
    cpus=$(cat "$policy/related_cpus" 2>/dev/null)
    for cpu in $cpus; do
      for node in /proc/cpudvfs/cpufreq_debug /proc/cpuhvfs/cpufreq_debug; do
        [ -e "$node" ] && sodium_set "$cpu $min $max" "$node" 1
      done
    done
  done
  return 0
}

sodium_mtk_perfmgr() {
  [ -e /proc/perfmgr/tchbst/user/usrtch ] && sodium_set 'enable 0' /proc/perfmgr/tchbst/user/usrtch 1
  [ -d /proc/perfmgr ] && chmod 0444 /proc/perfmgr/global_reclaim 2>/dev/null
  return 0
}

sodium_mtk_powerhal_cpu_ctrl() {
  local d=/proc/powerhal_cpu_ctrl
  local policy avail min max n=0 c0min="" c0max="" c1min="" c1max="" c2min="" c2max=""
  local cpuid
  [ -d "$d" ] || return 0
  for policy in /sys/devices/system/cpu/cpufreq/policy*; do
    avail="$policy/scaling_available_frequencies"
    [ -r "$avail" ] || continue
    min=$(sodium_num_selector Min "$avail")
    max=$(sodium_num_selector Max "$avail")
    case "$n" in
      0) c0min="$min"; c0max="$max" ;;
      1) c1min="$min"; c1max="$max" ;;
      2) c2min="$min"; c2max="$max" ;;
    esac
    n=$((n + 1))
  done
  if [ -e "$d/enable_cpu_timing_hint" ]; then
    sodium_set 0 "$d/enable_cpu_timing_hint"
    cpuid=0; while [ "$cpuid" -le 7 ]; do sodium_set "$cpuid 0 0" "$d/perfserv_freq" 1; cpuid=$((cpuid + 1)); done
  elif [ -e "$d/adpf_enable" ] && [ -e "$d/sf_hint_low_power_enabled" ]; then
    sodium_set 0 "$d/adpf_enable"
    sodium_set 0 "$d/sf_hint_low_power_enabled"
    sodium_set "$c0min $c0max $c1min $c1max $c2min $c2max" "$d/perfserv_freq" 1
  elif [ -e "$d/adpf_enable" ]; then
    sodium_set 0 "$d/adpf_enable"
    cpuid=0; while [ "$cpuid" -le 7 ]; do sodium_set "$cpuid 0 0" "$d/perfserv_freq" 1; cpuid=$((cpuid + 1)); done
  else
    sodium_set "$c0min $c0max $c1min $c1max $c2min $c2max" "$d/perfserv_freq" 1
  fi
  return 0
}

sodium_mtk_game() {
  local edir=/sys/module/mtk_game/parameters cdir=/sys/kernel/game
  local list tgid line
  if [ -d "$edir" ]; then
    [ "$SODIUM_LOOP" = "0" ] && sodium_set_tree 0 "$edir"
  elif [ -e "$edir" ]; then
    sodium_set 0 "$edir"
  fi
  if [ -d "$cdir" ]; then
    [ "$SODIUM_LOOP" = "0" ] && sodium_set_tree 0 "$cdir"
  elif [ -e "$cdir" ]; then
    sodium_set 0 "$cdir"
  fi
  list="$cdir/loom_enable_by_process"
  if [ -r "$list" ]; then
    grep -E '^[0-9]+$' "$list" 2>/dev/null | while IFS= read -r tgid; do
      sodium_set "$tgid 0" "$list" 1
    done
  fi
  [ -e "$list" ] && sodium_set '0 0' "$list" 1
  [ -e "$cdir/loom_task_cfg" ] && sodium_set '0 0 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1 -1' "$cdir/loom_task_cfg" 1
  return 0
}

sodium_mtk_misc_limiters() {
  local d max_temp i
  sodium_mtk_cpufreq_lite
  sodium_mtk_perfmgr
  sodium_mtk_powerhal_cpu_ctrl
  sodium_mtk_game
  d=/sys/kernel/thermal
  max_temp=105000
  if [ -d "$d" ]; then
    [ -e "$d/max_ttj" ] && sodium_set "MAX_TTJ $max_temp $max_temp $max_temp" "$d/max_ttj" 1
    [ -e "$d/min_ttj" ] && sodium_set "MIN_TTJ $max_temp" "$d/min_ttj" 1
    [ -e "$d/ttj" ] && sodium_set "TTJ $max_temp $max_temp $max_temp" "$d/ttj" 1
    [ -e "$d/sports_mode" ] && sodium_set 0 "$d/sports_mode"
    [ -e "$d/cg_policy_mode" ] && sodium_set 0 "$d/cg_policy_mode"
  fi
  [ "$SODIUM_LOOP" = "0" ] && sodium_service_stop frs
  [ -e /sys/kernel/pelt_hint/common/gai_cpu_boost_enable ] && sodium_set 0 /sys/kernel/pelt_hint/common/gai_cpu_boost_enable
  [ -e /sys/kernel/pelt_hint/gai_cpu_boost_enable ] && sodium_set 0 /sys/kernel/pelt_hint/gai_cpu_boost_enable
  for i in /sys/devices/platform/cpu_power_throttling/boot_notify /sys/devices/platform/gpu_power_throttling/boot_notify /sys/devices/platform/cpu-power-throttling/boot_notify /sys/devices/platform/gpu-power-throttling/boot_notify; do
    [ -e "$i" ] && sodium_set 1 "$i"
  done
  [ -e /proc/mtk_batoc_throttling/battery_oc_protect_ut ] && sodium_set 'Utest 0' /proc/mtk_batoc_throttling/battery_oc_protect_ut 1
  [ -e /proc/mtk_batoc_throttling/battery_oc_protect_stop ] && sodium_set 'stop 1' /proc/mtk_batoc_throttling/battery_oc_protect_stop 1
  [ -e /sys/kernel/debug/bp_thl/bp_thl_ut ] && sodium_set 0 /sys/kernel/debug/bp_thl/bp_thl_ut
  for i in /sys/devices/platform/low_battery_throttling/low_battery_protect_ut /sys/devices/platform/low_battery_throttling/low_battery_protect_stop /sys/devices/platform/low-battery-throttling/low_battery_protect_ut /sys/devices/platform/low-battery-throttling/low_battery_protect_stop; do
    case "$i" in
      *low_battery_protect_ut) [ -e "$i" ] && sodium_set 'Utest 0' "$i" 1 ;;
      *low_battery_protect_stop) [ -e "$i" ] && sodium_set 'stop 1' "$i" 1 ;;
    esac
  done
  [ -e /sys/devices/platform/bp_thl/bp_thl_ut ] && sodium_set 'Utest 0' /sys/devices/platform/bp_thl/bp_thl_ut 1
  [ -e /sys/devices/platform/bp_thl/bp_thl_stop ] && sodium_set 'stop 1' /sys/devices/platform/bp_thl/bp_thl_stop 1
  [ -e /sys/class/cg_ppt/cg_ppt/mode ] && sodium_set 2 /sys/class/cg_ppt/cg_ppt/mode
  [ -e /sys/devices/system/cpu/sched_ctl/fake_cpuinfo_max_freq_cpu ] && sodium_set -1 /sys/devices/system/cpu/sched_ctl/fake_cpuinfo_max_freq_cpu
  [ -e /proc/cpu_loading/onoff ] && sodium_set 0 /proc/cpu_loading/onoff
  [ -e /proc/touch_boost/enable ] && sodium_set 0 /proc/touch_boost/enable
  [ -e /proc/touch_boost/tb_enable ] && sodium_set 0 /proc/touch_boost/tb_enable
  [ "$SODIUM_LOOP" = "0" ] && sodium_service_stop touch_boost
  [ -e /proc/mtk_lpm/cpuidle/enable ] && sodium_set 1 /proc/mtk_lpm/cpuidle/enable
  [ -e /proc/mtk_lpm/cpuidle/cpu_ret_en ] && sodium_set 1 /proc/mtk_lpm/cpuidle/cpu_ret_en
  [ -e /proc/mtk_lpm/cpuidle/cpu_pf_en ] && sodium_set 0 /proc/mtk_lpm/cpuidle/cpu_pf_en
  [ -e /sys/kernel/jank_detection/jank_detection ] && sodium_set 0x18 /sys/kernel/jank_detection/jank_detection
  [ -e /proc/hps/enabled ] && sodium_set 0 /proc/hps/enabled
  local sbe=""
  for i in /sys/module/mtk_sbe/parameters /sys/module/sbe/parameters; do
    [ -e "$i" ] && sbe="$i"
  done
  if [ -n "$sbe" ]; then
    if [ -d "$sbe" ]; then
      [ "$SODIUM_LOOP" = "0" ] && sodium_set_tree 0 "$sbe"
    else
      sodium_set 0 "$sbe"
    fi
    [ -e "$sbe/sbe_affinity_task" ] && sodium_set 255 "$sbe/sbe_affinity_task"
  fi
  for i in /sys/module/task_turbo/parameters /sys/module/vip_engine/parameters; do
    if [ -d "$i" ]; then
      [ "$SODIUM_LOOP" = "0" ] && sodium_set_tree 0 "$i"
    elif [ -e "$i" ]; then
      sodium_set 0 "$i"
    fi
  done
  [ -e /proc/mtk_scheduler/control_idle_util_enable ] && sodium_set 0 /proc/mtk_scheduler/control_idle_util_enable
  return 0
}

sodium_mtk_d1x00() {
  case "${ENABLE_LEGACY_D1X00:-auto}" in
    0|off|false) return 0 ;;
  esac
  case "$SODIUM_SOC" in
    mt6891|mt6893|mt6889) ;;
    *) return 0 ;;
  esac
  local c0=/sys/devices/system/cpu/cpu0/core_ctl
  local c1=/sys/devices/system/cpu/cpu4/core_ctl
  local c2=/sys/devices/system/cpu/cpu7/core_ctl
  local i row idx v
  sodium_set 4 "$c0/max_cpus"; sodium_set 4 "$c0/min_cpus"; sodium_set 0 "$c0/enable"
  sodium_set 3 "$c1/max_cpus"; sodium_set 3 "$c1/min_cpus"; sodium_set 0 "$c1/enable"
  sodium_set 1 "$c2/max_cpus"; sodium_set 1 "$c2/min_cpus"; sodium_set 0 "$c2/enable"
  sodium_set -1 /sys/kernel/fpsgo/fbt/thrm_limit_cpu
  sodium_set -1 /sys/kernel/fpsgo/fbt/thrm_sub_cpu
  chmod 000 /sys/devices/system/cpu/sched/set_sched_isolation 2>/dev/null
  if [ "$SODIUM_LOOP" = "0" ]; then
    for i in 0 1 2 3 4 5 6 7; do
      [ -e /sys/devices/system/cpu/sched/set_sched_deisolation ] && sodium_set "$i" /sys/devices/system/cpu/sched/set_sched_deisolation 1
    done
    for i in 3 4 5 6; do
      [ -e /proc/gpufreq/gpufreq_limit_table ] && sodium_set "$i 0 0" /proc/gpufreq/gpufreq_limit_table 1
    done
    for i in hard_userlimit_cpu_freq hard_userlimit_freq_limit_by_others; do
      if [ -e "/proc/ppm/policy/$i" ]; then
        sodium_set '0 -1' "/proc/ppm/policy/$i" 1
        sodium_set '1 -1' "/proc/ppm/policy/$i" 1
        chmod 0444 "/proc/ppm/policy/$i" 2>/dev/null
      fi
    done
    [ -e /proc/ppm/enabled ] && sodium_set 1 /proc/ppm/enabled 1
    if [ -r /proc/ppm/policy_status ]; then
      while IFS= read -r row; do
        case "$row" in
          *PPM_POLICY_HARD_USER_LIMIT*) v=1 ;;
          *) v=0 ;;
        esac
        idx=$(printf '%s' "$row" | sed -n 's/^\[\([0-9]*\)\].*/\1/p')
        [ -n "$idx" ] && sodium_set "$idx $v" /proc/ppm/policy_status 1
      done < /proc/ppm/policy_status
    fi
  fi
  [ -e /sys/kernel/fpsgo/fbt/thrm_temp_th ] && sodium_set 100 /sys/kernel/fpsgo/fbt/thrm_temp_th
  return 0
}

sodium_apply_mtk() {
  [ "$ENABLE_MTK_MISC" = "1" ] || return 0
  sodium_is_qcom && return 0
  sodium_mtk_restart_powerhal
  sodium_mtk_fpsgo
  sodium_mtk_magt
  sodium_mtk_core_ctl
  sodium_mtk_gpu
  sodium_mtk_gpt
  sodium_mtk_misc_limiters
  sodium_mtk_d1x00
  return 0
}

