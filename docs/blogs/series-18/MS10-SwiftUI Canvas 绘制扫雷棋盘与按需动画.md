# Swift macOS 开发实战·扫雷篇 10｜SwiftUI Canvas 绘制扫雷棋盘与按需动画

![扫雷篇 10 · Canvas 棋盘绘制](images/MS10-cover.png)

*封面为深色技术风主题示意，棋盘用于装饰。*

> 示例项目：[Minesweeper-Swift](https://github.com/fengcms/Minesweeper-Swift)。已提交源码基线为 [`9dcffc8`](https://github.com/fengcms/Minesweeper-Swift/commit/9dcffc85c0b1a853962a67710f5e4410879507cd)；节选需结合所在文件的类型与上下文阅读。

扫雷棋盘上要画的东西并不少。未揭格、数字、旗帜和地雷各有样式，还要叠加键盘焦点、展开反馈与触雷效果。高级棋盘有数百个格子，这些内容最好使用同一套尺寸和坐标计算。

项目采用 `SwiftUI Canvas` 集中绘制棋盘，上面再覆盖一个输入视图，负责接收鼠标和键盘操作。绘制时读取棋盘状态，操作时把命令交给会话，两部分共用格子边长，避免看见的位置和点到的位置不一致。

下面先算棋盘尺寸，再看每格如何根据状态绘制，最后处理动画刷新。Canvas 画出的图形不会自动成为逐格控件，所以输入和辅助功能仍然需要另外补上，不能因为棋盘已经显示出来，就认为交互也一并完成了。

## 先确定一个共同的格子边长

![绘制与命中，共用一个格子边长](images/MS10-inline-01.png)

*技术示意：绘制与命中，共用一个格子边长。*


棋盘要保持正方形格子，不能横向刚好铺满、纵向却拉长。项目分别根据可用宽度除列数、可用高度除行数，取较小值，再限制在 18～44 点之间。

源码节选：[Sources/MinesweeperApp/Board.swift，第 10～13 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperApp/Board.swift#L10-L13)。

```swift
GeometryReader { geometry in
    let config = session.game.configuration
    let cell = max(18, min(44, floor(min((geometry.size.width - 32) / Double(config.columns), (geometry.size.height - 32) / Double(config.rows)))))
    let size = CGSize(width: cell * Double(config.columns), height: cell * Double(config.rows))
```

例如可用区域为 620×400、棋盘 30×16，扣除预留空间后，横向约能分到 19.6 点，纵向约 23 点，取整后使用 19 点。最终棋盘宽高分别是 570 和 304 点，剩余空间用于居中和留白。

下限 18 保护基本可读性，上限 44 避免小棋盘在大窗口里过分膨胀。但下限也意味着：如果容器小到连每格 18 点都放不下，公式不会继续缩小，存在超出可用区域的可能。主窗口的最小尺寸与布局约束需要一起考虑，不能宣称这个公式对任何容器都保证不溢出。

## 绘制坐标与输入坐标必须同源

编号 i 的左上角是 x = (i % columns) × cell，y = (i / columns) × cell。背景矩形在格子里留一圈空隙，避免相邻格子粘成一整块。数字、旗帜和地雷也都按 cell 的比例定位。

源码节选：[Sources/MinesweeperApp/Board.swift，第 42～56 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperApp/Board.swift#L42-L56)。

```swift
let colors: [Color] = [.clear] + GameColor.numbers.map { palette.color($0) }
for i in 0..<config.count {
    let x = Double(i % config.columns) * cell, y = Double(i / config.columns) * cell
    var rect = CGRect(x: x + 1, y: y + 1, width: cell - 2, height: cell - 2)
    let open = game.revealed.contains(i)
    let hit = game.exploded == i
    let flag = game.flags.contains(i)
    if duration > 0 && session.flagAnimation == i && age < duration {
        let scale = 0.94 + 0.06 * min(1, age / duration)
        rect = rect.insetBy(dx: cell * (1 - scale) / 2, dy: cell * (1 - scale) / 2)
    }
    let shape = Path(roundedRect: rect, cornerRadius: 3)
    let base = palette.color(open ? .revealed : .covered)
    context.fill(shape, with: .color(hit ? palette.color(.explosion).opacity(0.7) : base))
    context.stroke(shape, with: .color(palette.color(.cellBorder).opacity(open ? 0.025 : 0.12)), lineWidth: 0.6)
```

`open`、`hit` 和 `flag` 分别来自已揭集合、触雷编号和旗帜集合。绘制时先确定格子底色，再叠加内容与反馈。颜色通过语义角色读取，Canvas 不需要知道“暗色模式下数字 3 应该用哪个 RGB 值”。

如果输入层另算了一套 cell，或者把外框留白也算进格子坐标，用户看到的格子与点击命中的格子就会错开。项目给 Canvas 和 BoardInput 相同的棋盘尺寸、相同边长，让外框装饰留在它们外面。

## 终局显示要尊重状态含义

正常已揭格显示数字，零格不绘制数字；失败时显示隐藏地雷与错误旗帜；胜利时使用旗帜展示完整雷区。焦点边框则由键盘导航状态决定，不依赖鼠标悬浮。

同一个格子可能需要多层表现。例如被点击的雷格有爆炸底色，还可以叠加衰减的高亮边框。这些都是 `exploded` 与时间共同推导的画面，不需要往规则模型添加“爆炸动画第几帧”。

这样的分层让静态恢复很自然：重新打开一个失败存档，即使没有上次的动画时间线，也能正确显示最终棋盘。业务结果完整存在于模型中，临时反馈不承担保存事实的责任。

## TimelineView 只在有反馈时推进

项目把 Canvas 放在 TimelineView 内，通过时间计算反馈进度，但当没有动画或动画被关闭时暂停时间线。

源码节选：[Sources/MinesweeperApp/Board.swift，第 19～24 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperApp/Board.swift#L19-L24)。

```swift
TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !session.animationRunning || session.animationDuration == 0)) { timeline in
    Canvas { context, _ in draw(context: &context, cell: cell, date: timeline.date) }
        .frame(width: size.width, height: size.height)
}
BoardInput(session: session, cell: cell, focus: session.focused, revision: session.game.revealed.count + session.game.flags.count, hidden: session.paused || !session.active)
    .frame(width: size.width, height: size.height)
```

`minimumInterval` 为 1/30，表达当前时间线更新的间隔设置，不保证每台机器都精确以 30 帧运行。更重要的是 paused 条件：棋盘静止时，没有必要仅仅为了画相同内容持续推进动画时间。

暂停时间线不意味着棋盘不再响应模型更新。规则结果、主题切换等状态变化仍会驱动视图刷新；时间线负责的是“时间自己过去时，画面需不需要变化”。把这两种更新来源区分开，才不会为了实时显示数字而永久运行动画。

## 展开效果不遮住新信息

格子展开后，数字立即可见，反馈使用边框亮度衰减。项目根据格子与起点的曼哈顿距离增加一点延迟，形成扩散感，而不是把新数字盖住等动画完成。

这里的距离只是视觉近似，不是实际展开路径。对角线与障碍旗帜可能使规则遍历顺序不同，因此不能把动画解释为求解器逐格工作的实时记录。

| 动画对象 | 使用的数据 | 不应该影响的结果 |
| --- | --- | --- |
| 插旗轻微缩放 | 标记编号、动画起始时间 | 旗帜是否已生效 |
| 展开边框 | 本次揭格列表、距离 | 数字何时进入规则状态 |
| 触雷高亮 | exploded、时间 | 失败判定与历史记录 |
| 胜利纸屑 | 结局、庆祝时长 | 胜利是否已经保存 |

这些反馈结束后，画面回到完全由棋盘状态决定的稳定结果。

## 减少动态效果应当沿同一条路径生效

![外观与动画设置中的速度和减少动态效果说明](images/MS10-inline-02.jpg)

*应用实拍：外观与动画设置中的速度和减少动态效果说明。截图来自项目现有 1.1.0 构建，在独立验证目录中操作。*


会话根据用户动画设置与系统减少动态效果偏好计算统一时长。时长为零时，TimelineView 暂停，绘制函数中的动态分支也被跳过。规则操作、成绩和音效事件仍按各自条件执行。

不要只关纸屑却留下插旗缩放，也不要让“无动画”变成“等待零秒再异步结算”。统一的时长入口能减少遗漏，但原生全屏切换等系统动画并不由这段棋盘代码控制，界面说明需要区分范围。

## 用同一状态做静态与动态对照

排查绘制错误时，可以固定一份已知棋盘，分别在动画开启和关闭时查看最终画面。两个版本的数字、旗帜、错误标记和结局应该相同，只有过渡过程不同。若关闭动画后少显示一个数字，说明表现逻辑已经错误地承担了状态推进。

缩放检查也可以固定焦点编号。把窗口从初始大小调大，再调回允许的最小尺寸，观察焦点边框是否始终包住同一格，数字是否居中，棋盘外框是否与输入区域一致。相比每次都随机点一局，这种固定输入更容易发现几何偏差。

明暗检查则使用同一份状态切换方案，关注已揭与未揭能否区分、错误旗帜能否辨认、焦点是否压过数字。仅比较背景颜色是否变黑，不足以验证整个棋盘的可读性；叠加透明度之后，色值看起来合格也可能失去对比。

胜利纸屑通过编号与时间计算位置，不需要为每一片纸屑建立持久化对象。这样的程序化效果适合短暂装饰，但不会复现真实物理，也不保证每次效果都有独立随机轨迹。读者如果需要复杂粒子系统，应另外定义生命周期与性能预算。

性能观察应覆盖静止、单格操作、大面积展开和胜利庆祝，而不是只测初始空棋盘。当前 TimelineView 已经表达“没有动画就停止时间推进”的意图，下一步若要优化，应先确认实际重绘频率和绘制耗时，再决定缓存数字或预计算集合是否值得。

这套对照方法的好处是把问题拆成状态、几何、主题和时间四个维度。一次只改变一个维度，更容易知道错误来自规则数据、尺寸计算，还是动画绘制条件。

## 这项选择的成本也要承认

集中绘制让棋盘样式容易统一，但逐格按钮语义、独立焦点和辅助功能树需要额外实现。当前项目有棋盘级描述与键盘焦点信息，并不是每格都有完整的原生可访问控件。

绘制函数里也有逐格计算与列表查询。以当前规模可以先保持直观，若测量发现持续帧开销明显，再考虑缓存与集合化；本轮没有做渲染性能基准，不能凭使用 Canvas 就声称性能已经最优。

棋盘绘制需要保持三件事一致：所有图形使用相同坐标，所有颜色来自语义角色，所有动画都能停下来。这样，棋盘既能在操作时给出反馈，也能在没有事情发生时安静地保持结果。

## 延伸阅读

- [成为全栈·Flutter App 篇·从 React 到 Flutter：声明式 UI 相似，状态与布局模型哪里不同](https://blog.csdn.net/fungleo/article/details/167266219)：可对照声明式 UI 的状态与布局模型，理解绘制刷新和规则更新为什么需要分开。

**本系列回顾：**

- 第 09 篇《加载提示不该闪烁：把忙碌、提示和动画分开》。

各位看官，如果本文的实践对你有帮助，欢迎点赞、收藏，也欢迎关注我的博客。有什么不同的做法或踩过的坑，欢迎在评论区交流，谢谢大家！

> **本文由 FungLeo 主导，Deepseek 优化校阅，转发请注明首发地址，谢谢大家！**
