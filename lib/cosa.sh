#!/system/bin/sh
# COSA (应用增强服务) cleanup.
SODIUM_COSA_COMPONENTS="com.oplus.cosa/.gpalibrary.service.GPAService com.oplus.cosa/.gamemanagersdk.HyperBoostService com.oplus.cosa/.gamemanagersdk.CosaHyperBoostService com.oplus.cosa/.oiface.OifaceService"
sodium_cosa_disable_components() { local c; for c in $SODIUM_COSA_COMPONENTS; do pm disable-user --user "$1" "$c" >/dev/null 2>&1 || pm disable --user "$1" "$c" >/dev/null 2>&1; done; }
sodium_cosa_enable_components() { local c; for c in $SODIUM_COSA_COMPONENTS; do pm enable --user "$1" "$c" >/dev/null 2>&1 || pm enable "$c" >/dev/null 2>&1; done; }
sodium_cosa_db() {
  local d; SODIUM_COSA_DB=""
  for d in "/data/user/$1/com.oplus.cosa/databases/db_game_database" "/data/user_de/$1/com.oplus.cosa/databases/db_game_database" "/data/data/com.oplus.cosa/databases/db_game_database"; do
    [ -e "$d" ] && { SODIUM_COSA_DB="$d"; return 0; }
  done; return 1
}
sodium_cosa_sqlite() { local b="$MODDIR/bin/sqlite3"; [ -x "$b" ] && sodium_is_arm64 || return 1; "$b" "$@" 2>/dev/null; }
sodium_cosa_full_clean() {
  local user svc i
  [ "${ENABLE_COSA_CLEAN:-1}" = 1 ] || return 0
  command -v pm >/dev/null 2>&1 && command -v am >/dev/null 2>&1 || return 0
  sodium_pkg_installed com.oplus.cosa || return 0
  if [ ! -x "$MODDIR/bin/sqlite3" ] || ! sodium_is_arm64; then sodium_log "COSA skip: sqlite3 不适用于当前架构或缺失"; return 0; fi
  user=$(sodium_current_user); svc=com.oplus.cosa/com.oplus.cosa.service.COSAService
  sodium_cosa_disable_components "$user"
  am startservice -n "$svc" --user "$user" >/dev/null 2>&1 || am startservice -n "$svc" >/dev/null 2>&1
  sleep 3; i=0; while [ "$i" -lt 15 ]; do sodium_cosa_db "$user" && break; sleep 1; i=$((i + 1)); done
  if [ -z "$SODIUM_COSA_DB" ] || [ ! -e "$SODIUM_COSA_DB" ]; then
    if pidof com.oplus.cosa >/dev/null 2>&1; then sodium_log "COSA: 未找到数据库 db_game_database"; else sodium_log "COSA: 服务未运行且未找到数据库"; fi
    return 0
  fi
  am force-stop com.oplus.games >/dev/null 2>&1; am force-stop com.oplus.cosa >/dev/null 2>&1; sleep 1
  sodium_cosa_sqlite "$SODIUM_COSA_DB" "DROP TABLE IF EXISTS PackageConfigBean;"; sleep 1
  am startservice -n "$svc" --user "$user" >/dev/null 2>&1 || am startservice -n "$svc" >/dev/null 2>&1
  if sodium_cosa_sqlite "$SODIUM_COSA_DB" "SELECT 1 FROM sqlite_master WHERE name='PackageConfigBean';" | grep -q 1; then
    sodium_log "COSA: PackageConfigBean 仍然存在（可能被服务重建）"
  else sodium_log "COSA: 已清理 PackageConfigBean"; fi
  sodium_cosa_disable_components "$user"; return 0
}
sodium_cosa_light_check() {
  local user
  [ "${ENABLE_COSA_CLEAN:-1}" = 1 ] && [ "${ENABLE_DAEMON:-1}" = 1 ] || return 0
  command -v pm >/dev/null 2>&1 || return 0; sodium_pkg_installed com.oplus.cosa || return 0
  [ -x "$MODDIR/bin/sqlite3" ] && sodium_is_arm64 || return 0
  user=$(sodium_current_user); sodium_cosa_db "$user" || return 0
  if sodium_cosa_sqlite "$SODIUM_COSA_DB" "SELECT 1 FROM sqlite_master WHERE name='PackageConfigBean';" | grep -q 1; then
    am force-stop com.oplus.games >/dev/null 2>&1; am force-stop com.oplus.cosa >/dev/null 2>&1; sleep 1
    sodium_cosa_sqlite "$SODIUM_COSA_DB" "DROP TABLE IF EXISTS PackageConfigBean;"; sodium_log "COSA: 守护检查发现调度表被重建，已再次清理"
  fi; return 0
}
sodium_cosa_restore() {
  local user; command -v pm >/dev/null 2>&1 || return 0
  user=$(sodium_current_user); sodium_cosa_enable_components "$user"
  sodium_pkg_installed com.oplus.cosa && pm clear com.oplus.cosa >/dev/null 2>&1
  pm enable com.oplus.cosa >/dev/null 2>&1; pm enable com.oplus.games >/dev/null 2>&1
  am startservice -n com.oplus.cosa/com.oplus.cosa.service.COSAService --user "$user" >/dev/null 2>&1; return 0
}
