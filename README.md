# 青屿温室

青屿温室是一个使用 HarmonyOS Stage 模型、ArkTS 和 ArkUI 开发的智能温室模拟控制台，对应课程主题三「智能场景规则编排与交互仿真系统」。

首次使用可按操作说明启动应用、发布采样并核对设备状态。[青屿温室使用说明](docs/使用说明.md)

## 联调验证视频

实测录屏展示网页发布采样、HarmonyOS 模拟器采样并回传，以及动态温室从晴热排风灌溉切换到阴雨补光的过程。

https://github.com/user-attachments/assets/a36b1650-d3d7-4b13-82ac-440636b5449c

## 1.3 手机控制台 · 雨后玻璃温室

HarmonyOS 控制台新增温室实景风格、环境读数卡片和场景切换栏。补光灯开启时切换到有灯光的温室画面，设备开关与运行数量随规则联动或手动操作更新。自动联动卡片显示最近一轮评估结果，包括规则匹配、设备切换和低优先级跳过数量。

| 阴雨低光 | 晴热干燥 |
| --- | --- |
| <img src="docs/screenshots/console-rainy-v13.jpeg" width="260" alt="阴雨低光时补光灯开启"> | <img src="docs/screenshots/console-sunny-v13.jpeg" width="260" alt="晴热干燥时排风扇与灌溉泵开启"> |

在 DevEco Studio 的 HarmonyOS 手机模拟器运行 `entry` 即可体验。进入控制台后点击场景预设，或向下滑到「电脑仿真平台」获取外部采样。[使用说明](docs/使用说明.md) · [验证记录](docs/验证记录.md)

## 动态温室

从电脑仿真台点「打开动态温室」。在「应用联动」模式，应用回传一轮采样后，场景会同步显示风扇转动、喷头水流和补光变化。切到「手动演示」即可直接操作三个开关，演示动作仅作用于当前页面。[排风与灌溉](docs/screenshots/greenhouse-ventilation.png) · [补光效果](docs/screenshots/greenhouse-grow-light.png)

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
