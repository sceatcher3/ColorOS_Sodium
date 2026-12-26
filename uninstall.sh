#!/system/bin/sh
# ColorOS_Sodium : uninstall cleanup.
MODDIR=${0%/*}; export MODDIR
. "$MODDIR/lib/common.sh"
. "$MODDIR/lib/thermal.sh"
. "$MODDIR/lib/cosa.sh"
sodium_load_config
if [ -f "$SODIUM_PIDFILE" ]; then
  pid=""; IFS= read -r pid 2>/dev/null < "$SODIUM_PIDFILE"; pid=${pid%%[!0-9]*}
  if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then kill "$pid" 2>/dev/null; sleep 1; kill -9 "$pid" 2>/dev/null; fi
  rm -f "$SODIUM_PIDFILE"
fi
b="$SODIUM_STATE_DIR/backup/props.bak"
if [ -f "$b" ]; then
  while IFS= read -r line; do
    case "$line" in ''|'#'*) continue ;; esac
    key=${line%%=*}; val=${line#*=}; [ -n "$key" ] || continue
    if [ -z "$val" ]; then sodium_prop_delete "$key"; else sodium_prop_set "$key" "$val"; fi
  done < "$b"
fi
sodium_restore_refresh_rate_runtime
[ "${ENABLE_COSA_CLEAN:-0}" = 1 ] && sodium_cosa_restore
rm -rf "$SODIUM_STATE_DIR" 2>/dev/null
echo "ColorOS_Sodium 已卸载；元模块配置中自动加入的额外分区不会自动移除，可在元模块配置中按需删除。"
exit 0
