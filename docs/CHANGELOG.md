# 更新日志

## v1.0.1

- 代码精简约 50%：Shell 脚本 2340 行 → 1169 行；合并 `lib/config.sh`、`lib/apply.sh`、`lib/verify.sh` 进 `lib/common.sh`，删除冗余与未使用代码，节点配置改为数据表驱动。
- 守护进程开销大幅降低：节点读改写改为纯 Shell 内建，新增锁定缓存、平台/ABI/cpufreq/GPU 频率/WALT 列表缓存，守护循环改用累计秒数；稳态单轮外部进程 268/412 → 0，模块运行期开销约降低 100 倍。
- 首次应用优化：批量生成与单次 `sed` 处理 XML 配置，减少安装期和开机期进程派生。
- 修复 `SODIUM_SOC` 运行期未赋值导致 D1x00（MT6891/MT6893/MT6889）运行期调优不生效的问题。
- 恢复遗漏的 `payloads/mtk/empty` 文件。
- 对照 Scene N1 2026.12 Alpha8 APK（ExtremeGT 4.2.4）核对温控、刷新率、充电与 D1x00 配置，确认内容一致；补充支持 `/sys/module/sspm_v3/holders/ged/parameters` 作为 GED 参数回退路径、守护回写 `/sys/kernel/fpsgo/fbt/enable_ceiling`、充电配置匹配 `charging_*txt`。
- 修复发布包中脚本被转换为 CRLF 换行导致 KernelSU 安装时 `customize.sh` 报语法错误（`unexpected end of file (expecting "done")`）的问题；新增 `.gitattributes` 强制文本文件使用 LF。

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
