#!/system/bin/sh
# Apply all enabled runtime nodes.
# 调用前请先 sodium_load_config；SODIUM_LOOP=0 表示启动首次执行，1 表示守护轮询。

sodium_apply_all() {
  [ -f "$MODDIR/disable" ] && return 0
  sodium_apply_kernel_tweaks
  sodium_apply_scheduler_block
  sodium_apply_qualcomm
  sodium_apply_mtk
  sodium_apply_thermal
  return 0
}

