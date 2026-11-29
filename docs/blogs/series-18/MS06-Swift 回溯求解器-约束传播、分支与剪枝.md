# Swift macOS 开发实战·扫雷篇 06｜Swift 回溯求解器：约束传播、分支与剪枝

![扫雷篇 06 · 回溯传播与剪枝](images/MS06-cover.png)

*封面为深色技术风主题示意，棋盘用于装饰。*

> 示例项目：[Minesweeper-Swift](https://github.com/fengcms/Minesweeper-Swift)。已提交源码基线为 [`9dcffc8`](https://github.com/fengcms/Minesweeper-Swift/commit/9dcffc85c0b1a853962a67710f5e4410879507cd)；节选需结合所在文件的类型与上下文阅读。

前面已经把扫雷数字整理成了零一方程，接下来要根据这些条件找出一份合法布局。

最直接的办法，是把每个未知格都分别当作雷和安全格试一遍。变量只有几个时，这样做可以用来检查结果；高级棋盘有 480 格，就不能照着这个办法硬算了。数字已经告诉我们不少信息，应该先把能确定的格子推出来，剩下的才需要尝试。

项目使用的是约束传播加回溯：先检查每条方程还差几个雷，能直接确定的就赋值，出现矛盾就返回，无法继续推导时再选一个变量分支。下面结合小例子走一遍这个过程。这里要找的是一份可行布局，并不计算全部解，也不计算每一格的精确概率。

## 未知状态需要第三个值

变量最终只能是零或一，但搜索过程中还需要表达“尚未决定”。实现用 `Int8(-1)` 表示未知，零表示安全，一表示雷。安全集合先赋零，其他位置等待传播或分支。

对于一条约束，已确定雷数记为 s，未知格数记为 u，目标雷数记为 t，那么剩余必须安排的雷数是 r = t - s。所有基础推导都围绕 r 与 u 的关系展开。

| 条件 | 可以立即得出的结论 |
| --- | --- |
| r 小于零 | 已放雷过多，当前分支矛盾 |
| r 大于 u | 剩余空位不够，当前分支矛盾 |
| r 等于零 | 这些未知格全部安全 |
| r 等于 u | 这些未知格全部是雷 |
| r 在零与 u 之间 | 当前约束还不能独立决定全部变量 |

这不是针对扫雷写的一堆特例，而是零一求和约束的上下界。

## 传播要重复到不再变化

![传播的四种结果，只看剩余数量](images/MS06-inline-01.png)

*技术示意：传播的四种结果，只看剩余数量。*


一条方程赋值后，可能让另一条方程也满足全零或全一条件。因此不能只扫描一次约束表，而要重复扫描，直到这一轮没有任何新赋值。

源码节选：[Sources/MinesweeperCore/Game.swift，第 161～175 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperCore/Game.swift#L161-L175)。

```swift
while changed {
    changed = false
    for eq in all {
        var sum = 0, unknown: [Int] = []
        for cell in eq.cells {
            if values[cell] < 0 { unknown.append(cell) } else { sum += Int(values[cell]) }
        }
        let remaining = eq.target - sum
        if remaining < 0 || remaining > unknown.count { return nil }
        if !unknown.isEmpty && (remaining == 0 || remaining == unknown.count) {
            for cell in unknown { values[cell] = remaining == 0 ? 0 : 1 }
            changed = true
        }
    }
}
```

举个可手算的例子：A + B = 1，B + C = 1，并且 A 已被固定为零。第一条推出 B = 1，第二条于是推出 C = 0。如果扫描顺序相反，第一次看到第二条时还无法确定，所以需要下一轮。

每次发生有效传播，至少有未知变量变为确定值；当前搜索分支中的变量总数有限，因此这一阶段会停止。遇到上界或下界矛盾就返回失败，避免继续探索一个不可能完成的布局。

例如 A = 1 同时 A 在安全集合中，第一轮就会发现目标与赋值冲突。又例如 A + B = 2 但 A 已安全，剩余一个未知位置装不下两个雷，也无需递归。

## 优先处理数字边界上的变量

传播结束后，如果仍有未知位置，程序从参与局部数字约束的前沿变量中选择分支。一个位置参与的局部方程越多，权重越高，优先尝试它，希望一次赋值能触发更多推导。

这个启发式没有承诺总是最优。它只影响搜索顺序，不改变合法解集合。全局雷数等式会参与传播，但不把所有格子都当成需要递归的前沿；否则远离数字的大量等价位置也会制造无意义分支。

选中变量后，先尝试偏好的值，失败再尝试相反值。

源码节选：[Sources/MinesweeperCore/Game.swift，第 186～191 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperCore/Game.swift#L186-L191)。

```swift
let first: Int8 = preferred.map { $0.contains(branch) ? 1 : 0 } ?? Int8(order.firstIndex(of: branch)! % 2)
for choice: Int8 in [first, 1 - first] {
    var candidate = values; candidate[branch] = choice
    if let solution = search(candidate) { return solution }
}
return nil
```

`preferred` 来自现有布局，用于尽量保留旧雷位置。没有偏好时，按随机顺序的位置奇偶确定首先尝试的值。关键是后面仍然尝试 `1 - first`：偏好不是限制，不能因为首选失败就认定无解。

每次分支复制当前值数组，再给一个位置赋值后递归。这个写法便于推理回溯：子分支失败不会把修改残留到兄弟分支。它可能有复制与内存成本，但在当前实现中，可读性与验证难度同样需要考虑，不能未经测量就换成复杂的原地撤销日志。

## 没有局部约束的格子直接补齐

当所有前沿变量都确定，剩下的未知格只共同受全局雷数限制。此时无需继续逐个二分，可以算出还缺多少雷，从候选顺序中取相应数量。

源码节选：[Sources/MinesweeperCore/Game.swift，第 176～185 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperCore/Game.swift#L176-L185)。

```swift
// Variables outside the numbered frontier share only the global count.
guard let branch = frontier.filter({ values[$0] < 0 }).max(by: { weights[$0] < weights[$1] }) else {
    let assigned = values.filter { $0 == 1 }.count
    let free = order.filter { values[$0] < 0 }
    let prioritized = preferred.map { mines in free.filter { mines.contains($0) } + free.filter { !mines.contains($0) } } ?? free
    let remaining = total - assigned
    guard remaining >= 0 && remaining <= free.count else { return nil }
    for (offset, cell) in prioritized.enumerated() { values[cell] = offset < remaining ? 1 : 0 }
    return values
}
```

假设前沿已经确定七颗雷，总数要求十颗，远区还有二十个未知格。那么任取三个远区位置放雷，就能满足剩余约束。若偏好布局存在，先排列原来有雷的候选，再排列其他候选，尽量少动。

这里再次检查剩余雷数是否落在零到空位数之间。虽然前面的全局传播已经提供了保护，补齐出口仍明确检查自己的前提，让返回完整赋值的条件更容易审查。

## 看一棵必须回退的搜索树

![一次回退：首选失败后仍要试另一支](images/MS06-inline-02.png)

*技术示意：一次回退：首选失败后仍要试另一支。*


考虑三个变量 A、B、C，局部约束分别是 A + B = 1、B + C = 1，全局总数为一。初始没有安全赋值，任何单条约束都不能直接决定全部变量，需要分支。

如果先尝试 B = 0，传播会推出 A = 1、C = 1。此时全局目标只有一颗雷，却已确定两颗，remaining 变成负数，这个分支立即失败。回退后尝试 B = 1，两个局部约束分别推出 A = 0、C = 0，总数恰好满足，于是返回只含 B 的布局。

这个例子把“试错”和“剪枝”连在了一起：不是因为不喜欢 A、C 两颗雷的样子而放弃，而是它与全局约束冲突。如果删掉全局等式，错误分支就可能成为一份表面满足局部数字的答案。

还可以把两条局部约束改为 A + B = 1、A + B = 0。单看参数，每条都合法，但二者无法同时成立。无论先试哪个变量，最终都会遇到矛盾，只有完整探索后才能给出无解结论。参数合法与方程可满足是两个不同层次。

调试时可以记录每个分支选择、触发哪条约束失败，以及最终返回的集合；不必把这些日志放进正式游戏界面。对小例子观察搜索树，对大棋盘只记录统计量，可以避免日志本身成为性能负担。

如果以后增加时间预算，搜索树可能只探索一部分就停止。那时结果应表达“尚未得出结论”，不能沿用无解含义。这个例子也说明为什么取消与超时需要在接口语义上谨慎处理：没有走完另一条分支，就还不能排除那里的合法答案。

## 随机顺序不会自动带来均匀概率

项目打乱变量顺序，是为了避免固定低编号位置总被优先填雷。它并没有计算每个分支包含多少解，也没有按解空间大小进行加权抽样。因此，最终结果不能被称为所有合法布局的等概率样本。

“不会因为偏好漏掉合法解”和“每个合法解被选中的概率一样”，是完全不同的性质。前者依赖分支覆盖与正确剪枝，后者需要另一个采样目标。文章里把随机调用简单写成“公平分布”，会超出实现所能证明的范围。

权重相同的变量并没有唯一的最佳选择，当前顺序受随机排列影响。评估这一启发式时，应固定相同输入对比递归节点数或耗时，不能拿两盘不同随机棋局直接下结论。若某种优化减少了平均耗时，却让一个难例显著恶化，也需要把尾部情况保留下来，而不是只报告最漂亮的样本。

## 完备性有前提，性能也有边界

对于合法的无重复变量方程、未被取消的搜索，每次剪枝都来自不可满足的上下界；未知前沿的零和一都会尝试；剩余自由变量按总数补齐。这是理解算法不会主动排除合法解的依据。

但它没有承诺任意棋盘都在固定毫秒内完成。复杂约束可能导致大量回溯，最坏情况仍然昂贵。当前代码没有搜索预算，也没有独立的超时结果类型，不能拿几局预设棋盘的耗时当作最坏性能证明。

搜索入口会检查任务取消，并返回 `nil`。调用方必须结合任务生命周期判断返回原因，不能把取消当成数学无解。验证算法时则可以使用规模很小的完整枚举器，对比有解与无解，再核对每份返回布局的所有约束。小系统负责提供可信对照，大棋盘负责观察实际表现，两种检查各有用途。

## 延伸阅读

- [FengCMS ·PHP+MySQL 升级实录 · 性能测量方法论：先建基线、再判定，以及为什么暂缓 UNION 改写](https://blog.csdn.net/fungleo/article/details/171378413)：可参考基线与测量范围的区分，避免把一次快速样本写成算法性能保证。

**本系列回顾：**

- 第 05 篇《用 Swift 建立扫雷约束：怎样判断一格能否安全》。

各位看官，如果本文的实践对你有帮助，欢迎点赞、收藏，也欢迎关注我的博客。有什么不同的做法或踩过的坑，欢迎在评论区交流，谢谢大家！

> **本文由 FungLeo 主导，Deepseek 优化校阅，转发请注明首发地址，谢谢大家！**
