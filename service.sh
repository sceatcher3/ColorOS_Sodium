#!/system/bin/sh
# ColorOS_Sodium : runtime entry (KernelSU late_start service).
MODDIR=${0%/*}; export MODDIR
. "$MODDIR/lib/common.sh"
. "$MODDIR/lib/patchers.sh"
. "$MODDIR/lib/thermal.sh"
. "$MODDIR/lib/scheduler.sh"
. "$MODDIR/lib/qualcomm.sh"
. "$MODDIR/lib/mtk.sh"
. "$MODDIR/lib/cosa.sh"
[ -f "$MODDIR/disable" ] && exit 0
sodium_prepare; sodium_load_config; sodium_init_platform
sodium_log "service start"; sodium_wait_boot; sodium_load_config
SODIUM_LOOP=0; SODIUM_CHANGED=0; SODIUM_FAILED=0; sodium_apply_all
sodium_log "service initial apply: changed=$SODIUM_CHANGED failed=$SODIUM_FAILED"
if [ "${ENABLE_DAEMON:-1}" = 1 ]; then
  pidfile="$SODIUM_PIDFILE"
  if [ -f "$pidfile" ]; then
    old_pid=""; IFS= read -r old_pid 2>/dev/null < "$pidfile"; old_pid=${old_pid%%[!0-9]*}
    if [ -n "$old_pid" ] && kill -0 "$old_pid" 2>/dev/null; then kill "$old_pid" 2>/dev/null; sleep 1; fi
    rm -f "$pidfile"
  fi
  if command -v setsid >/dev/null 2>&1; then setsid sh "$MODDIR/lib/daemon.sh" >/dev/null 2>&1 &
  else nohup sh "$MODDIR/lib/daemon.sh" >/dev/null 2>&1 & fi
  sodium_log "daemon launch requested"
fi
exit 0
