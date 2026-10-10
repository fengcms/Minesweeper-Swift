# 扫雷 · Minesweeper

原生 macOS 扫雷，使用 Swift、SwiftUI 与 AppKit。支持 Apple Silicon Mac，要求 macOS 14 及以上。当前在本机 macOS 26、Swift 6.3.3 环境验证，尚未在实际 macOS 14 机器上运行。

## 运行

双击 `build/Minesweeper.app`，或在项目目录运行：

```sh
./scripts/build-app.sh
open build/Minesweeper.app
```

需要 Apple Command Line Tools 或 Xcode。应用无第三方运行时依赖，音频已随源码打包，离线运行。可在 Xcode 中打开 `Package.swift`；打包使用上述脚本。当前使用本机临时签名，尚未制作发布安装包。

## 玩法

- 初级 9×9／10 雷、中级 16×16／40 雷、高级 30×16／99 雷；自定义 9～30 列、9～24 行、1～总格数减 1 颗雷。
- 左键揭格，右键或 Control + 点击插旗／取消。双击已揭数字，在周围旗帜数符合数字时快速揭格；错误旗帜仍可能触雷。
- 首次揭格保证安全，揭开全部非雷格即获胜；胜利后自动标记地雷，剩余雷数归零。
- **容易模式**允许动态布雷。只依据已揭数字、已揭格安全性及地雷总数求解，旗帜不参与约束。点击格只要存在安全合法布局，就保证安全；只有逻辑上必然有雷时才判负。已揭数字永远不变。
- 容易模式求解在后台运行，不采用概率抽样判雷；计算期间暂停输入和计时。极复杂局面可能需要较长计算，开始新局可以取消旧计算。
- 自动保存当前对局、偏好和历史。恢复进行中对局时保持暂停，由玩家继续；经典与容易纪录按棋盘参数分别计算。
- 独立设置面板集中管理默认游戏、外观、音乐、音效、四档动画及胜利庆祝。音乐和音效分别开关及调整音量。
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

规则检查采用独立可执行程序，包含小系统穷举对照、完整容易胜局、首击安全、数字不变、旗帜独立、错误旗帜快速揭格、极端自定义配置、存档与完整胜负。会话检查使用独立临时目录，验证历史去重、恢复、放弃记录、旧计算失效和坏档保留。

界面检查使用独立数据：

```sh
open -n build/Minesweeper.app --args --verification
```

正常数据保存在 `~/Library/Application Support/local.fungleo.Minesweeper/state-v1.json`。验证模式保存于系统临时目录下的 `Minesweeper-Verification`；可加 `--verification-directory /absolute/test/path` 指定独立验证目录。不要同时运行多个使用同一数据目录的实例。

## 工程与文档

- `Sources/MinesweeperCore`：棋盘规则和精确布雷求解。
- `Sources/MinesweeperApp`：原生界面、会话计时、保存、设置、声音和动画。
- `Tests`：规则检查和会话集成检查。
- [项目想法](IDEA.md)、[界面方案](docs/01-界面设计.md)、[设置音频动画](docs/02-设置音频与动画.md)、[开发计划](docs/03-开发计划.md)、[开发验收](docs/04-开发与验收记录.md)。

背景音乐为 Carefree — Kevin MacLeod，CC BY 4.0；音效来自 Kenney，CC0。原始来源、选中文件、加工说明、许可证及校验值见 [第三方素材说明](THIRD_PARTY_NOTICES.md)，应用设置的“关于”页面也提供署名与链接。
