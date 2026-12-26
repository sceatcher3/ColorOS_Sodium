#!/system/bin/sh
# ColorOS_Sodium install hook (sourced by KernelSU installer).
command -v ui_print >/dev/null 2>&1 || ui_print() { echo "$1"; }
command -v abort >/dev/null 2>&1 || abort() { echo "! $1"; exit 1; }
MODPATH=${MODPATH:-${0%/*}}
. "$MODPATH/lib/common.sh"
. "$MODPATH/lib/patchers.sh"
. "$MODPATH/lib/install.sh"
sodium_install_main
if command -v set_perm_recursive >/dev/null 2>&1; then
  set_perm_recursive "$MODPATH" 0 0 0755 0644
  set_perm "$MODPATH/bin/sqlite3" 0 0 0755 2>/dev/null
  for f in "$MODPATH"/*.sh "$MODPATH"/lib/*.sh "$MODPATH/META-INF/com/google/android/update-binary"; do [ -f "$f" ] && set_perm "$f" 0 0 0755; done
else
  find "$MODPATH" -type d -exec chmod 0755 {} \; 2>/dev/null; find "$MODPATH" -type f -exec chmod 0644 {} \; 2>/dev/null
  chmod 0755 "$MODPATH"/bin/sqlite3 "$MODPATH"/*.sh "$MODPATH"/lib/*.sh "$MODPATH/META-INF/com/google/android/update-binary" 2>/dev/null
fi
ui_print "- 权限已设置"; ui_print "- 请重启设备使元模块挂载生效"
