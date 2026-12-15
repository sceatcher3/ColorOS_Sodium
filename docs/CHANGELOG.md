# 更新日志

## v1.0.0

- 首次整合 IMS_VAROS（ColorOS 调度屏蔽、高通/联发科调优、COSA 清理）与 Scene ExtremeGT（温控/刷新率/充电配置改写、热区伪装）。
- 移除所有自挂载：IMS_VAROS 的 `SingleMount`/`BatchMount` 与 ExtremeGT 的 `post-fs-data.sh` bind 挂载全部删除。
- 新增安装期元模块检测与布局适配：Magic Mount-rs 使用 `system/<分区>` 布局并自动写 `partitions`；Hybrid Mount / meta-overlayfs 使用顶层分区布局。
- 新增安装期暂存与清单校验，只输出成功生成的文件。
- 新增 `lib/daemon.sh` 守护进程，热加载配置，持续回写运行时节点。
- 新增 `action.sh` 状态/挂载检查与立即重应用。
- 新增属性、刷新率配置备份与卸载恢复；COSA 组件恢复。
- 联发科 `MAGT`、`perfmgr` 等不再使用 bind mount 伪节点。
- `meta-overlayfs` 无法挂载 OPPO 专有分区时安装中止并给出切换指引。
