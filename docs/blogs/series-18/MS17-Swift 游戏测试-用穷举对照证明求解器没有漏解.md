# Swift macOS 开发实战·扫雷篇 17｜Swift 游戏测试：用穷举对照证明求解器没有漏解

![扫雷篇 17 · 穷举对照测试](images/MS17-cover.png)

*封面为深色技术风主题示意，棋盘用于装饰。*

> 示例项目：[Minesweeper-Swift](https://github.com/fengcms/Minesweeper-Swift)。已提交源码基线为 [`9dcffc8`](https://github.com/fengcms/Minesweeper-Swift/commit/9dcffc85c0b1a853962a67710f5e4410879507cd)；节选需结合所在文件的类型与上下文阅读。

求解器返回一份布局，我们可以检查雷数和数字是否正确。但如果它直接返回无解，怎么知道是真的无解，还是代码漏掉了本来存在的答案？

拿几盘游戏试玩，遇不到错误，并不能回答这个问题。比较直接的办法，是先把变量数量缩小，把所有候选布局都枚举出来，再用这份结果对照正式求解器。小规模时枚举虽然笨，却容易检查，也不需要重复生产代码里的剪枝逻辑。

项目的规则检查就用了这种方法，再配合完整胜负和会话检查。本篇标题中的“证明没有漏解”，限定在构造的有限测试系统内；它不等于对任意规模输入做了形式化证明。下面先看对照器怎么写，再说明本轮复验实际通过了什么。

## 用简单方法检查复杂方法

![穷举对照器：验证“有没有解”](images/MS17-inline-01.png)

*技术示意：穷举对照器：验证“有没有解”。*


生产算法使用传播、分支与启发式，测试对照器则可以慢一点，只要足够直接。项目选择八个变量、三个雷，枚举 0～255 的位掩码，再筛选出雷数正确、点击位安全、所有方程成立的候选。

源码节选：[Tests/MinesweeperChecks/main.swift，第 10～27 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Tests/MinesweeperChecks/main.swift#L10-L27)。

```swift
for mask in 0..<256 where mask.nonzeroBitCount == 3 {
    let layout = Set((0..<8).filter { mask & (1 << $0) != 0 })
    for clueMask in [3, 15, 85, 170, 255] {
        let groups = [[0,1,2], [2,3,4], [4,5,6], [0,6,7]]
        let equations = groups.enumerated().filter { clueMask & (1 << $0.offset) != 0 }.map { Equation(cells: $0.element, target: Set($0.element).intersection(layout).count) }
        for clicked in 0..<8 {
            let valid = (0..<256).filter { candidate in
                candidate.nonzeroBitCount == 3 && candidate & (1 << clicked) == 0 && equations.allSatisfy { eq in eq.cells.filter { candidate & (1 << $0) != 0 }.count == eq.target }
            }
            let solved = MineSolver.solve(count: 8, total: 3, equations: equations, safe: [clicked])
            expect((solved != nil) == !valid.isEmpty, "穷举可满足性")
            let preferred = MineSolver.solve(count: 8, total: 3, equations: equations, safe: [clicked], preferred: layout, seed: UInt64(mask * 8 + clicked))
            expect((preferred != nil) == !valid.isEmpty, "随机与原布局偏好不改变可满足性")
            if let preferred { expect(preferred.count == 3 && !preferred.contains(clicked) && equations.allSatisfy { Set($0.cells).intersection(preferred).count == $0.target }, "偏好求解仍符合所有约束") }
            if let solved { expect(solved.count == 3 && !solved.contains(clicked) && equations.allSatisfy { Set($0.cells).intersection(solved).count == $0.target }, "布局符合约束") }
        }
    }
}
```

对于每个测试系统，枚举集合为空表示无解，非空表示至少有一个合法布局。随后分别调用普通求解与带原布局偏好的求解，对比“是否有解”，并检查返回布局真的符合每一条约束。

这样可以抓住两类错误：返回不存在的答案，以及漏掉本来存在的答案。只验证返回集合大小，会漏掉数字约束；只检查有解时合法，又会漏掉错误返回 nil 的情况。

## 对照器不要复制生产剪枝

如果测试也使用与生产完全相同的传播规则和分支顺序，两个实现可能犯同一个错误。位掩码枚举的价值，是用另一条更容易核对的路径得到参考结果。

它也有边界：项目穷举的是八变量候选布局，不是穷举所有可能的方程组合。约束组来自固定集合，安全点击逐个变化；这能提供较强的回归证据，但不代表覆盖任意重复变量、非法方程或所有取消时序。

测试解释必须把输入域说清楚。“跑了一万项断言”描述执行规模，却不能替代这些断言究竟覆盖了什么。

## 偏好不能改变可满足性

引入原布局偏好以后，最需要保护的是：同一组硬约束，带偏好与不带偏好应具有相同的有解结论。偏好只允许改变首先找到的解，不允许把合法解排除。

因此，检查不要求两次返回完全相同集合，而要求它们各自合法且有解性一致。如果把结果完全相等当成目标，反而会阻止算法合理改变搜索顺序。

| 检查对象 | 合适的断言 | 不合适的推论 |
| --- | --- | --- |
| 精确求解 | 与枚举有解性一致，返回解合法 | 所有规模都在固定时间完成 |
| 原布局偏好 | 不改变有解性 | 必定找到全局最少移动方案 |
| 固定种子分区 | 没有历史上的明显顶部聚集 | 所有合法布局等概率 |
| 完整胜局 | 操作链能到达正确终态 | GUI 每个入口都已验收 |

这些区别让测试名称与证据保持一致。

## 小系统之外，还要走完整游戏

核心检查还覆盖预设开局、序列化往返、容易模式数字保持、旗帜不参与约束、局部换雷与完整胜负。当前本地补丁又加入首击邻域保护和高密度配置。

本轮在 2026 年 11 月 29 日复跑规则检查，通过 10,804 项断言。随机棋局会影响条件分支中的断言数量，因此历史记录中的数量不必与本轮完全相同；不能为追求数字一致而改写输出。

同轮初级、中级、高级容易模式各三局耗时分别为 0.008、0.079、0.355 秒。这只是该环境的一次样本，机器、布局和工具链不同都会变化，不是界面响应的最坏上界。

## 会话检查关注时序与持久化

规则库不知道设置面板、忙碌提示和历史列表，所以另外需要会话检查。项目通过人工工作延迟，验证新局可以淘汰旧结果，提示在阈值后出现、完成后清除。

源码节选：[Tests/SessionChecks/main.swift，第 34～44 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Tests/SessionChecks/main.swift#L34-L44)。

```swift
let slow = Session(workDelay: .milliseconds(400))
slow.newGame(Configuration(columns: 9, rows: 9, mines: 80, easy: true))
slow.reveal(0)
precondition(slow.busy && !slow.showWorkHint)
try? await Task.sleep(for: .milliseconds(340))
precondition(slow.busy && slow.showWorkHint)
while slow.busy { try? await Task.sleep(for: .milliseconds(10)) }
precondition(!slow.showWorkHint && slow.game.outcome == .won)
slow.newGame(Configuration()); slow.reveal(0); slow.newGame(Configuration.presets[2])
try? await Task.sleep(for: .milliseconds(450))
precondition(!slow.busy && !slow.showWorkHint && slow.game.outcome == .ready)
```

这段代码不依赖“碰巧遇到一盘难题”，而是主动把任务保持在未完成阶段。它检查的是 token、busy 和提示的生命周期，不是求解性能。两种目标不要用同一个等待用例混在一起。

会话检查还会构造旧配色与损坏存档，因此必须运行在独立目录。只加一个 verification 标记而不提供唯一目录，可能复用固定临时路径；项目脚本使用 mktemp，再明确传入 verification-directory，隔离每次检查的数据。

## 测试脚本也有工具链假设

![测试结论，要与实际执行范围对应](images/MS17-inline-02.png)

*技术示意：测试结论，要与实际执行范围对应。*


仓库原脚本先构建规则模块，再手工编译 Session、主题和检查入口。

源码节选：[scripts/check-session.sh，第 1～8 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/scripts/check-session.sh#L1-L8)。

```bash
#!/bin/zsh
set -euo pipefail
cd "${0:A:h:h}"
swift build -c release --product MinesweeperChecks
binary_dir="$(swift build -c release --show-bin-path)"
check_dir="$(mktemp -d /tmp/minesweeper-session-checks.XXXXXX)"
swiftc -parse-as-library -I "$binary_dir/Modules" Sources/MinesweeperApp/Session.swift Sources/MinesweeperApp/SettingsPage.swift Sources/MinesweeperApp/Theme.swift Tests/SessionChecks/main.swift "$binary_dir/MinesweeperCore.build/Game.swift.o" -o "$check_dir/checks"
"$check_dir/checks" --verification --verification-directory "$check_dir/data"
```

本轮直接执行时，在导入 MinesweeperCore 阶段失败。原因是当前 Swift 6.4.2 默认构建系统产生的模块和对象位于 `out/Products/Release`，而脚本假设的是 `Modules` 目录和 `MinesweeperCore.build/Game.swift.o`。

我没有修改游戏脚本，而是根据实际产物路径，在临时目录编译相同会话源码与检查入口，再传入独立存档目录运行，结果通过。这个结论应准确写成“适配产物路径后会话检查通过”，不能掩盖原脚本在当前环境直接失败的事实。

## 让失败材料比通过数字更容易复用

如果某个小系统对照失败，最有用的输出是变量数、总雷数、方程列表、安全集合、偏好布局和种子，以及枚举器找到的候选与求解器结果。只有一句“穷举可满足性失败”，定位时还得重新追踪循环所在输入。

当前断言工具主要通过消息终止，后续可以增加失败输入输出，但不必把成功时每个候选都打印出来。保留最小反例能够让开发者在不运行整个游戏的情况下重现错误，也能成为下一次固定回归样例。

测试之间的独立性同样重要。规则检查可以反复创建新的 Game；会话检查则会写文件、启动定时器并恢复数据，所以必须说明哪些实例故意共享同一个临时目录，哪些运行应完全隔离。多个实例共享是为了验证恢复路径，不应该误连到用户平时的应用支持目录。

原脚本在当前环境的失败也应作为一项独立结果保存：构建成功不等于后面的 swiftc 导入成功，手工适配通过也不等于原脚本已经被修复。本轮保留两份日志，让后来维护脚本的人能看清问题发生在哪个阶段。

对于随机完整游戏，失败时尤其应尽量保存棋盘状态，因为只记录“高级第三局失败”通常无法复现。固定种子的分区回归与随机开局检查可以共存，前者保障已知故障可复验，后者扩大实际状态探索范围。

最后，不要为了让检查数量更漂亮而拆出大量镜像断言。一个准确覆盖取消后写回的场景，可能比几十个重复 getter 检查更能保护产品。断言数量可以记录，但新增测试的理由应当是出现了新的失败模式或尚未覆盖的约束。

## 没有运行的检查也要留下边界

本轮没有重新完成全屏、VoiceOver、真实音频听感和最低系统版本 GUI 验收，也没有重新生成发行 DMG。会话检查中的坏档场景没有模拟复制失败，因此不能证明备份失败时原文件不会被覆盖。

测试工程最有价值的产物，不只是一个绿色结果，而是知道每个结果能支持多大的结论。小系统枚举守住算法边界，完整游戏验证状态演进，会话检查验证时序与恢复，真实应用验收补上窗口和系统集成。各层互相补充，才不会让一个通过数字掩盖真正缺少的证据。

## 延伸阅读

- [成为全栈·Go 后端篇·契约一致性与差分测试：两套实现如何互相校验](https://blog.csdn.net/fungleo/article/details/169252089)：两套不同实现互相校验的思路，正好对应枚举对照器与生产求解器。
- [成为全栈·Vue 管理后台篇·Vue 后台测试怎么分层：从纯函数到真实页面路径](https://blog.csdn.net/fungleo/article/details/170822232)：可参考逻辑、会话和真实界面分别证明什么。

**本系列回顾：**

- 第 06 篇《Swift 回溯求解器：约束传播、分支与剪枝》。
- 第 13 篇《Swift Codable 存档恢复：状态校验与失败边界》。

各位看官，如果本文的实践对你有帮助，欢迎点赞、收藏，也欢迎关注我的博客。有什么不同的做法或踩过的坑，欢迎在评论区交流，谢谢大家！

> **本文由 FungLeo 主导，Deepseek 优化校阅，转发请注明首发地址，谢谢大家！**
