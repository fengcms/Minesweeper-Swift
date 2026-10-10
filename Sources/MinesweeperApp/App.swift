import SwiftUI
import AppKit
import MinesweeperCore

@main struct MinesweeperApplication: App {
    @StateObject private var session = Session()
    @NSApplicationDelegateAdaptor(AppDelegate.self) var delegate
    var body: some Scene {
        Window("扫雷", id: "game") {
            MainView(session: session).preferredColorScheme(session.scheme)
        }
        .defaultSize(width: 620, height: 610)
        .windowResizability(.contentMinSize)
        .commands {
            CommandGroup(replacing: .appSettings) {
                OpenSettingsButton(session: session).keyboardShortcut(",")
            }
            CommandGroup(replacing: .newItem) {
                Button("新局") { session.requestNew() }.keyboardShortcut("n").disabled(session.settingsRequested)
            }
            CommandMenu("游戏") {
                Button(session.paused ? "继续" : "暂停") { session.togglePause() }.keyboardShortcut("p")
                Button("进入／退出全屏") { NSApp.keyWindow?.toggleFullScreen(nil) }.keyboardShortcut("f", modifiers: [.command, .control])
                Divider()
                OpenHistoryButton().keyboardShortcut("s", modifiers: [.command, .shift])
                Button("操作说明") { showRules() }
            }
            CommandGroup(replacing: .appInfo) {
                Button("关于扫雷") { NSApp.orderFrontStandardAboutPanel(options: [.applicationName: "扫雷 · Minesweeper", .applicationVersion: "1.0.0", .credits: NSAttributedString(string: "原生 macOS 经典扫雷与动态容易模式\n作者：Fungleo\n键鼠请游戏人间 风流谈笑傲江湖\n音乐：Carefree — Kevin MacLeod (CC BY 4.0)\n音效：Kenney (CC0)")]) }
            }
        }

        Window("扫雷成绩", id: "history") { HistoryView(session: session).preferredColorScheme(session.scheme) }.defaultSize(width: 760, height: 540)
    }
}
@MainActor final class AppDelegate: NSObject, NSApplicationDelegate {
    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
    }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool { false }
}

struct OpenHistoryButton: View {
    @Environment(\.openWindow) var openWindow
    var body: some View { Button("历史成绩", systemImage: "chart.bar.xaxis") { openWindow(id: "history") } }
}
struct OpenSettingsButton: View {
    @ObservedObject var session: Session
    @Environment(\.openWindow) var openWindow
    var body: some View {
        Button("设置…") { openWindow(id: "game"); session.settingsRequested = true }
    }
}
struct MainView: View {
    @ObservedObject var session: Session
    @Environment(\.scenePhase) private var phase
    @Environment(\.colorScheme) private var colorScheme
    @State private var custom = false
    @State private var customConfig = Configuration()
    var minimumWidth: Double { max(440, Double(session.game.configuration.columns) * 24 + 64) }
    var minimumHeight: Double { max(460, Double(session.game.configuration.rows) * 20 + 176) }
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                meter(icon: "flag.fill", value: String(session.game.configuration.mines - session.game.flags.count), title: "剩余雷数")
                Spacer()
                Button { session.requestNew() } label: { Face(outcome: session.game.outcome).frame(width: 42, height: 42) }
                    .buttonStyle(.plain).help("新局（⌘N）").accessibilityLabel("新局")
                Spacer()
                meter(icon: "clock", value: timeString(session.elapsed), title: "用时")
            }.padding(.horizontal, 28).padding(.top, 20).padding(.bottom, 8)
            HStack(spacing: 8) {
                Text(session.game.configuration.difficulty).font(.caption.weight(.medium))
                Text(session.game.configuration.easy ? "容易" : "经典").font(.caption.weight(.semibold)).padding(.horizontal, 8).padding(.vertical, 3)
                    .background(session.game.configuration.easy ? Color.green.opacity(0.12) : Color.accentColor.opacity(0.1), in: Capsule())
                Text("\(session.game.configuration.columns) × \(session.game.configuration.rows)").font(.caption).foregroundStyle(.secondary)
            }
            Board(session: session).id(session.game.id).transition(.opacity).padding(.horizontal, 14).padding(.top, 4)
            HStack {
                Text(session.status).font(.callout).foregroundStyle(session.terminal ? .primary : .secondary)
                Spacer()
                if session.game.outcome == .won {
                    if session.isRecord { Label("新纪录", systemImage: "trophy.fill").foregroundStyle(.orange).font(.caption.weight(.semibold)) }
                    Button("再来一局") { session.requestNew() }.buttonStyle(.borderedProminent)
                } else if let best = session.personalBest { Text("最佳 \(timeString(best))").font(.caption).foregroundStyle(.secondary) }
            }.padding(.horizontal, 26).padding(.top, 8).padding(.bottom, 18)
        }
        .frame(minWidth: minimumWidth, minHeight: minimumHeight)
        .background(MeadowBackground())
        .background(NewGameShortcuts(session: session).frame(width: 0, height: 0))
        .toolbar {
            ToolbarItemGroup(placement: .automatic) {
                Menu {
                    ForEach(Array(Configuration.presets.enumerated()), id: \.offset) { _, config in
                        Button(config.difficulty) { var next = config; next.easy = session.preferences.configuration.easy; session.requestNew(next) }
                    }
                    Divider()
                    Button("自定义…") { customConfig = session.preferences.configuration; custom = true }
                } label: { Label("难度", systemImage: "square.grid.3x3") }
                Toggle("容易模式", isOn: Binding(get: { session.preferences.configuration.easy }, set: { value in
                    var config = session.preferences.configuration; config.easy = value; session.requestNew(config)
                })).help("依据已揭数字和雷数：存在安全可能的格子，点击时保证无雷。规则变更开始新局。")
                OpenHistoryButton().labelStyle(.iconOnly)
                Button { session.togglePause() } label: { Image(systemName: session.paused ? "play.fill" : "pause.fill") }.help("暂停／继续（⌘P）").disabled(session.terminal || session.busy)
                Button {
                    session.preferences.appearance = colorScheme == .dark ? "light" : "dark"
                    session.preferencesChanged()
                } label: { Image(systemName: colorScheme == .dark ? "sun.max" : "moon") }
                    .help(colorScheme == .dark ? "切换为亮色" : "切换为暗色")
                    .accessibilityLabel("切换明暗外观")
                Button { session.settingsRequested = true } label: { Image(systemName: "gearshape") }.help("设置（⌘,）").accessibilityLabel("设置")
            }
        }
        .alert("结束当前对局并开始新局？", isPresented: Binding(get: { session.pendingNew != nil }, set: { if !$0 { session.pendingNew = nil } })) {
            Button("开始新局", role: .destructive) { if let config = session.pendingNew { session.newGame(config) } }.keyboardShortcut(.defaultAction)
            Button("取消", role: .cancel) { session.pendingNew = nil }.keyboardShortcut(.cancelAction)
        } message: { Text("当前对局将记录为放弃。") }
        .alert("提示", isPresented: Binding(get: { session.error != nil }, set: { if !$0 { session.error = nil } })) { Button("好") { session.error = nil } } message: { Text(session.error ?? "") }
        .sheet(isPresented: $session.settingsRequested) {
            VStack(spacing: 0) {
                HStack {
                    Text("设置").font(.headline)
                    Spacer()
                    Button("完成") { session.settingsRequested = false }.keyboardShortcut(.cancelAction)
                }.padding(.horizontal, 20).padding(.vertical, 12)
                Divider()
                SettingsView(session: session)
            }.preferredColorScheme(session.scheme)
        }
        .sheet(isPresented: $custom) {
            VStack(alignment: .leading, spacing: 18) {
                Text("自定义棋盘").font(.title2.weight(.semibold))
                ConfigFields(config: $customConfig)
                HStack { Spacer(); Button("取消") { custom = false }.keyboardShortcut(.cancelAction); Button("开始") { custom = false; session.requestNew(customConfig) }.keyboardShortcut(.defaultAction).disabled(!customConfig.valid) }
            }.padding(28).frame(width: 380)
        }
        .onChange(of: phase) { _, value in session.setActive(value == .active) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willResignActiveNotification)) { _ in session.setActive(false) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in session.setActive(true) }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in session.accountTime(); session.save() }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.willSleepNotification)) { _ in session.setActive(false) }
        .onReceive(NSWorkspace.shared.notificationCenter.publisher(for: NSWorkspace.didWakeNotification)) { _ in session.setActive(NSApp.isActive) }
        .onDisappear { session.accountTime(); session.paused = true; session.preferencesChanged() }
    }
    func meter(icon: String, value: String, title: String) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Label(title, systemImage: icon).font(.caption).foregroundStyle(.secondary)
            Text(value).font(.system(size: 27, weight: .medium, design: .rounded)).monospacedDigit().frame(minWidth: 90, alignment: .leading)
        }.accessibilityElement(children: .combine)
    }
}
struct Face: View {
    var outcome: Outcome
    var body: some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size).insetBy(dx: 3, dy: 3)
            context.fill(Path(ellipseIn: rect), with: .color(Color(red: 1, green: 0.8, blue: 0.28)))
            context.stroke(Path(ellipseIn: rect), with: .color(.orange.opacity(0.4)), lineWidth: 1)
            for x in [15.0, 27.0] {
                if outcome == .lost {
                    var p = Path(); p.move(to: CGPoint(x: x-2, y: 15)); p.addLine(to: CGPoint(x: x+2, y: 19)); p.move(to: CGPoint(x: x+2, y: 15)); p.addLine(to: CGPoint(x: x-2, y: 19)); context.stroke(p, with: .color(.black.opacity(0.8)), lineWidth: 1.5)
                } else { context.fill(Path(ellipseIn: CGRect(x: x-1.5, y: 15, width: 3, height: 4)), with: .color(.black.opacity(0.8))) }
            }
            var smile = Path(); smile.move(to: CGPoint(x: 13, y: outcome == .lost ? 30 : 26)); smile.addQuadCurve(to: CGPoint(x: 29, y: outcome == .lost ? 30 : 26), control: CGPoint(x: 21, y: outcome == .lost ? 20 : 36)); context.stroke(smile, with: .color(.black.opacity(0.8)), style: StrokeStyle(lineWidth: 1.7, lineCap: .round))
            if outcome == .won { context.fill(Path(roundedRect: CGRect(x: 10, y: 14, width: 23, height: 7), cornerRadius: 2), with: .color(.black.opacity(0.8))) }
        }
    }
}
struct ConfigFields: View {
    @Binding var config: Configuration
    var body: some View {
        Stepper("列数：\(config.columns)", value: $config.columns, in: 9...30).onChange(of: config.columns) { _, _ in config.mines = min(config.mines, config.count - 1) }
        Stepper("行数：\(config.rows)", value: $config.rows, in: 9...24).onChange(of: config.rows) { _, _ in config.mines = min(config.mines, config.count - 1) }
        HStack { Text("地雷数"); TextField("地雷数", value: $config.mines, format: .number).labelsHidden().textFieldStyle(.roundedBorder).frame(width: 85) }
        Text("地雷数范围：1～\(config.count - 1)").font(.caption).foregroundStyle(config.valid ? Color.secondary : Color.red)
        Toggle("容易模式", isOn: $config.easy)
    }
}
@MainActor func showRules() {
    let alert = NSAlert(); alert.messageText = "扫雷操作说明"
    alert.informativeText = "左键揭格，右键或 Control + 点击插旗／取消。数字表示周围八格的雷数，空白自动展开。\n\n双击已揭数字：周围旗帜数符合数字时快速揭格，插错旗仍可能触雷。揭开所有非雷格即可获胜。首击安全。\n\n容易模式只依据数字和地雷总数推理，旗帜不参与约束。存在安全合法布局的格子保证无雷，必然有雷的格子仍会触雷。\n\n方向键移动，空格揭格，F 插旗，回车快速揭格。⌘N 新局，⌘P 暂停，⌃⌘F 原生全屏，⇧⌘S 历史成绩，⌘, 设置。\n\n暂停、切出应用及后台求解期间不计时。"
    alert.addButton(withTitle: "明白了"); alert.runModal()
}
