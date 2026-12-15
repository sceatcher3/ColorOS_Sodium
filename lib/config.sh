#!/system/bin/sh
# Load default values, then user overrides.
# 每次调用都会先重新载入默认值，因此配置项被删除时也会恢复默认。

sodium_load_config() {
  local base="${MODDIR:-${0%/*}}"
  SODIUM_DEBUG=0
  if [ -f "$base/config/default.conf" ]; then
    . "$base/config/default.conf"
  fi
  if [ -f "$SODIUM_USER_CONFIG" ]; then
    . "$SODIUM_USER_CONFIG"
  fi
}

