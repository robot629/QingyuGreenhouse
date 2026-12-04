# 青屿温室

青屿温室是一个使用 HarmonyOS Stage 模型、ArkTS 和 ArkUI 开发的智能温室模拟控制台，对应课程主题三「智能场景规则编排与交互仿真系统」。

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

## 本机仿真平台

在项目根目录执行 `node simulator/server.mjs` 启动服务，再在另一个终端执行 `node simulator/demo.mjs` 验证四个场景的采样、规则计算和设备回传。也可通过 HDC 反向端口转发，直接让 HarmonyOS 手机模拟器调用该服务。[平台运行与联调说明](docs/本机仿真平台.md)

## 如何验证

[![自动验证](https://github.com/robot629/QingyuGreenhouse/actions/workflows/verify.yml/badge.svg?branch=main)](https://github.com/robot629/QingyuGreenhouse/actions/workflows/verify.yml)

在 [GitHub Actions](https://github.com/robot629/QingyuGreenhouse/actions/workflows/verify.yml) 打开对应提交的验证记录，即可查看测试日志。也可以克隆仓库，在 Node.js 22.15 或更新版本上运行同一组测试，无需安装项目依赖。

```powershell
git clone https://github.com/robot629/QingyuGreenhouse.git
cd QingyuGreenhouse
node --test tests/engine.test.mjs tests/preferences.test.mjs tests/simulator.test.mjs
```

预期 17 项通过。用例覆盖联动条件和规则优先级、用临时文件模拟 Preferences 保存和恢复，以及通过本机 HTTP 验证采样与设备状态回传。HarmonyOS 界面和真 Preferences 重启恢复可用 DevEco 模拟器按「演示流程」复现，实测截图和日志见「模拟器实测」与验证记录。

- [软件需求说明书](docs/软件需求说明书.md)
- [验证记录](docs/验证记录.md)
- [华为 DevEco Studio 命令行构建文档](https://developer.huawei.com/consumer/cn/doc/doccenter-deveco-studio/ide-command-line-building-app/)
