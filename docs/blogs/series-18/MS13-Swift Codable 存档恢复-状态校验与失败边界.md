# Swift macOS 开发实战·扫雷篇 13｜Swift Codable 存档恢复：状态校验与失败边界

![扫雷篇 13 · 存档校验与恢复](images/MS13-cover.png)

*封面为深色技术风主题示意，棋盘用于装饰。*

> 示例项目：[Minesweeper-Swift](https://github.com/fengcms/Minesweeper-Swift)。已提交源码基线为 [`9dcffc8`](https://github.com/fengcms/Minesweeper-Swift/commit/9dcffc85c0b1a853962a67710f5e4410879507cd)；节选需结合所在文件的类型与上下文阅读。

游戏退出以后，下次打开还能接着玩，就需要把当前棋盘保存下来。Swift 有 `Codable`，把数据编码成 JSON，再读回来并不复杂。

不过，文件能读出来，不代表里面的状态就一定能用。比如已揭格编号越界、成绩秒数是负数，或者旧版本根本没有新增的配色字段，都需要分别处理。读到损坏文件时，还要考虑原文件有没有保留下来，后面的保存会不会把它覆盖。

项目用一份 JSON 保存棋盘、偏好、时间和历史。下面沿着保存与恢复的顺序看代码，说明已经做了哪些校验，以及坏档复制失败时还缺少什么处理。这些地方要按实际实现来讲，不能看到一个原子写入参数，就把整个恢复过程都当作没有风险。

## 保存的是一个会话快照

存档外层带版本号，并把几类需要一起恢复的数据放在同一个结构中。

源码节选：[Sources/MinesweeperApp/Session.swift，第 40～46 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperApp/Session.swift#L40-L46)。

```swift
struct SavedState: Codable {
    var version = 1
    var preferences: Preferences
    var game: Game
    var elapsed: Double
    var history: [Record]
}
```

这样可以避免棋盘来自这一次保存、计时却来自上一次保存的组合。用户偏好中的默认配置与当前 Game 的配置也分别保存：前者用于下一局，后者描述当前局，两者不必始终相等。

当前版本号为 1，读取要求版本恰好匹配。它为未来迁移留下入口，但不是已经实现了任意版本迁移。遇到未知版本时，目前会进入失败恢复路径，而非自动猜测字段含义。

## 解码成功只完成第一层检查

![恢复存档：解码以后还要检查状态](images/MS13-inline-01.png)

*技术示意：恢复存档：解码以后还要检查状态。*


读取时先获取文件数据并解码，然后检查棋盘结构、elapsed 是否有限且非负、默认配置是否合法，以及每条历史的配置、秒数和结果类型。

源码节选：[Sources/MinesweeperApp/Session.swift，第 120～130 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperApp/Session.swift#L120-L130)。

```swift
let url = directory.appendingPathComponent("state-v1.json")
if let data = try? Data(contentsOf: url), let saved = try? JSONDecoder().decode(SavedState.self, from: data), saved.version == 1, saved.game.structurallyValid, saved.elapsed.isFinite, saved.elapsed >= 0, saved.preferences.configuration.valid, saved.history.allSatisfy({ $0.configuration.valid && $0.seconds.isFinite && $0.seconds >= 0 && ["胜利", "失败", "放弃"].contains($0.result) }) {
    game = saved.game; preferences = saved.preferences; history = saved.history; elapsed = saved.elapsed
    paused = game.outcome == .playing
} else {
    game = Game(configuration: Configuration()); preferences = Preferences(); history = []; elapsed = 0
    if FileManager.default.fileExists(atPath: url.path) {
        try? FileManager.default.copyItem(at: url, to: directory.appendingPathComponent("state-damaged-\(Int(Date().timeIntervalSince1970)).json"))
        error = "存档无法读取，已保留原文件并建立新局。"
    }
}
```

例如 JSON 中记录了一个负数秒数，从 Double 的类型角度可能完全可解码，但对成绩无意义；一个 won 棋盘如果只揭了两格，也可能具有正确字段类型，却不符合规则结构。

这里的检查保护“恢复之后基本可以使用”，没有验证所有历史记录 ID 唯一，也没有重放操作来证明棋局可达。校验范围应明确列出，不能把 `structurallyValid` 写成完整的存档真实性认证。

恢复到 playing 状态时，项目主动设置 paused。用户重新打开窗口后，有时间先认清棋盘，再决定继续；应用关闭期间也不会凭开始日期补算用时。已经胜利或失败的状态则按终局恢复。

## 对偏好的容错要按字段说明

普通偏好使用 `decodeIfPresent` 加默认值，缺失或 null 可以回退；若字段类型错误，例如把音量写成字符串，这种写法仍然会抛错。颜色主题另外使用更宽容的解码路径，允许局部损坏回退而不丢失对局。

读取后还会夹紧音量到零至一，并把未知动画速度恢复为默认。不能因为存在这些修正，就声称所有偏好损坏都能局部修复。不同字段的失败策略不同，文章与测试都要对应实际实现。

| 输入问题 | 当前处理范围 |
| --- | --- |
| 旧档缺少常规偏好字段 | 使用字段默认值 |
| 单项颜色值损坏 | 丢弃该覆盖，保留其他有效颜色 |
| 棋盘结构不合法 | 整体进入新局恢复路径 |
| 历史秒数为负或结果未知 | 整体校验失败 |
| 未知存档版本 | 不自动迁移，进入失败路径 |

## 原子写入解决的是完整文件替换

保存时创建目录，编码完整快照，再使用 atomic 选项写入。成功后更新上次保存时间，失败则设置界面错误信息。

源码节选：[Sources/MinesweeperApp/Session.swift，第 261～270 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperApp/Session.swift#L261-L270)。

```swift
func save() {
    colorSaveTask?.cancel(); colorSaveTask = nil
    do {
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let state = SavedState(preferences: preferences, game: game, elapsed: elapsed, history: history)
        let data = try JSONEncoder().encode(state)
        try data.write(to: directory.appendingPathComponent("state-v1.json"), options: .atomic)
        lastSave = ProcessInfo.processInfo.systemUptime
    } catch { self.error = "保存失败：\(error.localizedDescription)" }
}
```

原子替换有助于避免原文件只写入一半的状态，但不等于没有任何磁盘故障，也不等于已经保留历史版本。当前代码没有多代备份轮转、冲突合并或跨进程写锁。

保存函数在 MainActor 会话中同步执行，没有单独的文件写入 actor。以当前数据规模可以先保持简单，但不能照搬其他项目的异步保存结论。如果历史越来越多，应测量编码与写盘耗时，再决定是否引入有序保存队列。

颜色拖动会延迟合并保存；直接调用 save 时，待执行的颜色保存任务被取消，当前快照立即写入。这避免一个已完成的显式保存后，又由旧延迟任务重复落盘。

## 坏档复制失败是当前的真实缺口

![坏档备份：当前实现还有失败缺口](images/MS13-inline-02.png)

*技术示意：坏档备份：当前实现还有失败缺口。*


读取失败且原文件存在时，代码尝试复制为带时间戳的 damaged 文件，然后建立新局。但复制使用 `try?`，失败不会进入单独分支，提示文案仍然写“已保留原文件”。

这就存在一个不能忽略的边界：如果复制因权限、空间或文件名冲突失败，后续定时保存仍可能替换原存档。当前实现没有“备份成功前禁止覆盖”的状态，也没有要求用户另选恢复位置。

因此，我不会把它描述为损坏数据一定被安全保留。更完整的改进可以是：显式捕获复制结果，复制成功才允许覆盖；失败时保持只读恢复或写入另一个新文件，并给出真实错误。但这些是后续产品修复方向，本轮文章整理没有修改游戏源码。

## 测试成功路径之外的后置状态

项目会话检查使用临时目录，写入非法内容后重建会话，检查出现错误提示并回到准备状态。这覆盖了坏档恢复入口，却不能单凭这条断言证明复制一定成功，更没有制造复制失败后验证写入阻断。

验证备份策略时，需要额外核对备份文件存在、内容与原文件一致，再模拟复制失败并观察原文件是否被后续保存覆盖。当前缺口恰好说明，测试名称叫“损坏存档保留”，不代表所有保留性质都已经被断言覆盖。

对旧档迁移则适合构造缺少颜色字段、单项颜色非法、整套暗色方案非法等输入，观察棋盘 ID、历史与其他偏好是否保留。测试应明确破坏哪一层，避免每个用例都只用一个完全无法解码的文件。

## 将读取失败拆成可定位的阶段

当前初始化把读取、解码、版本和业务校验串在一个条件里，使用起来简短，但失败后统一进入新局路径，错误信息没有区分究竟是哪一步失败。对用户可以保持简洁，对开发排查却需要知道是路径权限、JSON 格式还是结构不合法。

如果后续扩展诊断，可以在不暴露敏感存档内容的前提下，记录失败阶段与错误类型，并保留原始字节供用户自行备份。这属于改进方向，当前实现没有这套分阶段错误报告，不应在文档里虚构。

可以按顺序构造几份小文件：合法旧档缺字段、合法 JSON 但棋盘越界、已知版本以外的档案、完全不是 JSON 的字节。观察每份输入的行为，有助于判断默认值、局部容错与整体恢复是否在正确层次触发。

特别要检查“能读取但不能复制”的情况，因为它与“完全无法读取”不同。应用可能已经拿到原始数据，却在保留副本时遇到错误；此时若继续启用周期保存，就会发生前文指出的风险。备份策略的测试应围绕文件实际是否保留，而不只检查错误字符串出现。

保存失败后，当前函数不会更新 lastSave，因此定时检查后续仍可能再次尝试。反复失败时提示的呈现与重试节奏也属于用户体验，而不是 atomic 一项参数能够解决的问题。对于频繁变化的设置数据，合理的落盘策略应同时考虑成功后的合并与失败后的可解释性。

## 恢复策略也是用户体验

用户面对坏档最关心的是原来的内容还在不在、现在会不会再次覆盖，以及还能做什么。准确的失败文案应当由实际操作结果驱动，而不是在 `try?` 后直接宣布成功。

这个小项目已经把结构校验、暂停恢复和原子保存放在了明确位置，同时也留下坏档复制失败的改进空间。把这些边界公开写清楚，比把每个持久化功能都包装成“安全可靠”更有复用价值。

## 延伸阅读

- [成为全栈·Go 后端篇·文件与数据库没有共同事务：共享附件怎样补偿](https://blog.csdn.net/fungleo/article/details/169828318)：其中的补偿与失败后置状态，可帮助理解为什么一次复制尝试不等于数据已经受到保护。

**本系列回顾：**

- 第 12 篇《扫雷计时与成绩：有效时长、放弃与纪录去重》。

各位看官，如果本文的实践对你有帮助，欢迎点赞、收藏，也欢迎关注我的博客。有什么不同的做法或踩过的坑，欢迎在评论区交流，谢谢大家！

> **本文由 FungLeo 主导，Deepseek 优化校阅，转发请注明首发地址，谢谢大家！**
