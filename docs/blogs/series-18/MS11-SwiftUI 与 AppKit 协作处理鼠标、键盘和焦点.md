# Swift macOS 开发实战·扫雷篇 11｜SwiftUI 与 AppKit 协作处理鼠标、键盘和焦点

![扫雷篇 11 · 鼠标键盘与焦点](images/MS11-cover.png)

*封面为深色技术风主题示意，棋盘用于装饰。*

> 示例项目：[Minesweeper-Swift](https://github.com/fengcms/Minesweeper-Swift)。已提交源码基线为 [`9dcffc8`](https://github.com/fengcms/Minesweeper-Swift/commit/9dcffc85c0b1a853962a67710f5e4410879507cd)；节选需结合所在文件的类型与上下文阅读。

上一篇用 Canvas 把棋盘画出来了，接下来还得让它能操作。扫雷除了左键揭格，还要右键插旗、Control 点击、双击数字，以及方向键、空格和回车等键盘操作。

如果只给画布加一个点击手势，后面这些事情就不好统一处理了。比如点击后谁接收键盘事件，窗口坐标怎么转换成格子编号，设置面板打开时是否还允许操作棋盘，都需要明确的入口。

项目用 `NSViewRepresentable` 接入 AppKit 的 `NSView`，在这里识别原生事件，再调用会话中的揭格和插旗方法。我们先看这层桥接怎样与 Canvas 对齐，再看焦点、暂停和辅助功能描述。输入方式可以不同，但不能各自维护一套游戏规则。

## 输入层覆盖真实棋盘区域

BoardInput 与 Canvas 使用相同的 cell 和 frame，创建一个透明的 InputView。它持有对会话的弱引用，更新时接收最新边长，并刷新辅助功能描述。

源码节选：[Sources/MinesweeperApp/Board.swift，第 110～118 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperApp/Board.swift#L110-L118)。

```swift
struct BoardInput: NSViewRepresentable {
    var session: Session
    var cell: Double
    var focus: Int
    var revision: Int
    var hidden: Bool
    func makeNSView(context: Context) -> InputView { let view = InputView(); view.session = session; view.cell = cell; return view }
    func updateNSView(_ view: InputView, context: Context) { view.session = session; view.cell = cell; view.updateAccessibility() }
}
```

这里的 `focus`、`revision` 和 `hidden` 让桥接视图关联焦点、棋盘变化与遮罩状态；实际辅助功能内容通过会话读取。InputView 本身不保存另一份地雷或旗帜集合，因此不存在两套棋盘同步的问题。

绘制层外侧的阴影和边框不属于格子区域。输入视图只覆盖真实棋盘，避免把装饰留白误算成第一行或最后一列。这个边界在窗口缩放后尤其需要检查。

## 先统一坐标方向

![一次鼠标事件，先变成局部坐标](images/MS11-inline-01.png)

*技术示意：一次鼠标事件，先变成局部坐标。*


AppKit 视图的坐标约定与棋盘从左上角开始编号的习惯，需要明确对齐。InputView 将 `isFlipped` 设为 true，再把窗口事件坐标转换到自身局部坐标。

源码节选：[Sources/MinesweeperApp/Board.swift，第 119～140 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperApp/Board.swift#L119-L140)。

```swift
@MainActor final class InputView: NSView {
    weak var session: Session?
    var cell: Double = 28
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        guard let session, let i = index(event) else { return }
        session.showKeyboardFocus = false
        if event.modifierFlags.contains(.control) { session.flag(i) }
        else { session.reveal(i, chord: event.clickCount >= 2 && session.game.revealed.contains(i)) }
    }
    override func rightMouseDown(with event: NSEvent) { window?.makeFirstResponder(self); if let i = index(event) { session?.showKeyboardFocus = false; session?.flag(i) } }
    override func keyDown(with event: NSEvent) {
        if [123,124,125,126,49,36].contains(event.keyCode) || event.charactersIgnoringModifiers?.lowercased() == "f" { session?.key(event.keyCode, characters: event.charactersIgnoringModifiers) } else { super.keyDown(with: event) }
    }
    func index(_ event: NSEvent) -> Int? {
        guard let session else { return nil }
        let p = convert(event.locationInWindow, from: nil)
        guard bounds.contains(p) else { return nil }
        return Int(p.y / cell) * session.game.configuration.columns + Int(p.x / cell)
    }
```

命中时先检查 `bounds.contains`，再用坐标除边长得到行列。不能直接把 `locationInWindow` 除以 cell，因为窗口里还有标题栏、工具栏和其他布局偏移。

鼠标按下时先让输入视图成为 first responder，这样接下来的方向键与 F 才有明确接收者。Control 点击优先解释为插旗；普通连续点击只有目标已揭开时才请求快速展开。真正能否展开，仍由 Session 与 Game 再判断。

右键也会取得焦点并发起插旗。没有消费的键盘事件传给 `super`，而不是把整个窗口的按键全部吞掉。输入桥接的职责是识别自己拥有的命令，不是接管应用中的所有快捷键。

## 所有输入方式汇合到会话

鼠标与键盘最终调用同一组 `flag`、`reveal` 方法，暂停、失活、忙碌与设置显示统一在会话中阻止。这样即使遮罩因为某个布局问题没有挡住事件，规则入口仍有保护。

源码节选：[Sources/MinesweeperApp/Session.swift，第 271～284 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperApp/Session.swift#L271-L284)。

```swift
func key(_ keyCode: UInt16, characters: String?) {
    guard !blocked else { return }
    let c = game.configuration.columns, count = game.configuration.count
    showKeyboardFocus = true
    switch keyCode {
    case 123: focused = max(0, focused - 1)
    case 124: focused = min(count - 1, focused + 1)
    case 125: focused = min(count - 1, focused + c)
    case 126: focused = max(0, focused - c)
    case 49: reveal(focused)
    case 36: reveal(focused, chord: game.revealed.contains(focused))
    default: if characters?.lowercased() == "f" { flag(focused) }
    }
}
```

方向键只移动焦点，空格揭格，回车在已揭格上请求快速展开，F 插旗。显示焦点与执行动作分开，因此读者可以看到当前选择，而不必每移动一步都改变棋盘。

这段实现按一维索引做左右移动，所以从某行第一格向左，会移动到上一行最后一格；上下则按列数增减并夹紧到全盘边界。这是当前行为，不应在文章里说成“左右键绝不会跨行”。如果未来希望停在每行边缘，需要显式引入行内坐标限制。

## 暂停需要同时处理显示与动作

![鼠标与键盘，汇合到同一组命令](images/MS11-inline-02.png)

*技术示意：鼠标与键盘，汇合到同一组命令。*


项目在暂停或应用失活时，用实色覆盖棋盘，并显示暂停说明。显示覆盖只保护视觉信息，输入阻断仍由 `blocked` 完成；辅助功能描述也改成“已暂停”，避免视觉遮住后，当前焦点仍朗读原数字。

| 层次 | 暂停时要做的事 |
| --- | --- |
| 画面 | 遮住数字、旗帜和布局 |
| 会话 | 拒绝揭格、插旗和导航命令 |
| 时间 | 停止累计有效用时 |
| 辅助功能 | 不继续暴露焦点格的游戏信息 |

其中任何一层遗漏，暂停都可能只完成了一部分。例如只画遮罩却继续累计时间，用户调整设置后成绩就变差；只阻止鼠标却允许键盘揭格，则是另一条入口绕过保护。

## 辅助功能应准确描述完成度

当前 InputView 被标记为一个棋盘 group，提供行列规模、操作说明，以及当前焦点位置和格子状态。未揭格描述为未揭开，旗帜描述为已插旗，已揭格描述为数字，暂停时不继续报告这些内容。

这比完全没有描述更有帮助，但它不是逐格独立的可访问元素树，也不能仅凭这些 API 调用就宣称完整 VoiceOver 可玩。焦点变化是否被及时朗读、窗口切换后是否容易找回、设置控件是否可遍历，都需要真实辅助技术验收。

Canvas 的方便之处是集中绘制，代价之一就是输入和语义需要主动补齐。文章应该把补齐的范围写清楚，不能用“支持键盘”替代完整无障碍结论。

## 不让焦点成为第二份选中状态

项目只有会话中的 focused 表示键盘当前位置。Canvas 依据它画边框，InputView 依据它生成描述，键盘命令也用它决定目标。若输入视图自己再保存一个选中编号，就可能出现边框在 A、按空格却揭开 B 的不同步。

鼠标操作会把 showKeyboardFocus 设为 false，让视觉上不必一直显示键盘边框；随后方向键操作再显示它。这改变的是表现，不是删除 focused。玩家从鼠标切回键盘时，仍有一个明确起点。

右键在棋盘外发生时，命中检查应拒绝产生格子命令，即使窗口已经获得焦点也不应随意修改第零格。焦点取得与命中成功属于两件事，这也是为什么边界检查应该早于索引计算后的业务操作。

对于双击，还需要区分输入事件数量与业务动作数量。第一次点击未揭格可能已经发起后台工作，第二次事件到来时会被 busy 拦住；对已揭数字发起快速展开则要满足 canChord。不能仅凭 clickCount 大于一，就绕过会话状态直接批量揭格。

一个具体检查可以是：先选中一块未揭格，按 F 插旗，再按空格，确认它没有被揭开；再次按 F 撤旗，空格才触发正常揭格。鼠标右键与左键重复同样步骤，最后比较状态。这样验证的是两种输入是否汇合到同一语义，而不只是各自都有响应。

如果以后增加新的输入方式，例如触控板手势或菜单操作，也应把它翻译成既有会话命令。不要为了快捷实现而直接改 flags 或 revealed 集合，否则暂停、计时、音效与保存都可能被绕过。输入桥接越薄，跨设备行为越容易保持一致。

键盘导航还要考虑终局行为。当前 key 入口主要检查 blocked，方向键仍可改变终局焦点，而 reveal 和 flag 自己拒绝改变结局。焦点可移动与棋盘可修改并非同一权限，这也让用户有机会查看最终状态。若后续要求终局完全冻结导航，应明确改动这一层，而不是依靠某个绘制分支偶然不显示边框。测试应分别检查焦点编号和游戏集合，才能判断到底哪种行为发生了。

## 真实窗口里怎么检查

可以先从边缘命中开始：点击左上、右下与棋盘外侧，确认没有偏移和越界；改变窗口尺寸后再重复。然后测试左键、右键、Control 点击与双击数字，观察它们是否进入正确会话命令。

再检查焦点链：点击棋盘后方向键可用；打开设置时输入框可以正常输入；关闭设置后回到棋盘，能重新获得操作焦点。对于菜单快捷键和确认弹窗，要避免输入监听器抢走原本属于文本编辑的动作。

本轮写作完成的是源码核对与隔离的逻辑检查，没有把上述全部 GUI 路径重新操作一遍，因此这些是可复用的验收步骤，不是本轮全部通过的声明。

SwiftUI 与 AppKit 的边界可以很简单：一方表达状态与布局，一方提供需要的原生事件，再把动作交回统一会话。只要不在桥接层偷偷维护第二套规则，混合使用也能保持清楚。

## 延伸阅读

- [成为全栈·Next.js 网站前台篇·响应式、可访问性与错误状态：内容站不能只验桌面首页](https://blog.csdn.net/fungleo/article/details/167172856)：可对照响应式、可访问性与错误状态的验收范围，避免只看正常鼠标路径。

**本系列回顾：**

- 第 10 篇《SwiftUI Canvas 绘制扫雷棋盘与按需动画》。

各位看官，如果本文的实践对你有帮助，欢迎点赞、收藏，也欢迎关注我的博客。有什么不同的做法或踩过的坑，欢迎在评论区交流，谢谢大家！

> **本文由 FungLeo 主导，Deepseek 优化校阅，转发请注明首发地址，谢谢大家！**
