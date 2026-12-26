#!/system/bin/sh
# ColorOS_Sodium : manual action button / diagnostics.
MODDIR=${0%/*}; export MODDIR
. "$MODDIR/lib/common.sh"
. "$MODDIR/lib/patchers.sh"
. "$MODDIR/lib/thermal.sh"
. "$MODDIR/lib/scheduler.sh"
. "$MODDIR/lib/qualcomm.sh"
. "$MODDIR/lib/mtk.sh"
. "$MODDIR/lib/cosa.sh"
sodium_prepare; sodium_load_config; sodium_init_platform
echo "────────────────────────────────"; echo " ColorOS_Sodium 状态"; echo "────────────────────────────────"
ver=unknown; sodium_prop_get version "$MODDIR/module.prop" && ver=$REPLY; echo "版本：$ver"
if [ -f "$SODIUM_STATE_DIR/meta.env" ]; then . "$SODIUM_STATE_DIR/meta.env"; echo "元模块：${SODIUM_META_ID:-unknown}（${SODIUM_META_KIND:-unknown}，布局 ${SODIUM_LAYOUT:-unknown}）"; fi
echo "温控模式：${THERMAL_MODE:-unknown}"
echo "调度屏蔽：${ENABLE_SCHEDULER_BLOCK:-?}  热控解除：${ENABLE_THERMAL_UNLOCK:-?}"
echo "守护进程：${ENABLE_DAEMON:-?}  调度 COSA：${ENABLE_COSA_CLEAN:-?}"
if [ -f "$SODIUM_PIDFILE" ]; then
  pid=""; IFS= read -r pid 2>/dev/null < "$SODIUM_PIDFILE"; pid=${pid%%[!0-9]*}
  if [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null; then echo "守护进程运行中：pid=$pid"; else echo "守护进程未运行（pid 文件残留）"; fi
else echo "守护进程未运行"; fi
echo ""; echo "── 挂载检查 ──"; sodium_verify_mounts; echo ""; echo "── 立即重新应用运行时节点 ──"
SODIUM_LOOP=1; SODIUM_CHANGED=0; SODIUM_FAILED=0; sodium_apply_all
echo "本次修正：$SODIUM_CHANGED 个节点；失败：$SODIUM_FAILED 个"; echo ""; echo "── 最近日志 ──"
if [ -f "$SODIUM_LOG" ]; then tail -n 15 "$SODIUM_LOG" 2>/dev/null; else echo "暂无日志"; fi
echo ""
if [ -f "$SODIUM_STATE_DIR/config.conf" ]; then echo "用户配置：$SODIUM_STATE_DIR/config.conf"
else echo "用户配置：尚未创建（可复制 $MODDIR/config/default.conf 到 $SODIUM_STATE_DIR/config.conf）"; fi
echo "覆盖类配置在安装时生成；修改总开关后建议卸载重装并重启。"
