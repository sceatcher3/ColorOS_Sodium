#!/system/bin/sh
# ColorOS_Sodium : uninstall cleanup
MODDIR=${0%/*}
export MODDIR
. "$MODDIR/lib/common.sh"
. "$MODDIR/lib/config.sh"
. "$MODDIR/lib/thermal.sh"
. "$MODDIR/lib/cosa.sh"

sodium_load_config

# 1. 停止守护进程
pidfile=$(sodium_daemon_pidfile)
if [ -f "$pidfile" ]; then
  pid=$(cat "$pidfile" 2>/dev/null | tr -dc '0-9')
  if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then
    kill "$pid" 2>/dev/null
    sleep 1
    kill -9 "$pid" 2>/dev/null
  fi
  rm -f "$pidfile"
fi

# 2. 恢复安装前的内存属性值
b="$SODIUM_STATE_DIR/backup/props.bak"
if [ -f "$b" ]; then
  while IFS= read -r line; do
    case "$line" in ''|'#'*) continue ;; esac
    key=${line%%=*}
    val=${line#*=}
    [ -n "$key" ] || continue
    if [ -z "$val" ]; then
      sodium_prop_delete "$key"
    else
      sodium_prop_set "$key" "$val"
    fi
  done < "$b"
fi

# 3. 恢复运行期改过的 /data/system/refresh_rate_config.xml
sodium_restore_refresh_rate_runtime

# 4. 恢复 COSA 组件与数据（仅当启用过 COSA 清理）
if [ "${ENABLE_COSA_CLEAN:-0}" = "1" ]; then
  sodium_cosa_restore
fi

# 5. 清理状态目录
rm -rf "$SODIUM_STATE_DIR" 2>/dev/null
echo "ColorOS_Sodium 已卸载；元模块配置中自动加入的额外分区不会自动移除，可在元模块配置中按需删除。"
exit 0
