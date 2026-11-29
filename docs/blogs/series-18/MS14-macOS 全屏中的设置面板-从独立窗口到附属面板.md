# Swift macOS 开发实战·扫雷篇 14｜macOS 全屏中的设置面板：从独立窗口到附属面板

![扫雷篇 14 · 全屏设置面板](images/MS14-cover.png)

*封面为深色技术风主题示意，棋盘用于装饰。*

> 示例项目：[Minesweeper-Swift](https://github.com/fengcms/Minesweeper-Swift)。已提交源码基线为 [`9dcffc8`](https://github.com/fengcms/Minesweeper-Swift/commit/9dcffc85c0b1a853962a67710f5e4410879507cd)；节选需结合所在文件的类型与上下文阅读。

设置窗口在普通窗口模式下能够打开，进入原生全屏以后，却不一定仍然好用。点了齿轮没看见面板，或者窗口跑到了别的空间，用户还得切回去找，操作就很别扭。

扫雷项目的设置做过一次调整，从独立窗口改成了主窗口附属的 sheet。这样设置跟着游戏走，但也需要把打开与关闭时的状态处理补齐：是否暂停、是否停止音乐、修改什么时候保存，不能只换一个展示方式就结束。

下面结合这次调整，把设置分成游戏、外观、颜色、声音和关于五页，再看默认配置、新局确认和快捷键分别怎样处理。尤其要分清关闭面板、保存默认值和开始新局，它们虽然都可能有一个按钮，却不应该做成同一件事。

## 先确定设置依附于哪项任务

扫雷的设置主要服务于当前游戏：调整外观、配色、声音，以及下一局默认配置。让它附属于主游戏窗口，可以让用户留在当前上下文，不必把一个小设置流程变成多窗口寻找任务。

项目通过主视图的 sheet 展示设置。菜单入口如果从其他窗口进入，会先请求打开主游戏窗口，再设置请求状态和目标页；“关于”同样复用设置中的对应页面。

源码节选：[Sources/MinesweeperApp/App.swift，第 125～127 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperApp/App.swift#L125-L127)。

```swift
.sheet(isPresented: $session.settingsRequested) {
    SettingsView(session: session).preferredColorScheme(session.scheme)
}
```

这个例子说明，选择 sheet 不只是布局变化，也改变了生命周期：显示时要暂停，关闭时要保存，并恢复到明确的游戏状态。历史文档中早期的独立窗口方案，应当作为演进记录，而不是当前代码说明。

## 请求显示与已经显示分开

![设置随主窗口展示，关闭后仍保持暂停](images/MS14-inline-01.png)

*技术示意：设置随主窗口展示，关闭后仍保持暂停。*


Session 有 `settingsRequested` 和 `settingsVisible`。前者绑定 sheet 展示，表达“要求打开”；后者由面板生命周期更新，用于阻断游戏输入、音乐控制等会话判断。

两个字段并非完全同义。请求发出到实际出现之间、关闭请求到视图消失之间，都可能存在生命周期衔接。将会话处理放到出现和消失入口，能让保存与暂停有明确落点。

源码节选：[Sources/MinesweeperApp/Session.swift，第 173～178 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperApp/Session.swift#L173-L178)。

```swift
func togglePause() {
    guard !terminal, !busy, !settingsVisible else { return }
    accountTime(); paused.toggle(); audio.play(paused ? "pause" : "resume", preferences: preferences); syncAudio(); save()
}
func openSettings() { accountTime(); settingsVisible = true; if !terminal { paused = true }; syncAudio(); save() }
func closeSettings() { settingsVisible = false; syncAudio(); save() }
```

打开设置前先结算有效时间，再把未终局游戏暂停。关闭时清除可见状态并保存，但不会自动把 paused 改回 false。用户回到棋盘后主动继续，避免在阅读界面时已经开始计时。

对于已经胜利或失败的棋盘，打开设置不会把终局改造成进行中的暂停局。状态转换需要尊重原结局，而不是所有打开面板的路径都粗暴设置同一组值。

## 五页按用户任务组织

![设置面板按游戏、外观与动画、颜色、声音、关于分组](images/MS14-inline-02.jpg)

*应用实拍：设置面板按游戏、外观与动画、颜色、声音、关于分组。截图来自项目现有 1.1.0 构建，在独立验证目录中操作。*


设置分为游戏、外观、颜色、声音、关于。这个拆分把不同生效时间的选项分开：游戏页编辑下一局默认配置，外观与颜色可以影响当前显示，声音页可以试听并调整音量。

| 页面 | 主要内容 | 需要说明的边界 |
| --- | --- | --- |
| 游戏 | 难度、尺寸、雷数与容易模式 | 保存默认值不重建当前棋盘 |
| 外观 | 明暗模式、动画与庆祝 | 原生全屏动画由系统管理 |
| 颜色 | 两套语义配色 | 编辑模式与当前显示模式可不同 |
| 声音 | 音乐、音效、音量和试听 | 试听与正常游戏播放有不同场景 |
| 关于 | 应用信息与来源 | 版本和第三方资料应与发行对应 |

配置编辑使用草稿，只有用户点击保存默认配置才写入偏好。否则在 Stepper 上修改一次列数就重开游戏，会让用户付出意外的数据代价。当前局配置与默认配置各自保留，也让历史记录有稳定解释。

## 新局是另一种需要确认的动作

用户请求新局时，如果当前仍在 playing，Session 保存待确认配置，界面显示“当前对局将记录为放弃”。确认以后才进入真正的新局方法，取消则清除待处理请求。

这个流程不同于设置面板的完成按钮。完成只是离开设置，不应该隐式开始新局；保存默认配置也不应该顺手结束旧局。把几个动作在文案和状态上分开，用户才知道自己保留了什么。

默认回车与取消快捷键由 alert 提供。项目还为新局确认增加了一个局部的 Command+C 取消行为，必须严格限制作用范围，否则会破坏普通复制。

源码节选：[Sources/MinesweeperApp/WindowSupport.swift，第 42～54 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperApp/WindowSupport.swift#L42-L54)。

```swift
func install() {
    monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
        let cancelled = MainActor.assumeIsolated {
            guard let session = self?.session, session.pendingNew != nil, !session.settingsRequested,
                  event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command,
                  event.charactersIgnoringModifiers?.lowercased() == "c" else { return false }
            session.pendingNew = nil
            return true
        }
        return cancelled ? nil : event
    }
}
func remove() { if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil }
```

监听器只有在 pendingNew 存在、设置未请求显示、修饰键恰好为 Command 且字符为 C 时才消费事件。其余情况返回原事件，让正常复制和其他按键继续处理。视图拆除时还会移除监听器，避免生命周期结束后继续拦截输入。

## 全屏问题要在全屏里验证

普通窗口打开设置正常，只验证了一个场景。更完整的检查应包括：主窗口进入原生全屏后打开设置，逐页切换，编辑数值，关闭后仍留在游戏空间；再从菜单进入关于，检查目标页是否正确。

还应观察应用失活再回来、设置打开时新局快捷键、确认弹窗中的回车和取消，以及文本输入区域里的复制。这些都是窗口层与输入层相遇的位置，单元测试无法完整代替。

本轮没有重跑全部 GUI 验收。文章依据的是当前 sheet 实现与项目历史记录，不能把历史机器上的通过结论推广到所有系统版本和多显示器组合。

## 用状态表检查完成与取消

设置打开时，settingsRequested 驱动展示，onAppear 再调用 openSettings。用户点击完成，先改变请求状态，视图消失时调用 closeSettings。这里没有把“完成”解释成保存一份表单里的所有设置：部分偏好已经实时写入，游戏默认配置则有自己的保存按钮。

这意味着用户按取消快捷键关闭面板，也不会自动回滚之前改过的颜色或音量。界面中的完成表达结束编辑，而不是数据库事务提交。若产品希望提供真正的取消恢复，就需要建立完整草稿与提交边界，不能仅给关闭按钮换个标题。

新局确认则不同。pendingNew 是尚未执行的请求，取消只清除它，棋盘仍保留；确认才调用 newGame 并记录放弃。两种面板都能关闭，但它们的取消语义并不相同。

验收时可以先修改音量、关闭设置、重新打开，确认值保留；再修改游戏页草稿但不保存默认配置，关闭重开，确认草稿回到偏好值。最后在进行中请求新局后取消，核对 Game ID 没变、历史没有新增放弃。三个场景能把“实时偏好”“表单草稿”“待确认动作”清楚地区分开。

这种差异也应该体现在文案里。保存默认配置、恢复颜色默认和开始新局，各自影响不同数据，不能都简写为“确定”。用户预测得越准确，面板越不需要依靠额外说明来补救。

如果以后增加多个游戏窗口，当前共享 Session 的设计还需要重新审查。主窗口附属面板解决的是现有单会话上下文，不代表天然支持每窗独立设置和独立对局。扩展之前，应先决定偏好是全应用共享，还是跟随各窗口保存。

## 选色器暴露了更深的窗口依赖

历史记录还显示，设置内的原生颜色选择器曾在全屏附属面板中产生可用性问题；尝试调整原生色板的窗口行为后，项目最终改成内嵌选色器。这个经历说明，主设置已经变成 sheet，并不代表它调用的其他独立面板自动拥有相同上下文。

这不意味着所有原生色板都不可靠，也不能从一个项目推导整个框架不可用。正确结论是：当前交互组合在实际场景中遇到了问题，于是通过减少外部窗口依赖解决。相关实现的输入与持久化还需要另外讨论。

对一个小工具而言，窗口数量越多并不一定越像“专业桌面软件”。更重要的是用户能否判断自己正在处理哪件事、关闭面板以后回到哪里，以及哪些修改已经生效。把这些问题写成状态转换，窗口方案才有可验证的依据。

## 延伸阅读

- [成为全栈·Taro 小程序篇·四 Tab 与页面栈：小程序生命周期如何影响页面状态](https://blog.csdn.net/fungleo/article/details/168641359)：虽然平台不同，但页面与窗口生命周期如何影响状态保留，是可以相互对照的问题。

**本系列回顾：**

- 第 11 篇《SwiftUI 与 AppKit 协作处理鼠标、键盘和焦点》。

各位看官，如果本文的实践对你有帮助，欢迎点赞、收藏，也欢迎关注我的博客。有什么不同的做法或踩过的坑，欢迎在评论区交流，谢谢大家！

> **本文由 FungLeo 主导，Deepseek 优化校阅，转发请注明首发地址，谢谢大家！**
