#!/system/bin/sh
# ColorOS_Sodium shared runtime helpers (POSIX / BusyBox ash).
SODIUM_STATE_DIR="/data/adb/ColorOS_Sodium"
SODIUM_LOG_DIR="$SODIUM_STATE_DIR/log"
SODIUM_LOG="$SODIUM_LOG_DIR/sodium.log"
SODIUM_USER_CONFIG="$SODIUM_STATE_DIR/config.conf"
SODIUM_PIDFILE="$SODIUM_STATE_DIR/daemon.pid"
SODIUM_DEBUG="${SODIUM_DEBUG:-0}"
SODIUM_LOOP=0; SODIUM_CHANGED=0; SODIUM_FAILED=0; SODIUM_LOCKED=""
SODIUM_CR=$(printf '\r')

sodium_now() { date '+%Y-%m-%d %H:%M:%S' 2>/dev/null || date 2>/dev/null; }
sodium_prepare() { mkdir -p "$SODIUM_LOG_DIR" "$SODIUM_STATE_DIR/tmp" "$SODIUM_STATE_DIR/backup" 2>/dev/null; }
sodium_log() {
  [ -d "$SODIUM_LOG_DIR" ] || mkdir -p "$SODIUM_LOG_DIR" 2>/dev/null
  if [ -f "$SODIUM_LOG" ]; then
    local size; size=$(wc -c < "$SODIUM_LOG" 2>/dev/null); size=${size%%[!0-9]*}
    [ -n "$size" ] && [ "$size" -gt 524288 ] 2>/dev/null && mv -f "$SODIUM_LOG" "$SODIUM_LOG.old" 2>/dev/null
  fi
  printf '%s %s\n' "$(sodium_now)" "$*" >> "$SODIUM_LOG" 2>/dev/null
}

sodium_load_config() {
  local base="${MODDIR:-${0%/*}}"; SODIUM_DEBUG=0
  [ -f "$base/config/default.conf" ] && . "$base/config/default.conf"
  [ -f "$SODIUM_USER_CONFIG" ] && . "$SODIUM_USER_CONFIG"
  return 0
}

sodium_init_platform() {
  [ -n "$SODIUM_PLATFORM_READY" ] && return 0
  SODIUM_IS_QCOM=0; [ "$(getprop ro.hardware 2>/dev/null)" = qcom ] && SODIUM_IS_QCOM=1
  SODIUM_SOC=$(getprop ro.board.platform 2>/dev/null); SODIUM_PLATFORM_READY=1
}
sodium_is_qcom() { sodium_init_platform; [ "$SODIUM_IS_QCOM" = 1 ]; }
sodium_init_arch() {
  [ -n "$SODIUM_ARCH_READY" ] && return 0
  SODIUM_IS_ARM64=0
  case "$(getprop ro.product.cpu.abi 2>/dev/null)" in arm64-v8a) SODIUM_IS_ARM64=1 ;; esac
  [ "$SODIUM_IS_ARM64" = 0 ] && case "$(uname -m 2>/dev/null)" in aarch64|arm64) SODIUM_IS_ARM64=1 ;; esac
  SODIUM_ARCH_READY=1
}
sodium_is_arm64() { sodium_init_arch; [ "$SODIUM_IS_ARM64" = 1 ]; }

sodium_prop_bin() {
  SODIUM_RESETPROP=""
  if [ -x /data/adb/ksu/bin/resetprop ]; then SODIUM_RESETPROP=/data/adb/ksu/bin/resetprop
  elif command -v resetprop >/dev/null 2>&1; then SODIUM_RESETPROP=$(command -v resetprop); fi
}
sodium_prop_set() { [ -n "$SODIUM_RESETPROP" ] || sodium_prop_bin; [ -n "$SODIUM_RESETPROP" ] && "$SODIUM_RESETPROP" -n "$1" "$2" >/dev/null 2>&1; }
sodium_prop_delete() { [ -n "$SODIUM_RESETPROP" ] || sodium_prop_bin; [ -n "$SODIUM_RESETPROP" ] && "$SODIUM_RESETPROP" -n --delete "$1" >/dev/null 2>&1; }

sodium_prop_get() {
  local line; REPLY=""
  while IFS= read -r line; do case "$line" in "$1="*) REPLY=${line#*=}; return 0 ;; esac; done 2>/dev/null < "$2"
  return 1
}

sodium_set() {
  local val="$1" file="$2" force="${3:-0}" cur line lock=1
  [ -n "$file" ] && [ -e "$file" ] || return 1
  case "$file" in /proc/*) lock=0 ;; esac
  if [ "$force" != 1 ]; then
    cur=""; while IFS= read -r line || [ -n "$line" ]; do cur="${cur}${line}"; done 2>/dev/null < "$file"
    [ "${cur%"$SODIUM_CR"}" = "$val" ] && return 0
  fi
  if ! printf '%s\n' "$val" 2>/dev/null > "$file"; then
    chmod 0644 "$file" 2>/dev/null
    if ! printf '%s\n' "$val" 2>/dev/null > "$file"; then
      SODIUM_FAILED=$((SODIUM_FAILED + 1)); [ "$SODIUM_DEBUG" = 1 ] && sodium_log "FAILED $file = $val"
      [ "$lock" = 1 ] && sodium_lock "$file"; return 1
    fi
  fi
  SODIUM_CHANGED=$((SODIUM_CHANGED + 1)); [ "$SODIUM_DEBUG" = 1 ] && sodium_log "SET $file = $val"
  [ "$lock" = 1 ] && sodium_lock "$file"; return 0
}
sodium_lock() {
  case " $SODIUM_LOCKED " in *" $1 "*) return 0 ;; esac
  chmod 0444 "$1" 2>/dev/null && SODIUM_LOCKED="${SODIUM_LOCKED} $1"
}

sodium_blank() {
  local file="$1" lock=1
  [ -n "$file" ] && [ -e "$file" ] || return 1
  case "$file" in /proc/*) lock=0 ;; esac
  if ! printf '' 2>/dev/null > "$file"; then
    chmod 0644 "$file" 2>/dev/null
    if ! printf '' 2>/dev/null > "$file"; then SODIUM_FAILED=$((SODIUM_FAILED + 1)); [ "$lock" = 1 ] && sodium_lock "$file"; return 1; fi
  fi
  SODIUM_CHANGED=$((SODIUM_CHANGED + 1)); [ "$lock" = 1 ] && sodium_lock "$file"; return 0
}

sodium_set_tree() {
  local val="$1" dir="$2" tmp f; [ -d "$dir" ] || return 0
  [ -d "$SODIUM_STATE_DIR/tmp" ] || mkdir -p "$SODIUM_STATE_DIR/tmp" 2>/dev/null
  tmp="$SODIUM_STATE_DIR/tmp/tree.$$"; find "$dir" -type f 2>/dev/null > "$tmp"
  while IFS= read -r f; do [ -n "$f" ] && sodium_set "$val" "$f"; done < "$tmp"; rm -f "$tmp"
}

# Pick a number from a whitespace list into REPLY: Min | Max | plain | >N | <N
sodium_num_selector() {
  local spec="$1" file="$2" line x have=0 min max op t r found=0
  REPLY=""; [ -r "$file" ] || return 1
  case "$spec" in
    Min|Max)
      while IFS= read -r line || [ -n "$line" ]; do for x in $line; do case "$x" in ''|*[!0-9]*) continue ;; esac
        if [ "$have" = 0 ]; then min=$x; max=$x; have=1
        else [ "$x" -lt "$min" ] 2>/dev/null && min=$x; [ "$x" -gt "$max" ] 2>/dev/null && max=$x; fi
      done; done 2>/dev/null < "$file"
      [ "$have" = 1 ] || return 1; [ "$spec" = Min ] && REPLY=$min || REPLY=$max ;;
    '>'*) op=gt; t=${spec#>} ;; '<'*) op=lt; t=${spec#<} ;; *) REPLY=$spec; return 0 ;;
  esac
  case "$op" in
    gt|lt) while IFS= read -r line || [ -n "$line" ]; do for x in $line; do case "$x" in ''|*[!0-9]*) continue ;; esac
      if [ "$op" = gt ]; then [ "$x" -gt "$t" ] 2>/dev/null && { [ "$found" = 0 ] || [ "$x" -lt "$r" ]; } && { r=$x; found=1; }
      else [ "$x" -lt "$t" ] 2>/dev/null && { [ "$found" = 0 ] || [ "$x" -gt "$r" ]; } && { r=$x; found=1; }; fi
    done; done 2>/dev/null < "$file"
    [ "$found" = 1 ] || return 1; REPLY=$r ;;
  esac
  return 0
}

sodium_wait_boot() { while [ "$(getprop sys.boot_completed 2>/dev/null)" != 1 ]; do sleep 2; done; }
sodium_current_user() { local u; u=$(am get-current-user 2>/dev/null | tr -dc '0-9'); echo "${u:-0}"; }
sodium_pkg_installed() { [ -n "$1" ] && pm path "$1" >/dev/null 2>&1; }
sodium_service_stop() { stop "$1" >/dev/null 2>&1; }

sodium_apply_all() {
  [ -f "$MODDIR/disable" ] && return 0
  sodium_apply_kernel_tweaks; sodium_apply_scheduler_block; sodium_apply_qualcomm; sodium_apply_mtk; sodium_apply_thermal
  return 0
}

# Verify overlay files are actually mounted over stock files.
sodium_verify_mounts() {
  local manifest="$SODIUM_STATE_DIR/overlay_manifest.txt" status="$SODIUM_STATE_DIR/mount_status.txt"
  local out="$SODIUM_LOG_DIR/mount_check.log" missing="$SODIUM_STATE_DIR/tmp/verify_missing.$$"
  local rel dest_rel src target total=0 ok=0 fail=0 has_cmp=0
  mkdir -p "$SODIUM_LOG_DIR" "$SODIUM_STATE_DIR/tmp" 2>/dev/null; : > "$missing"
  command -v cmp >/dev/null 2>&1 && has_cmp=1
  if [ -f "$manifest" ]; then
    while IFS='|' read -r rel dest_rel; do
      [ -n "$rel" ] && [ -n "$dest_rel" ] || continue
      total=$((total + 1)); src="$MODDIR/$dest_rel"; target="/$rel"
      if [ -f "$src" ] && [ -f "$target" ] && { [ "$has_cmp" = 0 ] || cmp -s "$src" "$target" 2>/dev/null; }; then ok=$((ok + 1))
      else fail=$((fail + 1)); echo "$rel" >> "$missing"; fi
    done < "$manifest"
  fi
  { echo "time: $(sodium_now)"; echo "mount check: ok=$ok fail=$fail total=$total"
    [ "$fail" -gt 0 ] && { echo "not mounted / content differs:"; cat "$missing"; }; } > "$out" 2>/dev/null
  printf 'total=%s\nok=%s\nfail=%s\ntime=%s\n' "$total" "$ok" "$fail" "$(sodium_now)" > "$status" 2>/dev/null
  rm -f "$missing"; sodium_log "mount check: ok=$ok fail=$fail total=$total"
  echo "挂载检查：$ok/$total 个文件已由元模块正确覆盖，失败 $fail 个"
  [ "$fail" -gt 0 ] && [ -s "$out" ] && echo "详情见：$out"
  return 0
}
