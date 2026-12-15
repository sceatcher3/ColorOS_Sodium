#!/system/bin/sh
# COSA (应用增强服务) cleanup, adapted from IMS_VAROS/D

sodium_cosa_components() {
  echo "com.oplus.cosa/.gpalibrary.service.GPAService com.oplus.cosa/.gamemanagersdk.HyperBoostService com.oplus.cosa/.gamemanagersdk.CosaHyperBoostService com.oplus.cosa/.oiface.OifaceService"
}

sodium_cosa_disable_components() {
  local user="$1" comp
  for comp in $(sodium_cosa_components); do
    pm disable-user --user "$user" "$comp" >/dev/null 2>&1 || pm disable --user "$user" "$comp" >/dev/null 2>&1
  done
}

sodium_cosa_enable_components() {
  local user="$1" comp
  for comp in $(sodium_cosa_components); do
    pm enable --user "$user" "$comp" >/dev/null 2>&1 || pm enable "$comp" >/dev/null 2>&1
  done
}

sodium_cosa_db() {
  local user="$1" d
  for d in "/data/user/$user/com.oplus.cosa/databases/db_game_database" "/data/user_de/$user/com.oplus.cosa/databases/db_game_database" "/data/data/com.oplus.cosa/databases/db_game_database"; do
    if [ -e "$d" ]; then
      echo "$d"
      return 0
    fi
  done
  return 1
}

sodium_cosa_sqlite() {
  local bin="$MODDIR/bin/sqlite3"
  [ -x "$bin" ] || return 1
  sodium_is_arm64 || return 1
  "$bin" "$@" 2>/dev/null
}

sodium_cosa_full_clean() {
  local user db i svc
  [ "${ENABLE_COSA_CLEAN:-1}" = "1" ] || return 0
  command -v pm >/dev/null 2>&1 || return 0
  command -v am >/dev/null 2>&1 || return 0
  sodium_pkg_installed com.oplus.cosa || return 0
  [ -x "$MODDIR/bin/sqlite3" ] && sodium_is_arm64 || {
    sodium_log "COSA skip: sqlite3 不适用于当前架构或缺失"
    return 0
  }
  user=$(sodium_current_user)
  svc=com.oplus.cosa/com.oplus.cosa.service.COSAService
  sodium_cosa_disable_components "$user"

  am startservice -n "$svc" --user "$user" >/dev/null 2>&1 || am startservice -n "$svc" >/dev/null 2>&1
  sleep 3
  i=0
  while [ "$i" -lt 15 ]; do
    db=$(sodium_cosa_db "$user") && break
    sleep 1
    i=$((i + 1))
  done
  if [ -z "$db" ] || [ ! -e "$db" ]; then
    if pidof com.oplus.cosa >/dev/null 2>&1; then
      sodium_log "COSA: 未找到数据库 db_game_database"
    else
      sodium_log "COSA: 服务未运行且未找到数据库"
    fi
    return 0
  fi

  am force-stop com.oplus.games >/dev/null 2>&1
  am force-stop com.oplus.cosa >/dev/null 2>&1
  sleep 1
  sodium_cosa_sqlite "$db" "DROP TABLE IF EXISTS PackageConfigBean;"
  sleep 1
  am startservice -n "$svc" --user "$user" >/dev/null 2>&1 || am startservice -n "$svc" >/dev/null 2>&1
  if sodium_cosa_sqlite "$db" "SELECT 1 FROM sqlite_master WHERE name='PackageConfigBean';" | grep -q 1; then
    sodium_log "COSA: PackageConfigBean 仍然存在（可能被服务重建）"
  else
    sodium_log "COSA: 已清理 PackageConfigBean"
  fi
  # 清理后重新禁用组件，避免唤醒后再次启动调度组件
  sodium_cosa_disable_components "$user"
  return 0
}

# 守护进程周期检查：表被重建时只做轻量清理，不反复拉起服务。
sodium_cosa_light_check() {
  local user db
  [ "${ENABLE_COSA_CLEAN:-1}" = "1" ] || return 0
  [ "${ENABLE_DAEMON:-1}" = "1" ] || return 0
  command -v pm >/dev/null 2>&1 || return 0
  sodium_pkg_installed com.oplus.cosa || return 0
  [ -x "$MODDIR/bin/sqlite3" ] && sodium_is_arm64 || return 0
  user=$(sodium_current_user)
  db=$(sodium_cosa_db "$user") || return 0
  [ -n "$db" ] || return 0
  if sodium_cosa_sqlite "$db" "SELECT 1 FROM sqlite_master WHERE name='PackageConfigBean';" | grep -q 1; then
    am force-stop com.oplus.games >/dev/null 2>&1
    am force-stop com.oplus.cosa >/dev/null 2>&1
    sleep 1
    sodium_cosa_sqlite "$db" "DROP TABLE IF EXISTS PackageConfigBean;"
    sodium_log "COSA: 守护检查发现调度表被重建，已再次清理"
  fi
  return 0
}

sodium_cosa_restore() {
  local user
  command -v pm >/dev/null 2>&1 || return 0
  user=$(sodium_current_user)
  sodium_cosa_enable_components "$user"
  if sodium_pkg_installed com.oplus.cosa; then
    pm clear com.oplus.cosa >/dev/null 2>&1
  fi
  pm enable com.oplus.cosa >/dev/null 2>&1
  pm enable com.oplus.games >/dev/null 2>&1
  am startservice -n com.oplus.cosa/com.oplus.cosa.service.COSAService --user "$user" >/dev/null 2>&1
  return 0
}

