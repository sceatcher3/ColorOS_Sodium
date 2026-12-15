#!/system/bin/sh
# ColorOS_Sodium : verify that the KernelSU metamodule mounted our overlays.
MODDIR=${0%/*}
export MODDIR
. "$MODDIR/lib/common.sh"
. "$MODDIR/lib/verify.sh"
[ -f "$MODDIR/disable" ] && exit 0
sodium_verify_mounts
exit 0
