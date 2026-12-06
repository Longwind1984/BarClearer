# WORKLOG

## 2026-12-06 · 视觉体系全面换装「黑曜石天幕 Obsidian Veil」并发布 v1.0.1

### 做了什么
1. **重塑 App 图标与多尺寸构建管线**：
   - 将长虹熏黑玻璃 + 拉丝钛金滑块的「Obsidian Veil」原画沉淀为 `Resources/AppIconSource.png`，升级 `scripts/generate-icon.swift` 按 Apple macOS HIG 连续圆角规范（`9.8%` 边距、`22.37%` 圆角半径 + 钛金内高光边）自动生成 16–1024px `.iconset`、`Resources/AppIcon.icns` 及 512px `docs/assets/app-icon.png`，在 20–32px 小尺寸下轮廓依然锐利清晰。
2. **统一弹窗内部与 GitHub 门面视觉语言**：
   - 在 `SettingsPopoverView.swift` 引入 `ObsidianPalette` 明暗自适应令牌（暗色冰晶青 `#7DD3FC` / 亮色光学青 `#0284C7`、0.5pt 精密发丝边、微光状态点），并在浮层顶栏嵌入 24px 品牌应用图标。
   - 重绘 1280×640 哑光曜石钛风格 `docs/assets/social-preview.png` 与 `docs/assets/icon-styles.svg`，同步更新三语 README 徽章配色、版本 `1.0.1` 与 `CHANGELOG.md`。

### 关键决策与被否决的备选
- **选定方向 B「黑曜石天幕」并否决方向 A「冰川棱镜」**：两者在 1024px 均具高级光学质感，但经 20–64px 实寸 Dock/Spotlight 对比，方向 A 浅色玻璃在小尺寸下对比度偏柔、不易秒辨，方向 B 的高反差钛金滑块与哑光曜石底在任意尺寸和明暗壁纸下均清晰利落。
- **版本顺延发布 `v1.0.1` 而非覆盖 `v1.0.0` 标签**：保持公开仓库语义化版本与 `CHANGELOG.md` 记录完整可追溯，`/releases/latest` 自动指向最新装机包。

### 当前状态
- `./scripts/test.sh` 15/15 全绿零警告；隐私扫描 0 命中；本机 `/Applications/BarClearer.app` 已更新重启运行，公开仓库 `main` 与 `v1.0.1` Release 均已同步发布。

### 未尽事项与已知问题
- GitHub 仓库 Social Preview 需在 Settings → General → Social preview 手动上传新版 `docs/assets/social-preview.png`。

### 文件级变更清单
- 新增 `Resources/AppIconSource.png`
- 重绘 `Resources/AppIcon.icns`、`docs/assets/app-icon.png`、`docs/assets/social-preview.png`、`docs/assets/icon-styles.svg`
- 修改 `scripts/generate-icon.swift`、`Sources/BarClearer/UI/SettingsPopoverView.swift`、`Resources/Info.plist`
- 修改 `README.md`、`README.zh-CN.md`、`README.ja.md`、`CHANGELOG.md`、`WORKLOG.md`

## 2026-12-06 · 开源发布准备：三语 SEO 文档、视觉素材、隐私清理与 GitHub v1.0.0 发布

### 做了什么
1. **完善多语言与 SEO 开源文档体系**：
   - 将主入口 [README.md](README.md) 升级为面向全球 GitHub 与搜索引擎的英文主文档，并新增地道自然的简体中文版 [README.zh-CN.md](README.zh-CN.md) 与日文版 [README.ja.md](README.ja.md)，顶部统一提供三语切换导航。
   - 补齐高转化对比表（原生可见性断言 vs 传统屏幕录制方案）、隐私权限边界声明、Mermaid 架构图、手势对照表、源码编译与预编译 Release 安装指引及高频 FAQ。
2. **生成高辨识度开源视觉素材与社区配套文件**：
   - 生成 512px `docs/assets/app-icon.png`、1280×640 深靛蓝液态玻璃风格 `docs/assets/social-preview.png` 以及 6 款单色触发图标矢量展示图 `docs/assets/icon-styles.svg`。
   - 补齐 `LICENSE`（MIT）、`CHANGELOG.md`、`CONTRIBUTING.md`、`SECURITY.md` 以及 `.github/` Issue/PR 模板。
3. **公开发布隐私审计与无痕发布包**：
   - 清除文档与测试注释中的个人邮箱、本地证书标识、私有路径与个人外设型号；仓库提交邮箱统一配置为 GitHub noreply 地址。
   - 公开发布包使用独立 `CODESIGN_IDENTITY="-"` ad-hoc 签名打包 `BarClearer-1.0.0-arm64.zip` 与 `SHA256SUMS.txt`，确保不含任何个人证书元数据；已完成公开仓库创建、20 个 SEO Topics 配置与 `v1.0.0` Release 发布。

### 关键决策与被否决的备选
- **以英文 `README.md` 为主入口、中/日为并列多语言文档**：兼顾 GitHub/Google 全球自然检索流量与中文/日文 Mac 社区的高转化体验。
- **暂不添加 GitHub Actions macOS CI**：当前托管 Runner 尚未提供 macOS 26/27 SDK，强行接入必红 CI 反而损害开源可信度；改在 `CONTRIBUTING.md` 明确本机 `./scripts/test.sh` 验证路径。

### 当前状态
- 公开仓库 `https://github.com/Longwind1984/BarClearer` 与 `https://github.com/Longwind1984/BarClearer/releases/tag/v1.0.0` 已上线，包含 MIT 协议、20 个 SEO Topics 与 `BarClearer-1.0.0-arm64.zip` / `SHA256SUMS.txt` 预编译附件。
- `./scripts/test.sh` 15/15 全绿零警告；全仓及提交史隐私扫描 0 命中。

### 未尽事项与已知问题
- GitHub 仓库 Social Preview 卡片需在仓库 Settings → General → Social preview 手动上传 `docs/assets/social-preview.png`（GitHub API 暂不支持命令行设置 Social Preview 图）。

### 文件级变更清单
- 重写 `README.md`、`WORKLOG.md`
- 新增 `README.zh-CN.md`、`README.ja.md`、`LICENSE`、`CHANGELOG.md`、`CONTRIBUTING.md`、`SECURITY.md`
- 新增 `docs/assets/app-icon.png`、`docs/assets/social-preview.png`、`docs/assets/icon-styles.svg`
- 新增 `.github/ISSUE_TEMPLATE/bug_report.yml`、`.github/ISSUE_TEMPLATE/feature_request.yml`、`.github/PULL_REQUEST_TEMPLATE.md`
- 清理 `Tests/BarClearerTests/BarClearerTests.swift` 注释

## 2026-12-06 · 动画流畅度专项调优：GPU 120Hz 弹簧浮层、叶子视图隔离与后台 AX 扫描

### 做了什么
1. **将 Liquid Glass 浮层开关迁离 CPU 主线程 `setFrame`**：`GlassPopoverPanel` 改为固定尺寸透明舞台（顶部余量 `6pt` 不覆盖菜单栏图层），开关动画全程由 WindowServer GPU `CASpringAnimation` 驱动 `glassView.layer.transform`（以触发图标水平位置为顶部锚点做缩放与滑入）与 `opacity`，支持中途打断无缝反向衔接；大跨度重锚改用轻淡出 + 新锚点弹簧展开。
2. **消除设置面板内悬浮、滚动与倒计时的全树重绘**：`TriggerIconRenderer` 与 `AppIconCache` 全量缓存图标与路径查找，拆出独立叶子视图并补齐 `matchedGeometryEffect` 滑动选择器、`.numericText` 倒计时与无倒转刷新旋转。
3. **后台线程执行多屏 AX 扫描**：`MenuBarDiscovery` 新增 `scanMenuBarItemsAsync` 迁至 `Task.detached(priority: .utility)`，状态栏图标切换补齐 `0.14s` `CATransition` 柔和过渡。

### 关键决策与被否决的备选
- **否决继续微调 `NSWindow.animator().setFrame` 时长**：主线程步进修改窗口 frame 会迫使 `NSGlassEffectView` 逐帧重算背景折射与阴影，改为固定透明舞台 + GPU `CALayer` 弹簧变换从根源消除掉帧。
- **顶部透明舞台余量锁定为 `6pt`**：既保留完整弹簧上滑空间，又不与上方菜单栏图层重叠。

### 当前状态
- `./scripts/test.sh` 6 组 15 项全绿零警告，空闲 CPU `0.0%`，浮层距菜单栏精确 `6.0pt`。

### 未尽事项与已知问题
- 菜单栏第三方图标隐藏/恢复过渡由系统 `MenuBarAgent` 内部控制，`MenuBarClientCore` 未开放自定义时长参数。

### 文件级变更清单
- 修改 `Sources/BarClearer/UI/GlassPopoverPanel.swift`、`SettingsPopoverView.swift`、`TriggerIconRenderer.swift`、`StatusBarController.swift`
- 修改 `Sources/BarClearer/Core/MenuBarDiscovery.swift`、`CollapseCoordinator.swift`
- 修改 `WORKLOG.md`

## 2026-12-06 · 完整实现 BarClearer 1.0 与 macOS 27 多屏适配

### 做了什么
1. 完整实现全部 16 个核心模块与构建/测试/图标生成脚本，基于 `MenuBarClientCore` 动态桥接实现毫秒级原生菜单栏收纳与原位还原，零屏幕录制与零输入监控权限。
2. 补齐双屏与上下叠放外接显示器（负 Quartz Y 坐标）几何适配、系统休眠与 `MenuBarAgent` 重启自愈、触控板手势级滚轮防抖、悬停菜单栏自动暂停倒计时、应用数 >8 自动筛选框以及构建脚本本地证书自动复用防 TCC 重置。

### 关键决策与被否决的备选
- **使用 `"AXTrustedCheckOptionPrompt"` 字符串常量替代 C 全局 `kAXTrustedCheckOptionPrompt`**：满足 Swift 6 严格并发零警告要求。
- **通过 `onGeometryChange` 精确驱动列表容器高度而非仅用 `maxHeight`**：消除 AppKit `NSHostingView` 中裸 `ScrollView` 的高度抖动。
- **全局快捷键默认预设为 `⌃⌥B`（默认关闭）**：避免与系统 Spotlight 或主流启动器快捷键冲突。

### 当前状态
- 单元测试 15/15 全绿，实机验证 `MenuBarAgent` 1ms 激活断言、`preferredPosition = 10.0` 零位移、`SIGTERM` 退出前 30ms 精准释放断言恢复全部图标。

### 未尽事项与已知问题
- 第三方应用识别与空白菜单栏点击需用户授予辅助功能权限一次；使用本地固定签名证书构建后，后续升级不再重置 TCC 授权。

### 文件级变更清单
- 新增 `Package.swift`、`.gitignore`、`README.md`、`WORKLOG.md`、`Resources/Info.plist`、`Resources/AppIcon.icns`
- 新增 `Sources/BarClearer/Core/*`、`Sources/BarClearer/UI/*`、`Sources/BarClearer/App/*`
- 新增 `Tests/BarClearerTests/BarClearerTests.swift`、`scripts/generate-icon.swift`、`scripts/build-app.sh`、`scripts/test.sh`
