#!/system/bin/sh
# ColorOS official scheduler suppression (from IMS_VAROS C/F/G/Z)

sodium_disable_node() {
  [ "$1" = "1" ] || return 0
  [ -n "$2" ] || return 0
  sodium_set 0 "$2"
}

sodium_apply_coloros_kernel_modules() {
  local mod modonoff file dir1 dir2
  sodium_disable_node "${SchedAssist_Disable:-0}" /proc/oplus_scheduler/sched_assist/sched_assist_enabled
  sodium_disable_node "${CpufreqBouncing_Disable:-0}" /sys/module/cpufreq_bouncing/parameters/enable
  sodium_disable_node "${CpufreqEffiency_Disable:-0}" /sys/module/cpufreq_effiency/parameters/affect_mode
  sodium_disable_node "${OplusMultipleRailGroup_Disable:-0}" /sys/devices/platform/soc/soc:oplus-omrg/oplus-omrg0/ruler_enable
  sodium_disable_node "${TaskCPUstats_Disable:-0}" /proc/task_info/task_cpustats/task_cpustats_enable
  sodium_disable_node "${TaskOverload_Disable:-0}" /proc/task_overload/skip_goplus_enabled
  sodium_disable_node "${TaskLoadInfo_Disable:-0}" /proc/task_info/task_load_info/monitor_status
  sodium_disable_node "${Geas_Disable:-0}" /proc/sys/geas/cpu/geas_cpu_enable
  sodium_disable_node "${FreqqosMonitor_Disable:-0}" /proc/oplus_freqreq_monitor/fqm_enable
  sodium_disable_node "${SmartFreq_Disable:-0}" /proc/sys/smart_freq/enable
  sodium_disable_node "${OSMLMonitor_Disable:-0}" /sys/module/osml_monitor/parameters/enable

  if [ "${TaskSchedInfo_Disable:-0}" = "1" ]; then
    sodium_set 0 /sys/module/oplus_bsp_task_sched/parameters/sched_info_ctrl
    sodium_set 0 /proc/task_info/task_sched_info/task_sched_info_enable
  fi

  if [ "${CloseLoop_Disable:-0}" = "1" ] && [ -e /proc/oplus_cl ]; then
    sodium_set 0 /proc/oplus_cl/cl_enable
    sodium_blank /proc/oplus_cl/cl_core_ctl
  fi

  if [ "${FreqQoSArbiter_Disable:-0}" = "1" ] && [ -e /sys/kernel/qos_arbiter/parameters ]; then
    sodium_set '0:0 1:0 2:0 3:0 4:0 5:0 6:0 7:0' /sys/kernel/qos_arbiter/parameters/cpu_min_freq
    sodium_set '0:9999999 1:9999999 2:9999999 3:9999999 4:9999999 5:9999999 6:9999999 7:9999999' /sys/kernel/qos_arbiter/parameters/cpu_max_freq
    sodium_set '0:9999999 1:9999999 2:9999999 3:9999999 4:9999999 5:9999999 6:9999999 7:9999999' /sys/kernel/qos_arbiter/parameters/thermal_max_freq
    sodium_set 1 /proc/qos_test/qos_test_remove_all
    sodium_set 0 /proc/qos_test/qos_test_begin
  fi

  if [ -e /proc/hmbird_sched ]; then
    sodium_set 0 /proc/hmbird_sched
  elif [ -d /proc/oplus_hmbird ]; then
    sodium_set -1 /proc/oplus_hmbird/manager_pid
    sodium_set -1 /proc/oplus_hmbird/gpa_pid
    sodium_set stop /proc/oplus_hmbird/manager_hb_feed
    [ "$SODIUM_LOOP" = "0" ] && sodium_service_stop oplusHmbirdBpfManager
  fi

  if [ -e /proc/oplus_slc ]; then
    sodium_set 0 /proc/oplus_slc/disable
    sodium_set 0 /proc/oplus_slc/disable_cdwb
    sodium_set '1,100' /proc/oplus_slc/force_ratio 1
    sodium_set '2,100' /proc/oplus_slc/force_ratio 1
    sodium_set 2 /proc/oplus_slc/priority
  fi
  return 0
}

sodium_apply_gameopt() {
  local d=/proc/game_opt
  [ -e "$d" ] || return 0
  sodium_set 0 "$d/game_pid"
  sodium_set 1 "$d/disable_cpufreq_limit"
  sodium_set 0 "$d/early_detect/ed_enable"
  sodium_set 0 /proc/oplus_cpu_game/early_detect/ed_enable
  sodium_set 0 "$d/frame_load_track/flt_enable"
  sodium_set 0 "$d/task_boost/ct_enable"
  sodium_set 0 "$d/task_boost/htb_enable"
  sodium_set 0 "$d/multi_task/multi_task_util_enable"
  sodium_set 0 "$d/fake_cpu7_cpuinfo_max_freq"
  sodium_set '0 120 10' "$d/yield_opt"
  sodium_set 0 "$d/yield_pid"
  sodium_set '0 0' "$d/lock_stealing"
  sodium_set 0 "$d/rt_info"
  sodium_set 0 "$d/ui_assist_thread"
  sodium_set 0 "$d/multi_task/multi_task_pid"
  sodium_set 0 "$d/debug_enable"
  sodium_set 0 "$d/skip_gameself_setaffinity"
  sodium_set 0 "$d/lpm_disable"
  sodium_set '0 0 0' "$d/tt_user"
  sodium_set '0:0 1:0 2:0 3:0 4:0 5:0 6:0 7:0' "$d/chtb_cpu_min_freq"
  sodium_set '0:2147483647 1:2147483647 2:2147483647 3:2147483647 4:2147483647 5:2147483647 6:2147483647 7:2147483647' "$d/chtb_cpu_max_freq"
  return 0
}

sodium_apply_core_ctl() {
  local i
  for i in /sys/devices/system/cpu/cpu*; do
    [ -f "$i/core_ctl/enable" ] || continue
    if [ -f "$i/core_ctl/min_cpus" ]; then
      sodium_set 99 "$i/core_ctl/min_cpus"
      sodium_set 99 "$i/core_ctl/max_cpus"
    fi
    sodium_set 0 "$i/core_ctl/enable"
  done
  return 0
}

sodium_apply_kernel_tweaks() {
  [ "$ENABLE_KERNEL_TWEAKS" = "1" ] || return 0
  sodium_apply_core_ctl
  return 0
}

sodium_apply_scheduler_block() {
  [ "$ENABLE_SCHEDULER_BLOCK" = "1" ] || return 0
  sodium_apply_coloros_kernel_modules
  sodium_apply_gameopt
  if [ "$SODIUM_LOOP" = "0" ]; then
    if command -v cmd >/dev/null 2>&1; then
      cmd game ext game_adp disable_adp >/dev/null 2>&1
    fi
  fi
  return 0
}

sodium_clean_orms_dirs() {
  [ "$ENABLE_SCHEDULER_BLOCK" = "1" ] || return 0
  [ -e /data/system/orms ] && rm -rf /data/system/orms 2>/dev/null
  [ -e /data/vendor/uah ] && rm -rf /data/vendor/uah 2>/dev/null
  return 0
}

