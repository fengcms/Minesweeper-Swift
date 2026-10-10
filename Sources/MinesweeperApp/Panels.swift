import SwiftUI
import AppKit
import MinesweeperCore

struct SettingsView: View {
    @ObservedObject var session: Session
    @Environment(\.colorScheme) private var scheme
    var palette: GamePalette { session.palette(for: scheme) }
    @State private var draft = Configuration()
    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("设置").font(.title3.weight(.semibold))
                Spacer()
                Button("完成") { session.settingsRequested = false }.keyboardShortcut(.cancelAction)
            }.padding(.horizontal, 24).padding(.top, 18).padding(.bottom, 12)
            HStack(spacing: 4) {
                ForEach(SettingsPage.allCases) { page in
                    Button { session.settingsPage = page } label: {
                        Text(page.title).font(.system(size: 13, weight: session.settingsPage == page ? .semibold : .regular))
                            .frame(maxWidth: .infinity).padding(.vertical, 8)
                            .background(session.settingsPage == page ? palette.color(.accent).opacity(0.13) : .clear, in: RoundedRectangle(cornerRadius: 8))
                    }.buttonStyle(.plain).accessibilityAddTraits(session.settingsPage == page ? .isSelected : [])
                }
            }.padding(.horizontal, 24).padding(.bottom, 8)
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    switch session.settingsPage {
                    case .game: gameSettings
                    case .appearance: appearanceSettings
                    case .colors: ColorSettings(session: session)
                    case .sound: soundSettings
                    case .about: AboutContent(palette: palette)
                    }
                }.frame(maxWidth: .infinity, alignment: .leading).padding(24)
            }
        }.foregroundStyle(palette.color(.primaryText)).tint(palette.color(.accent))
        .frame(width: 560, height: 550).background(.background)
        .onAppear { draft = session.preferences.configuration; session.openSettings() }
        .onDisappear { session.audio.music?.pause(); session.closeSettings() }
        .onChange(of: session.preferences.appearance) { _, _ in session.preferencesChanged() }
        .onChange(of: session.preferences.animationSpeed) { _, _ in session.preferencesChanged() }
        .onChange(of: session.preferences.celebration) { _, _ in session.preferencesChanged() }
        .onChange(of: session.preferences.music) { _, _ in session.preferencesChanged() }
        .onChange(of: session.preferences.effects) { _, _ in session.preferencesChanged() }
        .onChange(of: session.preferences.musicVolume) { _, _ in session.preferencesChanged() }
        .onChange(of: session.preferences.effectsVolume) { _, _ in session.preferencesChanged() }
    }
    private var gameSettings: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("默认游戏").font(.headline)
            settingRow("难度") {
                Picker("难度", selection: difficultyBinding) {
                    Text("初级").tag("初级"); Text("中级").tag("中级"); Text("高级").tag("高级"); Text("自定义").tag("自定义")
                }.labelsHidden()
            }
            ConfigFields(config: $draft)
            Button("保存为下一局默认配置") { session.preferences.configuration = draft; session.preferencesChanged() }.disabled(!draft.valid)
            Text("配置在下一局生效，当前棋盘保持不变。容易模式保证存在安全可能的格子不会触雷，旗帜不参与计算。").font(.caption).foregroundStyle(palette.color(.secondaryText))
        }
    }
    private var appearanceSettings: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text("外观").font(.headline)
            settingRow("显示模式") {
                Picker("显示模式", selection: $session.preferences.appearance) { Text("跟随系统").tag("system"); Text("亮色").tag("light"); Text("暗色").tag("dark") }.labelsHidden()
            }
            Text("标题栏太阳／月亮按钮可快速切换明暗。颜色页面用于调整两套配色。").font(.caption).foregroundStyle(palette.color(.secondaryText))
            Text("动画").font(.headline).padding(.top, 8)
            settingRow("动画速度") {
                Picker("动画速度", selection: $session.preferences.animationSpeed) { Text("无").tag("none"); Text("慢").tag("slow"); Text("中等").tag("medium"); Text("快").tag("fast") }.labelsHidden()
            }
            Toggle("胜利庆祝", isOn: $session.preferences.celebration)
            Text("“无”关闭所有应用动效。系统启用减少动态效果时也会减少动画。原生全屏动画由 macOS 管理。").font(.caption).foregroundStyle(palette.color(.secondaryText))
            Button("恢复外观与动画默认值") {
                session.preferences.appearance = "system"; session.preferences.animationSpeed = "medium"; session.preferences.celebration = true
                session.preferencesChanged()
            }
        }
    }
    private var soundSettings: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("背景音乐").font(.headline)
            Toggle("播放背景音乐", isOn: $session.preferences.music)
            settingRow("音乐音量") { Slider(value: $session.preferences.musicVolume, in: 0...1).accessibilityLabel("音乐音量").disabled(!session.preferences.music); Text("\(Int(session.preferences.musicVolume * 100))%").monospacedDigit().frame(width: 40) }
            Text("Carefree · Kevin MacLeod").font(.caption).foregroundStyle(palette.color(.secondaryText))
            HStack {
                Button("试听音乐") { session.audio.music?.volume = Float(session.preferences.musicVolume); if session.preferences.music { session.audio.music?.play() } }.disabled(!session.preferences.music)
                Button("停止试听") { session.audio.music?.pause() }
            }
            Text("操作音效").font(.headline).padding(.top, 12)
            Toggle("播放操作音效", isOn: $session.preferences.effects)
            settingRow("音效音量") { Slider(value: $session.preferences.effectsVolume, in: 0...1).accessibilityLabel("音效音量").disabled(!session.preferences.effects); Text("\(Int(session.preferences.effectsVolume * 100))%").monospacedDigit().frame(width: 40) }
            HStack { Button("插旗") { session.audio.play("flag", preferences: session.preferences) }; Button("触雷") { session.audio.play("lose", preferences: session.preferences) }; Button("胜利") { session.audio.play("win", preferences: session.preferences) } }.disabled(!session.preferences.effects)
            Text("音乐和音效独立控制，暂停、切出应用时不播放背景音乐。").font(.caption).foregroundStyle(palette.color(.secondaryText))
            Button("恢复声音默认值") { session.preferences.music = true; session.preferences.effects = true; session.preferences.musicVolume = 0.15; session.preferences.effectsVolume = 0.45; session.preferencesChanged() }
        }
    }
    private func settingRow<Content: View>(_ title: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(spacing: 14) { Text(title).frame(width: 82, alignment: .leading); content() }
    }
    private var difficultyBinding: Binding<String> {
        Binding(get: { draft.difficulty }, set: { value in
            if let next = Configuration.presets.first(where: { $0.difficulty == value }) { let easy = draft.easy; draft = next; draft.easy = easy }
            else if value == "自定义" && draft.difficulty != "自定义" { draft = Configuration(columns: 12, rows: 12, mines: 24, easy: draft.easy) }
        })
    }
}

struct AboutContent: View {
    var palette: GamePalette
    private var version: String { Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "开发版" }
    var body: some View {
        VStack(spacing: 16) {
            if let icon = NSApplication.shared.applicationIconImage {
                Image(nsImage: icon).resizable().scaledToFit().frame(width: 68, height: 68).accessibilityLabel("扫雷图标")
            }
            VStack(spacing: 4) { Text("扫雷 · Minesweeper").font(.title2.weight(.semibold)); Text("版本 \(version)").font(.caption).foregroundStyle(palette.color(.secondaryText)) }
            VStack(spacing: 10) {
                Text("在方格之间，寻找数字留下的线索。").font(.headline)
                Text("一款为 Mac 打造的经典扫雷：从初级到高级，也可以自定义棋盘，在观察与推理中完成每一局挑战。")
                Text("容易模式让不确定的选择安心落下——只要格子仍有安全的可能，点击就不会触雷；已经揭开的数字始终真实。搭配柔和配色、轻音乐与细腻动效，让思考多一份从容。")
            }.font(.callout).foregroundStyle(palette.color(.secondaryText)).multilineTextAlignment(.center)
            VStack(spacing: 8) {
                Text("作者 · Fungleo").font(.headline)
                Text("键鼠轻游戏人间 风流谈笑傲江湖").font(.system(size: 14, design: .serif))
                Link("GitHub · fengcms/Minesweeper-Swift", destination: URL(string: "https://github.com/fengcms/Minesweeper-Swift")!).foregroundStyle(palette.color(.accent))
                Link("个人博客 · fungleo.com", destination: URL(string: "http://fungleo.com")!).foregroundStyle(palette.color(.accent))
            }.padding(.top, 8)
            DisclosureGroup("音乐与素材致谢") {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Carefree — Kevin MacLeod · CC BY 4.0\n原曲随应用打包，播放时低音量循环。")
                    Link("音乐来源", destination: URL(string: "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1400037")!).foregroundStyle(palette.color(.accent))
                    Link("CC BY 4.0 许可证", destination: URL(string: "https://creativecommons.org/licenses/by/4.0/")!).foregroundStyle(palette.color(.accent))
                    Text("操作音效：Kenney · CC0\n部分音效已转换为 WAV，来源记录随应用保存。")
                    Link("Kenney 素材", destination: URL(string: "https://kenney.nl/assets")!).foregroundStyle(palette.color(.accent))
                    Link("CC0 许可证", destination: URL(string: "https://creativecommons.org/publicdomain/zero/1.0/")!).foregroundStyle(palette.color(.accent))
                }.font(.caption).padding(.top, 8).frame(maxWidth: .infinity, alignment: .leading)
            }.padding(.top, 8)
        }.frame(maxWidth: .infinity)
    }
}
struct HistoryView: View {
    @Environment(\.colorScheme) private var scheme
    var palette: GamePalette { session.palette(for: scheme) }
    @ObservedObject var session: Session
    @State private var rule = "all"
    @State private var difficulty = "全部"
    @State private var result = "全部"
    @State private var clear = false
    var records: [Record] { session.history.filter { (rule == "all" || $0.configuration.easy == (rule == "easy")) && (difficulty == "全部" || $0.configuration.difficulty == difficulty) && (result == "全部" || $0.result == result) } }
    var wins: [Record] { records.filter { $0.result == "胜利" } }
    var groups: [(Configuration, Double)] {
        Dictionary(grouping: wins, by: { $0.configuration }).map { ($0.key, $0.value.map(\.seconds).min()!) }.sorted { $0.0.key < $1.0.key }
    }
    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                Text("历史成绩").font(.title2.weight(.semibold))
                Spacer()
                Button("清空记录", role: .destructive) { clear = true }.disabled(session.history.isEmpty)
            }
            HStack {
                Picker("规则", selection: $rule) { Text("全部").tag("all"); Text("经典").tag("classic"); Text("容易").tag("easy") }.frame(width: 170)
                Picker("难度", selection: $difficulty) { ForEach(["全部", "初级", "中级", "高级", "自定义"], id: \.self) { Text($0) } }.frame(width: 170)
                Picker("结果", selection: $result) { ForEach(["全部", "胜利", "失败", "放弃"], id: \.self) { Text($0) } }.frame(width: 170)
            }
            Text("筛选结果：\(records.count) 局 · 胜利 \(wins.count) 局 · 胜率 \(records.isEmpty ? 0 : Int(Double(wins.count) / Double(records.count) * 100))%（含放弃）").font(.callout).foregroundStyle(palette.color(.secondaryText))
            if !groups.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 12) {
                        ForEach(groups, id: \.0.key) { config, seconds in
                            VStack(alignment: .leading, spacing: 5) {
                                Text("\(config.difficulty) · \(config.easy ? "容易" : "经典")").font(.caption.weight(.medium))
                                Text(timeString(seconds)).font(.title3.weight(.semibold)).monospacedDigit()
                                Text("\(config.columns)×\(config.rows) · \(config.mines) 雷").font(.caption2).foregroundStyle(palette.color(.secondaryText))
                            }.padding(12).background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }.frame(height: 96)
            }
            Table(records) {
                TableColumn("开始时间") { record in Text(record.date.formatted(date: .numeric, time: .shortened)).font(.caption) }.width(min: 120)
                TableColumn("棋盘") { record in Text("\(record.configuration.difficulty) · \(record.configuration.columns)×\(record.configuration.rows) · \(record.configuration.mines) 雷") }.width(min: 150)
                TableColumn("规则") { record in Text(record.configuration.easy ? "容易" : "经典") }.width(55)
                TableColumn("结果") { record in Text(record.result).foregroundStyle(palette.color(record.result == "胜利" ? .easyBadge : .secondaryText)) }.width(55)
                TableColumn("用时") { record in Text(timeString(record.seconds)).monospacedDigit() }.width(75)
            }.overlay { if records.isEmpty { ContentUnavailableView("暂无记录", systemImage: "clock", description: Text("完成对局后，成绩将保存在这里。")) } }
        }.foregroundStyle(palette.color(.primaryText)).tint(palette.color(.accent))
        .padding(22).frame(minWidth: 700, minHeight: 480)
        .alert("清空全部历史成绩？", isPresented: $clear) { Button("清空", role: .destructive) { session.clearHistory() }; Button("取消", role: .cancel) {} } message: { Text("此操作无法撤销，不会删除当前棋盘和偏好。") }
    }
}
