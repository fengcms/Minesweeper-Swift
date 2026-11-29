# Swift macOS 开发实战·扫雷篇 01｜用 Swift 开发原生扫雷，如何划分规则与桌面体验

![扫雷篇 01 · 规则与桌面体验](images/MS01-cover.png)

*封面为深色技术风主题示意，棋盘用于装饰。*

> 示例项目：[Minesweeper-Swift](https://github.com/fengcms/Minesweeper-Swift)。已提交源码基线为 [`9dcffc8`](https://github.com/fengcms/Minesweeper-Swift/commit/9dcffc85c0b1a853962a67710f5e4410879507cd)；节选需结合所在文件的类型与上下文阅读。

前面整理了空当接龙项目，这次我们换一个小游戏，看看用 `Swift` 开发原生 macOS 扫雷，需要处理哪些问题。

扫雷的基本规则大家都熟悉，但写成程序以后，要考虑的事情并不少。格子里的数字怎么计算，空白区域怎么展开，容易模式怎么调整地雷，计算过程中又怎样避免卡住界面，这些都得逐项解决。再加上设置、存档、音效和安装包，一个可以自己运行的小程序，才算有了完整的使用过程。

这一系列就结合项目源码，把这些实现逐篇整理出来。先从代码结构开始：哪些事情交给规则模块，哪些事情留给桌面应用，以及为什么这样划分。读者可以沿着一次点击的处理过程看代码，不必一上来就记住所有文件。

## 先写清楚玩家得到什么

我把游戏分成经典和容易两种模式。经典模式在首击布雷后保持布局；容易模式允许调整尚未揭开的地雷，只要所有已经看到的数字、已揭安全格和地雷总数仍然成立。

“容易”有一个严格含义：如果存在一种合法布局，使这次点击的位置没有雷，就采用安全布局；如果每种合法布局都要求那里有雷，仍然会失败。它不是自动提示，也不是先生成一个保证不猜就能通关的棋盘。用户误插的旗帜不能变成规则事实，否则玩家只需随意插旗，就能改变系统对安全性的判断。

| 体验承诺 | 规则或会话需要承担的责任 |
| --- | --- |
| 第一次有效揭格安全 | 首击时才确定布局，排除点击位置 |
| 数字不会悄悄变化 | 调整布局必须保持所有已揭数字 |
| 快速展开不等于免死 | 旗数符合条件后，仍按真实规则逐格揭开 |
| 切出应用不消耗成绩时间 | 会话按有效游戏区间累计时间 |
| 新局不会突然变回旧局 | 后台结果写回前检查对局代次 |

这些承诺决定了模块边界。比如“数字不变”应该在没有窗口的规则检查里验证；“切出应用停止计时”则必须由知道应用状态的会话处理。

## 用两个模块表达当前的规模

![两层代码，分别负责规则与桌面体验](images/MS01-inline-01.png)

*技术示意：两层代码，分别负责规则与桌面体验。*


项目通过 Swift Package 定义规则库和桌面应用。下面是包配置的实际内容。

源码节选：[Package.swift，第 1～11 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Package.swift#L1-L11)。

```swift
// swift-tools-version: 6.0
import PackageDescription

let package = Package(name: "Minesweeper", platforms: [.macOS(.v14)], products: [
    .library(name: "MinesweeperCore", targets: ["MinesweeperCore"]),
    .executable(name: "Minesweeper", targets: ["MinesweeperApp"])
], targets: [
    .target(name: "MinesweeperCore"),
    .executableTarget(name: "MinesweeperApp", dependencies: ["MinesweeperCore"], resources: [.copy("Resources/Audio")]),
    .executableTarget(name: "MinesweeperChecks", dependencies: ["MinesweeperCore"], path: "Tests/MinesweeperChecks")
])
```

`MinesweeperCore` 负责配置、棋盘和求解器，`MinesweeperApp` 依赖它，并处理 SwiftUI、AppKit 与音频资源。独立的 `MinesweeperChecks` 可执行程序同样只依赖规则库，用于运行断言检查。

这里没有为了形式再拆一个通用展示层。一个小项目首先需要可理解的边界，而不是更多目录。只有当多个前端共享展示逻辑、会话变得难以测试，或者构建依赖出现明显负担时，再讨论进一步拆分才有依据。

Package 中声明的 macOS 14 是部署下限，不等于我已经在所有 macOS 14 设备上验证过。工具链版本、部署配置和实际验收环境，应当分别记录，不能用一行配置替代平台测试。

## 棋盘保存事实，会话协调副作用

棋盘是值类型，保存雷、已揭格、旗帜和结局。它不需要知道音量、窗口焦点，也不需要在触雷时直接播放声音。

源码节选：[Sources/MinesweeperCore/Game.swift，第 25～41 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperCore/Game.swift#L25-L41)。

```swift
public enum Outcome: String, Codable, Sendable { case ready, playing, won, lost }
public struct Move: Sendable {
    public var revealed: [Int] = []
    public var exploded: Int?
    public var changed: Bool = false
    public init() {}
}
public struct Game: Codable, Sendable {
    public let id: UUID
    public let configuration: Configuration
    public private(set) var mines: Set<Int> = []
    public private(set) var revealed: Set<Int> = []
    public private(set) var flags: Set<Int> = []
    public private(set) var outcome: Outcome = .ready
    public private(set) var exploded: Int?
    public private(set) var startedAt: Date?
    public init(configuration: Configuration) { self.id = UUID(); self.configuration = configuration }
```

这里把集合的写权限限制在类型内部，让外部通过揭格、插旗等操作改变状态。这样，视图不能随手把一个雷格塞进已揭集合，绕开胜负判断。`Move` 则用来报告一次操作揭开了哪些格子、是否触雷，以及是否发生有效变化，供上层选择反馈。

但 `Codable` 的存在提醒我们：状态也可能从存档进入。操作入口受控，不意味着恢复的数据天然可信。因此读取之后仍需检查结构，不能把访问控制当成存档校验。

会话负责另一组事实：当前是否暂停、应用是否活跃、后台是否忙碌、设置是否显示，以及操作是否被暂时阻止。

源码节选：[Sources/MinesweeperApp/Session.swift，第 71～83 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperApp/Session.swift#L71-L83)。

```swift
@MainActor final class Session: ObservableObject {
    @Published var game: Game
    @Published var preferences: Preferences
    @Published var history: [Record]
    @Published var elapsed: Double
    @Published var paused = false
    @Published var active = true
    @Published var busy = false
    @Published private(set) var showWorkHint = false
    @Published var settingsVisible = false
    @Published var settingsRequested = false
    @Published var settingsPage: SettingsPage = .game
    @Published var pendingNew: Configuration?
```

这些字段虽然都会影响“当前能否操作”，却不能合成一个布尔值。后台搜索需要阻断输入，却不一定要停止背景音乐；打开设置需要暂停对局，却不代表游戏已经结束。一个状态只表达一件事，上层才能按场景组合。

## 沿着一次点击理解调用关系

![一次点击，沿同一条路径完成](images/MS01-inline-02.png)

*技术示意：一次点击，沿同一条路径完成。*


假设玩家点击一个未揭格。输入层先把鼠标坐标转换成格子编号，然后交给 `Session.reveal`。会话检查暂停、忙碌和结局，保存棋盘快照，安排后台规则计算。规则层返回新棋盘与操作结果，会话核对这仍属于当前对局，再更新画面、记录结局、播放音效和保存。

整个过程中，Canvas 只根据已有状态画图。它不会在绘制数字时顺便判断胜利，也不会因为动画还没播完就延迟成绩入库。这样，关闭动画后，游戏仍然沿着完全相同的规则路径运行。

反过来，如果把胜利判断放进某个视图的动画完成回调，窗口消失、减少动态效果或动画被取消，都可能影响业务结果。表现和规则一旦互相依赖，小功能就会变成一串难复现的时序问题。

## 用完整的一局组织验收

我会把检查分成三层，但不机械地要求每层使用同一种工具。规则层验证邻域、展开、布局约束和胜负；会话层验证暂停恢复、历史去重、旧任务失效；真实界面层观察鼠标键盘、全屏设置、音量与明暗对比。

一个最小的验收故事可以是：新建一局，先插旗，再揭格；切出应用后回来，打开设置并关闭，主动继续；最终完成一局，再重启应用查看成绩。这个过程同时覆盖“未开始”和“进行中”，比只截图一张漂亮棋盘更容易发现边界错误。

验收还应包含失败故事。例如经典模式触雷后继续点击，规则应该拒绝变化；保存失败时界面应该给出错误；新局替换后台搜索时旧结果不能覆盖新棋盘。成功路径说明功能可用，失败路径才暴露职责是否清晰。

## 用一个需求变更检查边界是否成立

假设现在要求“关闭背景音乐，但保留胜利音效”。这个变更应该主要落在偏好、音频控制和设置页，Game 的雷集合与胜利判断没有理由变化。如果改一个音量开关还得修改求解器，就说明副作用已经混进规则。

再换一个需求：“首击尽量展开空白”。它首先改变布局选择，再增加边角与密集棋盘的规则检查，Canvas 仍旧读取同样的 revealed 集合。只有需要调整说明文案时，界面才跟着变化。用这种具体变更做一次纸面演练，比单纯看目录命名更能判断模块是否分得合适。

还有一类需求会跨层，例如增加一种结局。规则层定义何时发生，会话层决定计时与历史，界面层决定文字和图形，存档层判断旧数据如何读取。跨层不是坏事，关键是每层承担不同责任，而不是在三个地方重复实现同一判断。

文档也可以按这种责任分工组织：产品说明写用户能期待什么，规则说明写状态约束，验收记录写哪个环境做了哪些检查。把三者混成一个长期更新的大文件，容易出现早期计划与当前事实并排却没有时间标记的情况。

阅读这个项目，可以先追踪一个实际操作入口，查看它修改的状态与触发的副作用，再回到包依赖核对这些代码放在哪里。这样能发现名义上放在 Core 的代码是否真的独立，也能看到名字很像界面的 Session 实际承担了多少业务协调。架构图最好来自这条调用链，而不是先画好盒子再把代码硬塞进去。

## 为后续文章留下可核对的依据

本系列以固定提交为已提交源码基线。工作区另有一份首击邻域保护改动，我会在相关篇目明确标注本地补丁，不把它假装成 GitHub 上已经存在的代码。历史文档中的耗时与检查结果也保留时间背景，不直接作为当前环境的结论。

对这个项目而言，值得复用的经验是：先把承诺变成可检查的状态约束，再让模块负责各自能观察到的事情。规则库不知道窗口是否全屏，窗口也不应该决定一格是否必然有雷。有了这个基础，后面的复杂功能才能沿着明确的路径增加。

## 延伸阅读

- [成为全栈·Vue 管理后台篇·Pinia 与 Zustand：客户端状态应该保存什么](https://blog.csdn.net/fungleo/article/details/170566676)：它同样讨论客户端应该保存哪些状态，可对照棋盘事实与界面状态的分工。

各位看官，如果本文的实践对你有帮助，欢迎点赞、收藏，也欢迎关注我的博客。有什么不同的做法或踩过的坑，欢迎在评论区交流，谢谢大家！

> **本文由 FungLeo 主导，Deepseek 优化校阅，转发请注明首发地址，谢谢大家！**
