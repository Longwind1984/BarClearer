<div align="center">

<p>
  <a href="README.md">English</a> &nbsp;·&nbsp;
  <strong>简体中文</strong> &nbsp;·&nbsp;
  <a href="README.ja.md">日本語</a>
</p>

<img src="docs/assets/social-preview.png" alt="BarClearer — 原生 macOS 27 极简菜单栏管理工具，支持 Liquid Glass 液态玻璃界面且无需录屏权限" width="840" />

<h1>BarClearer</h1>

<p>
  <strong>极简、隐私优先的原生 macOS 27+ 菜单栏图标管理器。</strong><br />
  基于系统原生可见性断言实现毫秒级零闪烁收纳，搭配 120Hz Liquid Glass（液态玻璃）配置浮层，<strong>全程无需「屏幕录制」权限</strong>。
</p>

<p>
  <a href="https://github.com/Longwind1984/BarClearer/releases/latest">
    <img src="https://img.shields.io/github/v/release/Longwind1984/BarClearer?style=flat-square&color=38BDF8&label=Release" alt="最新版本" />
  </a>
  <img src="https://img.shields.io/badge/macOS-27%2B-0B0D12?style=flat-square&logo=apple&logoColor=E8F3FF" alt="macOS 27+" />
  <img src="https://img.shields.io/badge/架构-Apple%20Silicon-0B0D12?style=flat-square" alt="Apple Silicon" />
  <img src="https://img.shields.io/badge/Swift-6.2%2B-1E232B?style=flat-square&logo=swift&logoColor=F05138" alt="Swift 6.2+" />
  <img src="https://img.shields.io/badge/屏幕录制权限-永不需要-10A16F?style=flat-square" alt="无需屏幕录制权限" />
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/协议-MIT-0B0D12?style=flat-square" alt="MIT License" />
  </a>
</p>

<p>
  <a href="#安装与构建">快速安装</a> &nbsp;·&nbsp;
  <a href="#为什么选择-barclearer">方案对比</a> &nbsp;·&nbsp;
  <a href="#核心特性">核心特性</a> &nbsp;·&nbsp;
  <a href="#隐私与权限模型">隐私承诺</a> &nbsp;·&nbsp;
  <a href="#工作原理与架构">技术架构</a> &nbsp;·&nbsp;
  <a href="#常见问题">常见问题</a>
</p>

</div>

---

## 为什么选择 BarClearer？

传统的 macOS 菜单栏管理工具（如 Bartender、Ice、Hidden Bar 等）往往依赖插入超宽占位符或申请**「屏幕录制（Screen Recording）」**权限截取菜单栏像素，再把图标重绘到伪造的二级栏里。

**BarClearer 在 macOS 27+ 上选择了彻底不同的原生路线**：通过动态桥接系统 `MenuBarClientCore` 可见性断言接口，直接通知 `MenuBarAgent` 仅保留你勾选的常显白名单——**约 1–10ms 原生隐藏**其余图标，展开或退出时所有真实图标瞬间**原位恢复**，不截屏、不重绘、不产生任何假图标。

| 能力维度 | **BarClearer** | 传统截屏 / 占位类菜单栏工具 |
| :--- | :---: | :---: |
| **屏幕录制权限** | **永不需要** | 通常必须授权 |
| **输入监控权限** | **永不需要** | 部分功能需要 |
| **隐藏机制** | 原生 `MenuBarAgent` 可见性断言 | 占位符挤出或截屏重绘 |
| **收纳 / 还原速度** | ~1–10ms 零闪烁隐藏，原位恢复真图标 | 依赖像素抓帧或二级伪造栏 |
| **触发图标零位移** | 紧贴控制中心左侧，展开收纳 **0px 漂移** | 图标展开时触发按钮横向跳动 |
| **macOS 27 液态玻璃界面** | 原生 `NSGlassEffectView` + 120Hz GPU 弹簧动画 | 传统弹窗或自定义模糊背景 |
| **刘海屏与上下双屏适配** | 完整适配刘海区与外接屏负 Y 坐标 | 叠放多屏常出现浮层错位或误触 |
| **系统 `<<` 溢出栏保护** | 自动避让并暂停倒计时，绝不劫持点击 | 容易误吞系统溢出按钮点击 |
| **包体与空闲占用** | **~1.4 MB 可执行文件 · 0.0% 空闲 CPU** | 常驻截屏进程与较高内存开销 |
| **开源与费用** | **免费开源（MIT 协议）** | 商业付费或闭源方案 |

---

## 核心特性

- **原生毫秒级收纳与热更新**：自由配置常显的系统项（Wi-Fi、电池、蓝牙、声音、显示器、屏幕镜像、键盘亮度）与任意第三方菜单栏应用，开关切换实时零闪烁生效。
- **内置防锁死安全底线**：时钟、控制中心与 BarClearer 自身在桥接层强制锁定，即使配置文件损坏也绝不会把菜单栏隐藏到无法操作。
- **紧贴控制中心零位移锚定**：默认位置通过 `NSStatusItem Preferred Position = 10.0` 固定在控制中心左侧，切换展开/收纳时触发图标水平位移 `0px`；同时支持「最左侧」与「⌘自由拖动」模式。
- **原生 120Hz GPU Liquid Glass 设置浮层**：基于 macOS 26/27 原生 `NSGlassEffectView`（`.regular`、`cornerRadius: 18`）与无边框非激活 `NSPanel`，由 WindowServer GPU `CASpringAnimation` 驱动缩放与滑入，锚点对准触发图标水平中心，快速连续开关可随时打断无缝衔接。
- **刘海屏与多显示器原位适配**：精准识别 MacBook 刘海左右安全区（`auxiliaryTopLeftArea` / `auxiliaryTopRightArea`）与外接显示器（含上下叠放产生的负 Quartz Y 坐标），浮层始终精准锚定在当前触发图标所在屏幕菜单栏下方 `6pt`。
- **智能暂停自动收纳**：支持 `5s / 10s / 15s / 30s / 60s / 手动` 多档延时与顶栏实时倒计时；当鼠标悬停在菜单栏、打开任意菜单或 macOS `<<` 溢出栏、或打开设置面板时自动暂停计时，绝不在操作中途突然收起。
- **6 款无装饰单色模板图标**：细箭头、轻尖角、单微点、三微点、短横线、微菱形，与系统原生图标视觉对齐，无多余竖线、胶囊框或空心圆圈。

<div align="center">
  <img src="docs/assets/icon-styles.svg" alt="BarClearer 6 款单色触发图标样式：细箭头、轻尖角、单微点、三微点、短横线、微菱形" width="760" />
</div>

- **嵌套 Helper 智能归并**：自动将 Electron、Chromium、微信、飞书等嵌套子进程沿路径回溯到最外层 `.app`，界面展示真实的父应用图标与名称，同时向 `MenuBarAgent` 传递精确的运行中进程 Bundle ID。
- **休眠自愈与退出还原保证**：监听系统休眠唤醒（`didWake` / `screensDidWake`）与 `MenuBarAgent` 重启自动重挂断言；正常退出或收到 `SIGINT` / `SIGTERM` / `SIGHUP` 时立刻释放断言恢复全部图标。
- **后台线程异步发现**：多屏辅助功能 AX 树扫描全部运行在后台 `Task.detached`，并在捕获第三方 `AXApplication` 后即时剪枝，完全不阻塞主线程交互渲染。

---

## 隐私与权限模型

BarClearer 遵循严格的**最小权限原则**——无联网请求、无埋点统计、无遥测上报。

- **按需授权（仅一项）**：
  - **辅助功能（Accessibility / `AXIsProcessTrusted`）**：仅用于读取 `MenuBarAgent` AX 树以列出第三方应用、识别下拉菜单与系统 `<<` 溢出栏状态，以及精准计算空白菜单栏点击区域。未授予时，核心系统项收纳功能依然可直接运行。
- **明确禁止（绝不申请）**：
  - **禁止屏幕录制权限**：永不截取菜单栏图像或读取 `CGWindowName`。
  - **禁止完全磁盘访问权限**：仅读取系统标准应用包元信息以展示名称和图标。
  - **禁止输入监控权限**：可选全局快捷键通过 Carbon HIToolbox `RegisterEventHotKey` 实现，空白栏点击与滚轮通过标准 AppKit 全局鼠标监听实现。

---

## 环境要求

- **macOS 27.0+**（已在 macOS 27.2.1 Build `26B131` 实机验证）
- **Apple Silicon（`arm64`）**
- 源码构建需 **Swift 6.2+**（Apple Command Line Tools 或 Xcode 均可，SDK 26.0+，不强制安装完整 Xcode）

---

## 安装与构建

### 方式一：直接下载预编译 Release

1. 前往 [**Releases 页面**](https://github.com/Longwind1984/BarClearer/releases/latest) 下载 `BarClearer-1.0.1-arm64.zip`。
2. 解压后将 **`BarClearer.app`** 拖入 `/Applications/` 目录 *（`MenuBarAgent` 识别应用身份与 `SMAppService.mainApp` 登录自启均要求应用位于 `/Applications/`）*。
3. 由于开源预编译包采用 ad-hoc 签名（未做付费 Developer ID 公证），首次运行前清除下载隔离属性即可：
   ```bash
   xattr -cr /Applications/BarClearer.app
   open /Applications/BarClearer.app
   ```

### 方式二：源码一键编译安装（推荐，约 10 秒）

本机编译脚本会自动优先复用你钥匙串中已有的 `Apple Development` 或自签名代码证书，确保以后每次重新编译安装时**不会重置 macOS 辅助功能 TCC 授权**：

```bash
git clone https://github.com/Longwind1984/BarClearer.git
cd BarClearer
./scripts/build-app.sh
open /Applications/BarClearer.app
```

> 如需强制使用 ad-hoc 签名或指定自定义证书：
> ```bash
> CODESIGN_IDENTITY="-" ./scripts/build-app.sh
> # 或指定本机证书名称
> CODESIGN_IDENTITY="你的证书名称" ./scripts/build-app.sh
> ```

---

## 操作手势一览

| 操作方式 | 触发效果 |
| :--- | :--- |
| **左键点击**触发图标 | 一键切换展开 / 收纳（浮层已打开时优先关闭浮层） |
| **右键 / ⌥+点击 / ⌃+点击**触发图标 | 打开或关闭 284pt 原生 Liquid Glass 设置浮层 |
| **点击菜单栏空白区** | 切换展开 / 收纳（自动排除应用菜单、刘海、图标与系统 `<<` 溢出钮） |
| **在触发图标或空白菜单栏滚动滚轮** | 切换展开 / 收纳（内置手势门控，过滤触控板惯性尾帧与滚轮回弹） |
| **点击菜单栏外部区域** | 展开状态下自动收纳（打开任意菜单或溢出栏时自动跳过） |
| **全局快捷键** *（可选，默认关闭）* | 快捷切换展开 / 收纳（支持 `⌃⌥B`、`⌃⌥Space`、`⌘⇧B`、`⌥B`、`⌥Space`） |
| **⌘+拖动**触发图标 *（`⌘自由拖动` 模式）* | 使用 macOS 原生方式自由调整图标位置 |
| **再次打开 `/Applications/BarClearer.app`** | 单实例守卫自动唤起已有实例的设置浮层，不产生重复图标 |

---

## 工作原理与架构

```mermaid
flowchart LR
    User["触发图标 / 空白菜单栏 / 滚轮 / 快捷键"] --> Coord["CollapseCoordinator<br/>状态机 · 智能暂停 · 休眠自愈"]
    Coord --> Bridge["MenuBarBridge<br/>Fail-Soft dlopen · 安全底线"]
    Bridge -->|"MBAssessmentModeAssertion<br/>NSArray&lt;NSNumber&gt;(0..8) + BundleIDs"| Agent["macOS MenuBarAgent"]
    Coord -.->|"后台 Task.detached"| Disc["MenuBarDiscovery<br/>多 AXDialog 合并 · 多屏几何"]
    Disc -.->|"AX 树（零录屏）"| Agent
    Coord --> UI["GlassPopoverPanel<br/>NSGlassEffectView · 120Hz GPU 弹簧"]
```

### 运行单元测试

```bash
./scripts/test.sh
```

---

## 常见问题

<details>
<summary><strong>为什么部分控制中心模块显示「展开显示」而无法单独开关？</strong></summary>

`MenuBarClientCore` 的 `MBSystemItemIdentifier` 枚举共提供 9 个可独立加入白名单的系统项（`0...8`：电池、蓝牙、时钟、显示器、键盘亮度、声音、Wi-Fi、屏幕镜像、控制中心）。其余控制中心扩展（如专注模式、聚焦搜索、时间机器等）无法单独白名单放行，收纳时会隐藏，展开时自动原位恢复。
</details>

<details>
<summary><strong>为什么重新编译后需要重新勾选辅助功能权限？</strong></summary>

使用 `codesign --sign -`（ad-hoc 签名）每次重编都会改变二进制的 CDHash，导致 macOS TCC 将旧授权置为失效。在「钥匙串访问」创建一张本地自签名代码签名证书（或使用已有的 `Apple Development` 证书）后运行 `./scripts/build-app.sh`，脚本会自动复用稳定签名，之后重编升级无需再重复授权。
</details>

<details>
<summary><strong>如果 BarClearer 异常崩溃或被强杀，被隐藏的图标会消失吗？</strong></summary>

不会。可见性断言绑定在 XPC 连接生命周期上，无论正常退出、`SIGTERM` 还是 `SIGKILL`，`MenuBarAgent` 都会在断连瞬间自动释放限制并将所有真实图标原位还原。
</details>

<details>
<summary><strong>如何彻底卸载？</strong></summary>

1. 在设置浮层关闭「登录时启动」并点击「退出」。
2. 删除 `/Applications/BarClearer.app`。
3. （可选）清理偏好设置：`defaults delete com.local.BarClearer`。
</details>

---

## 参与贡献与开源协议

欢迎提交 Issue 或 Pull Request，请参阅 [CONTRIBUTING.md](CONTRIBUTING.md) 与 [SECURITY.md](SECURITY.md)。

本项目基于 [MIT License](LICENSE) 开源。
