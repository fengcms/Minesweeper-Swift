# 扫雷 · Minesweeper

原生 macOS 扫雷，使用 Swift、SwiftUI 与 AppKit。支持 Apple Silicon Mac，要求 macOS 14 及以上。当前在本机 macOS 26、Swift 6.3.3 环境验证，尚未在实际 macOS 14 机器上运行。

## 运行

双击 `build/Minesweeper.app`，或在项目目录运行：

```sh
./scripts/build-app.sh
open build/Minesweeper.app
```

需要 Apple Command Line Tools 或 Xcode。应用无第三方运行时依赖，音频已随源码打包，离线运行。可在 Xcode 中打开 `Package.swift`；打包使用上述脚本。当前使用本机临时签名，尚未经过 Apple 公证。

生成 DMG 安装包：

```sh
./scripts/build-dmg.sh
```

输出 `build/Minesweeper-1.1.1-arm64.dmg` 和 SHA-256 校验文件。DMG 包含应用、Applications 快捷方式及安装说明。GitHub Release 提供下载。

## 玩法

- 初级 9×9／10 雷、中级 16×16／40 雷、高级 30×16／99 雷；自定义 9～30 列、9～24 行、1～总格数减 1 颗雷。
- 左键揭格，右键或 Control + 点击插旗／取消。双击已揭数字，在周围旗帜数符合数字时快速揭格；错误旗帜仍可能触雷。
- 首次揭格保证安全，常规难度会从空白格自动展开。自定义棋盘雷数过多时，尽可能保护首击周围的格子。揭开全部非雷格即获胜；胜利后自动标记地雷，剩余雷数归零。
- **容易模式**允许动态布雷。只依据已揭数字、已揭格安全性及地雷总数求解，旗帜不参与约束。点击格只要存在安全合法布局，就保证安全；只有逻辑上必然有雷时才判负。已揭数字永远不变。
- 容易模式求解在后台运行，不采用概率抽样判雷；计算期间暂停输入和计时。极复杂局面可能需要较长计算，开始新局可以取消旧计算。
- 自动保存当前对局、偏好和历史。恢复进行中对局时保持暂停，由玩家继续；经典与容易纪录按棋盘参数分别计算。
- 设置面板按游戏、外观与动画、颜色、声音、关于分成五页，附着主窗口，支持全屏内打开。音乐和音效独立开关与音量控制。
- 亮暗两套方案各支持 42 项颜色自定义；点击颜色样块打开面板内选色器，支持色相、饱和度、明度、RGB 和 HEX 输入，实时预览并保存。支持单项、当前方案、全部颜色重置；全部重置需要确认，其他偏好与对局保持不变。
- 普通揭格和双击展开不显示转圈；后台计算超过 300 毫秒时只在底部显示文字提示。
- 支持浅色、深色、跟随系统外观，以及 macOS 原生全屏独立空间。

快捷键：`⌘N` 新局，`⌘P` 暂停／继续，`⌃⌘F` 全屏，`⇧⌘S` 成绩，`⌘,` 设置。棋盘内方向键移动，空格揭格，F 插旗，回车揭格／快速揭格。点击棋盘后可使用键盘。

计时排除手动暂停、设置窗口、切出应用、睡眠及后台求解时间；胜负判定立即停止，不包含庆祝动画。旗帜不启动计时，首次有效揭格才开始。已开始的对局被新局结束时记录为放弃，胜率包含放弃。

## 验证

```sh
swift run -c release MinesweeperChecks
./scripts/check-session.sh
swift scripts/check-audio.swift Sources/MinesweeperApp/Resources/Audio
./scripts/build-app.sh
codesign --verify --deep --strict build/Minesweeper.app
```

规则检查采用独立可执行程序，包含小系统穷举对照、完整容易胜局、首击安全、数字不变、旗帜独立、错误旗帜快速揭格、极端自定义配置、存档与完整胜负。会话检查使用独立临时目录，验证历史去重、恢复、放弃记录、旧计算与延迟提示失效、坏档保留，以及旧存档配色迁移、单项损坏隔离、颜色持久化、亮暗独立和重置范围。

界面检查使用独立数据：

```sh
open -n build/Minesweeper.app --args --verification
```

正常数据保存在 `~/Library/Application Support/local.fungleo.Minesweeper/state-v1.json`。验证模式保存于系统临时目录下的 `Minesweeper-Verification`；可加 `--verification-directory /absolute/test/path` 指定独立验证目录。不要同时运行多个使用同一数据目录的实例。

## 工程与文档

- `Sources/MinesweeperCore`：棋盘规则和精确布雷求解。
- `Sources/MinesweeperApp`：原生界面、会话计时、保存、设置、声音和动画。
- `Tests`：规则检查和会话集成检查。
- [项目想法](IDEA.md)、[界面方案](docs/01-界面设计.md)、[设置音频动画](docs/02-设置音频与动画.md)、[开发计划](docs/03-开发计划.md)、[开发验收](docs/04-开发与验收记录.md)、[细节与配色规划](docs/05-细节优化与自定义配色需求规划.md)、[1.1.0 验收记录](docs/06-细节优化与配色验收.md)。

背景音乐为 Carefree — Kevin MacLeod，CC BY 4.0；音效来自 Kenney，CC0。原始来源、选中文件、加工说明、许可证及校验值见 [第三方素材说明](THIRD_PARTY_NOTICES.md)，应用设置的“关于”页面也提供署名与链接。
