#!/system/bin/sh
# ColorOS_Sodium : runtime entry (KernelSU late_start service)
MODDIR=${0%/*}
export MODDIR

. "$MODDIR/lib/common.sh"
. "$MODDIR/lib/config.sh"
. "$MODDIR/lib/patchers.sh"
. "$MODDIR/lib/thermal.sh"
. "$MODDIR/lib/scheduler.sh"
. "$MODDIR/lib/qualcomm.sh"
. "$MODDIR/lib/mtk.sh"
. "$MODDIR/lib/cosa.sh"
. "$MODDIR/lib/apply.sh"

[ -f "$MODDIR/disable" ] && exit 0
sodium_load_config
sodium_log "service start"

# 等待系统启动完成，然后立即应用一次；随后交给守护进程持续回写。
sodium_wait_boot
sodium_load_config

SODIUM_LOOP=0
SODIUM_CHANGED=0
SODIUM_FAILED=0
sodium_apply_all
sodium_log "service initial apply: changed=$SODIUM_CHANGED failed=$SODIUM_FAILED"

if [ "${ENABLE_DAEMON:-1}" = "1" ]; then
  pidfile=$(sodium_daemon_pidfile)
  if [ -f "$pidfile" ]; then
    old_pid=$(cat "$pidfile" 2>/dev/null | tr -dc '0-9')
    if [ -n "$old_pid" ] && kill -0 "$old_pid" 2>/dev/null; then
      kill "$old_pid" 2>/dev/null
      sleep 1
    fi
    rm -f "$pidfile"
  fi
  if command -v setsid >/dev/null 2>&1; then
    setsid sh "$MODDIR/lib/daemon.sh" >/dev/null 2>&1 &
  else
    nohup sh "$MODDIR/lib/daemon.sh" >/dev/null 2>&1 &
  fi
  sodium_log "daemon launch requested"
fi

exit 0
