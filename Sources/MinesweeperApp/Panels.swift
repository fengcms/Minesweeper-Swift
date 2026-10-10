import SwiftUI
import MinesweeperCore

struct SettingsView: View {
    @ObservedObject var session: Session
    @State private var draft = Configuration()
    var body: some View {
        TabView {
            gameSettings.tabItem { Label("游戏", systemImage: "square.grid.3x3") }
            appearanceSettings
            soundSettings
            aboutSettings
        }.frame(width: 510, height: 510)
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
    private var appearanceSettings: some View {
            Form {
                Picker("外观", selection: $session.preferences.appearance) { Text("跟随系统").tag("system"); Text("浅色").tag("light"); Text("深色").tag("dark") }
                Picker("动画速度", selection: $session.preferences.animationSpeed) { Text("无").tag("none"); Text("慢").tag("slow"); Text("中等").tag("medium"); Text("快").tag("fast") }
                Toggle("胜利庆祝", isOn: $session.preferences.celebration)
                Text("“无”关闭所有应用动效。系统启用减少动态效果时也会减少动画。原生全屏动画由 macOS 管理。").font(.caption).foregroundStyle(.secondary)
            }.formStyle(.grouped).tabItem { Label("外观与动画", systemImage: "sparkles") }
    }
    private var soundSettings: some View {

            Form {
                Section("背景音乐") {
                    Toggle("播放背景音乐", isOn: $session.preferences.music)
                    Slider(value: $session.preferences.musicVolume, in: 0...1) { Text("音乐音量") }.disabled(!session.preferences.music)
                    Text("Carefree · Kevin MacLeod").font(.caption).foregroundStyle(.secondary)
                    Button("试听音乐") { session.audio.music?.volume = Float(session.preferences.musicVolume); if session.preferences.music { session.audio.music?.play() } }.disabled(!session.preferences.music)
                    Button("停止试听") { session.audio.music?.pause() }
                }
                Section("操作音效") {
                    Toggle("播放操作音效", isOn: $session.preferences.effects)
                    Slider(value: $session.preferences.effectsVolume, in: 0...1) { Text("音效音量") }.disabled(!session.preferences.effects)
                    HStack { Button("插旗") { session.audio.play("flag", preferences: session.preferences) }; Button("触雷") { session.audio.play("lose", preferences: session.preferences) }; Button("胜利") { session.audio.play("win", preferences: session.preferences) } }.disabled(!session.preferences.effects)
                }
                Text("音乐和音效独立控制，暂停、切出应用时不播放背景音乐。").font(.caption).foregroundStyle(.secondary)
            }.formStyle(.grouped).tabItem { Label("声音", systemImage: "speaker.wave.2") }
    }
    private var aboutSettings: some View {

            VStack(alignment: .leading, spacing: 14) {
                Text("扫雷 · Minesweeper").font(.title2.weight(.semibold))
                Text("原生 macOS 扫雷 · 1.0.0\n作者：Fungleo\n键鼠请游戏人间 风流谈笑傲江湖")
                Divider()
                Text("Carefree — Kevin MacLeod\nCC BY 4.0；原曲随应用打包，播放时低音量循环。")
                Link("音乐来源", destination: URL(string: "https://incompetech.com/music/royalty-free/index.html?isrc=USUAN1400037")!)
                Link("CC BY 4.0 许可证", destination: URL(string: "https://creativecommons.org/licenses/by/4.0/")!)
                Text("操作音效：Kenney · CC0\n部分音效已转换为 WAV，来源记录随应用保存。")
                Link("Kenney 素材", destination: URL(string: "https://kenney.nl/assets")!)
                Link("CC0 许可证", destination: URL(string: "https://creativecommons.org/publicdomain/zero/1.0/")!)
                Spacer()
                Button("恢复声音和外观默认值") {
                    let config = session.preferences.configuration
                    session.preferences = Preferences(); session.preferences.configuration = config
                    session.preferencesChanged()
                }
            }.padding(26).tabItem { Label("关于", systemImage: "info.circle") }
    }
    private var gameSettings: some View {
        Form {
            Section("默认游戏") {
                Picker("难度", selection: difficultyBinding) {
                    Text("初级").tag("初级")
                    Text("中级").tag("中级")
                    Text("高级").tag("高级")
                    Text("自定义").tag("自定义")
                }
                ConfigFields(config: $draft)
                Button("保存为下一局默认配置") { session.preferences.configuration = draft; session.preferencesChanged() }.disabled(!draft.valid)
                Text("配置在下一局生效，当前棋盘保持不变。容易模式保证存在安全可能的格子不会触雷，旗帜不参与计算。").font(.caption).foregroundStyle(.secondary)
            }
        }.formStyle(.grouped)
    }
    private var difficultyBinding: Binding<String> {
        Binding(get: { draft.difficulty }, set: { value in
            if let next = Configuration.presets.first(where: { $0.difficulty == value }) {
                let easy = draft.easy; draft = next; draft.easy = easy
            } else if value == "自定义" && draft.difficulty != "自定义" {
                draft = Configuration(columns: 12, rows: 12, mines: 24, easy: draft.easy)
            }
        })
    }

}

struct HistoryView: View {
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
            Text("筛选结果：\(records.count) 局 · 胜利 \(wins.count) 局 · 胜率 \(records.isEmpty ? 0 : Int(Double(wins.count) / Double(records.count) * 100))%（含放弃）").font(.callout).foregroundStyle(.secondary)
            if !groups.isEmpty {
                ScrollView(.horizontal) {
                    HStack(spacing: 12) {
                        ForEach(groups, id: \.0.key) { config, seconds in
                            VStack(alignment: .leading, spacing: 5) {
                                Text("\(config.difficulty) · \(config.easy ? "容易" : "经典")").font(.caption.weight(.medium))
                                Text(timeString(seconds)).font(.title3.weight(.semibold)).monospacedDigit()
                                Text("\(config.columns)×\(config.rows) · \(config.mines) 雷").font(.caption2).foregroundStyle(.secondary)
                            }.padding(12).background(.quaternary, in: RoundedRectangle(cornerRadius: 10))
                        }
                    }
                }.frame(height: 96)
            }
            Table(records) {
                TableColumn("开始时间") { record in Text(record.date.formatted(date: .numeric, time: .shortened)).font(.caption) }.width(min: 120)
                TableColumn("棋盘") { record in Text("\(record.configuration.difficulty) · \(record.configuration.columns)×\(record.configuration.rows) · \(record.configuration.mines) 雷") }.width(min: 150)
                TableColumn("规则") { record in Text(record.configuration.easy ? "容易" : "经典") }.width(55)
                TableColumn("结果") { record in Text(record.result).foregroundStyle(record.result == "胜利" ? Color.green : Color.secondary) }.width(55)
                TableColumn("用时") { record in Text(timeString(record.seconds)).monospacedDigit() }.width(75)
            }.overlay { if records.isEmpty { ContentUnavailableView("暂无记录", systemImage: "clock", description: Text("完成对局后，成绩将保存在这里。")) } }
        }.padding(22).frame(minWidth: 700, minHeight: 480)
        .alert("清空全部历史成绩？", isPresented: $clear) { Button("清空", role: .destructive) { session.clearHistory() }; Button("取消", role: .cancel) {} } message: { Text("此操作无法撤销，不会删除当前棋盘和偏好。") }
    }
}
