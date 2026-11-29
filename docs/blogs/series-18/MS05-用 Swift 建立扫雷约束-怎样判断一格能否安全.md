# Swift macOS 开发实战·扫雷篇 05｜用 Swift 建立扫雷约束：怎样判断一格能否安全

![扫雷篇 05 · 安全布局约束](images/MS05-cover.png)

*封面为深色技术风主题示意，棋盘用于装饰。*

> 示例项目：[Minesweeper-Swift](https://github.com/fengcms/Minesweeper-Swift)。已提交源码基线为 [`9dcffc8`](https://github.com/fengcms/Minesweeper-Swift/commit/9dcffc85c0b1a853962a67710f5e4410879507cd)；节选需结合所在文件的类型与上下文阅读。

容易模式的规则是：点击的位置只要还有安全的可能，就让它安全揭开；如果根据已有数字已经能确定那里有雷，仍然会触雷。

这句话好理解，写成代码就需要说清楚“安全的可能”怎么算。不能只看附近一个数字，也不能把玩家插的旗当成正确答案，还得保证调整以后总雷数没变，已经揭开的数字也没有变化。

我们可以把未知格写成零或一，再把数字写成加法等式。例如两个未知格旁边的数字为 1，就表示它们当中恰好有一个雷。先用几个变量手算一遍，再对应到 `Equation` 和安全集合，求解器要解决什么问题就清楚了。搜索怎么提速可以放在后面，模型这一层先不要写错。

## 给每个未知格一个零或一

![把数字、总数与点击写成约束](images/MS05-inline-01.png)

*技术示意：把数字、总数与点击写成约束。*


把每个位置看成一个布尔变量：零表示安全，一表示有雷。已揭格已经确定安全；某个已揭数字为 2，就表示它周围尚未揭开的格子，变量之和等于 2。

假设数字两侧只剩 A、B 未知，可以得到 A + B = 1。它表示二者恰好一个是雷，不能决定具体是哪一个。如果另一个数字给出 B + C = 1，再加上 A 安全，那么 B 必须为雷、C 必须安全。

项目用一个很小的结构表达这种方程。

源码节选：[Sources/MinesweeperCore/Game.swift，第 125～129 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperCore/Game.swift#L125-L129)。

```swift
public struct Equation: Sendable {
    public var cells: [Int]
    public var target: Int
    public init(cells: [Int], target: Int) { self.cells = cells; self.target = target }
}
```

`cells` 是参与等式的格子编号，`target` 是其中的雷数。这里的编号仍然使用整盘的一维索引，没有在每次搜索时重新给未知区域编号。这样，最终解可以直接回写地雷集合，减少索引映射出错的机会。

## 已揭数字为什么只统计未揭邻居

已揭格都安全，所以从数字的邻域里移除已揭格，不会改变雷数目标。假设数字 2 周围八格里，五格已经安全揭开，只剩 A、B、C，那么方程就是 A + B + C = 2。

项目根据所有已揭格生成约束，然后把已揭集合与本次点击格合并为安全集合。

源码节选：[Sources/MinesweeperCore/Game.swift，第 112～113 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperCore/Game.swift#L112-L113)。

```swift
let constraints = revealed.sorted().map { Equation(cells: neighbors($0).filter { !revealed.contains($0) }, target: number($0)) }
return MineSolver.solve(count: configuration.count, total: configuration.mines, equations: constraints, safe: revealed.union([index]), preferred: mines, seed: seed)
```

注意，这里没有从目标数中减去旗帜数量，也没有强行把旗帜变量设成一。旗帜来自玩家猜测，如果猜错也强制成立，求解器可能为了迎合错误标记而改变本来必然有雷的位置，破坏容易模式的承诺。

当前实际布局可以作为搜索偏好，让程序先尝试少改动的方案；但它也不是新的硬约束。旧雷位置如果必须改变，就应该允许改变。软偏好只影响先找哪个解，不能影响有没有解。

## 总雷数不能遗漏

只有局部数字方程，还不足以描述整盘。远离所有已揭数字的区域，可能完全没有局部约束，但它仍然必须与边界区域共同满足配置雷数。

源码节选：[Sources/MinesweeperCore/Game.swift，第 146～156 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperCore/Game.swift#L146-L156)。

```swift
public static func solve(count: Int, total: Int, equations: [Equation], safe: Set<Int>, preferred: Set<Int>? = nil, seed: UInt64 = 0) -> Set<Int>? {
    guard count > 0, total >= 0, total <= count, safe.allSatisfy({ (0..<count).contains($0) }), equations.allSatisfy({ $0.target >= 0 && $0.target <= $0.cells.count && $0.cells.allSatisfy { (0..<count).contains($0) } }) else { return nil }
    var values = Array(repeating: Int8(-1), count: count)
    for i in safe { values[i] = 0 }
    let all = equations + [Equation(cells: Array(0..<count), target: total)]
    var random = LayoutRandom(seed: seed)
    let order = Array(0..<count).shuffled(using: &random)
    let frontierCells = Set(equations.flatMap(\.cells))
    let frontier = order.filter { frontierCells.contains($0) }
    var weights = Array(repeating: 0, count: count)
    for eq in equations { for cell in eq.cells { weights[cell] += 1 } }
```

求解器先把安全集合赋值为零，再追加一个覆盖所有格子的全局等式。比如全盘还允许三个雷，边界区域已经必然占两个，剩余未知远区就只能有一个。若省略这个条件，算法可能返回满足每个可见数字、却多放或少放地雷的布局。

| 信息来源 | 在模型中的表达 |
| --- | --- |
| 已揭安全格 | 对应变量固定为零 |
| 已揭数字 | 邻域变量之和等于数字 |
| 配置总雷数 | 全部变量之和等于总雷数 |
| 本次希望安全的点击 | 点击变量固定为零 |
| 玩家插旗 | 不进入求解约束 |

这张表也可以用于代码审查：每一条产品承诺都应该找到对应约束，每一条加入的约束都应该有可靠的信息来源。

## 安全可能与必然安全不是一回事

![可能安全，与必然安全不同](images/MS05-inline-02.png)

*技术示意：可能安全，与必然安全不同。*



现在回到 A + B = 1。强制 A = 0 后仍有解 B = 1，因此 A“可能安全”；强制 A = 1 后也有解，因此 A 并非“必然安全”。容易模式使用的是前一个判断：存在安全布局，就采用其中一个。

经典推理提示器如果要告诉玩家“这个位置一定安全”，则需要检查相反假设是否无解。两者都可以使用求解器，但提出的问题不同，不能把容易模式包装成一个证明每步都可推理的提示系统。

再看更强的信息：某个数字只剩 A 一个未揭邻居，数字为 1。这直接给出 A = 1。如果用户点击 A，安全集合要求 A = 0，两者冲突，完整搜索也找不到解。容易模式在这种情况下依然会触雷，符合“必然雷不能救”的规则。

## 为什么只在实际点到雷时求解

如果点击位置在当前布局里本来就安全，那么当前布局本身已经是一份见证：它满足数字、总数和这次点击安全，无需再找第二份答案。项目因此可以直接保留已有布局。

只有当前位置为雷时，才需要尝试局部交换或完整搜索。找到新布局以后，普通揭格流程继续执行，可能展开零格并产生更多数字。这些新信息成为下一次判断必须遵守的条件。

这也解释了为什么一次安全点击不需要告诉玩家“地雷移动到了哪里”。产品承诺针对可见信息与结果，而未揭区域本来就是隐藏状态。不过开发者在测试里应检查全部已揭数字没有变化，不能只检查本次点击没有失败。

## 用四个变量演算一次完整约束


为了同时看到局部数字与总数的作用，设未知格为 A、B、C、D，总共两个雷，局部条件是 A + B = 1、B + C = 1。现在点击 A，希望它安全，于是增加 A = 0。

第一条条件推出 B = 1，第二条推出 C = 0，全局两个雷要求 D = 1。最终只有 B、D 为雷。这份答案既满足两个可见数字，也满足总雷数与点击安全，可以作为安全性的具体见证。

如果旧布局偏好把 A、C 视为雷，它与当前安全请求不一致，但不能让求解失败。偏好应让位于上述推导，返回 B、D。项目中的小系统检查也包含这一类“必须改掉偏好才能满足约束”的场景。

现在只把总雷数改成一，A 仍然可以安全，但 D 必须变成零。若总雷数改成零，则第一条数字条件已经要求一颗雷，整个系统无解。这说明远区变量即使没有接触任何数字，也不能脱离全局数量随意安排。

再换一个点击目标 B：B = 0 会让 A = 1、C = 1，两个雷已经用完，D = 0，仍然有合法答案。A 和 B 各自都可能安全，却没有一份答案让它们同时安全，因为 A + B 必须等于一。这个例子能够直接解释为什么连续揭格需要逐步加入新信息。

在代码评审里，几行这样的手算常常比长篇算法术语更有用。它给出了输入、推导过程与预期集合，既可转成测试，又能检查“总数”“安全集合”“偏好”有没有被放到正确位置。

给读者展示方程时，可以先隐藏真实雷布局，只提供数字与总数，让读者独立列出候选。随后再揭示当前布局与算法选择，检查调整是否只改变了未知部分。这样既解释了容易模式的承诺，也避免把“程序知道真正的雷在哪里”误当成推理依据。模型依赖的是已经公开的信息，现有布局只是一份满足信息的具体实现。

## 小心接口返回值的证据强度

当前 `solve` 返回可选集合，`nil` 不只可能表示逻辑无解，还可能来自参数无效或任务取消。只有输入合法、搜索没有被取消并完成遍历时，才可以把它解释为“不存在安全布局”。这一点在后台任务场景非常关键。

此外，求解器的公开 `Equation` 接受数组，当前没有单独拒绝重复变量。游戏从邻域生成的方程没有重复项，因此符合预期；如果把它抽出来当通用约束库使用，需要另外定义并校验这个前提。不能仅凭类型公开就推导它适用于任意外部输入。

建立模型的收益，是把模糊的“帮玩家避雷”变成可以手算、枚举和比较的问题。读者即使暂时不实现回溯，也可以拿三四个变量验证每条约束。只要先把问题问对，后面的传播和剪枝才有明确的正确性目标。

## 延伸阅读

- [成为全栈·Go 后端篇·契约一致性与差分测试：两套实现如何互相校验](https://blog.csdn.net/fungleo/article/details/169252089)：其中的契约与对照验证思路，适合用于比较方程模型和实际棋盘行为。

**本系列回顾：**

- 第 04 篇《扫雷插旗与双击展开：数量正确为什么仍会触雷》。

各位看官，如果本文的实践对你有帮助，欢迎点赞、收藏，也欢迎关注我的博客。有什么不同的做法或踩过的坑，欢迎在评论区交流，谢谢大家！

> **本文由 FungLeo 主导，Deepseek 优化校阅，转发请注明首发地址，谢谢大家！**
