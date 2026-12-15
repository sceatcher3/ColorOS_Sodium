#!/system/bin/sh
# ColorOS_Sodium : early cleanup only. No mounts are performed here.
MODDIR=${0%/*}
export MODDIR
. "$MODDIR/lib/common.sh"
. "$MODDIR/lib/config.sh"
. "$MODDIR/lib/scheduler.sh"
[ -f "$MODDIR/disable" ] && exit 0
sodium_load_config
sodium_clean_orms_dirs
exit 0
