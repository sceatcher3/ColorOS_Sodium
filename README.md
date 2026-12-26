# ColorOS_Sodium

[![GitHub release](https://img.shields.io/github/v/release/sceatcher3/ColorOS_Sodium?style=flat-square)](https://github.com/sceatcher3/ColorOS_Sodium/releases/latest)
[![KernelSU](https://img.shields.io/badge/KernelSU-v3.x-blue?style=flat-square)](https://kernelsu.org/)
[![Module format](https://img.shields.io/badge/module-KernelSU%20metamodule-success?style=flat-square)](https://kernelsu.org/zh_CN/guide/metamodule.html)

**下载：** [最新 Release](https://github.com/sceatcher3/ColorOS_Sodium/releases/latest) · **在线更新元数据：** [`update.json`](update.json) · **更新日志：** [`docs/CHANGELOG.md`](docs/CHANGELOG.md)

`ColorOS_Sodium` 是一个面向 ColorOS / RealmeUI 的 KernelSU 模块，把 **IMS_VAROS** 的 ColorOS 官方调度屏蔽与平台调优，和 **Scene ExtremeGT** 的锁帧 / 温控解除、热区伪装合并并重构。

> **核心原则：模块自身不执行任何挂载（没有 `mount` / bind / overlay 命令）。**
> `system`、`vendor`、`odm`、`my_product`、`my_stock`、`my_heytap` 等覆盖文件全部由 KernelSU 元模块挂载。
> 运行期对 sysfs / proc 节点直接写值，由守护进程负责持续回写；旧版的 `mask_val` 挂载锁值做法已移除。

---

## 1. 快速开始

### 前置条件

- KernelSU v3.x（或基于 KernelSU 的发行版），并且**已安装可用的元模块**；推荐 **Magic Mount-rs** 或 **Hybrid Mount**。
- arm64 设备；高通或联发科平台。
- ColorOS 12～17（含 RealmeUI 及兼容 ColorOS 的 OxygenOS）。
- **先卸载或禁用旧模块**：`IMS_VAROS`、`IMS`、`extreme_gt`，否则安装器会中止。

### 安装步骤

1. 确认 KernelSU 元模块已安装并启用，且设备已重启。
2. 禁用 / 卸载上述旧模块。
3. 在 KernelSU 管理器中刷入最新的 `ColorOS_Sodium_*.zip`。
4. 重启设备。
5. 重启后在模块页面运行 `action.sh`（附加程序），查看状态、挂载检查和日志。

### 验证安装

- 安装日志：`/data/adb/ColorOS_Sodium/log/install.log`
- 运行日志：`/data/adb/ColorOS_Sodium/log/sodium.log`
- 挂载检查：`/data/adb/ColorOS_Sodium/log/mount_check.log`
- 覆盖清单：`/data/adb/ColorOS_Sodium/overlay_manifest.txt`

`action.sh` 会输出元模块类型、布局、守护进程状态、挂载检查结果，并支持立即重新应用一次运行时节点。

---

## 2. 工作原理

模块按启动阶段拆分职责：

| 阶段 | 入口 | 职责 |
| --- | --- | --- |
| 安装 | `customize.sh` → `lib/install.sh` | 检测元模块与设备平台、生成覆盖文件与 `system.prop`、写入覆盖清单、配置元模块额外分区、备份属性与刷新率配置 |
| 早期开机 | `post-fs-data.sh` | 按配置清理 `/data/system/orms` 与 `/data/vendor/uah` 目录；不执行挂载 |
| 挂载后 | `post-mount.sh` | 校验覆盖文件是否已由元模块正确挂载 |
| 开机后期 | `service.sh` | 等待 `sys.boot_completed=1`，执行首次运行时调优，然后启动守护进程 |
| 常驻 | `lib/daemon.sh` | 按节奏重新应用会被系统服务改回的节点，热加载用户配置，定期处理 COSA 与刷新率数据文件 |
| 卸载 | `uninstall.sh` | 停止守护进程、恢复属性与刷新率配置、恢复 COSA 组件、清理状态目录 |

运行期守护节奏默认：开机前 2 分钟每 2 秒检查一次，之后每 30 秒检查一次；值未变化的节点不会写入，也不会派生外部进程。

### 为什么不自挂载

KernelSU v3 之后，模块文件挂载由元模块统一管理。自行 bind mount 会与元模块冲突，也容易被系统服务覆盖，并留下卸载/升级残留。因此本模块：

- 安装期只负责把要覆盖的文件生成到模块目录；
- 运行期只写 sysfs / proc 节点，并由守护进程回写；
- 挂载与卸载挂载点完全交给元模块。

### 元模块兼容性

| 元模块 | 支持情况 | 说明 |
| --- | --- | --- |
| **Magic Mount-rs** | 完全支持 | 覆盖文件按 `system/<分区>/...` 生成；安装器自动把 `my_product`、`my_stock`、`my_heytap` 等额外分区加入 `/data/adb/magic_mount/config.toml` 的 `partitions`。 |
| **Hybrid Mount** | 完全支持 | 覆盖文件按顶层分区目录生成；Hybrid Mount 原生扫描 `my_*` 分区，无需修改配置。 |
| **meta-overlayfs** | 仅标准分区 | 只支持 `system`、`vendor`、`product`、`system_ext`、`odm`、`oem`；若需要覆盖 OPPO 专有分区，安装会中止并提示更换元模块。 |
| 其它（nomount / mountify 等） | 视实现 | 继续安装并按顶层分区布局生成，但可能无法挂载额外分区；可用 `action.sh` 查看实际挂载结果。 |

---

## 3. 功能组成

### 3.1 ColorOS 官方调度屏蔽

- ORMS / URCC、OIface、GameOpt、COSA、Horae 相关配置与属性覆盖。
- ColorOS 调度内核模块关闭项：`sched_assist`、`cpufreq_bouncing`、`cpufreq_effiency`、`oplus-omrg`、`task_info`、`geas`、`qos_arbiter`、`hmbird`、`oplus_slc` 等。
- `cmd game ext game_adp disable_adp` 等运行期屏蔽。
- 可按配置单独开关各内核模块项，见 `config/default.conf`。

### 3.2 温控解除与热区伪装

- 改写 `sys_thermal_control_config*.xml`、`sys_thermal_config.xml`、`sys_high_temp_protect*.xml`。
- 改写 `refresh_rate_config.xml`、`thermallevel_to_fps.xml`、`oppo_display_perf_list.xml`、`multimedia_display_perf_list.xml`、`sys_resolution_switch_config.xml`。
- 改写 `game_thermal_config.xml`、`QEGA_Config.txt`、`devices_config.json`、`charging_*txt`（充电温度阈值默认 +5°C）。
- 热区 `emul_temp` 伪装（CPU / 外壳 / 电池 / 相机 / WiFi / 主板 / CPU hw trip）与 `/proc/shell-temp`、`GAUGE_UPDATE` 采样率。
- 联发科 `/vendor/etc/thermal` 配置替换；Dimensity 1100 / 1200（MT6891 / MT6893 / MT6889）旧平台专用文件与运行期调优。

### 3.3 平台运行期调优

- **高通**：停止 QLM 温控服务、WALT input boost / smart freq、`msm_performance` 限制解除、Kgsl3d0（GPU 频率、电流限制、thermal_pwrlevel、bus / L3 投票等）、UFS cooling device。
- **联发科**：PowerHAL 配置覆盖与重启、FPSGO / GBE、MAGT、core_ctl、GED（DCS、SmartBoost、InputBoost、FastDVFS、DVFS margin、load mode）、GPT、CPU DVFS 调试节点、`/proc/powerhal_cpu_ctrl`、`mtk_game`、MTK Thermal TTJ、FRS、pelt hint、功耗 / 低电量节流、touch_boost、mtk_lpm、jank_detection、hps、SBE、task_turbo、mtk_scheduler。

### 3.4 COSA 清理

清理「应用增强服务」数据库中的 `PackageConfigBean` 调度表，并禁用其调度组件；可由 `ENABLE_COSA_CLEAN=0` 关闭。

### 3.5 配置文件与系统属性

覆盖 ORMS、UAH、OIface、QAPE / QGPE / PerformanceBoosts / PowerOpt、MTK PowerHAL 等配置，并通过 `system.prop` 写入安装时属性。

> 功能主要继承自 IMS_VAROS（作者 IMS·E·A）与 Scene ExtremeGT 4.2.4（作者 嘟嘟ski & SCENE），本模块仅做整合、重构与兼容性调整。

---

## 4. 配置

默认配置位于模块内 `config/default.conf`。要自定义，复制为用户配置后编辑：

```sh
cp /data/adb/modules/ColorOS_Sodium/config/default.conf /data/adb/ColorOS_Sodium/config.conf
```

### 生效方式

| 修改内容 | 生效方式 |
| --- | --- |
| 运行期节点相关开关（守护、调度节点、GPU 运行参数等） | 守护进程下一轮轮询自动重新读取；也可运行 `action.sh` 立即应用 |
| 安装期覆盖文件相关总开关（如 `ENABLE_SCHEDULER_BLOCK`、`ENABLE_THERMAL_UNLOCK`、`ENABLE_QUALCOMM_MISC`、`ENABLE_MTK_MISC`） | 覆盖文件在安装时按当时配置生成，修改后需重刷模块 zip 并重启 |
| `post-fs-data.sh` 目录清理 | 下次开机生效 |
| 系统 OTA 升级后 | 建议重刷一次模块，以按新系统配置重新生成补丁 |

### 配置分组

| 配置项 | 说明 |
| --- | --- |
| `ENABLE_SCHEDULER_BLOCK` | 调度屏蔽总开关，影响覆盖文件与运行期节点 |
| `ENABLE_THERMAL_UNLOCK` | 温控解除总开关，影响温控 / 刷新率 / 充电覆盖文件与热区伪装 |
| `ENABLE_KERNEL_TWEAKS` | 关闭各 CPU `core_ctl` 限制 |
| `ENABLE_QUALCOMM_MISC` / `ENABLE_MTK_MISC` | 高通 / 联发科平台运行期调优与覆盖配置总开关 |
| `ENABLE_COSA_CLEAN` | 清理 COSA 调度表并禁用其调度组件 |
| `ENABLE_DATA_PATCH` | 是否修正 `/data/system/refresh_rate_config.xml` |
| `ENABLE_LEGACY_D1X00` | `auto` / `1` / `0`，是否对 MT6891 / MT6893 / MT6889 应用 D1x00 调优 |
| `THERMAL_MODE` | `extreme`（默认）、`balanced`、`custom`、`off` |
| `CPU_ZONE_TEMP` 等 | `custom` 模式下的热区伪装值，单位毫℃ |
| `CHARGING_TEMP_OFFSET` | 充电温度表安装期抬高量，单位 0.1°C，默认 `50`（+5°C） |
| `ENABLE_DAEMON` | 是否启用守护进程持续回写 |
| `DAEMON_INTERVAL` / `DAEMON_BURST_INTERVAL` / `DAEMON_BURST_DURATION` | 守护轮询间隔、开机爆发间隔与持续时间 |
| `DAEMON_COSA_INTERVAL` / `DAEMON_COSA_BOOT_DELAY` / `DAEMON_DATA_INTERVAL` | COSA 与数据文件周期处理 |
| `SchedAssist_Disable` 等调度模块开关 | `1` 关闭对应内核功能，`0` 不处理；见 `config/default.conf` 注释 |
| `Kgsl3d0_Max_Freq` / `Kgsl3d0_Min_Freq` | 高通 GPU 频率限制：`Max` / `Min` / 数值 / `>数值` / `<数值` |
| 联发科 GPU / GED / GPT 项 | `GPU`、`Force_LB_Enable`、`LB_New_Margin_*`、`GPT_Enable` 等，沿用 IMS_VAROS 含义 |
| `MTK_FPSGO_WIPE` | 开机阶段是否将 `/sys/kernel/fpsgo` 下文件清零 |
| `MTK_RESTART_POWERHAL` / `STOP_QLM` / `SODIUM_DEBUG` | 平台服务重启、QLM 停止、调试日志开关 |

完整注释见 [`config/default.conf`](config/default.conf)。

---

## 5. 诊断与故障排查

### 常用检查点

- `action.sh`：查看版本、元模块、温控模式、守护进程状态、挂载检查、最近日志、立即重新应用。
- 守护进程 PID：`/data/adb/ColorOS_Sodium/daemon.pid`
- 覆盖清单：`/data/adb/ColorOS_Sodium/overlay_manifest.txt`
- 挂载状态：`/data/adb/ColorOS_Sodium/mount_status.txt`

### 常见问题

| 现象 | 排查方向 |
| --- | --- |
| 安装中止并提示缺少元模块 | 先安装并启用 Magic Mount-rs / Hybrid Mount 等元模块并重启 |
| 安装中止并提示旧模块冲突 | 卸载或禁用 `IMS_VAROS`、`IMS`、`extreme_gt` 后重试 |
| `meta-overlayfs` 安装中止 | 设备存在 `my_product` 等 OPPO 专有分区，改用 Magic Mount-rs 或 Hybrid Mount |
| `action.sh` 显示挂载失败 | 用 `mount_check.log` 查看差异文件，确认元模块分区配置包含对应分区 |
| 设置一段时间后失效 | 确认 `ENABLE_DAEMON=1`，查看守护进程是否运行及 `sodium.log` |
| COSA 未清理 | 检查是否 arm64 且 `bin/sqlite3` 可执行；查看 `sodium.log` |
| 安装脚本报语法错误 | 确认下载的是最新 Release 压缩包，不要从有 CRLF 转换的环境自行打包脚本 |

---

## 6. 风险与已知限制

- **解除温控会提高发热与功耗**：`THERMAL_MODE=extreme` 会把多个热区伪装为低温，长期高负载可能造成机身过热、电池衰减或器件寿命缩短；建议先用 `balanced` 观察。
- **COSA 清理**会清空调度表并禁用部分组件，可能导致游戏助手侧边栏、插帧等官方功能异常；可用 `ENABLE_COSA_CLEAN=0` 关闭。
- **`meta-overlayfs` 无法挂载 OPPO 专有分区**；需要此类分区时必须更换元模块。
- 运行期直接写入 sysfs / proc 节点依赖内核接口存在且可写；原版通过 bind mount 伪造的 `/proc/perfmgr/...` 等特殊 ioctl 重定向已按要求移除，相关功能由其余节点与守护回写覆盖。
- `/data/vendor/pwr`、`/data/vendor/powerhal` 等数据分区配置不在元模块覆盖范围内；本模块只覆盖系统分区中的同名配置。
- 安装器不会修改或删除其它元模块的配置备份；卸载时自动追加到 Magic Mount / Hybrid Mount 的分区项不会自动移除，可在元模块配置中手动清理。
- `bin/sqlite3` 为 arm64 二进制；非 arm64 设备会跳过 COSA 数据库清理。

---

## 7. 卸载

在 KernelSU 管理器中卸载模块并重启。`uninstall.sh` 会：

- 停止守护进程；
- 从 `backup/props.bak` 恢复安装前的内存属性值；
- 恢复 `/data/system/refresh_rate_config.xml`（如有备份）；
- 当启用过 COSA 清理时，恢复 COSA 组件并清空其数据；
- 删除 `/data/adb/ColorOS_Sodium` 状态目录。

---

## 8. 仓库结构

```text
ColorOS_Sodium/
├── customize.sh          # 安装入口（KernelSU 安装器调用）
├── post-fs-data.sh       # 早期开机清理（不挂载）
├── post-mount.sh         # 挂载结果校验
├── service.sh            # 开机后期首次应用并启动守护进程
├── action.sh             # 附加程序：状态、挂载检查、立即重应用
├── uninstall.sh          # 卸载恢复
├── config/default.conf   # 默认配置
├── lib/
│   ├── common.sh         # 公共函数、节点写入、配置加载、挂载校验
│   ├── install.sh        # 安装期元模块检测与覆盖层生成
│   ├── patchers.sh       # XML / 文本配置改写
│   ├── scheduler.sh      # ColorOS 调度屏蔽
│   ├── thermal.sh        # 热区伪装与刷新率数据修正
│   ├── qualcomm.sh       # 高通运行期调优
│   ├── mtk.sh            # 联发科运行期调优
│   ├── cosa.sh           # COSA 清理与恢复
│   └── daemon.sh         # 守护进程
├── payloads/             # 覆盖配置模板（ORM / UAH / QCOM / MTK / ColorOS / D1x00）
├── bin/sqlite3           # arm64 sqlite3（COSA 清理）
├── docs/CHANGELOG.md     # 更新日志
├── module.prop
└── update.json
```

---

## 9. 致谢

- **IMS_VAROS**（作者 IMS·E·A）：调度屏蔽、平台运行期调优、COSA 清理与 `sqlite3` 二进制。
- **Scene / ExtremeGT**（作者 嘟嘟ski & SCENE）：温控配置改写、热区伪装、刷新率与充电配置。
- **KernelSU / Magic Mount-rs / Hybrid Mount** 社区。

本模块只做功能整合与重构，原始模块的版权与许可归原作者所有。
