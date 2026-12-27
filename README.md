<div align="center">

<img src="store_assets/01_hero_banner_16x9.png" alt="哈气机 Hajimi Banner" width="100%" />

<br />

# 哈气机 · Hajimi

**面向 HarmonyOS NEXT 的沉浸式猫咪哈气自定义音板应用**

[![HarmonyOS NEXT](https://img.shields.io/badge/HarmonyOS_NEXT-API_24-FF6B2C?style=flat-square&logo=huawei&logoColor=white)](https://developer.huawei.com/)
[![ArkTS](https://img.shields.io/badge/ArkTS-ArkUI_V2-007DFF?style=flat-square)](https://developer.huawei.com/)
[![Devices](https://img.shields.io/badge/Devices-Phone%20%7C%20Tablet%20%7C%202in1-22C55E?style=flat-square)](#)
[![License: MIT](https://img.shields.io/badge/License-MIT-F59E0B?style=flat-square)](LICENSE)

*一按即哈，声浪全开 —— 硬件音频池零延迟触发、一镜到底互动舞台、毫秒级波形分段、自由连招编排与现场采音。*

</div>

---

## 界面预览

<table align="center">
  <tr>
    <td align="center" width="33%">
      <img src="store_assets/02_stage_interactive_9x16.png" alt="一按即哈 沉浸舞台" width="100%" />
      <br />
      <sub><b>沉浸舞台 · 一按即哈</b></sub>
    </td>
    <td align="center" width="33%">
      <img src="store_assets/03_combo_trimmer_9x16.png" alt="毫秒分段 自由连招" width="100%" />
      <br />
      <sub><b>毫秒分段 · 自由连招</b></sub>
    </td>
    <td align="center" width="33%">
      <img src="store_assets/04_record_library_9x16.png" alt="现场采音 自建音库" width="100%" />
      <br />
      <sub><b>现场采音 · 自建音库</b></sub>
    </td>
  </tr>
</table>

---

## 核心特性

- **一镜到底沉浸互动舞台**
  - 原生矢量绘制「圆头耄耋」橘白猫咪角色，支持待机呼吸/眨眼/抖耳、长按蓄力递增微颤、爆发压耳缩圆头、双层声波冲击环与定向喷气气流微动效。
  - 完整手势状态机：**轻点瞬发** + **长按无缝循环** + **松手爆发收尾**，支持原地连续压缩展开自定义槽位与一键切换预设。
- **硬件音频池零延迟引擎（Native SoundPool + 离线 WAV 烘焙）**
  - 告别 JS 线程混音卡顿与电子杂音：基于 `@kit.MediaKit` `SoundPool` 构建低延迟硬件播放池，搭配离线 PCM/WAV 淡入淡出防爆音烘焙与冷启动预加载队列，确保首次点按零丢音。
- **音库与毫秒级波形分段一体化**
  - 内置 12 段精选经典原声分类音板，点击音块右上角剪辑图标即可原地展开波形分段器，自由微调 `Start / End` 毫秒切点、`Crossfade` 循环淡化与触发模式，修改实时热烘焙并持久化实装。
- **自由连招编排器**
  - 支持长按卡片拖拽排序、单步倍速与重复次数调节、静音蓄力停顿插入、循环试听与个人连招预设保存。
- **现场采音与本地音源导入**
  - 支持通过 `@kit.CoreFileKit` 系统文件选择器导入本地 `WAV / MP3 / M4A / AAC / OGG` 音频；
  - 支持通过 `@kit.AudioKit` `AudioCapturer` 进行最长 15 秒 44.1kHz 麦克风实时采音（带 12 柱实时电平条、首尾静音自动裁切与 88% 峰值音量归一化），入库后自动同步至舞台、音库、分段与连招全链路。
- **遵循 HarmonyOS NEXT 通用 UX 与视觉规范**
  - 完整支持 **浅色「雪域灰」 / 深色「纯黑」 / 跟随系统** 双态语义色板、原生 `HdsTabs` 悬浮胶囊导航、`SymbolGlyph` 动效图标、等宽数字（`tnum`）、沉浸边缘光效与分屏断点自适应。

---

## 技术栈与项目结构

- **系统与模型**：HarmonyOS NEXT Stage 模型（`compatibleSdkVersion: 6.1.0(23)` / `targetSdkVersion: 6.1.1(24)`）
- **UI 框架**：ArkTS + ArkUI 状态管理 V2（`@ComponentV2`、`@ObservedV2`、`@Trace`、`@Computed`、`@Monitor`）+ `@kit.UIDesignKit`（`HdsTabs`）
- **音频与系统能力**：`@kit.MediaKit`（`SoundPool`）、`@kit.AudioKit`（`AudioCapturer`）、`@kit.CoreFileKit`（`DocumentViewPicker` / `fs`）、`@kit.ArkData`（`preferences`）、`@kit.SensorServiceKit`（震动反馈）

```text
Hajimi/
├── AppScope/                          # 应用全局配置与分层应用图标 (1024×1024)
├── entry/
│   └── src/main/
│       ├── ets/
│       │   ├── components/            # 互动大猫咪舞台、动态情绪极光背景
│       │   ├── data/                  # 默认音库元数据、分类与预设配置
│       │   ├── engine/                # SoundPool 音频引擎、WAV 烘焙、麦克风录音、震动反馈
│       │   ├── entryability/          # EntryAbility 生命周期、主题模式与音频冷启动预热
│       │   ├── model/                 # V2 响应式状态模型与持久化数据结构
│       │   ├── pages/                 # 主入口 Index、舞台、连招、音库与分段、设置页
│       │   ├── utils/                 # 沉浸光感缓存与安全兜底工具
│       │   └── viewmodel/             # 音库分段与连招编排 MVVM ViewModel
│       └── resources/
│           ├── base/                  # 浅色语义色板、字号圆角间距 Token、字符串与图标
│           ├── dark/                  # 深色暗夜语义色板
│           └── rawfile/sounds/        # 内置 12 段 WAV 原始音频与 manifest.json
├── store_assets/                      # 应用市场宣传大图 (16:9 横版 + 9:16 竖版)
├── build-profile.json5                # 工程构建配置（开源脱敏模板）
└── hvigorfile.ts                      # Hvigor 构建脚本
```

---

## 快速开始

### 1. 环境准备

- **DevEco Studio**：支持 HarmonyOS NEXT API 23 / 24 的最新版本
- **运行设备**：HarmonyOS NEXT 真机（手机 / 平板）或 DevEco Studio 本地 Emulator

### 2. 克隆并打开工程

```bash
git clone https://github.com/FlandrasYiMa/Hajimi.git
```

使用 **DevEco Studio** 打开 `Hajimi` 根目录，等待 `ohpm` 与 `hvigor` 同步完成。

### 3. 配置调试签名（真机运行）

开源仓库中的 `build-profile.json5` 已对个人签名信息脱敏。真机运行前请在 DevEco Studio 中：

1. 打开 `File` → `Project Structure` → `Project` → `Signing Configs`；
2. 勾选 `Automatically generate signature` 并登录华为开发者账号生成本地调试证书；
3. 点击右上角 **Run (`entry`)** 即可编译安装至真机体验。

> 命令行打包示例：`hvigorw --mode module -p product=default -p buildMode=debug assembleHap --no-daemon`

---

## 贡献指南

欢迎提交 Issue 反馈问题或发起 Pull Request 改进功能！详细协作规范请查阅 [CONTRIBUTING.md](CONTRIBUTING.md)。

---

## 版权与免责声明

1. 本仓库全部源代码依据 [MIT License](LICENSE) 开源。
2. `entry/src/main/resources/rawfile/sounds/` 中附带的猫咪语音切片素材仅用于 **HarmonyOS 音频开发技术学习、交互演示与个人娱乐交流**，原始素材版权归原作者所有。如涉及版权问题，请通过 Issue 联系我们立即移除。

---

## License

Copyright © 2026 [FlandrasYiMa](https://github.com/FlandrasYiMa).  
Released under the [MIT License](LICENSE).
