# Swift macOS 开发实战·扫雷篇 18｜从 Swift 项目到 DMG：资源、签名与交付复盘

![扫雷篇 18 · 资源打包与 DMG](images/MS18-cover.png)

*封面为深色技术风主题示意，棋盘用于装饰。*

> 示例项目：[Minesweeper-Swift](https://github.com/fengcms/Minesweeper-Swift)。已提交源码基线为 [`9dcffc8`](https://github.com/fengcms/Minesweeper-Swift/commit/9dcffc85c0b1a853962a67710f5e4410879507cd)；节选需结合所在文件的类型与上下文阅读。

程序在开发目录里能够运行，打包给别人用时，还需要再走一遍交付流程。扫雷除了可执行文件，还有音乐、音效、图标和版本信息，少复制一个资源包，都可能变成开发机正常、安装后没声音。

这个项目用脚本组装 App，再制作 DMG，附上安装说明和文件摘要。系列最后一篇就把这条流程整理一下：资源怎样带进去，临时签名表示什么，镜像如何生成，以及发布前还要检查哪些内容。

文章按仓库现有脚本和项目记录说明实现，同时保留本轮核对的实际范围。本轮重新检查了源码并运行了部分检查，没有重新制作 DMG，也没有发布 GitHub Release，不能把脚本已经存在写成安装包已经重新验收通过。

## 资源要随程序一起走

![交付链：程序、资源与说明一起进入 App](images/MS18-inline-01.png)

*技术示意：交付链：程序、资源与说明一起进入 App。*


Swift Package 为应用目标复制 Audio 目录，运行时代码通过 Bundle.module 查找音乐和音效。开发目录里有文件，不代表打包后的应用一定能找到它；资源包必须放进最终 App 的预期位置。

项目背景音乐使用 MP3，操作音效使用 WAV。AudioController 分别保存背景音乐与当前音效播放器，音乐循环播放；新的效果音会替换前一个效果播放器，因此当前不是任意数量音效同时混音的引擎。

资源错误也有静默路径：找不到 URL 或播放器创建失败时，不一定出现显式错误弹窗。因此交付前需要独立检查资源，而不能只看游戏棋盘能否启动。

源码节选：[scripts/check-audio.swift，第 1～8 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/scripts/check-audio.swift#L1-L8)。

```swift
import Foundation
import AVFoundation
let root = URL(fileURLWithPath: CommandLine.arguments[1])
for url in try FileManager.default.contentsOfDirectory(at: root, includingPropertiesForKeys: nil) where ["mp3", "wav"].contains(url.pathExtension) {
    let player = try AVAudioPlayer(contentsOf: url)
    guard player.duration > 0 && player.prepareToPlay() else { fatalError("无法播放 \(url)") }
    print("\(url.lastPathComponent): \(String(format: "%.2f", player.duration)) 秒，可解码")
}
```

这个脚本逐个创建 AVAudioPlayer，检查时长和准备播放是否成功。它能发现损坏或不支持的文件，但没有真的验证用户扬声器能听见、音乐循环没有突兀接缝，或者不同音效的响度一致。可解码与听感验收是不同阶段。

## 来源说明也是应用资源

![声音设置展示背景音乐署名与操作音效入口](images/MS18-inline-02.jpg)

*应用实拍：声音设置展示背景音乐署名与操作音效入口。截图来自项目现有 1.1.0 构建，在独立验证目录中操作。*



仓库的 THIRD_PARTY_NOTICES 记录原文件、来源包、应用文件 SHA-256 和音乐署名信息。Kenney 音效在项目中由 OGG 转成 PCM WAV，背景音乐保留 MP3；这些过程应与实际装入应用的文件一致。

这里依据的是项目已经保存的来源记录，不把文章当成一份新的许可审查。开发者不应因为应用源码采用某种许可证，就推导第三方音频自动采用相同条款。最终分发材料需要保留其各自说明。

资源摘要也不能只计算下载前的原文件。经过转码以后，用户拿到的是另一组字节，因此记录应用文件的哈希，才能核对真正随包交付的内容。

## 从构建产物组装 App


现有脚本构建 arm64 产品，读取二进制输出目录，再把可执行文件、资源包、Info.plist、图标和第三方说明放到应用包结构中。

源码节选：[scripts/build-app.sh，第 9～19 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/scripts/build-app.sh#L9-L19)。

```bash
swift build -c "$configuration" --arch arm64 --product Minesweeper
binary_dir="$(swift build -c "$configuration" --arch arm64 --show-bin-path)"
app_dir="$PWD/build/Minesweeper.app"
mkdir -p "$app_dir/Contents/MacOS" "$app_dir/Contents/Resources"
cp "$binary_dir/Minesweeper" "$app_dir/Contents/MacOS/Minesweeper"
cp -R "$binary_dir/Minesweeper_MinesweeperApp.bundle" "$app_dir/Contents/Resources/"
cp App/Info.plist "$app_dir/Contents/Info.plist"
if [[ -f App/Minesweeper.icns ]]; then cp App/Minesweeper.icns "$app_dir/Contents/Resources/Minesweeper.icns"; fi
cp THIRD_PARTY_NOTICES.md "$app_dir/Contents/Resources/THIRD_PARTY_NOTICES.md"
codesign --force --deep --sign - "$app_dir"
print "Built: $app_dir"
```

`Contents/MacOS` 放可执行文件，`Contents/Resources` 放资源，Info.plist 放在 Contents 下。脚本最后执行临时签名，也就是 ad hoc 签名；这不等于具有开发者身份的发行签名，更不等于完成 Apple 公证。

| 环节 | 它负责什么 | 不能据此宣称什么 |
| --- | --- | --- |
| Swift 构建 | 生成当前目标的程序产物 | 所有系统与架构都已验证 |
| App 组装 | 收齐运行与展示所需文件 | 资源路径在任意工具链都兼容 |
| 临时签名 | 为当前包执行 ad hoc 签名 | 已有公证或可信发行身份 |
| DMG 校验 | 检查镜像结构 | 游戏规则与 UI 没有缺陷 |
| SHA-256 | 核对文件字节是否一致 | 单独证明发布者身份可信 |

这个表能避免交付说明把几项不同性质的检查合并成一个“已经安全验证”。

## 工具链变化会影响脚本假设

本轮会话检查已经遇到构建目录变化：当前 Swift 6.4.2 默认构建系统的模块布局不同于原脚本假设。这也提醒我们，发行脚本中硬编码的资源包名称和路径，需要在实际发行时重新核对。

这里没有因为代码看起来合理，就宣布本轮 App 和 DMG 已构建成功。正确流程应当检查本次 `--show-bin-path` 对应的实际文件，再验证 App 内资源完整性，必要时调整脚本并重新验收。

此外，脚本使用现有 build 目录组装，并非自动保证完全清理过的隔离发行环境。若后续资源被删除或重命名，旧产物残留也值得检查。文章保留这些可复验点，而不是擅自修改用户的构建流程。

## DMG 给用户一条明确安装路径

镜像脚本先调用 App 构建，从 Info.plist 读取版本，创建临时 staging 目录，复制 App，并放入指向 Applications 的快捷入口和安装说明。最后创建压缩镜像、验证，再写摘要文件。

源码节选：[scripts/build-dmg.sh，第 25～29 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/scripts/build-dmg.sh#L25-L29)。

```bash
output="$PWD/build/Minesweeper-$version-arm64.dmg"
hdiutil create -volname "扫雷 $version" -srcfolder "$staging_dir" -format UDZO -ov "$output"
hdiutil verify "$output"
(cd build && shasum -a 256 "Minesweeper-$version-arm64.dmg") > "$output.sha256"
print "Built: $output"
```

文件名带版本号和 arm64，帮助使用者识别架构。安装说明同时说明临时签名、未公证和升级前退出旧版，避免下载页只强调“原生 macOS”却隐去实际发行状态。

存档位于用户应用支持目录，替换应用包本身不会主动删除它们；但这不意味着所有未来存档版本都自动兼容。数据迁移仍需由应用的版本读取策略处理，安装位置与格式兼容不能混为一谈。

## 历史记录要按时间阅读

项目 1.1.0 的验收文档曾记录“尚未制作安装包”，之后固定基线提交增加了 DMG 脚本。这两条信息并不矛盾，分别描述不同阶段。

同样，Package 声明 macOS 14，下限配置不等于本轮在 macOS 14 真机运行；脚本指定 arm64，也没有生成 Intel 或通用二进制。历史验收环境、当前写作环境与目标支持范围应分别列出。

正式发布时，可以把版本、提交、工作区差异、工具链、构建命令、签名、公证状态、资源清单与摘要集中记录。若包含本地首击补丁，还要先决定它属于哪个正式提交，不能一边链接旧源码，一边分发另一份未标识行为。

## 正式交付前做一次从下载者视角的检查

发行验证应尽量从最终文件开始，而不是只运行构建目录里的二进制。先核对镜像摘要，再挂载镜像，查看应用和安装说明是否齐全；复制 App 后再启动，观察图标、版本、音乐资源和设置保存路径是否正常。这条路径才能暴露遗漏资源包的问题。

验证升级时，应先备份独立验证目录中的一份旧存档，退出旧程序，再使用新包读取。对局、成绩与偏好能否保留，应由实际数据检查说明；如果格式不兼容，要确认错误提示和原文件保护策略符合预期，不能只看新应用成功打开。

签名与公证状态应使用实际构建产物核对，并在发行说明中保持一致。当前脚本的临时签名不能被博客封面或下载按钮上的“正式版”字样自动升级。应用能在开发机运行，也可能依赖开发机已有的信任或本地环境，需要另一个干净场景观察安装体验。

资源验证则可以把 notices 中的摘要与 App 内实际文件逐项对应，确认复制的是预期版本。如果后来替换音效，只改文件却不更新来源记录，就会让清单失去核对价值。摘要证明字节一致，来源记录解释这些字节是什么，两者应一起维护。

上述是正式发行时的检查流程，本轮没有执行镜像安装与跨机器验证，也没有把它们标记为通过。保留一份明确的未执行清单，比给读者一个笼统的“全部完成”更方便下一次接续工作。

发行记录也应该区分源码已提交、应用已构建、镜像已验证和版本已发布。让每一步都有对应产物与检查证据，接手的人就不必重新猜测当前停在哪个阶段。尤其不能仅凭脚本存在，就把一个版本标记为已经交付。

## 回看这 18 篇真正积累了什么

扫雷规则本身不长，但它把许多工程问题压缩到了一个容易观察的小产品里：数字是约束，旗帜是猜测；后台取消需要结果归属；时间需要按状态累计；存档要区分解码与业务有效性；颜色编辑要允许局部失败；交付则需要把程序之外的材料一起带走。

写作也应沿着同样的事实链。代码能支持的就展示代码，历史结论保留时间背景，本轮没有验证的就明确范围。把项目写成系列文章，不是把每个功能包装成成熟方案，而是让读者看到一个可运行实现如何作出选择、怎样检查，以及还剩哪些改进空间。

## 延伸阅读

- [FengCMS · PHP+MySQL 升级实录 · 开源发布工程：GitHub Releases + SHA-256+ 三版发布说明](https://blog.csdn.net/fungleo/article/details/171501541)：可继续阅读版本材料、Release 与摘要如何组成可核对的发布记录。

**本系列回顾：**

- 第 13 篇《Swift Codable 存档恢复：状态校验与失败边界》。
- 第 17 篇《Swift 游戏测试：用穷举对照证明求解器没有漏解》。

各位看官，如果本文的实践对你有帮助，欢迎点赞、收藏，也欢迎关注我的博客。有什么不同的做法或踩过的坑，欢迎在评论区交流，谢谢大家！

> **本文由 FungLeo 主导，Deepseek 优化校阅，转发请注明首发地址，谢谢大家！**
