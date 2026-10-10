import SwiftUI
import AppKit

struct ColorSettings: View {
    @ObservedObject var session: Session
    @Environment(\.colorScheme) private var scheme
    @State private var mode: ThemeMode = .light
    @State private var resetAll = false
    var interfacePalette: GamePalette { session.palette(for: scheme) }
    var palette: GamePalette { GamePalette(palette: session.preferences.colorThemes[mode], mode: mode) }
    var lowContrast: Bool { !palette.palette.overrides.isEmpty && (GameColor.numbers.contains { palette.rgb($0).contrast(palette.rgb(.revealed)) < 2 } || palette.rgb(.primaryText).contrast(palette.rgb(.backgroundMiddle)) < 3) }
    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Picker("编辑配色", selection: $mode) { ForEach(ThemeMode.allCases) { Text($0.title).tag($0) } }.pickerStyle(.segmented)
            ThemePreview(palette: palette)
            Text("预览为独立示意棋盘。编辑对应方案会立即应用，不改变当前对局。阴影、纹理等透明度沿用绘制规则；暗色默认不显示草地纹理。").font(.caption).foregroundStyle(interfacePalette.color(.secondaryText))
            if lowContrast { Label("部分文字或数字对比偏低，可调整颜色或恢复默认。", systemImage: "circle.lefthalf.filled").font(.caption).foregroundStyle(interfacePalette.color(.secondaryText)) }
            HStack {
                Button("恢复当前方案") { session.resetColors(mode) }
                Button("恢复全部颜色…") { resetAll = true }
            }
            ForEach(GameColor.groups, id: \.self) { group in
                VStack(alignment: .leading, spacing: 10) {
                    Text(group).font(.headline)
                    ForEach(GameColor.allCases.filter { $0.group == group }) { id in
                        ColorRow(session: session, id: id, mode: mode).id("\(mode.rawValue)-\(id.rawValue)")
                    }
                }
            }
            Text("窗口按钮、系统菜单及控件材质由 macOS 管理。").font(.caption).foregroundStyle(interfacePalette.color(.secondaryText))
        }
        .onAppear { mode = scheme == .dark ? .dark : .light }
        .alert("恢复亮色和暗色的全部颜色？", isPresented: $resetAll) {
            Button("恢复", role: .destructive) { session.resetColors() }.keyboardShortcut(.defaultAction)
            Button("取消", role: .cancel) {}
        } message: { Text("只重置颜色，不影响当前对局、历史、声音和动画设置。") }
    }
}

struct ColorRow: View {
    @ObservedObject var session: Session
    var id: GameColor
    var mode: ThemeMode
    @State private var expanded = false
    @State private var hex = ""
    @State private var invalidHex = false
    var rgb: RGB { session.preferences.colorThemes[mode].value(id, mode: mode) }
    func component(_ key: WritableKeyPath<RGB, Double>) -> Binding<Double> {
        Binding(get: { rgb[keyPath: key] * 255 }, set: { number in
            guard number.isFinite else { return }
            var updated = rgb; updated[keyPath: key] = min(255, max(0, number.rounded())) / 255
            session.setColor(updated, id: id, mode: mode)
        })
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Text(id.title).frame(width: 105, alignment: .leading)
                Button { expanded.toggle(); hex = rgb.hex; invalidHex = false } label: {
                    RoundedRectangle(cornerRadius: 5).fill(rgb.color).frame(width: 36, height: 22)
                        .overlay(RoundedRectangle(cornerRadius: 5).stroke(.secondary.opacity(0.4)))
                }.buttonStyle(.plain).accessibilityLabel("选择\(id.title)颜色")
                Button(rgb.hex) { expanded.toggle(); hex = rgb.hex; invalidHex = false }
                    .font(.system(.caption, design: .monospaced)).help("展开 RGB 和十六进制输入")
                    .accessibilityLabel("\(id.title)精确输入")
                Button { invalidHex = false; session.setColor(nil, id: id, mode: mode); hex = rgb.hex } label: { Image(systemName: "arrow.uturn.backward") }
                    .buttonStyle(.plain).help("恢复\(id.title)默认颜色").accessibilityLabel("恢复\(id.title)默认颜色")
            }
            if expanded {
                VStack(alignment: .leading, spacing: 8) {
                    InlineColorPicker(value: Binding(get: { rgb }, set: { session.setColor($0, id: id, mode: mode) }), title: id.title)
                    channel("R", key: \.red); channel("G", key: \.green); channel("B", key: \.blue)
                    HStack {
                        Text("HEX").font(.caption).frame(width: 24)
                        TextField("#RRGGBB", text: $hex).textFieldStyle(.roundedBorder).frame(width: 105)
                            .accessibilityLabel("\(id.title)十六进制颜色").onSubmit(applyHex)
                        Button("应用", action: applyHex)
                        if invalidHex { Text("请输入 6 位十六进制颜色").font(.caption).foregroundStyle(.secondary) }
                    }
                }.padding(.leading, 12)
            }
        }
        .onChange(of: rgb) { _, value in invalidHex = false; hex = value.hex }
    }
    private func channel(_ title: String, key: WritableKeyPath<RGB, Double>) -> some View {
        HStack(spacing: 10) {
            Text(title).font(.caption).frame(width: 24)
            Slider(value: component(key), in: 0...255, step: 1).accessibilityLabel("\(id.title) \(title)")
            TextField(title, value: component(key), format: .number.precision(.fractionLength(0)))
                .textFieldStyle(.roundedBorder).frame(width: 50).accessibilityLabel("\(id.title) \(title)数值")
        }
    }
    private func applyHex() {
        guard let value = RGB(hex: hex) else { invalidHex = true; return }
        invalidHex = false; session.setColor(value, id: id, mode: mode); hex = value.hex
    }
}

// Contains no Game or Session: cannot expose mines from the paused current game.
struct ThemePreview: View {
    var palette: GamePalette
    var body: some View {
        VStack(spacing: 8) {
            HStack {
                Text("配色预览").font(.caption.weight(.semibold))
                Spacer()
                Face(outcome: .won, palette: palette).frame(width: 42, height: 42)
            }.foregroundStyle(palette.color(.primaryText))
            Canvas { context, size in
                let cell = min(40, size.width / 8)
                for i in 0..<16 {
                    let x = Double(i % 8) * cell, y = Double(i / 8) * cell
                    let rect = CGRect(x: x + 1, y: y + 1, width: cell - 2, height: cell - 2)
                    let shape = Path(roundedRect: rect, cornerRadius: 3)
                    let open = (1...9).contains(i)
                    context.fill(shape, with: .color(palette.color(i == 13 ? .explosion : open ? .revealed : .covered)))
                    context.stroke(shape, with: .color(palette.color(.cellBorder).opacity(open ? 0.025 : 0.12)), lineWidth: 0.6)
                    if !open {
                        var edge = Path(); edge.move(to: CGPoint(x: x + 4, y: y + 2)); edge.addLine(to: CGPoint(x: x + cell - 4, y: y + 2))
                        context.stroke(edge, with: .color(palette.color(.cellHighlight).opacity(palette.mode == .dark ? 0.16 : 0.55)), lineWidth: 1)
                    }
                    let center = CGPoint(x: x + cell / 2, y: y + cell / 2)
                    if (2...9).contains(i) {
                        context.draw(Text("\(i - 1)").font(.system(size: cell * 0.53, weight: .bold, design: .rounded)).foregroundColor(palette.color(GameColor.numbers[i - 2])), at: center)
                    } else if i == 10 || i == 11 {
                        var pole = Path(); pole.move(to: CGPoint(x: x + cell * 0.43, y: y + cell * 0.25)); pole.addLine(to: CGPoint(x: x + cell * 0.43, y: y + cell * 0.76)); pole.move(to: CGPoint(x: x + cell * 0.3, y: y + cell * 0.76)); pole.addLine(to: CGPoint(x: x + cell * 0.66, y: y + cell * 0.76))
                        context.stroke(pole, with: .color(palette.color(.flagPole).opacity(0.8)), lineWidth: 1.7)
                        var flag = Path(); flag.move(to: CGPoint(x: x + cell * 0.44, y: y + cell * 0.25)); flag.addLine(to: CGPoint(x: x + cell * 0.72, y: y + cell * 0.37)); flag.addLine(to: CGPoint(x: x + cell * 0.44, y: y + cell * 0.5)); flag.closeSubpath()
                        context.fill(flag, with: .color(palette.color(.flag)))
                        if i == 11 { var cross = Path(); cross.move(to: CGPoint(x: x + 5, y: y + 5)); cross.addLine(to: CGPoint(x: x + cell - 5, y: y + cell - 5)); cross.move(to: CGPoint(x: x + cell - 5, y: y + 5)); cross.addLine(to: CGPoint(x: x + 5, y: y + cell - 5)); context.stroke(cross, with: .color(palette.color(.wrongFlag)), lineWidth: 2) }
                    } else if i == 12 || i == 13 {
                        context.fill(Path(ellipseIn: rect.insetBy(dx: cell * 0.33, dy: cell * 0.33)), with: .color(palette.color(.mine)))
                        for n in 0..<8 { let a = Double(n) * .pi / 4; var ray = Path(); ray.move(to: CGPoint(x: center.x + cos(a) * cell * 0.12, y: center.y + sin(a) * cell * 0.12)); ray.addLine(to: CGPoint(x: center.x + cos(a) * cell * 0.25, y: center.y + sin(a) * cell * 0.25)); context.stroke(ray, with: .color(palette.color(.mine)), lineWidth: 1.8) }
                    }
                    if i == 13 || i == 14 || i == 15 { context.stroke(shape, with: .color(palette.color(i == 13 ? .hitHighlight : i == 14 ? .focus : .revealFeedback)), lineWidth: 2) }
                }
            }.frame(width: 320, height: 80).padding(10)
                .background(palette.color(.boardBase).opacity(palette.mode == .dark ? 0.04 : 0.5), in: RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(palette.color(.boardBorder).opacity(0.08)))
            HStack(spacing: 10) {
                Text("经典").padding(4).background(palette.color(.classicBadge).opacity(0.1), in: Capsule())
                Text("容易").padding(4).background(palette.color(.easyBadge).opacity(0.12), in: Capsule())
                Text("新纪录").foregroundStyle(palette.color(.record))
                ForEach(GameColor.confetti) { id in RoundedRectangle(cornerRadius: 1).fill(palette.color(id)).frame(width: 5, height: 8) }
            }.font(.caption).foregroundStyle(palette.color(.secondaryText))
        }.padding(14).frame(maxWidth: .infinity)
            .background { MeadowBackground(palette: palette).clipShape(RoundedRectangle(cornerRadius: 12)) }
            .accessibilityElement(children: .ignore).accessibilityLabel("\(palette.mode.title)静态示意棋盘，包含数字 1 到 8、旗帜、地雷、触雷与焦点，不显示当前对局。")
    }
}

/// Entirely inside the settings sheet, including in a native fullscreen Space.
struct InlineColorPicker: View {
    @Binding var value: RGB
    var title: String
    @State private var hue = 0.0
    @State private var saturation = 0.0
    @State private var brightness = 1.0
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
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
            }.frame(height: 90).accessibilityLabel("\(title)饱和度与明度选色区，亦可用下方滑块调整")
            HStack { Text("色相").font(.caption).frame(width: 48); Slider(value: $hue, in: 0...1).tint(Color(hue: hue, saturation: 1, brightness: 1)).accessibilityLabel("\(title)色相").onChange(of: hue) { _, _ in apply() } }
            HStack { Text("饱和度").font(.caption).frame(width: 48); Slider(value: $saturation, in: 0...1).accessibilityLabel("\(title)饱和度").onChange(of: saturation) { _, _ in apply() } }
            HStack { Text("明度").font(.caption).frame(width: 48); Slider(value: $brightness, in: 0...1).accessibilityLabel("\(title)明度").onChange(of: brightness) { _, _ in apply() } }
        }.onAppear(perform: sync).onChange(of: value) { _, _ in sync() }
    }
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
}
