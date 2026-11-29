# Swift macOS 开发实战·扫雷篇 16｜SwiftUI 内嵌选色器：RGB、HSV、HEX 与延迟保存

![扫雷篇 16 · 内嵌选色器](images/MS16-cover.png)

*封面为深色技术风主题示意，棋盘用于装饰。*

> 示例项目：[Minesweeper-Swift](https://github.com/fengcms/Minesweeper-Swift)。已提交源码基线为 [`9dcffc8`](https://github.com/fengcms/Minesweeper-Swift/commit/9dcffc85c0b1a853962a67710f5e4410879507cd)；节选需结合所在文件的类型与上下文阅读。

配色模型有了，接下来还需要一个方便操作的选色界面。项目原本尝试使用系统颜色面板，但在原生全屏与附属设置面板的组合里遇到了操作问题，最后改成了内嵌选色器。

把选色器放在设置页内部，可以减少窗口之间的切换，不过拖动面板、RGB 数值框、HEX 输入和保存逻辑，就都需要自己接起来。几种方式编辑的是同一个颜色，不能出现面板已经变蓝，输入框或存档还是旧值的情况。

我们以 RGB 作为最终数据，HSV 用来选择颜色，HEX 用来精确输入，再把即时预览和延迟保存分开处理。下面逐项看转换和同步代码，也看看输入尚未完成、颜色变成灰黑色，以及关闭设置时该怎样处理。

## 持久化只保留一个颜色事实

![三种输入，一份 RGB 事实](images/MS16-inline-01.png)

*技术示意：三种输入，一份 RGB 事实。*


项目以 RGB 为最终模型，三个分量处于零至一范围。RGB 滑块和数值框只是把它显示为零至 255；HEX 是文本表达；HSV 用于交互选择。不要同时持久化四组互相需要同步的数据。

例如输入红色通道 128，写回模型的是 128/255。通道输入先检查有限值，再四舍五入并夹紧到合法范围。拖动产生的模型变化会同步 HEX 文本与 HSV 控件，不需要重新计算棋盘规则。

设置页每个颜色行还用模式与角色构成身份，切换亮暗编辑目标时重建对应局部状态。否则上一套方案尚未提交的 HEX 草稿，可能留在另一套颜色的输入框里。

## HSV 面板把二维拖动变成两个分量

![内嵌选色器中的 HSV、RGB 与 HEX 输入](images/MS16-inline-02.jpg)

*应用实拍：内嵌选色器中的 HSV、RGB 与 HEX 输入。截图来自项目现有 1.1.0 构建，在独立验证目录中操作。*



固定色相后，横轴表示饱和度，纵轴反向表示明度。面板先铺满当前色相，再从左到右叠加白色渐变，从上到下叠加黑色渐变。

源码节选：[Sources/MinesweeperApp/ColorSettings.swift，第 161～176 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperApp/ColorSettings.swift#L161-L176)。

```swift
GeometryReader { geometry in
    Rectangle().fill(Color(hue: hue, saturation: 1, brightness: 1))
        .overlay(LinearGradient(colors: [.white, .white.opacity(0)], startPoint: .leading, endPoint: .trailing))
        .overlay(LinearGradient(colors: [.clear, .black], startPoint: .top, endPoint: .bottom))
        .overlay(alignment: .topLeading) {
            Circle().stroke(.white, lineWidth: 2).shadow(color: .black.opacity(0.8), radius: 1)
                .frame(width: 10, height: 10)
                .offset(x: saturation * (geometry.size.width - 10), y: (1 - brightness) * (geometry.size.height - 10))
        }
        .clipShape(RoundedRectangle(cornerRadius: 6))
        .contentShape(Rectangle())
        .gesture(DragGesture(minimumDistance: 0).onChanged { event in
            saturation = min(1, max(0, event.location.x / geometry.size.width))
            brightness = 1 - min(1, max(0, event.location.y / geometry.size.height))
            apply()
        })
```

拖动位置除以面板宽高，得到归一化坐标，再限制在零至一。即使指针离开面板，值也不会越界。明度使用一减去纵向比例，让顶部明亮、底部变黑，与常见选色习惯一致。

旁边的圆形指示器与下方滑块提供两种操作方式。滑块也有可访问名称，但这仍不等于整个颜色编辑流程已经完成辅助技术验收，需要实际检查焦点、朗读和精确输入。

## 灰色和黑色没有稳定的色相

如果用户选了蓝色，再把饱和度拉到零，颜色变成灰色。此时从 RGB 反推 HSV，色相没有明确意义。如果每次都强行接受转换结果，用户再提高饱和度时，可能突然变回另一种颜色。

项目在同步时只在饱和度和明度都足够大时更新 hue，灰色或黑色保留之前的色相；apply 则转换回 sRGB，只在分量差超过小阈值时写回。

源码节选：[Sources/MinesweeperApp/ColorSettings.swift，第 183～193 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperApp/ColorSettings.swift#L183-L193)。

```swift
private func sync() {
    let c = NSColor(srgbRed: value.red, green: value.green, blue: value.blue, alpha: 1).usingColorSpace(.deviceRGB)!
    // Preserve hue for gray and black, so adjusting brightness/saturation stays useful.
    if c.saturationComponent > 0.0001 && c.brightnessComponent > 0.0001 { hue = c.hueComponent }
    saturation = c.saturationComponent; brightness = c.brightnessComponent
}
private func apply() {
    let c = NSColor(deviceHue: hue, saturation: saturation, brightness: brightness, alpha: 1).usingColorSpace(.sRGB)!
    let result = RGB(c.redComponent, c.greenComponent, c.blueComponent)
    if [abs(result.red - value.red), abs(result.green - value.green), abs(result.blue - value.blue)].max()! > 0.00001 { value = result }
}
```

这个阈值用于减少转换误差造成的反复更新，不代表颜色计算绝对没有误差。实现通过 AppKit 的 deviceRGB 与 sRGB 转换，也不应把它描述为独立于设备色彩环境的纯数学 HSV 标准库。

用户真正关心的是操作连续性：把颜色变黑，再提高明度，仍然沿着刚才的色相调整，而不是控件突然跳到不相关的位置。

## HEX 输入需要保留草稿与错误

用户输入 `#12` 时，还没有完成六位颜色。如果每输入一个字符就覆盖模型或恢复默认，输入框会与用户争抢内容。项目保留本地 HEX 字符串，按回车或应用按钮时才尝试解析。

无效输入只设置错误状态，不修改当前颜色。成功后写回模型，再用规范化的大写 HEX 更新显示。当前解析只支持去除井号后六位的形式，不支持三位缩写和 alpha；实现会移除字符串中所有井号，因此也不是严格“只能在开头有一个井号”的语法校验器。

| 输入或操作 | 模型是否变化 | 界面行为 |
| --- | --- | --- |
| 拖动合法 HSV | 是 | 预览、RGB 与 HEX 随之更新 |
| RGB 输入超出范围 | 经夹紧后变化 | 保持零至 255 的显示范围 |
| HEX 草稿尚未应用 | 否 | 允许用户继续编辑 |
| 应用非法 HEX | 否 | 显示错误，保留原颜色 |
| 恢复单项默认 | 删除该覆盖 | 显示该模式默认颜色 |

错误输入与合法黑色必须区分。解析失败不能退回零值，否则用户会以为自己选择了黑色，错误也失去可见反馈。

## 即时预览，延迟落盘


拖动每一步都会修改偏好中的颜色，使预览立即响应；但没有必要每一步都写文件。会话取消上一个延迟任务，等待 250 毫秒后再保存。

源码节选：[Sources/MinesweeperApp/Session.swift，第 154～170 行](https://github.com/fengcms/Minesweeper-Swift/blob/9dcffc85c0b1a853962a67710f5e4410879507cd/Sources/MinesweeperApp/Session.swift#L154-L170)。

```swift
func setColor(_ value: RGB?, id: GameColor, mode: ThemeMode) {
    guard value == nil || value!.valid else { return }
    preferences.colorThemes[mode].overrides[id.rawValue] = value
    scheduleColorSave()
}
func resetColors(_ mode: ThemeMode? = nil) {
    if let mode { preferences.colorThemes[mode] = ColorPalette() } else { preferences.colorThemes = ColorThemes() }
    save()
}
private func scheduleColorSave() {
    colorSaveTask?.cancel()
    colorSaveTask = Task { [weak self] in
        try? await Task.sleep(for: .milliseconds(250))
        guard !Task.isCancelled else { return }
        self?.save()
    }
}
```

这是对连续更新进行合并：用户持续拖动时，保存不断向后推迟；停止后，最后一次值才落盘。它没有把预览也延迟 250 毫秒，否则指针与颜色会脱节。

显式保存会取消待处理任务并保存当前完整状态，设置关闭和应用退出路径也会调用保存。正常结束路径因此可以收束最后一次调整，但突然崩溃或进程被强制结束仍可能丢失尚未落盘的短时间修改，不能把延迟保存描述成零丢失保证。

## 三种重置要有不同作用域

单项重置通过移除一个覆盖值实现；当前方案重置清空所选亮色或暗色字典；全部配色重置则清空两套方案，并使用确认提示。

重置颜色不应重开棋盘、清空历史或改变音量。项目会话检查保留这些数据的快照，再执行重置并比较，验证颜色功能不会越界修改其他偏好。恢复默认看起来是一个按钮，实际上需要非常明确的数据范围。

当设置页正在编辑暗色方案，而应用当前为亮色，重置当前方案也应作用于编辑目标。文案最好带出亮色或暗色名称，让用户能预测影响范围。

## 延迟保存是一条可以推演的时间线

假设用户在第零毫秒改色，创建保存任务 A；第一百毫秒继续拖动，取消 A，创建 B；第二百毫秒再次更新，取消 B，创建 C。如果之后停止，C 会在约第四百五十毫秒保存最后的颜色。

每个被取消的任务即使从 sleep 返回，也会检查取消状态后退出。因此不能只把 sleep 的错误吞掉就直接保存。项目用 try? 允许任务继续走到显式检查，再决定是否拥有执行资格。

如果第三百毫秒关闭设置，显式 save 会取消 C，并立即编码当前完整状态。保存的不是任务创建时捕获的旧 RGB，而是调用 save 时会话里的最新偏好，这有助于避免多个编辑入口产生旧值覆盖。

不过当前延迟任务都围绕同一个 MainActor 会话，不能直接推广成多进程文件同步方案。另一个程序同时写同一文件、或多个独立会话共享目录时，仍需要更高层的协调。本项目通过正常单会话与测试独立目录控制使用范围。

颜色精度也值得单独检查。HSV 转换可能产生非整数通道，HEX 显示会四舍五入到八位通道；用户把显示的 HEX 再应用回去，可能发生很小的量化变化。这不是丢失整个颜色，但也不能保证 RGB 经 HEX 文本往返后逐位 Double 完全一致。

因此，数值测试应区分两种目标：固定六位 HEX 应能规范化往返；任意连续 RGB 经 HEX 转换则应按量化精度比较。把它们都写成精确浮点相等，可能让合理的颜色编辑行为被错误判为失败。

## 验收要跨越输入方式

一个有用的顺序是：输入 HEX，拖动 HSV，修改单个 RGB 通道，切换亮暗方案，再关闭设置并重新打开。每一步都检查预览、文本、滑块和持久化结果一致。

另一个顺序专门验证灰黑状态：选蓝色，降低饱和度，恢复饱和度；再降明度到零，恢复明度，观察色相是否保持。最后输入非法 HEX，确认旧颜色没有被覆盖。

内嵌选色器的经验并不只是“自己画一块渐变”。它需要一份明确的颜色事实、允许暂时不合法的编辑草稿、可控的转换误差，以及与实时预览分离的保存节奏。把这些关系整理好以后，多种输入方式才能真正协作。

## 延伸阅读

- [成为全栈·Vue 管理后台篇·Naive UI 主题对齐：React 后台配色与明暗模式](https://blog.csdn.net/fungleo/article/details/170781231)：可继续对照颜色编辑结果如何进入统一主题，而不是只改变一个预览控件。

**本系列回顾：**

- 第 15 篇《Swift 语义配色系统：亮暗隔离与局部容错解码》。

各位看官，如果本文的实践对你有帮助，欢迎点赞、收藏，也欢迎关注我的博客。有什么不同的做法或踩过的坑，欢迎在评论区交流，谢谢大家！

> **本文由 FungLeo 主导，Deepseek 优化校阅，转发请注明首发地址，谢谢大家！**
