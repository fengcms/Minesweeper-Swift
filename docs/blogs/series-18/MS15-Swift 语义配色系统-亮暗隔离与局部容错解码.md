# Swift macOS 开发实战·扫雷篇 15｜Swift 语义配色系统：亮暗隔离与局部容错解码

![扫雷篇 15 · 亮暗语义配色](images/MS15-cover.png)

*封面为深色技术风主题示意，棋盘用于装饰。*

> 示例项目：[Minesweeper-Swift](https://github.com/fengcms/Minesweeper-Swift)。已提交源码基线为 [`9dcffc8`](https://github.com/fengcms/Minesweeper-Swift/commit/9dcffc85c0b1a853962a67710f5e4410879507cd)；节选需结合所在文件的类型与上下文阅读。

给棋盘换颜色，直接修改绘图代码里的 RGB 数值就可以了。但如果要让用户自己调整，还要支持亮暗模式和恢复默认，就不能把颜色散落在各个绘制位置了。

比如旗帜和触雷反馈默认都接近红色，用户想改旗帜时，不一定希望失败提示也跟着变。亮色方案里合适的数字颜色，放到暗色背景上也未必看得清楚。这些都需要在配置结构里区分用途和模式。

项目整理了 42 个颜色角色，亮色和暗色分别保存用户覆盖值，没有修改的部分继续使用默认值。下面看看这套结构怎样供棋盘使用，以及存档中的某一项颜色损坏时，如何只回退这一项，保留其余颜色、当前对局和历史成绩。

## 用用途命名，不用当前色值命名

数字 3、旗帜与触雷反馈默认都可能接近红色，但它们承担不同职责。用户只想换旗帜颜色时，不应该顺便把失败反馈也改掉。因此角色名称描述用途，而不是默认外观。

源码节选：[Sources/MinesweeperApp/Theme.swift，第 29～43 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperApp/Theme.swift#L29-L43)。

```swift
enum GameColor: String, CaseIterable, Identifiable {
    case backgroundStart, backgroundMiddle, backgroundEnd, grass, boardBase, boardBorder, shadow
    case covered, revealed, cellBorder, cellHighlight, number1, number2, number3, number4, number5, number6, number7, number8
    case flag, flagPole, mine, wrongFlag, explosion, hitHighlight, revealFeedback, focus, pauseCover
    case primaryText, secondaryText, accent, classicBadge, easyBadge, record
    case faceFill, faceBorder, faceFeatures, sunglasses, confetti1, confetti2, confetti3, confetti4
    var id: Self { self }
    var group: String {
        switch self {
        case .backgroundStart, .backgroundMiddle, .backgroundEnd, .grass, .boardBase, .boardBorder, .shadow: "背景与棋盘"
        case .covered, .revealed, .cellBorder, .cellHighlight, .number1, .number2, .number3, .number4, .number5, .number6, .number7, .number8: "方格与数字"
        case .flag, .flagPole, .mine, .wrongFlag, .explosion, .hitHighlight, .revealFeedback, .focus, .pauseCover: "标记与反馈"
        case .primaryText, .secondaryText, .accent, .classicBadge, .easyBadge, .record: "文字与强调"
        default: "笑脸与庆祝"
        }
```

42 项覆盖背景、棋盘、八个数字、旗帜、地雷、文字、焦点、笑脸和庆祝等。绘图代码读取 `.number1`、`.covered`、`.focus`，不关心颜色来自默认值还是用户覆盖。

角色变多以后，也需要避免每个页面自己维护不同清单。当前模型通过 CaseIterable 遍历并分组展示，同一个角色还能用于预览与真实棋盘。新增角色时应同时检查标题、默认值与绘制使用，而不只是让设置页多出一行。

## 持久化保存普通数值

颜色使用有限的零至一 sRGB 分量保存，不直接归档平台颜色对象。这样的数据容易检查、编码和构造损坏测试，也能明确排除负值、超范围和非有限值。

当前模型是不透明颜色，不包含可编辑 alpha。绘制时某些图形仍会叠加固定透明度，那属于绘制策略，不能据此宣称配置支持任意透明颜色。RGB 数值与最终合成到背景上的像素，也不是完全相同的概念。

默认颜色部分来自系统语义色，在指定亮暗外观中解析为 sRGB；部分使用项目自己的数值。默认表通过静态属性缓存，因此不能直接推导它会在用户改变系统强调色后立即动态重算。

## 默认值加覆盖，重置就是删除覆盖

![默认值 + 用户覆盖，亮暗分别保存](images/MS15-inline-01.png)

*技术示意：默认值 + 用户覆盖，亮暗分别保存。*


ColorPalette 只保存用户改过的角色，读取时先找覆盖，没有则使用该模式的默认值。这样新版本增加颜色角色时，旧存档即使完全没有这个键，也可以自然得到默认外观。

如果保存一份包含所有默认值的大字典，新版调整默认设计时，旧用户可能被全部旧值锁住，难以分辨哪些是用户选择、哪些只是上一版默认。覆盖模型保留了这种区别。

源码节选：[Sources/MinesweeperApp/Theme.swift，第 92～104 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperApp/Theme.swift#L92-L104)。

```swift
struct ColorPalette: Codable, Equatable {
    var overrides: [String: RGB] = [:]
    init() {}
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        for key in container.allKeys where GameColor(rawValue: key.stringValue) != nil {
            if let value = try? container.decode(RGB.self, forKey: key), value.valid { overrides[key.stringValue] = value }
        }
    }
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: Key.self)
        for (key, value) in overrides where value.valid { try container.encode(value, forKey: Key(stringValue: key)!) }
    }
```

这段解码逐键读取：只接受已知角色，对每个 RGB 单独尝试解码并检查有效性。某一个值坏了，只跳过该项，而不是让整套颜色和整个会话一起失败。

## 容错的层级必须明确

假设 light 里 covered 是合法 RGB，revealed 的 red 写成 2，flag 写成字符串；dark 整体写成字符串。预期是保留亮色 covered，其他坏项用默认值，暗色整套回退，同时保留棋盘与历史。

源码节选：[Sources/MinesweeperApp/Theme.swift，第 116～129 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperApp/Theme.swift#L116-L129)。

```swift
struct ColorThemes: Codable, Equatable {
    var light = ColorPalette()
    var dark = ColorPalette()
    init() {}
    enum CodingKeys: String, CodingKey { case light, dark }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        light = (try? c.decode(ColorPalette.self, forKey: .light)) ?? ColorPalette()
        dark = (try? c.decode(ColorPalette.self, forKey: .dark)) ?? ColorPalette()
    }
    subscript(mode: ThemeMode) -> ColorPalette {
        get { mode == .light ? light : dark }
        set { if mode == .light { light = newValue } else { dark = newValue } }
    }
```

ColorThemes 的两套方案分别尝试解码，使其中一套损坏不会拖累另一套。若整个 colorThemes 字段都无法解码，Preferences 还有外层默认回退。这里的宽容是有意限定在配色层，不代表棋盘、成绩等核心数据也应随意忽略错误。

| 损坏位置 | 回退范围 | 应保留的内容 |
| --- | --- | --- |
| 一个颜色值类型错误或越界 | 该角色默认值 | 同方案其他有效覆盖 |
| 一套方案不是对象 | 该方案全部默认 | 另一套方案 |
| 整个主题字段缺失或损坏 | 两套默认 | 对局、时间与历史 |
| 核心棋盘结构非法 | 不属于主题容错 | 交给会话恢复策略 |

这张表也可以直接转成测试用例，逐层破坏输入，观察保留范围。

## 亮暗隔离不等于自动反色

用户在亮色方案中修改数字 1，不应该连带覆盖暗色方案。两套字典相互独立，当前界面根据实际 colorScheme 选择对应 GamePalette，设置页则可以让用户明确选择正在编辑哪一套。

这意味着在亮色界面里编辑暗色方案是合理的。预览应展示被编辑方案，而真实主界面仍使用当前解析的模式。若把编辑模式直接绑定成整个应用模式，用户每次想调整另一套颜色都得先改变窗口外观，容易丢失上下文。

默认设计也不是简单把所有颜色做反色。暗色数字与已揭格背景需要重新搭配，阴影、边框和高光可能使用不同透明度。语义角色提供了统一入口，但实际可读性仍需要视觉检查。

## 预览不能泄露暂停棋盘

![暗色外观下的语义配色与棋盘预览](images/MS15-inline-02.jpg)

*应用实拍：暗色外观下的语义配色与棋盘预览。截图来自项目现有 1.1.0 构建，在独立验证目录中操作。*


颜色页面使用独立的静态示意棋盘，包含数字 1～8、旗帜、地雷、错误旗帜和焦点等元素。它接收 palette，不接收当前 Game 或 Session，所以没有读取真实雷布局的能力。

如果直接缩小当前对局作为设置预览，用户暂停后可能从另一个窗口继续观察布局，甚至因为预览为了展示地雷而泄露隐藏信息。用专门的示意数据，既覆盖视觉角色，也保持暂停的含义。

这个设计还能让验收更稳定：每次调整数字 8 的颜色，都能在固定位置看到数字 8，不必为了截图反复生成合适棋盘。

## 一次局部损坏恢复的实际数据流

假设用户只改了亮色旗帜和暗色数字 1，存档中无需保存其他四十项默认值。读取亮色方案时，flag 的 RGB 合法，就进入 overrides；读取暗色方案时，number1 合法，也进入对应字典。其他角色访问时自然落到各自模式的默认表。

现在把亮色 flag 改成字符串。逐项解码会跳过它，但暗色 number1 仍然保留，当前棋盘也不需要重建。用户最多失去一个自定义颜色，而不是整局进度和全部成绩。这正是把容错放在最小可恢复范围内的价值。

如果把整个 light 改成数组，ColorPalette 无法取得键值容器，会抛错，由 ColorThemes 的单方案回退接住。若把整个 colorThemes 改成字符串，则由 Preferences 的外层回退接住。每一层只负责自己拥有的结构，不需要在最底层猜测如何恢复整份会话。

未知颜色键会被忽略，这是对未来或过时字段的一种宽容，但也意味着当前版本不会保留并再次输出这些未知配置。若将来需要多个版本来回打开仍保留全部扩展项，就要设计额外字段容器，不能从“忽略未知键”推导“无损兼容未来版本”。

同样，角色改名相当于改变存档键，旧覆盖可能退回默认。如果只是显示标题调整，应保留 rawValue；如果确实要改变持久化标识，应增加明确迁移。把用户看见的名称与存档键分开考虑，能减少一次文案优化意外重置配色的问题。

测试除了检查颜色值，还应保留对局 ID、历史数量与非颜色偏好的快照，确保容错没有悄悄走到整体新局路径。只看到界面恢复默认颜色，并不能判断恢复范围是否正确。

## 可读性提示不是完整认证

项目对自定义配色提供简单的对比度提示，关注数字与已揭背景、主要文字与背景中间色的对比。阈值用于提醒，不会阻止保存，也没有覆盖所有透明度、渐变位置、字号和图形组合。

因此，不能把出现一个对比度计算函数写成“满足完整无障碍标准”。更准确的描述是：提供基础可读性预警，并允许用户恢复单项、当前方案或全部方案。

这套配色系统的价值，在于把颜色配置当作有边界的数据：角色稳定、默认可演进、两种模式独立、损坏局部回退。这样用户调整的是自己的外观，而不是承担整个存档解码失败的风险。

## 延伸阅读

- [成为全栈·Vue 管理后台篇·Naive UI 主题对齐：React 后台配色与明暗模式](https://blog.csdn.net/fungleo/article/details/170781231)：同样采用语义令牌与明暗方案，可对照跨组件主题如何保持一致。

**本系列回顾：**

- 第 13 篇《Swift Codable 存档恢复：状态校验与失败边界》。

各位看官，如果本文的实践对你有帮助，欢迎点赞、收藏，也欢迎关注我的博客。有什么不同的做法或踩过的坑，欢迎在评论区交流，谢谢大家！

> **本文由 FungLeo 主导，Deepseek 优化校阅，转发请注明首发地址，谢谢大家！**
