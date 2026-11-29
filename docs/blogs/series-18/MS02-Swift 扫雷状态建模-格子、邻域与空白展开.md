# Swift macOS 开发实战·扫雷篇 02｜Swift 扫雷状态建模：格子、邻域与空白展开

![扫雷篇 02 · 棋盘状态建模](images/MS02-cover.png)

*封面为深色技术风主题示意，棋盘用于装饰。*

> 示例项目：[Minesweeper-Swift](https://github.com/fengcms/Minesweeper-Swift)。已提交源码基线为 [`9dcffc8`](https://github.com/fengcms/Minesweeper-Swift/commit/9dcffc85c0b1a853962a67710f5e4410879507cd)；节选需结合所在文件的类型与上下文阅读。

扫雷的数字，表示周围八格中有多少颗雷。规则很简单，不过写代码时不能直接拿格子编号加一、减一，就当成左右相邻了。

比如一行有 9 格，编号 8 是第一行最后一格，编号 9 是第二行第一格。它们的编号挨在一起，位置却没有左右相邻。这个地方如果算错，后面的数字和空白展开都会跟着出问题，而且未必能从界面上立即看出来。

因此，我们先把格子的编号与坐标关系理清楚，再用同一个邻域函数计算数字、展开空白，最后判断胜负。把这部分放进不依赖界面的 `Game`，就可以单独构造小例子检查，不必每次启动窗口，靠点开一盘游戏来猜哪里出了错。

## 一维编号不等于可以直接加减

![编号相邻，不一定是空间邻居](images/MS02-inline-01.png)

*技术示意：编号相邻，不一定是空间邻居。*


项目用 `Set<Int>` 保存雷、旗帜和已揭格，而不是给每个格子分配一个引用对象。对于列数为 W 的棋盘，编号 i 对应横坐标 i % W、纵坐标 i / W；反向转换是 y × W + x。

以 9 列棋盘为例，编号 8 在第一行最右侧，编号 9 在第二行最左侧。两者数值相邻，空间上却不是左右邻居。因此，判断邻域时先转换坐标，再移动，最后检查边界。

源码节选：[Sources/MinesweeperCore/Game.swift，第 42～49 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperCore/Game.swift#L42-L49)。

```swift
public func neighbors(_ index: Int) -> [Int] {
    let x = index % configuration.columns, y = index / configuration.columns
    return (-1...1).flatMap { dy in (-1...1).compactMap { dx in
        let nx = x + dx, ny = y + dy
        return (dx != 0 || dy != 0) && nx >= 0 && ny >= 0 && nx < configuration.columns && ny < configuration.rows ? ny * configuration.columns + nx : nil
    }}
}
public func number(_ index: Int) -> Int { neighbors(index).filter { mines.contains($0) }.count }
```

`dx` 和 `dy` 都枚举 -1、0、1，排除同时为零的组合，再排除越界坐标。这个方法让角落自然得到三个邻居，边缘非角落得到五个，内部得到八个，不必为四个角分别维护特例。

| 9×9 棋盘的位置 | 编号 | 合法邻居数量 |
| --- | --- | --- |
| 左上角 | 0 | 3 |
| 第一行中间 | 4 | 5 |
| 中心 | 40 | 8 |
| 右下角 | 80 | 3 |

这些小例子适合直接手算。比如编号 0 的邻居应当是 1、9、10。只检查数量还不够：错误算法也可能返回三个错误的位置，应同时检查具体集合。

## 三个集合表达不同含义

地雷集合描述布局，已揭集合描述玩家已经获得的信息，旗帜集合描述玩家自己的判断。旗帜可以插错，所以不能要求它是地雷集合的子集；但已揭格必须和雷、旗帜都不相交。

数字不单独持久化，而是统计邻域中的地雷数量。这样避免“布局换了，缓存数字忘了更新”的双重事实问题。容易模式如果调整雷布局，需要证明所有已揭格的数字仍然一致，而不是随手修改显示文本。

项目还有一个特意保留的区别：触雷格通过 `exploded` 保存，不把它加入正常的已揭集合。因此，即使失败，`revealed` 仍能保持“这些都是安全格”的含义。绘制层通过结局与触雷编号显示爆炸，而不是让集合语义在失败后改变。

## 空白展开采用待处理栈

![空白展开：结果集合同时负责去重](images/MS02-inline-02.png)

*技术示意：空白展开：结果集合同时负责去重。*


揭开一个数字格，只增加它自己；揭开一个零格，则需要向周围扩展，直到遇到数字边界。项目使用数组作为待处理栈，以 `popLast()` 逐项处理。

源码节选：[Sources/MinesweeperCore/Game.swift，第 65～72 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperCore/Game.swift#L65-L72)。

```swift
var pending = [index]
while let next = pending.popLast() {
    guard !revealed.contains(next), !flags.contains(next), !mines.contains(next) else { continue }
    revealed.insert(next); move.revealed.append(next)
    if number(next) == 0 { pending.append(contentsOf: neighbors(next)) }
}
if revealed.count == configuration.count - configuration.mines { outcome = .won; flags = mines }
return move
```

这段节选发生在首击布雷、容易模式处理和触雷判断之后。因此进入展开过程时，起点已经确认不是雷。待处理项仍然要检查已揭、旗帜和地雷，因为同一个格子可能被多个零格重复加入。

假设两个相邻零格都把同一个边界数字加入待处理数组。第一次弹出时，它进入 `revealed`；第二次弹出时，被第一条条件跳过。这里的集合既是结果，也是去重依据。无需承诺每个编号只入栈一次，只需确保每个安全格最多被真正揭开一次。

使用栈意味着这是深度优先风格的展开，返回的 `Move.revealed` 顺序也不能被当作严格的距离顺序。如果想播放从点击点扩散的效果，应该在表现层根据坐标计算延迟，不能误把遍历顺序当成动画时间线。

## 旗帜挡住展开，是明确的交互规则

假设玩家错误地给一块安全格插旗，而旁边的零格触发自动展开，这个安全格仍会保留旗帜。系统不会因为自己知道布局，就替玩家把旗撤掉。

这意味着大量空白展开结束后，游戏可能仍未胜利。玩家需要撤掉错误旗帜，并揭开剩余安全格。相反，所有安全格揭开后，项目会将旗帜集合设置为雷集合，用作胜利后的完整显示。胜利前的旗帜是猜测，胜利后的自动标记是结果展示，两者不要混淆。

## 用安全格数量判断胜利

胜利条件是已揭安全格数量等于总格数减去雷数。它不要求玩家手动插出所有正确旗帜，更不依赖“剩余雷数”显示归零。后者只是配置雷数减旗数，旗插多了也可能出现负数。

这一条件成立的前提，是已揭集合始终不含雷、没有越界编号，也没有重复计数。因此胜负判断与结构不变量是一组互相支撑的设计，不能只摘出一行计数比较就认为足够。

源码节选：[Sources/MinesweeperCore/Game.swift，第 115～122 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperCore/Game.swift#L115-L122)。

```swift
public var structurallyValid: Bool {
    guard configuration.valid, revealed.allSatisfy({ (0..<configuration.count).contains($0) }), flags.allSatisfy({ (0..<configuration.count).contains($0) }), mines.allSatisfy({ (0..<configuration.count).contains($0) }), revealed.isDisjoint(with: flags), revealed.isDisjoint(with: mines) else { return false }
    if outcome == .ready { return mines.isEmpty && revealed.isEmpty && startedAt == nil && exploded == nil }
    guard mines.count == configuration.mines, startedAt != nil else { return false }
    if outcome == .lost { return exploded.map { mines.contains($0) } == true }
    guard exploded == nil else { return false }
    return outcome == .won ? revealed.count == configuration.count - configuration.mines : revealed.count < configuration.count - configuration.mines
}
```

恢复存档时，这个校验还会区分准备、进行、胜利和失败状态。准备状态允许先插旗，但要求尚未布雷、未揭格、没有开始时间；进行中的布局需要有准确雷数与开始时间；胜利时要求安全格数量完整。

需要注意，它叫“结构有效”，不是“已经证明这局历史真实”。一份手工构造、结构自洽的存档，仍可能不是通过真实操作得到的。当前检查也没有验证每一条历史操作。文章与接口命名都应保留这个边界。

## 把一次展开写成集合变化

以左上角编号 0 为例，假设它的数字为零，编号 1、9、10 都安全，其中 1 是数字格，9 也是零格，10 被玩家插了旗。开始时 pending 只有 0；弹出后揭开 0，再加入它的三个邻居。10 因旗帜跳过，9 揭开后继续加入自己的邻居，1 揭开后不再扩展。

这个过程里 pending 的具体顺序可以变化，但应保持两个结果性质：旗帜没有被擅自取消，所有新揭格都加入 Move 的差量。即使 1 又从 9 的邻域被加入一次，已揭集合也会让它在后续处理中被跳过。

现在把 10 的旗帜撤掉。撤旗只改变 flags，不会自动启动一次补充展开；用户还需要揭开它，或者通过满足条件的快捷操作触发。这是命令职责清楚带来的结果：toggleFlag 不偷偷执行 reveal，调用方也更容易选择对应音效和保存时机。

对于没有旗帜的普通零区，可以把最终结果理解为与起点相连的零格区域，加上它周围能够到达的数字边界；有旗帜时，标记会影响可达展开过程，因此测试不该只比较一个“理论上所有安全格”的集合。

另一个容易忽略的入口是非法配置。Configuration 有 valid 属性，但 Game 的初始化本身并没有抛错或拒绝创建。当前应用在配置入口和存档恢复处检查有效性，规则库使用者也应遵守这个前提。不要因为出现了 valid 属性，就默认每个构造路径都会自动调用它。把检查点写清楚，才知道以后新增命令行入口时需要补哪一道防线。

阅读这些检查时还可以区分状态与事件：Game 保存操作后的事实，Move 保存本次变化。重复揭格得到空 Move，并不意味着棋盘为空；胜利棋盘没有新 Move，也不意味着成绩尚未产生。两者分工明确以后，恢复存档和播放反馈就不会互相依赖。

## 检查规则时先绕过界面

这一层最有效的验证，不是盯着 Canvas 观察一盘，而是构造能手算的状态：四角和边缘邻域、被旗帜挡住的展开、重复揭格不改变状态、最后一块安全格触发胜利，以及失败后拒绝继续操作。

可以先用少量地雷完成整局，再把棋盘编码并解码，检查编号、对局 ID 与结构约束是否保留。这样的测试一旦失败，定位范围就在规则层，不需要猜测是坐标转换、动画还是鼠标事件丢失。

扫雷的格子状态并不复杂，复杂的是每个字段代表的事实必须保持一致。把邻域作为数字与展开的共同基础，把旗帜留给玩家判断，把触雷单独表示，之后才能安心地加入动态布局和后台计算。

## 延伸阅读

- [成为全栈·Node 后端篇·数据建模手艺：状态机、冗余计数与适配层的心法清单](https://blog.csdn.net/fungleo/article/details/165445806)：可对照其中状态机与冗余计数的讨论，理解为什么数字可以由布局推导。

**本系列回顾：**

- 第 01 篇《用 Swift 开发原生扫雷，如何划分规则与桌面体验》。

各位看官，如果本文的实践对你有帮助，欢迎点赞、收藏，也欢迎关注我的博客。有什么不同的做法或踩过的坑，欢迎在评论区交流，谢谢大家！

> **本文由 FungLeo 主导，Deepseek 优化校阅，转发请注明首发地址，谢谢大家！**
