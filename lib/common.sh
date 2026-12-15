#!/system/bin/sh
# ColorOS_Sodium common runtime helpers
# 这是一个 POSIX sh 文件（KernelSU 的 BusyBox ash 可执行）。

SODIUM_STATE_DIR="/data/adb/ColorOS_Sodium"
SODIUM_LOG_DIR="$SODIUM_STATE_DIR/log"
SODIUM_LOG="$SODIUM_LOG_DIR/sodium.log"
SODIUM_USER_CONFIG="$SODIUM_STATE_DIR/config.conf"
SODIUM_DEBUG="${SODIUM_DEBUG:-0}"
SODIUM_LOOP=0
SODIUM_CHANGED=0
SODIUM_FAILED=0

sodium_now() {
  date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || date 2>/dev/null
}

sodium_log() {
  mkdir -p "$SODIUM_LOG_DIR" 2>/dev/null
  if [ -f "$SODIUM_LOG" ]; then
    local size
    size=$(wc -c < "$SODIUM_LOG" 2>/dev/null | tr -d ' ')
    if [ -n "$size" ] && [ "$size" -gt 524288 ] 2>/dev/null; then
      mv -f "$SODIUM_LOG" "$SODIUM_LOG.old" 2>/dev/null
    fi
  fi
  printf '%s %s\n' "$(sodium_now)" "$*" >> "$SODIUM_LOG" 2>/dev/null
}

sodium_resetprop_bin() {
  if [ -x /data/adb/ksu/bin/resetprop ]; then
    echo /data/adb/ksu/bin/resetprop
  elif command -v resetprop >/dev/null 2>&1; then
    command -v resetprop
  fi
}

# 直接改写内存中的属性（不写 persistent 存储）。
sodium_prop_set() {
  local bin
  bin=$(sodium_resetprop_bin)
  [ -n "$bin" ] || return 1
  "$bin" -n "$1" "$2" >/dev/null 2>&1
}

sodium_prop_delete() {
  local bin
  bin=$(sodium_resetprop_bin)
  [ -n "$bin" ] || return 1
  "$bin" -n --delete "$1" >/dev/null 2>&1
}

# 修改文件式节点。
# $1 值；$2 节点；$3 = 1 时强制写入（用于命令式 proc/sysfs 节点）
sodium_set() {
  local val="$1"
  local file="$2"
  local force="${3:-0}"
  local cur
  [ -n "$file" ] || return 1
  [ -e "$file" ] || return 1
  if [ "$force" != "1" ]; then
    cur=$(cat "$file" 2>/dev/null | tr -d '\r\n')
    if [ "$cur" = "$val" ]; then
      return 0
    fi
  fi
  chmod 0644 "$file" 2>/dev/null
  if printf '%s\n' "$val" > "$file" 2>/dev/null; then
    SODIUM_CHANGED=$((SODIUM_CHANGED + 1))
    [ "$SODIUM_DEBUG" = "1" ] && sodium_log "SET $file = $val"
    chmod 0444 "$file" 2>/dev/null
    return 0
  fi
  SODIUM_FAILED=$((SODIUM_FAILED + 1))
  [ "$SODIUM_DEBUG" = "1" ] && sodium_log "FAILED $file = $val"
  chmod 0444 "$file" 2>/dev/null
  return 1
}

# 清空一个节点（等价于 IMS_VAROS 的 Mask 空文件）
sodium_blank() {
  local file="$1"
  [ -e "$file" ] || return 1
  chmod 0644 "$file" 2>/dev/null
  if printf '' > "$file" 2>/dev/null; then
    SODIUM_CHANGED=$((SODIUM_CHANGED + 1))
    chmod 0444 "$file" 2>/dev/null
    return 0
  fi
  SODIUM_FAILED=$((SODIUM_FAILED + 1))
  chmod 0444 "$file" 2>/dev/null
  return 1
}

# 把目录下所有普通文件写成同一个值，等价于 IMS_VAROS lock_val 对目录的处理。
# 仅建议用于启动阶段，避免在守护循环里反复写大量文件。
sodium_set_tree() {
  local val="$1"
  local dir="$2"
  local tmp list f
  [ -d "$dir" ] || return 0
  mkdir -p "$SODIUM_STATE_DIR/tmp" 2>/dev/null
  tmp="$SODIUM_STATE_DIR/tmp/tree.$$"
  find "$dir" -type f 2>/dev/null > "$tmp"
  while IFS= read -r f; do
    [ -n "$f" ] && sodium_set "$val" "$f"
  done < "$tmp"
  rm -f "$tmp"
}

# 从“单行纯数字文件”中按条件挑选一个频率/索引。
# 支持：Min、Max、纯数值、>N、<N（N 可含单位）
sodium_num_selector() {
  local spec="$1"
  local file="$2"
  [ -r "$file" ] || return 1
  case "$spec" in
    Min|Max)
      awk -v spec="$spec" '
        { for (i = 1; i <= NF; i++) { if ($i ~ /^[0-9]+$/) { n++; v[n] = $i + 0 } } }
        END {
          if (n == 0) exit 1
          r = v[1]
          for (i = 2; i <= n; i++) {
            if (spec == "Min" && v[i] < r) r = v[i]
            if (spec == "Max" && v[i] > r) r = v[i]
          }
          print r
        }' "$file"
      ;;
    '>'*)
      awk -v t="${spec#>}" '
        BEGIN { t = t + 0; found = 0 }
        { for (i = 1; i <= NF; i++) { if ($i ~ /^[0-9]+$/) { x = $i + 0; if (x > t && (found == 0 || x < r)) { r = x; found = 1 } } } }
        END { if (!found) exit 1; print r }' "$file"
      ;;
    '<'*)
      awk -v t="${spec#<}" '
        BEGIN { t = t + 0; found = 0 }
        { for (i = 1; i <= NF; i++) { if ($i ~ /^[0-9]+$/) { x = $i + 0; if (x < t && (found == 0 || x > r)) { r = x; found = 1 } } } }
        END { if (!found) exit 1; print r }' "$file"
      ;;
    *)
      echo "$spec"
      ;;
  esac
}

sodium_wait_boot() {
  while [ "$(getprop sys.boot_completed 2>/dev/null)" != "1" ]; do
    sleep 2
  done
}

sodium_wait_unlock() {
  while [ ! -d /data/data/android ]; do
    sleep 2
  done
}

sodium_soc() {
  getprop ro.board.platform 2>/dev/null
}

sodium_is_qcom() {
  [ "$(getprop ro.hardware 2>/dev/null)" = "qcom" ]
}

sodium_is_arm64() {
  case "$(getprop ro.product.cpu.abi 2>/dev/null)" in
    arm64-v8a) return 0 ;;
  esac
  case "$(uname -m 2>/dev/null)" in
    aarch64|arm64) return 0 ;;
  esac
  return 1
}

# 当前用户 id；获取失败时回退 0。
sodium_current_user() {
  local u
  u=$(am get-current-user 2>/dev/null | tr -dc '0-9')
  [ -n "$u" ] || u=0
  echo "$u"
}

sodium_pkg_installed() {
  [ -n "$1" ] || return 1
  pm path "$1" >/dev/null 2>&1
}

sodium_service_stop() {
  stop "$1" >/dev/null 2>&1
}

# 后台守护所需的文件锁检查
sodium_daemon_pidfile() {
  echo "$SODIUM_STATE_DIR/daemon.pid"
}

