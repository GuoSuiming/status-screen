<div align="center">

# StatusScreen

**An ultra-lightweight, low-power native macOS menu bar monitor for CPU, GPU, Memory, Disks & Temperature — built for Apple Silicon.**

[English](README.md) · [简体中文](README.zh-CN.md)

[![macOS 14+](https://img.shields.io/badge/macOS-14.0%2B-007AFF?style=flat-square&logo=apple&logoColor=white)](https://www.apple.com/macos/)
[![Apple Silicon & Intel](https://img.shields.io/badge/Arch-Universal%20(arm64%20%2B%20x86__64)-34C759?style=flat-square)](https://developer.apple.com/silicon/)
[![Swift 6](https://img.shields.io/badge/Swift-SwiftUI%20%2B%20AppKit%20%2B%20C-F05138?style=flat-square&logo=swift&logoColor=white)](https://swift.org)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue?style=flat-square)](LICENSE)

<br/>

<img src="docs/images/showcase.png" alt="StatusScreen Showcase" width="760"/>

</div>

---

## Why StatusScreen?

Running heavy compilers, local LLMs, Docker, or GPU workloads on a MacBook Pro or Mac mini makes you want instant visibility into CPU, GPU, Memory, and thermal headroom — without draining battery or paying for bloated Electron monitors.

**StatusScreen** is written in pure **Swift + SwiftUI + AppKit + C (IOKit / AppleSMC)** with a clean dark-graphite aesthetic inspired by iStat Menus 7:

- **Minimal Menu Bar Readout**: Crisp Retina-rendered **`CPU · GPU · MEM · TMP (°C)`** (plus optional **`SSD`**) with monospaced digits (zero horizontal jitter) and automatic light/dark menu bar adaptation.
- **Automatic System Language**: Follows macOS system language automatically (**English** & **简体中文**), including per-app language overrides in System Settings.
- **Smart Click Routing**: Click `CPU / GPU / TMP` to open **CPU & GPU**, `MEM` to open **Memory**, or `SSD` to open **Disks**.
- **Silky 120Hz GPU-Accelerated Fluid Rings**: All circular gauges (per-core rings, GPU 4-ring cluster, Memory Pressure & 3-color donut ring, Volume capacity rings) are driven by CoreAnimation `CAShapeLayer` + `CASpringAnimation`, gliding smoothly like liquid in a U-tube with zero CPU software rasterization.
- **Apple Silicon Native Telemetry** (tested on Apple M5, works across M1–M5 & Intel):
  - **CPU**: Stacked User/System vertical bar history, single-row per-core utilization rings (Efficiency vs Performance/Super cores), real AppleSMC die temperature (`°C`), load averages, uptime, and Top 5 CPU processes.
  - **GPU**: Device / Renderer utilization, GPU memory ratio & allocated bytes, GPU die temperature (`°C`), and Metal core count.
  - **Memory**: Dual large circular gauges (`PRESSURE` + 3-segment `MEMORY` ring for App / Wired / Compressed), full breakdown (App / Wired / Compressed / Free / Cached / Swap), and Top 8 Memory processes with cached native app icons.
  - **Disks**: Writable mounted volume capacity rings (`Macintosh HD` & external drives), iconic bipolar **Read (up) / Write (down)** throughput bar graph with peak speed readouts, and live per-process Disk **R / W** activity via `proc_pid_rusage`.
- **Detachable Floating HUD**: Pin the popover into an always-on-top floating window while benchmarking or running sustained workloads.

<div align="center">
  <img src="docs/images/menubar.png" alt="Menu Bar Preview" width="440"/>
</div>

---

## Built for All-Day Battery Life

Measured live via macOS `top` on an **Apple M5 MacBook Pro** (popover closed, menu bar active):

| Metric | Measured Idle Value |
| :--- | :--- |
| **Energy Impact (`POWER`)** | **`0.0 – 0.4`** |
| **CPU Usage (`%CPU`)** | **`0.0% – 0.4%`** (single Efficiency core) |
| **Idle Wakeups (`IDLEW`)** | **`0`** |
| **Memory Footprint (`MEM`)** | **`~14 MB`** |

How it stays practically invisible on battery:
- **Closed-Popover Low-Power Mode**: Only samples metrics currently visible in the menu bar; completely skips process table (`libproc`) scanning, detailed sensor dumps, and SwiftUI view updates when closed.
- **Lean IOKit & Cached SMC Keys**: Discovers SMC keys once at startup; reads only minimal CPU temperature keys (~1.1–1.5 ms) and fetches only the ~300 B `PerformanceStatistics` property from `IOAccelerator`.
- **Efficiency-Core Scheduling & Timer Coalescing**: Background polling runs on `.background` QoS with generous timer leeway (`400 ms`).
- **Battery / Low Power Auto-Throttling**: Automatically halves polling frequency when running on battery or macOS Low Power Mode.
- **Zero Sleep Wakeups**: Completely pauses timers on display sleep / system sleep (`NSWorkspace.willSleepNotification` & `screensDidSleepNotification`).

---

## Build & Install

Requires **macOS 14.0+** and Xcode Command Line Tools (`xcode-select --install`). No full Xcode installation is required.

```bash
# 1. Clone the repository
git clone https://github.com/GuoSuiming/status-screen.git
cd status-screen

# 2. Run hardware telemetry unit tests
swift test --enable-swift-testing --disable-xctest

# 3. Build Universal .app & .dmg installer (arm64 + x86_64)
./scripts/build_dmg.sh

# 4. Launch directly or drag dist/StatusScreen.app into /Applications
open dist/StatusScreen.app
```

> **Note for transferring ad-hoc builds between Macs**: If macOS Gatekeeper warns on another Mac when opening an unsigned build, clear the quarantine attribute once:
> ```bash
> xattr -cr /Applications/StatusScreen.app && open /Applications/StatusScreen.app
> ```

---

## Project Structure

```text
status-screen/
├── Package.swift
├── Sources/
│   ├── CSMCBridge/                   # C bridge for AppleSMC (80B struct), IOHID fallback & libproc
│   └── StatusScreen/
│       ├── App/                      # NSApplicationDelegate, StatusBarController, floating HUD
│       ├── MenuBar/                  # High-DPI CoreGraphics menu bar renderer
│       ├── Telemetry/                # CPU, GPU, Memory, SMC Thermal, Process & adaptive monitor
│       └── UI/                       # SwiftUI + CAShapeLayer GPU liquid rings & dark glass panels
├── Tests/StatusScreenTests/          # Swift Testing hardware bridge & latency tests
├── scripts/
│   ├── build_app.sh                  # Fast local release .app builder
│   ├── build_dmg.sh                  # Universal (arm64 + x86_64) .dmg packager
│   └── generate_icon.swift           # Programmatic macOS squircle AppIcon.icns generator
└── docs/images/                      # Retina screenshots
```

## License

Released under the [MIT License](LICENSE).
