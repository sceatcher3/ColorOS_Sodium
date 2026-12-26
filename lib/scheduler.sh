#!/system/bin/sh
# ColorOS official scheduler suppression.
sodium_apply_coloros_kernel_modules() {
  local spec name path item
  for spec in \
    SchedAssist_Disable:/proc/oplus_scheduler/sched_assist/sched_assist_enabled CpufreqBouncing_Disable:/sys/module/cpufreq_bouncing/parameters/enable \
    CpufreqEffiency_Disable:/sys/module/cpufreq_effiency/parameters/affect_mode OplusMultipleRailGroup_Disable:/sys/devices/platform/soc/soc:oplus-omrg/oplus-omrg0/ruler_enable \
    TaskCPUstats_Disable:/proc/task_info/task_cpustats/task_cpustats_enable TaskOverload_Disable:/proc/task_overload/skip_goplus_enabled \
    TaskLoadInfo_Disable:/proc/task_info/task_load_info/monitor_status Geas_Disable:/proc/sys/geas/cpu/geas_cpu_enable \
    FreqqosMonitor_Disable:/proc/oplus_freqreq_monitor/fqm_enable SmartFreq_Disable:/proc/sys/smart_freq/enable \
    OSMLMonitor_Disable:/sys/module/osml_monitor/parameters/enable
  do name=${spec%%:*}; path=${spec#*:}; eval "[ \"\${$name:-0}\" = 1 ]" && sodium_set 0 "$path"; done
  if [ "${TaskSchedInfo_Disable:-0}" = 1 ]; then
    sodium_set 0 /sys/module/oplus_bsp_task_sched/parameters/sched_info_ctrl
    sodium_set 0 /proc/task_info/task_sched_info/task_sched_info_enable
  fi
  if [ "${CloseLoop_Disable:-0}" = 1 ] && [ -e /proc/oplus_cl ]; then
    sodium_set 0 /proc/oplus_cl/cl_enable; sodium_blank /proc/oplus_cl/cl_core_ctl
  fi
  if [ "${FreqQoSArbiter_Disable:-0}" = 1 ] && [ -e /sys/kernel/qos_arbiter/parameters ]; then
    sodium_set '0:0 1:0 2:0 3:0 4:0 5:0 6:0 7:0' /sys/kernel/qos_arbiter/parameters/cpu_min_freq
    sodium_set '0:9999999 1:9999999 2:9999999 3:9999999 4:9999999 5:9999999 6:9999999 7:9999999' /sys/kernel/qos_arbiter/parameters/cpu_max_freq
    sodium_set '0:9999999 1:9999999 2:9999999 3:9999999 4:9999999 5:9999999 6:9999999 7:9999999' /sys/kernel/qos_arbiter/parameters/thermal_max_freq
    sodium_set 1 /proc/qos_test/qos_test_remove_all; sodium_set 0 /proc/qos_test/qos_test_begin
  fi
  if [ -e /proc/hmbird_sched ]; then sodium_set 0 /proc/hmbird_sched
  elif [ -d /proc/oplus_hmbird ]; then
    sodium_set -1 /proc/oplus_hmbird/manager_pid; sodium_set -1 /proc/oplus_hmbird/gpa_pid
    sodium_set stop /proc/oplus_hmbird/manager_hb_feed
    [ "$SODIUM_LOOP" = 0 ] && sodium_service_stop oplusHmbirdBpfManager
  fi
  if [ -e /proc/oplus_slc ]; then
    sodium_set 0 /proc/oplus_slc/disable; sodium_set 0 /proc/oplus_slc/disable_cdwb
    sodium_set '1,100' /proc/oplus_slc/force_ratio 1; sodium_set '2,100' /proc/oplus_slc/force_ratio 1
    sodium_set 2 /proc/oplus_slc/priority
  fi
  return 0
}
sodium_apply_gameopt() {
  local item path val
  [ -e /proc/game_opt ] || return 0
  for item in \
    "/proc/game_opt/game_pid|0" "/proc/game_opt/disable_cpufreq_limit|1" "/proc/game_opt/early_detect/ed_enable|0" \
    "/proc/oplus_cpu_game/early_detect/ed_enable|0" "/proc/game_opt/frame_load_track/flt_enable|0" "/proc/game_opt/task_boost/ct_enable|0" \
    "/proc/game_opt/task_boost/htb_enable|0" "/proc/game_opt/multi_task/multi_task_util_enable|0" "/proc/game_opt/fake_cpu7_cpuinfo_max_freq|0" \
    "/proc/game_opt/yield_opt|0 120 10" "/proc/game_opt/yield_pid|0" "/proc/game_opt/lock_stealing|0 0" "/proc/game_opt/rt_info|0" \
    "/proc/game_opt/ui_assist_thread|0" "/proc/game_opt/multi_task/multi_task_pid|0" "/proc/game_opt/debug_enable|0" \
    "/proc/game_opt/skip_gameself_setaffinity|0" "/proc/game_opt/lpm_disable|0" "/proc/game_opt/tt_user|0 0 0" \
    "/proc/game_opt/chtb_cpu_min_freq|0:0 1:0 2:0 3:0 4:0 5:0 6:0 7:0" \
    "/proc/game_opt/chtb_cpu_max_freq|0:2147483647 1:2147483647 2:2147483647 3:2147483647 4:2147483647 5:2147483647 6:2147483647 7:2147483647"
  do path=${item%%|*}; val=${item#*|}; sodium_set "$val" "$path"; done
  return 0
}
sodium_apply_core_ctl() {
  local i
  for i in /sys/devices/system/cpu/cpu*; do
    [ -f "$i/core_ctl/enable" ] || continue
    if [ -f "$i/core_ctl/min_cpus" ]; then sodium_set 99 "$i/core_ctl/min_cpus"; sodium_set 99 "$i/core_ctl/max_cpus"; fi
    sodium_set 0 "$i/core_ctl/enable"
  done; return 0
}
sodium_apply_kernel_tweaks() { [ "$ENABLE_KERNEL_TWEAKS" = 1 ] && sodium_apply_core_ctl; return 0; }
sodium_apply_scheduler_block() {
  [ "$ENABLE_SCHEDULER_BLOCK" = 1 ] || return 0
  sodium_apply_coloros_kernel_modules; sodium_apply_gameopt
  [ "$SODIUM_LOOP" = 0 ] && command -v cmd >/dev/null 2>&1 && cmd game ext game_adp disable_adp >/dev/null 2>&1
  return 0
}
sodium_clean_orms_dirs() {
  [ "$ENABLE_SCHEDULER_BLOCK" = 1 ] || return 0
  [ -e /data/system/orms ] && rm -rf /data/system/orms 2>/dev/null
  [ -e /data/vendor/uah ] && rm -rf /data/vendor/uah 2>/dev/null; return 0
}
