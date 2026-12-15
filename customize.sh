#!/system/bin/sh
# ColorOS_Sodium install hook (sourced by KernelSU installer).

# 兜底函数（KernelSU 安装环境通常会提供）
command -v ui_print >/dev/null 2>&1 || ui_print() { echo "$1"; }
command -v abort >/dev/null 2>&1 || abort() { echo "! $1"; exit 1; }

MODPATH=${MODPATH:-${0%/*}}

. "$MODPATH/lib/common.sh"
. "$MODPATH/lib/patchers.sh"
. "$MODPATH/lib/install.sh"

sodium_install_main

# 权限与可执行位
if command -v set_perm_recursive >/dev/null 2>&1; then
  set_perm_recursive "$MODPATH" 0 0 0755 0644
fi
if command -v set_perm >/dev/null 2>&1; then
  [ -f "$MODPATH/bin/sqlite3" ] && set_perm "$MODPATH/bin/sqlite3" 0 0 0755
  for f in "$MODPATH"/*.sh "$MODPATH"/lib/*.sh; do
    [ -f "$f" ] && set_perm "$f" 0 0 0755
  done
  [ -f "$MODPATH/META-INF/com/google/android/update-binary" ] && set_perm "$MODPATH/META-INF/com/google/android/update-binary" 0 0 0755
else
  find "$MODPATH" -type d -exec chmod 0755 {} \; 2>/dev/null
  find "$MODPATH" -type f -exec chmod 0644 {} \; 2>/dev/null
  [ -f "$MODPATH/bin/sqlite3" ] && chmod 0755 "$MODPATH/bin/sqlite3"
  chmod 0755 "$MODPATH"/*.sh "$MODPATH"/lib/*.sh 2>/dev/null
  [ -f "$MODPATH/META-INF/com/google/android/update-binary" ] && chmod 0755 "$MODPATH/META-INF/com/google/android/update-binary"
fi

ui_print "- 权限已设置"
ui_print "- 请重启设备使元模块挂载生效"
