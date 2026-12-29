# 联动实验室 · 智能宿舍自动化规则编排 App

<p><strong>HarmonyOS 5.0.5（API 17）· ArkTS · ArkUI · Stage 模型 · Preferences 本地持久化</strong></p>

“联动实验室”是《鸿蒙高级应用开发工程师认证》期末大作业的独立完成作品，选题为**主题三：联动实验室——智能宿舍自动化规则编排 App**。应用提供 Mock 环境调节、场景演练、自动化规则编排、设备联动、优先级冲突处理和执行日志，完全离线运行，不依赖真实硬件或云平台。

<table>
  <tr>
    <td align="center"><img src="docs/evidence/02-dashboard.jpeg" width="270" alt="联动总览"><br><sub>总览：场景、模拟环境与冲突摘要</sub></td>
    <td align="center"><img src="docs/evidence/03-dashboard-devices.jpeg" width="270" alt="设备与最近一次联动"><br><sub>四类设备与最近一次联动</sub></td>
    <td align="center"><img src="docs/evidence/04-rules.jpeg" width="270" alt="规则编排"><br><sub>规则编排：条件、动作、优先级</sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/evidence/05-rule-editor.jpeg" width="270" alt="规则编辑器"><br><sub>规则编辑器：最多 2 条件、4 动作</sub></td>
    <td align="center"><img src="docs/evidence/07-logs-priority-flip.jpeg" width="270" alt="执行日志"><br><sub>日志：优先级反转后的冲突判定</sub></td>
    <td align="center"><img src="docs/evidence/08-restart-restored.jpeg" width="270" alt="重启恢复"><br><sub>强制结束进程后重新打开仍恢复</sub></td>
  </tr>
</table>

## 功能清单

- **模拟环境**：温度 16–36℃、光照 0–1000 lx、人体存在开关；调整后点击“应用环境并执行联动”。
- **场景演练**：内置“夏夜有人”“明亮空房”“傍晚有人”三组场景。
- **规则编排**：新增、编辑、启用/停用、删除；1–2 个条件按 AND 组合；1–4 个动作；优先级 P1–P9。
- **确定性规则引擎**：优先级高者先执行，同级按列表顺序；同设备不同指令由先执行的动作占用，后执行者被压制并写入日志，原因会区分“更高优先”与“同优先级但先执行”。
- **四类设备**：照明灯、空调、风扇、窗帘；支持手动开关，灯亮度/空调目标温度/风扇档位可调。
- **可追溯日志**：保存环境快照、命中规则顺序、逐动作判定原因及设备前后变化，保留最近 30 条。
- **本地持久化**：规则、设备、环境和日志保存到 Preferences；结束进程后重新启动可恢复。
- **异常处理**：规则字段校验、范围校验、损坏快照回退、读取/保存失败提示及重试；保存操作串行化，避免旧快照覆盖新状态。

## 演示：一次可复现的冲突消解

1. 首次启动进入“傍晚有人”：26℃、250 lx、有人；照明灯初始关闭。
2. **R1 有人学习（P5）** 与 **R2 日光节电（P3）** 同时命中且都控制照明灯。
3. 默认 R1 先执行：开灯；R2 被标记为“与更高优先的‘有人学习’(P5) 冲突，本动作被压制”。
4. 在规则页编辑 R2，把优先级从 P3 提升到 P7 并保存。
5. 应用自动重新计算：R2 先执行，照明灯关闭，R1 被压制；日志中出现新的首条记录，旧记录保留。
6. 回到总览或直接强制结束进程并重新打开：R2=P7、照明灯关闭状态和日志均恢复。

默认规则：

| 编号 | 名称 | 条件 | 动作 | 优先级 |
| --- | --- | --- | --- | --- |
| R1 | 有人学习 | 有人 且 光照 < 300 lx | 照明灯开启 | 5 |
| R2 | 日光节电 | 光照 ≥ 200 lx | 照明灯关闭 | 3 |
| R3 | 高温制冷 | 有人 且 温度 ≥ 28℃ | 空调开启 | 5 |
| R4 | 高温通风 | 温度 ≥ 30℃ | 风扇开启 | 4 |
| R5 | 无人节能 | 无人 | 照明灯、空调、风扇关闭 | 6 |
| R6 | 强光遮阳 | 光照 ≥ 600 lx | 窗帘关闭 | 2 |

## 工程结构

```text
harmony-dorm-linkage/
├─ AppScope/                          应用包名、名称与图标
├─ entry/
│  ├─ src/main/ets/
│  │  ├─ model/Models.ets            领域类型与常量
│  │  ├─ model/Defaults.ets          默认规则、设备、场景和深拷贝
│  │  ├─ domain/RuleEngine.ets       校验、条件求值、规则排序、冲突处理
│  │  ├─ domain/SnapshotCodec.ets    快照校验、序列化、损坏回退
│  │  ├─ storage/AppRepository.ets   Preferences 读写封装
│  │  ├─ common/Formatters.ets       展示文本格式化
│  │  ├─ pages/Index.ets             三页签、编辑器、状态与事件
│  │  └─ entryability/EntryAbility.ets
│  ├─ src/test/                      12 条本机 Hypium 单元测试
│  └─ src/ohosTest/                  2 条设备端 Preferences 持久化测试
├─ docs/
│  ├─ 软件需求说明书.md
│  ├─ 测试报告.md
│  ├─ 演示脚本.md
│  └─ evidence/                      真实模拟器截图、测试输出
├─ build-profile.json5
├─ hvigorfile.ts
├─ oh-package.json5
└─ README.md
```

## 架构

```mermaid
flowchart LR
  UI[ArkUI 页面与规则编辑器] --> VM[Index 状态与事件处理]
  VM --> ENG[RuleEngine 纯函数规则引擎]
  VM --> REPO[AppRepository]
  REPO --> CODEC[SnapshotCodec 校验与序列化]
  REPO --> PREFS[(Preferences: dorm_linkage_store/snapshot)]
  VM --> FORMAT[Formatters 展示格式化]
  ENG --> FORMAT
```

**一次环境应用的执行链**：用户点场景或“应用环境并执行联动” → 更新 `env` → `evaluate(env, devices, rules)` 返回 `matchedRules`、`decisions`、`changes`、`nextDevices` 与计数 → 页面不可变更新状态并追加 `ExecutionRecord` → `AppRepository.save` 写入 Preferences → ArkUI 按状态重建页面。

核心实现入口：

- 规则与优先级：`entry/src/main/ets/domain/RuleEngine.ets` 的 `evaluate`、`ruleMatches`、`validateRule`。
- 数据校验与回退：`entry/src/main/ets/domain/SnapshotCodec.ets` 的 `parseSnapshot`、`validateSnapshot`、`serializeSnapshot`。
- 存储：`entry/src/main/ets/storage/AppRepository.ets` 的 `load`、`save`。
- 页面与保存队列：`entry/src/main/ets/pages/Index.ets` 的 `evaluateAndPersist`、`persist`、`saveEditor`、`toggleRule`、`deleteRule`。

## 开发与运行环境

| 项目 | 本机实际版本 |
| --- | --- |
| DevEco Studio | 5.0.13.230（build 233.14475.28.36.5013230） |
| HarmonyOS SDK | 5.0.5（API 17），ets 5.0.5.165 |
| 构建/依赖工具 | Hvigor 5.17.5、ohpm 5.0.19、Hypium 1.0.21 |
| 模拟器 | Huawei_Phone，HarmonyOS 5.0.5(17)，1260×2720，x86_64 |
| 应用包名/模块 | `com.happypjh.dormlinkage` / `entry` |

### 方式一：DevEco Studio

1. 启动 DevEco Studio，打开本目录 `harmony-dorm-linkage`。
2. 等待 Sync 完成；在 Device Manager 启动 HarmonyOS 5.0.5 手机模拟器。
3. 选择 `entry` 配置并 Run。如果本机 IDE 要求签名，可在 Project Structure 中开启自动签名；本项目命令行验证使用的模拟器可直接安装 unsigned HAP。

### 方式二：命令行（本机已实际验证）

以下 PowerShell 变量按本机安装路径设置，其他环境请改成自己的 DevEco Studio 安装目录：

```powershell
$env:DEVECO_SDK_HOME = 'D:\Program Files\Huawei\DevEco Studio\sdk'
$env:JAVA_HOME = 'D:\Program Files\Huawei\DevEco Studio\jbr'
$env:NODE_HOME = 'D:\Program Files\Huawei\DevEco Studio\tools\node'
$env:Path = "$env:NODE_HOME;$env:JAVA_HOME\bin;D:\Program Files\Huawei\DevEco Studio\tools\hvigor\bin;D:\Program Files\Huawei\DevEco Studio\tools\ohpm\bin;$env:Path"

ohpm install --all
hvigorw --mode module -p product=default -p module=entry@default assembleHap --analyze=normal --parallel --incremental --no-daemon
```

启动模拟器后安装并打开（本机模拟器连接为 `127.0.0.1:5555`）：

```powershell
$hdc = 'D:\Program Files\Huawei\DevEco Studio\sdk\default\openharmony\toolchains\hdc.exe'
& $hdc install -r 'entry\build\default\outputs\default\entry-default-unsigned.hap'
& $hdc shell aa start -a EntryAbility -b com.happypjh.dormlinkage -m entry
```

模拟器也可以用 DevEco Studio 的 Device Manager 启动。本次验证所用本机设备没有配置签名材料，`hdc install -r` 直接安装 `entry-default-unsigned.hap` 成功。

### 运行测试

**本机单元测试（12 条，Hypium）**

```powershell
hvigorw --mode module -p product=default -p module=entry@default test --no-daemon
```

结果：`Tests run: 12, Failure: 0, Error: 0, Pass: 12, Ignore: 0`。Hvigor 原始结果在 `entry/.test/default/intermediates/test/coverage_data/test_result.txt`（构建目录不提交）；完整命令输出留存见 [`docs/evidence/local-unit-test-output.txt`](docs/evidence/local-unit-test-output.txt)，按用例整理的可读摘要见 [`docs/evidence/local-unit-test-result.txt`](docs/evidence/local-unit-test-result.txt)。

**设备端持久化测试（2 条，ohosTest）**

```powershell
hvigorw --mode module -p product=default -p module=entry@ohosTest assembleHap --analyze=normal --parallel --incremental --no-daemon
& $hdc install -r 'entry\build\default\outputs\ohosTest\entry-ohosTest-unsigned.hap'
& $hdc shell aa force-stop com.happypjh.dormlinkage
& $hdc shell aa test -b com.happypjh.dormlinkage -m entry_test -s unittest OpenHarmonyTestRunner -s timeout 15000 -s class PreferencesPersistence
```

结果：`Tests run: 2, Failure: 0, Error: 0, Pass: 2, Ignore: 0`。原始输出见 [`docs/evidence/device-test-output.txt`](docs/evidence/device-test-output.txt)。

## 测试覆盖摘要

| 类别 | 用例（节选） | 结果 |
| --- | --- | --- |
| 正常 | 夏夜有人命中 3 条规则并按顺序动作；明亮空房由无人规则关闭设备 | 通过 |
| 边界 | 28℃ 命中/27.99℃ 不命中；光照 199/200/300 的规则变化；R2 调至 P7 后冲突反转；同级按顺序并写入对应原因 | 通过 |
| 异常 | 规则名/优先级/条件/动作/重复设备校验；非法环境抛出明确错误；损坏/非法快照回退；异常日志截断 | 通过 |
| 设备持久化 | 保存后重新创建 Repository 可恢复环境、设备、规则；损坏载荷回退默认值 | 通过 |
| 模拟器手动 | 新建/编辑/启停/删除规则、三场景切换、手动环境、强制结束进程重启恢复 | 通过 |

完整说明、每条用例和截图对应关系见 [`docs/测试报告.md`](docs/测试报告.md)。

## 截图与演示材料

所有截图均为 `hdc shell snapshot_display` 从运行中的 HarmonyOS 5.0.5 模拟器直接抓取：

- [`docs/evidence/01-final-fresh-install.jpeg`](docs/evidence/01-final-fresh-install.jpeg)：卸载后重新安装最终构建的首次启动界面，默认 6 条规则和“傍晚有人”场景。
- [`docs/evidence/02-dashboard.jpeg`](docs/evidence/02-dashboard.jpeg)：初始总览，默认 R1(P5)/R2(P3) 冲突。
- [`docs/evidence/03-dashboard-devices.jpeg`](docs/evidence/03-dashboard-devices.jpeg)：四类设备与最近一次联动。
- [`docs/evidence/06-rule-priority-updated.jpeg`](docs/evidence/06-rule-priority-updated.jpeg)：R2 提升为 P7 并提示规则已更新。
- [`docs/evidence/07-logs-priority-flip.jpeg`](docs/evidence/07-logs-priority-flip.jpeg)：R2(P7) 先执行关灯，R1(P5) 被压制；旧日志仍保留。
- [`docs/evidence/08-restart-restored.jpeg`](docs/evidence/08-restart-restored.jpeg)、[`docs/evidence/09-restart-devices.jpeg`](docs/evidence/09-restart-devices.jpeg)：强制结束进程重启后的总览与设备状态。
- [`docs/evidence/12-created-rule-list.jpeg`](docs/evidence/12-created-rule-list.jpeg)、[`docs/evidence/13-rule-disabled.jpeg`](docs/evidence/13-rule-disabled.jpeg)、[`docs/evidence/15-after-delete.jpeg`](docs/evidence/15-after-delete.jpeg)：新建、停用、删除规则。
- [`docs/evidence/16-summer-scenario.jpeg`](docs/evidence/16-summer-scenario.jpeg)、[`docs/evidence/17-custom-environment.jpeg`](docs/evidence/17-custom-environment.jpeg)：场景与自定义环境演练。
- [`docs/evidence/18-final-device-toggle.jpeg`](docs/evidence/18-final-device-toggle.jpeg)、[`docs/evidence/19-final-device-restart.jpeg`](docs/evidence/19-final-device-restart.jpeg)：最终构建回归——手动关闭照明灯后卡片即时刷新为 OFF；`aa force-stop` 重启后仍为 OFF，两张截图的 SHA-256 一致。
- 现场录屏脚本见 [`docs/演示脚本.md`](docs/演示脚本.md)。

### 动态演示录屏

- [`docs/demo.mp4`](docs/demo.mp4)：H.264、1260×2720、2 帧/秒、约 63.0 秒（126 帧）、无声，约 3.5 MB，可在浏览器、Windows 播放器或 DevEco Studio 外直接播放。
- [`docs/demo.gif`](docs/demo.gif)：同一段录屏的 420×907 轻量 GIF 版本（约 1.8 MB），方便在 README 中直接预览。
- 录制内容来自真实 Huawei_Phone 模拟器：启动应用并查看初始状态 → 向下查看设备 → 进入规则页编辑 R2 → 将优先级由 P3 调至 P7 并保存 → 查看日志中的生效/压制反转 → 执行 `aa force-stop` 后重新启动 → 核对规则仍为 P7、照明灯关闭 → 点击“夏夜有人”场景重新联动。录屏由 `hdc shell snapshot_display` 按约 0.5 秒间隔抓取的连续画面合成，没有重绘界面、替换页面或添加虚假操作，也没有配音和字幕。

## 文档

- [`docs/软件需求说明书.md`](docs/软件需求说明书.md)：功能范围、规则、数据模型、接口、页面、非功能和验收标准。
- [`docs/测试报告.md`](docs/测试报告.md)：14 条自动化测试和手动验收记录。
- [`docs/演示脚本.md`](docs/演示脚本.md)：约 3 分钟的录屏/现场演示步骤与预期现象。

## 已知限制

- 设备为 Mock；没有真实硬件、云平台、登录或在线多人协作。
- 规则动作只负责开关，档位/目标温度在总览手动调整；如需将数值动作写入规则，可扩展 `ActionCommand` 与动作编辑器。
- 日志截断为最近 30 条，未实现关系型历史检索。
- 应用不采集或上传任何个人数据。

## 作者

`happypjh`（独立完成）。仓库：<https://github.com/happypjh/harmony-dorm-linkage>
