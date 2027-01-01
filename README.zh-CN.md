<div align="center">

# StatusScreen

**一款专为 Apple Silicon 打造的超轻量、低功耗原生 macOS 菜单栏监控工具，聚焦 CPU、GPU、内存、硬盘与温度。**

[English](README.md) · [简体中文](README.zh-CN.md)

[![macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-007AFF?style=flat-square&logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Universal Binary](https://img.shields.io/badge/架构-Universal%20(arm64%20%2B%20x86__64)-34C759?style=flat-square)](https://developer.apple.com/silicon/)
[![Swift 6](https://img.shields.io/badge/技术栈-SwiftUI%20%2B%20AppKit%20%2B%20C-F05138?style=flat-square&logo=swift&logoColor=white)](https://swift.org)
[![License: MIT](https://img.shields.io/badge/开源协议-MIT-blue?style=flat-square)](LICENSE)

<br/>

<img src="docs/images/showcase.png" alt="StatusScreen 界面预览" width="760"/>

</div>

---

## 项目亮点

在 MacBook Pro 或 Mac mini 上运行高负载编译、本地大模型、Docker 或图形渲染任务时，随时掌握 CPU、GPU、内存与核心温度至关重要——同时又不能让监控工具本身拖慢电脑或耗干电池。

**StatusScreen** 基于纯原生 **Swift + SwiftUI + AppKit + C（IOKit / AppleSMC）** 打造，界面采用类 iStat Menus 7 的深石墨磨砂玻璃风格，零 Electron 开销：

- **极简顶部菜单栏**：高清 Retina 绘制的 **`CPU · GPU · MEM · TMP (°C)`**（可选开启 **`SSD`**）等宽数字，无横向抖动，自动适配系统深浅色菜单栏。
- **自动跟随系统语言**：原生支持 **简体中文 / English** 自动切换，遵循 macOS 系统语言与「系统设置 → 语言与地区」单应用语言偏好。
- **智能分区点击**：点击 `CPU / GPU / TMP` 打开 **CPU & GPU**，点击 `MEM` 打开 **内存**，点击 `SSD` 打开 **硬盘**。
- **120Hz GPU 流体圆环动画**：所有环形表盘（逐核圆环、GPU 四联环、内存压力环与三色分段环、磁盘容量环）均基于 CoreAnimation `CAShapeLayer` + `CASpringAnimation` GPU 硬件加速，数值涨落如 U 形管液体般顺滑流畅，不消耗 CPU 做软件光栅化。
- **Apple Silicon 原生硬件遥测**（已在 Apple M5 实测验证，支持 M1–M5 及 Intel Mac）：
  - **CPU**：User / System 离散堆叠柱状历史图、单行紧凑排列的全核心占用圆环（能效核 / 超级核·性能核）、AppleSMC 真实核心温度（`°C`）、平均负载、运行时间及 Top 5 高负载进程。
  - **GPU**：Device / Renderer 占用率、显存活跃占比与已分配容量、GPU 核心温度（`°C`）与核心数。
  - **内存**：压力大环 + 内存三色分段大环（应用 / 联动 / 压缩），完整构成明细（含文件缓存与交换空间）以及带原生应用图标的 Top 8 内存进程。
  - **硬盘**：内置及外置可写磁盘容量环形表盘、经典上下双向 **读取（上）/ 写入（下）** 实时柱状图与峰值速率、以及基于 `proc_pid_rusage` 的实时进程磁盘 **R / W** 读写列表。
- **置顶悬浮窗模式**：点击右上角图钉图标即可将面板固定为置顶悬浮窗，跑压测或渲染时随时盯屏。

<div align="center">
  <img src="docs/images/menubar.png" alt="菜单栏预览" width="440"/>
</div>

---

## 实测极低功耗（出差拔电放心常驻）

在 **Apple M5 MacBook Pro** 上使用 macOS 原生 `top` 实测（弹窗收起、菜单栏常驻）：

| 实测指标 | 常驻数值 |
| :--- | :--- |
| **能耗影响 (`POWER`)** | **`0.0 – 0.4`** |
| **CPU 占用 (`%CPU`)** | **`0.0% – 0.4%`**（单颗能效核） |
| **空闲唤醒 (`IDLEW`)** | **`0`** |
| **物理内存 (`MEM`)** | **`约 14 MB`** |

核心省电工程设计：
- **收起即极简采样**：弹窗关闭时仅采集菜单栏可见项，完全跳过进程表（`libproc`）扫描与 SwiftUI 界面刷新；显示数字未变化时不重绘菜单栏图像。
- **轻量 IOKit 与 SMC 缓存**：启动时枚举缓存一次 SMC 键，后台极简温度采样仅耗时 `~1.1–1.5 ms`；GPU 仅读取 ~300 字节的 `PerformanceStatistics` 属性。
- **能效核调度与定时器合并**：后台采样运行于 `.background` QoS 并配置 `400 ms` 定时器合并容差。
- **拔电 / 低电量自动降频**：使用电池或开启低电量模式时自动拉长后台刷新间隔。
- **息屏 / 休眠彻底停表**：监听 `NSWorkspace` 休眠与息屏通知，合盖或息屏后 0 唤醒、0 耗电。

---

## 本地构建与安装

环境要求：**macOS 14.0+** 及 Xcode Command Line Tools（`xcode-select --install`），无需安装完整版 Xcode。

```bash
# 1. 克隆仓库
git clone https://github.com/GuoSuiming/status-screen.git
cd status-screen

# 2. 运行硬件桥接单元测试
swift test --enable-swift-testing --disable-xctest

# 3. 构建通用架构 .app 与 .dmg 安装包（同时支持 Apple Silicon 与 Intel）
./scripts/build_dmg.sh

# 4. 直接启动，或将 dist/StatusScreen.app 拖入 /Applications
open dist/StatusScreen.app
```

> **跨设备拷贝提示**：如将未公证的自编译版本拷贝到另一台 Mac（如 Mac mini）首次打开被系统拦截，在终端执行一次解除隔离属性即可：
> ```bash
> xattr -cr /Applications/StatusScreen.app && open /Applications/StatusScreen.app
> ```

---

## 目录结构

```text
status-screen/
├── Package.swift
├── Sources/
│   ├── CSMCBridge/                   # AppleSMC (80B 结构体)、IOHID 兜底与 libproc C 桥接层
│   └── StatusScreen/
│       ├── App/                      # 应用入口、菜单栏控制器与置顶悬浮窗管理
│       ├── MenuBar/                  # 高分屏 CoreGraphics 菜单栏绘制引擎
│       ├── Telemetry/                # CPU / GPU / 内存 / SMC 温度 / 进程采集与低功耗调度器
│       └── UI/                       # SwiftUI + CAShapeLayer 流体圆环与深色磨砂详情面板
├── Tests/StatusScreenTests/          # Swift Testing 硬件桥接与低延迟单元测试
├── scripts/
│   ├── build_app.sh                  # 本机快速构建发布版 .app
│   ├── build_dmg.sh                  # 通用架构（arm64 + x86_64）.dmg 打包脚本
│   └── generate_icon.swift           # 程序化生成 macOS AppIcon.icns 应用图标
└── docs/images/                      # 高清 Retina 界面截图
```

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。
