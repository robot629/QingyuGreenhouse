# 青屿温室

青屿温室是一个使用 HarmonyOS Stage 模型、ArkTS 和 ArkUI 开发的智能温室模拟控制台，对应课程主题三「智能场景规则编排与交互仿真系统」。

首次使用可按操作说明启动应用、发布采样并核对设备状态。[青屿温室使用说明](docs/使用说明.md)

## 三端界面与联调实测

手机首页可直接采样，回传成功后「电脑仿真平台」下方显示本次编号。采集页按发布时间绘制三组读数的变化。动态温室可全屏观察风扇、喷淋和补光，橙色标注表示设备已开启。

| 实测场景 | 手机控制台 | 数据采集 | 动态温室 |
| --- | --- | --- | --- |
| 晴热干燥 `40370bcb` | [查看手机](docs/interface/console-sunny.jpeg) | [发布](docs/interface/platform-published.png) · [回传](docs/interface/platform-sunny.png) | [排风、灌溉](docs/interface/scene-sunny.png) |
| 阴雨低光 `b8e67eaf` | [查看手机](docs/interface/console-rainy.jpeg) | [回传](docs/interface/platform-rainy.png) | [补光](docs/interface/scene-rainy.png) |

<img src="docs/interface/console-sunny.jpeg" width="21%" alt="手机显示两台设备运行"> <img src="docs/interface/scene-sunny.png" width="75%" alt="同一轮次在动态温室中的排风和灌溉">

[规则优先级](docs/interface/rules.jpeg) · [组合条件](docs/interface/rule-editor.jpeg) · [规则预演](docs/interface/rule-preview.jpeg) · [环境趋势](docs/interface/trend.jpeg) · [执行记录](docs/interface/logs.jpeg)

## 联调验证视频

### 新版三端实录

左侧是浏览器中的数据采集页和动态温室，右侧是 HarmonyOS 手机模拟器。视频约 61 秒，点击「采样并回传」后，可对照手机按钮左侧和网页上的采样编号。

https://github.com/user-attachments/assets/0b49bf70-3301-4262-8c02-3199e4158923

| 时间 | 操作与结果 |
| --- | --- |
| 00:00–00:12 | 网页发布晴热干燥，手机读取 34 °C、28%、6400 lx，按规则回传设备状态 |
| 00:12–00:25 | 核对编号 `14b28a17`，打开动态温室，隐藏标注观察风扇和喷头 |
| 00:25–00:38 | 改发阴雨低光，手机读取 23 °C、68%、1100 lx，回传编号为 `b656fb7a` |
| 00:38–00:43 | 风扇与水泵停止，手机插画和温室场景同步亮灯 |
| 00:43–01:01 | 在手机查看温度趋势和三条设备动作记录，返回控制台核对状态 |

每次发布都会生成新编号。上方截图和两段视频分别录自不同轮次，请在同一轮内对照编号。

### 原版联调实录

以下视频和同轮次截图保留了改版前的操作过程。新版把「采样并回传」移到了首页读数下方。

在 HarmonyOS 5.0.5（API 17）模拟器运行青屿温室 1.3.0。左侧是电脑仿真台和动态温室，右侧是实际运行的手机应用。视频约 55 秒，包含两轮完整的采样与回传。

https://github.com/user-attachments/assets/a36b1650-d3d7-4b13-82ac-440636b5449c

| 时间 | 可核对的操作与结果 |
| --- | --- |
| 00:03–00:21 | 网页发布晴热干燥。手机点「采样并回传」，网页出现三阶段时间及设备结果 |
| 00:21–00:27 | 打开动态温室，风扇转动、喷头出水，补光灯关闭 |
| 00:27–00:45 | 网页发布阴雨低光，手机读取第二轮并更新设备状态 |
| 00:45–00:55 | 动态温室停风停泵、开启补光，手机端同时显示补光灯运行中 |

### 平台与手机应用的连接

```mermaid
flowchart LR
  Web[电脑浏览器] -->|发布读数| Server[Node.js 仿真服务<br/>电脑 127.0.0.1:8787]
  Phone[HarmonyOS 应用<br/>采样 · 执行规则 · 保存结果] <-->|HDC 反向转发<br/>读取采样与回传设备状态| Server
  Server -->|按采样 ID 返回进度和状态| Web
  Server -->|最近确认的读数与设备结果| Canvas[动态温室 Canvas]
```

下图取自录屏时的复测。浏览器发布晴热干燥后等待应用读取。手机点击「采样并回传」后，网页用同一个采样 ID `6b95ac86` 显示发布时间、应用采样时间和设备回传时间。

| 网页已发布，手机尚未读取 | 同一轮已读取并回传 |
| --- | --- |
| [![晴热采样 6b95ac86 等待回传](docs/demo/platform-published.png)](docs/demo/platform-published.png) | [![晴热采样 6b95ac86 完成回传](docs/demo/platform-applied.png)](docs/demo/platform-applied.png) |

### 回传后的动态温室

动图剪自上面的实测视频。晴热轮次中，扇叶转动、喷头落水。阴雨轮次确认后，两者停止，苗床上方亮起补光。[查看动图原件](docs/demo/dynamic-greenhouse.gif)

![动态温室实录，晴热排风灌溉与阴雨低光补光](docs/demo/dynamic-greenhouse.gif)

| 录屏实测轮次 | 温度 / 土壤湿度 / 光照 | 网页与手机一致的设备状态 | 对照截图 |
| --- | --- | --- | --- |
| 晴热干燥 `6b95ac86` | 34 °C / 28% / 6400 lx | 排风开、灌溉开、补光关 | [手机](docs/demo/console-sunny.jpeg) · [温室](docs/demo/scene-sunny.png) |
| 阴雨低光 `c6656f63` | 23 °C / 68% / 1100 lx | 排风关、灌溉关、补光开 | [手机](docs/demo/console-rainy.jpeg) · [温室](docs/demo/scene-rainy.png) |

### 亲自复现

1. 在项目根目录运行 `node simulator/server.mjs`，打开 [电脑仿真台](http://127.0.0.1:8787/) 和 [动态温室](http://127.0.0.1:8787/greenhouse/) 两个页面。
2. 在 DevEco Studio 启动 HarmonyOS 手机模拟器，运行 `entry`。用 `hdc list targets` 确认已连接，再执行 `hdc rport tcp:8787 tcp:8787`。
3. 在网页发布「晴热干燥」，观察「应用采样」「设备回传」处于等待状态。在手机控制台找到「电脑仿真平台」，点击「采样并回传」。
4. 回到网页核对同一采样 ID 的三个时间和设备状态，再到动态温室的「应用联动」模式查看效果。用「阴雨低光」重复一轮，对比风扇、喷头和补光变化。

无模拟器时，可以用仓库的命令行客户端驱动同一仿真台，或在动态温室切换到「手动演示」操作设备。 [本机联调和命令行复现说明](docs/本机仿真平台.md)

## 早期界面存档 · 雨后玻璃温室

HarmonyOS 控制台新增温室实景风格、环境读数卡片和场景切换栏。补光灯开启时切换到有灯光的温室画面，设备开关与运行数量随规则联动或手动操作更新。自动联动卡片显示最近一轮评估结果，包括规则匹配、设备切换和低优先级跳过数量。

| 阴雨低光 | 晴热干燥 |
| --- | --- |
| <img src="docs/screenshots/console-rainy-v13.jpeg" width="260" alt="阴雨低光时补光灯开启"> | <img src="docs/screenshots/console-sunny-v13.jpeg" width="260" alt="晴热干燥时排风扇与灌溉泵开启"> |

在 DevEco Studio 的 HarmonyOS 手机模拟器运行 `entry` 即可体验。进入控制台后点击场景预设，或通过「电脑仿真平台」获取外部采样。[使用说明](docs/使用说明.md) · [验证记录](docs/验证记录.md)

## 1.2 新增功能

- **浏览器仿真台**提供五种预设和自定义整数读数，可针对单个条件、等值阈值和规则组合设计测试。
- **联调进度**按采样 ID 显示发布、读取与回传时间，并保留最近 12 轮采样及各自的设备结果。
- **回传恢复**在发送设备状态前将结果保存到 Preferences。网络故障后，可在应用「控制台」重发同一轮结果，包含应用重启后的恢复。

## 1.1 新增功能

- **多条件规则**支持每条规则最多 3 个触发条件，可选「全部满足」或「任一满足」。
- **规则预演**可用当前读数或预设场景试算。结果逐条显示条件命中、优先级覆盖原因和预计设备状态，设备及存档保持当前状态。
- **环境趋势**提供温度、湿度和光照的采样柱图，支持查看最近 12 或 48 次的最低值、平均值与最高值。
- 从 1.0 升级时自动保留设备、规则及执行记录。新版本采样会进入趋势历史。

## 功能

- 控制台查看温度、土壤湿度、光照和三台设备的开关状态，可手动控制排风扇、灌溉泵和补光灯。
- 选择「晴热干燥」「阴雨低光」「日常环境」，或使用滑块输入自定义读数。每次采样都会自动评估启用的规则。
- 可连接电脑端仿真平台，读取平台采样并回传规则计算后的设备状态。独立运行时也可直接使用应用内置模拟。
- 支持新增、编辑、停用、删除、调整规则优先级，以及用当前读数手动评估。每次评估中，同一设备只执行排序最靠前的匹配规则。
- 记录模拟采样、自动联动、手动控制与规则配置。通过 Preferences 保存读数、设备状态、规则和最近 60 条记录。

## 开发环境与运行

- DevEco Studio 5.0.13.240，HarmonyOS SDK 5.0.5（API 17），最低兼容 API 12。
- ArkTS、ArkUI、Ability Kit、ArkData Preferences。源码无第三方运行依赖。
- 在 DevEco Studio 打开含有 `build-profile.json5` 的项目根目录。等待同步完成，选择 `entry` 和 HarmonyOS 手机或模拟器，再点击 Run。真机调试签名可在 DevEco 的 **Project Structure → Signing Configs** 配置。DevEco 自带手机模拟器可以直接运行调试。
- 命令行也可在项目根目录运行 `hvigorw assembleHap --mode module -p product=default -p buildMode=debug --no-daemon`。构建产物位于 `entry/build/default/outputs/default/`。

## 演示流程

1. 初次打开时，默认温度为 24 °C、土壤湿度为 54%、光照为 4200 lx，三台设备关闭。
2. 点「晴热干燥」，读数改为 34 °C、28%、6400 lx，风扇和灌溉泵开启。点「阴雨低光」，风扇和泵关闭，补光灯开启。
3. 在「规则」新建「高温关风」，条件设为温度 ≥ 30 °C、排风扇关闭。将其移到第一位，再点「晴热干燥」。风扇保持关闭，「记录」出现低优先级被跳过的条数。
4. 手动打开补光灯，退出应用进程后重新打开。核查补光灯、规则顺序、读数及记录继续存在。返回控制台点击「日常环境」，补光灯由规则关闭。

## 模拟器实测

在 Huawei Phone 模拟器（HarmonyOS 5.0.5，API 17）中完成应用安装、平台读数联动、设备状态回传和应用进程重启恢复。晴热场景下，排风扇和灌溉泵开启，补光灯关闭。

| 平台采样与回传 | 进程重启后恢复 | 执行记录 |
| --- | --- | --- |
| [控制台截图](docs/screenshots/platform-console.jpeg) | [恢复结果截图](docs/screenshots/restored-console.jpeg) | [执行记录截图](docs/screenshots/execution-records.jpeg) |

[查看模拟器运行演示](docs/screenshots/emulator-demo.gif)。画面来自模拟器实测过程的连续截屏，展示日常场景、平台晴热采样、规则列表和执行记录。

### 1.1 版本实测

| 多条件表单 | 晴热场景预演 | 采样趋势 |
| --- | --- | --- |
| [编辑与条件组合](docs/screenshots/compound-rule-editor.jpeg) | [预计状态与逐项判断](docs/screenshots/rule-preview.jpeg) | [温度柱图与统计](docs/screenshots/trend-history.jpeg) |

在「规则」中编辑一条规则，添加第二个条件并选「任一满足」。保存后打开「规则预演」，在场景列表中切换读数即可核对模拟结果。回到「控制台」执行不同场景的采样，「趋势」会按采样顺序显示读数和统计。

### 1.2 版本实测

在浏览器发布 32 °C、60%、4201 lx，自定义采样由 API 17 模拟器读取。首次回传模拟失败，关闭应用进程后重开并重发，网页显示排风扇开启，灌溉泵和补光灯关闭，趋势样本数量保持一致。[浏览器仿真台](docs/screenshots/simulator-dashboard.png) · [重启后的重发入口](docs/screenshots/platform-delivery-retry.jpeg)

## 本机仿真平台

在项目根目录执行 `node simulator/server.mjs`，用浏览器打开 [本机仿真台](http://127.0.0.1:8787/)。发布采样后，在通过 HDC 转发端口的 HarmonyOS 模拟器中点「采样并回传」，即可看到网页中的进度与设备状态。没有模拟器时，可在另一个终端运行 `node simulator/demo.mjs`，验证五个场景的采样、规则计算和回传。[平台运行与联调说明](docs/本机仿真平台.md)

## 如何验证

[![自动验证](https://github.com/robot629/QingyuGreenhouse/actions/workflows/verify.yml/badge.svg?branch=main)](https://github.com/robot629/QingyuGreenhouse/actions/workflows/verify.yml)

在 [GitHub Actions](https://github.com/robot629/QingyuGreenhouse/actions/workflows/verify.yml) 打开对应提交的验证记录，即可查看测试日志。也可以克隆仓库，在 Node.js 22.15 或更新版本上运行同一组测试，无需安装项目依赖。

```powershell
git clone https://github.com/robot629/QingyuGreenhouse.git
cd QingyuGreenhouse
node --test tests/engine.test.mjs tests/preferences.test.mjs tests/simulator.test.mjs
```

预期 32 项通过，用例覆盖组合规则、预演、趋势统计、旧存档迁移、仿真台接口、动态温室状态和待回传结果恢复。HarmonyOS 界面和 Preferences 重启恢复可用 DevEco 模拟器复现，实测结果见「模拟器实测」与验证记录。

- [软件需求说明书](docs/软件需求说明书.md)
- [验证记录](docs/验证记录.md)
- [华为 DevEco Studio 命令行构建文档](https://developer.huawei.com/consumer/cn/doc/doccenter-deveco-studio/ide-command-line-building-app/)
