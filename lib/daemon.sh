#!/system/bin/sh
# ColorOS_Sodium watchdog daemon

SCRIPT_DIR=${0%/*}
[ "$SCRIPT_DIR" = "$0" ] && SCRIPT_DIR=.
if [ -z "$MODDIR" ]; then
  MODDIR=$(cd "$SCRIPT_DIR/.." 2>/dev/null && pwd)
fi
[ -n "$MODDIR" ] || exit 1

. "$MODDIR/lib/common.sh"
. "$MODDIR/lib/config.sh"
. "$MODDIR/lib/patchers.sh"
. "$MODDIR/lib/thermal.sh"
. "$MODDIR/lib/scheduler.sh"
. "$MODDIR/lib/qualcomm.sh"
. "$MODDIR/lib/mtk.sh"
. "$MODDIR/lib/cosa.sh"
. "$MODDIR/lib/apply.sh"

PIDFILE=$(sodium_daemon_pidfile)
mkdir -p "$SODIUM_STATE_DIR" 2>/dev/null
if [ -f "$PIDFILE" ]; then
  old_pid=$(cat "$PIDFILE" 2>/dev/null | tr -dc '0-9')
  if [ -n "$old_pid" ] && kill -0 "$old_pid" 2>/dev/null; then
    exit 0
  fi
fi
echo $$ > "$PIDFILE"

cleanup_daemon() {
  if [ -f "$PIDFILE" ] && [ "$(cat "$PIDFILE" 2>/dev/null)" = "$$" ]; then
    rm -f "$PIDFILE"
  fi
}
trap 'cleanup_daemon; exit 0' TERM INT
trap cleanup_daemon EXIT

sodium_load_config
sodium_log "daemon started (pid $$)"
started=$(date +%s 2>/dev/null)
[ -n "$started" ] || started=0
last_cosa=0
last_data=0
boot_cosa_pending=1

while :; do
  [ -f "$MODDIR/disable" ] && { sodium_log "module disabled, daemon exit"; break; }
  sodium_load_config
  [ "${ENABLE_DAEMON:-1}" = "1" ] || { sodium_log "ENABLE_DAEMON=0, daemon exit"; break; }
  SODIUM_LOOP=1
  SODIUM_CHANGED=0
  SODIUM_FAILED=0
  sodium_apply_all
  now=$(date +%s 2>/dev/null)
  [ -n "$now" ] || now=$((started + 1))
  if [ "$SODIUM_CHANGED" -gt 0 ] || [ "$SODIUM_FAILED" -gt 0 ]; then
    sodium_log "watchdog: changed=$SODIUM_CHANGED failed=$SODIUM_FAILED"
  fi
  if [ "$boot_cosa_pending" = "1" ] && [ -d /data/data/android ] && [ "${ENABLE_COSA_CLEAN:-0}" = "1" ]; then
    boot_delay=${DAEMON_COSA_BOOT_DELAY:-30}
    case "$boot_delay" in ''|*[!0-9]*) boot_delay=30 ;; esac
    if [ $((now - started)) -ge "$boot_delay" ]; then
      ( sodium_cosa_full_clean ) >/dev/null 2>&1 &
      boot_cosa_pending=0
      last_cosa=$now
    fi
  elif [ "${ENABLE_COSA_CLEAN:-1}" != "1" ]; then
    boot_cosa_pending=0
  fi
  data_interval=${DAEMON_DATA_INTERVAL:-3600}
  cos_active_interval=${DAEMON_COSA_INTERVAL:-1800}
  case "$data_interval" in ''|*[!0-9]*) data_interval=3600 ;; esac
  case "$cos_active_interval" in ''|*[!0-9]*) cos_active_interval=1800 ;; esac
  if [ "$data_interval" -gt 0 ] && [ $((now - last_data)) -ge "$data_interval" ]; then
    sodium_patch_refresh_rate_runtime
    last_data=$now
  fi
  if [ "$cos_active_interval" -gt 0 ] && [ $((now - last_cosa)) -ge "$cos_active_interval" ]; then
    sodium_cosa_light_check
    last_cosa=$now
  fi
  burst_duration=${DAEMON_BURST_DURATION:-120}
  case "$burst_duration" in ''|*[!0-9]*) burst_duration=120 ;; esac
  if [ $((now - started)) -lt "$burst_duration" ]; then
    interval=${DAEMON_BURST_INTERVAL:-2}
  else
    interval=${DAEMON_INTERVAL:-30}
  fi
  case "$interval" in ''|*[!0-9]*) interval=30 ;; esac
  [ "$interval" -ge 1 ] || interval=1
  sleep "$interval"
done

cleanup_daemon
