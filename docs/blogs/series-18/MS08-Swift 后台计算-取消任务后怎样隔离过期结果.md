# Swift macOS 开发实战·扫雷篇 08｜Swift 后台计算：取消任务后怎样隔离过期结果

![扫雷篇 08 · 后台任务与取消](images/MS08-cover.png)

*封面为深色技术风主题示意，棋盘用于装饰。*

> 示例项目：[Minesweeper-Swift](https://github.com/fengcms/Minesweeper-Swift)。已提交源码基线为 [`9dcffc8`](https://github.com/fengcms/Minesweeper-Swift/commit/9dcffc85c0b1a853962a67710f5e4410879507cd)；节选需结合所在文件的类型与上下文阅读。

容易模式可能需要搜索安全布局，这部分计算放在后台执行，界面才不会跟着卡住。不过，后台算完以后，结果不能不加判断就写回来。

比如旧棋盘还在计算，用户已经开始了新局。过了一会儿旧结果返回，如果直接更新 `game`，眼前的新棋盘就又变成旧棋盘了。即使新局时调用了 `cancel()`，也不能保证旧任务马上停止，已经算出的结果仍然可能到达写回入口。

所以这里需要两步处理：后台拿棋盘快照计算，返回时再检查这份结果属于哪一局。我们沿着 `Session.reveal` 和 `newGame` 看一遍，重点看代次校验放在哪里，以及哪些清理操作也必须放在校验之后。只拦住棋盘赋值，还不够。

## 先区分谁拥有可变状态

`Session` 标记为 `@MainActor`，拥有界面观察的棋盘、忙碌状态、计时和历史。后台计算不拿着会话对象直接修改这些属性，而是接收当前 `Game` 的值快照，在自己的局部变量上执行规则。

`Game` 与 `Move` 都声明为 `Sendable`，方便把规则输入输出跨任务传递。这里并不是把一个共享可变棋盘加锁后交给多个线程，而是计算完成后再整体交回新值。

源码节选：[Sources/MinesweeperApp/Session.swift，第 209～222 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperApp/Session.swift#L209-L222)。

```swift
busy = true
let current = game, token = generation, delay = workDelay
hintTask?.cancel(); showWorkHint = false
hintTask = Task {
    try? await Task.sleep(for: .milliseconds(300))
    guard !Task.isCancelled, generation == token, busy else { return }
    showWorkHint = true
}
let task = Task.detached(priority: .userInitiated) {
        if delay > .zero { try? await Task.sleep(for: delay) }
        var updated = current
        let move = chord ? updated.chord(index) : updated.reveal(index)
        return (updated, move)
}
```

`current` 表示开始计算那一刻的棋盘，`token` 表示那一刻的对局代次。真正的规则工作在 detached 任务里修改 `updated`，返回棋盘和操作差量。界面只在后续接收结果时更新自己的状态。

## 取消是请求，写回资格是另一回事

![旧任务返回，不代表还能写入](images/MS08-inline-01.png)

*技术示意：旧任务返回，不代表还能写入。*


设一次后台搜索属于对局 A。用户立即开始 B，对局 A 的任务收到取消请求，但它可能正在某个还没检查取消的循环里，也可能已经算出结果，正等主执行器处理写回。

因此，即使调用了 `cancel()`，仍然必须在写回入口比较代次。

源码节选：[Sources/MinesweeperApp/Session.swift，第 223～237 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperApp/Session.swift#L223-L237)。

```swift
work = task
Task {
    let result = await task.value
    guard generation == token else { return }
    work = nil; hintTask?.cancel(); showWorkHint = false
    game = result.0; busy = false; lastTick = ProcessInfo.processInfo.systemUptime
    if terminal { paused = false }
    let move = result.1
    if move.changed {
        feedback(revealed: move.revealed)
        if game.outcome == .won { record("胜利"); audio.play("win", preferences: preferences) }
        else if game.outcome == .lost { record("失败"); audio.play("lose", preferences: preferences) }
        else { audio.play(chord || move.revealed.count > 1 ? "expand" : "click", preferences: preferences) }
    }
    syncAudio(); save()
```

这个判断位于修改棋盘、清除忙碌状态、记录成绩之前。若代次不同，旧任务整段写回都退出，而不是只跳过 `game = result.0`。否则它仍可能把 B 的忙碌状态清掉，或者取消 B 的提示任务。

可以把 token 理解为结果的归属凭证：任务返回时，它需要证明自己仍然属于当前对局。已经过期的任务没有资格做清理，清理工作应由切换对局的入口负责。

## 新局入口统一失效旧工作

新局会先结算上一段有效时间，必要时记录放弃，然后更新代次，取消计算、延迟提示和动画任务，并初始化新状态。

源码节选：[Sources/MinesweeperApp/Session.swift，第 184～193 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperApp/Session.swift#L184-L193)。

```swift
func newGame(_ config: Configuration) {
    guard config.valid else { return }
    accountTime()
    if game.outcome == .playing { record("放弃") }
    generation = UUID(); work?.cancel(); work = nil; hintTask?.cancel(); showWorkHint = false; animationTask?.cancel(); animationRunning = false; busy = false; paused = settingsVisible
    withAnimation(.easeInOut(duration: animationDuration)) { game = Game(configuration: config) }
    preferences.configuration = config
    elapsed = 0; focused = 0; lastMove = []; flagAnimation = nil; animationDate = .distantPast
    pendingNew = nil; audio.reset(); audio.play("new", preferences: preferences); syncAudio(); save()
}
```

代次先变化，再发起后续状态替换。这样无论旧结果之后什么时候回来，都不能通过校验。忙碌状态在这里主动复位，所以不会依赖旧任务一定回来才解锁界面。

一个典型时间线如下。

| 时刻 | 事件 | 当前代次 | 处理结果 |
| --- | --- | --- | --- |
| T0 | A 发起揭格计算 | A | 保存快照与 token A |
| T1 | 用户开始新局 | B | 取消旧任务，初始化 B |
| T2 | B 发起自己的计算 | B | 保存 token B |
| T3 | A 的结果返回 | B | token 不同，直接丢弃 |
| T4 | B 的结果返回 | B | 更新 B 并完成反馈 |

如果只看任务是否结束，不检查归属，T3 很容易把 B 覆盖成 A。这个错误通常需要快速连续操作才能出现，所以正常试玩不容易抓住。

## 为什么当前项目用对局代次就够了

会话在开始工作时设置 `busy`，操作入口通过 `blocked` 阻止同一局连续发起多个揭格任务。因此当前不需要为每次普通点击再维护一套序列号，主要需要隔离新局替换。

这个结论依赖现有输入策略。如果未来支持并行提示、可撤销操作或允许搜索期间继续修改棋盘，对局 ID 相同也可能对应不同状态版本。那时应考虑请求编号或状态版本，而不是机械复用当前 token 粒度。

这里也存在范围边界：暂停、关闭设置等行为并不都更新 generation。代次表达的是对局替换，不是“任何 UI 变化都使结果失效”。应该先确定哪些状态变化改变了计算前提，再选择失效条件。

## 取消不能冒充无解证明

求解器在搜索入口观察 `Task.isCancelled`，快速展开在逐格循环之间也检查取消。但当前返回类型没有单独的 cancelled 分支：搜索取消可能表现为 `nil`，批量展开可能返回已处理的部分结果。

这在被新局替换的任务中，通过 generation 校验避免了写回。若把求解器用于别的功能，却直接将 `nil` 显示为“这个位置必然有雷”，就可能把取消误认成推理结论。

未来如果需要对用户区分无解、取消、超时和无效输入，可以引入显式结果类型。那是进一步设计建议，当前源码并没有这样的枚举。文章要解释现状，不能把建议混进已经完成的能力。

## 逐项检查过期任务还能碰到什么

![写回之前，先守住整段副作用](images/MS08-inline-02.png)

*技术示意：写回之前，先守住整段副作用。*


检查这段异步代码，可以先把 await 之后的每个写操作列出来：替换棋盘、清除 work、取消提示、设置 busy、更新 lastTick、记录历史、播放音效、保存文件。只要其中任意一项属于当前会话，就必须放在归属校验之后。

例如旧结果没有覆盖棋盘，却仍把 lastTick 改成现在，看起来不容易察觉，但会影响新局计时；旧任务误播放失败音效，则会让用户看到新棋盘却听到爆炸声。竞态不只有“大画面回退”这一种症状。

新局入口也需要检查清理是否完整。假如只更新 generation 和 game，没有把 busy 清掉，旧任务回来又因为过期直接退出，界面可能永久被忙碌状态锁住。正确的责任分配是：新局负责撤销旧会话的可见工作状态，旧任务负责在发现失效后不再干涉。

还可以推演“旧任务 A 返回时新任务 B 仍在进行”的情况。A 如果在校验前执行 work = nil，就会把会话保存的 B 句柄清掉；之后再次新局虽然能使 B 的结果失效，却失去了及时请求取消 B 的机会。即便最终画面没有错误，也留下不必要的后台消耗。

所以 token 检查的位置比有没有 token 字段更重要。把它放在更新棋盘前一行但排在一串清理之后，仍然不能建立完整的隔离边界。

测试可以围绕这些具体后置状态设计，而不是只等待一段时间确认没有崩溃。保留新局 ID、配置和准备状态，检查忙碌与提示，必要时再观察历史数量，能让“旧任务已失效”成为可验证的事实。对于音效和文件写入次数，当前检查没有全部观测，后续增加可注入的副作用接口时，可以把这些也纳入确定性测试。

还有一种观察方式是给每次工作日志附上代次，只在开发检查中记录开始、取消、返回和接受四个事件。返回但未接受是正常的过期路径，不应被误报为丢失操作；接受时代次已经变化才是真正错误。记录这四类事件有助于解释异步行为，也避免把任务完成等同于业务提交。当前产品没有完整的结构化追踪系统，这是一种排查方法，而不是额外已实现的功能。

## 用可控延迟验证竞态

项目为会话提供 `workDelay`，测试可以制造一个尚未返回的后台操作，再立刻调用新局。等待超过延迟后，检查新棋盘仍处于准备状态、配置没有被替换、忙碌与提示都已经清除。

这种测试不需要依赖某次棋局恰好很难，也不需要靠人工快速点击赌时机。它控制的是任务生命周期，验证的是旧结果没有权限改变新状态。

测试时仍需隔离存档目录，因为新局和保存会改变历史。这里核对的是会话路径与对应检查，窗口关闭、系统休眠及其他任务交错，仍需分别安排场景验证。

把计算放到后台只是第一步。让每个返回结果说明“我属于哪一版状态”，再决定它有没有资格写入，才是这个功能在真实操作中保持稳定的关键。

## 延伸阅读

- [FengCMS · PHP+MySQL升级实录 ·并发一致性连环坑：模板缓存、排队保存、备份恢复的竞态](https://blog.csdn.net/fungleo/article/details/171114075)：旧任务与新状态的竞态也出现在缓存、保存和恢复流程中，可对照结果归属的处理。

**本系列回顾：**

- 第 06 篇《Swift 回溯求解器：约束传播、分支与剪枝》。

各位看官，如果本文的实践对你有帮助，欢迎点赞、收藏，也欢迎关注我的博客。有什么不同的做法或踩过的坑，欢迎在评论区交流，谢谢大家！

> **本文由 FungLeo 主导，Deepseek 优化校阅，转发请注明首发地址，谢谢大家！**
