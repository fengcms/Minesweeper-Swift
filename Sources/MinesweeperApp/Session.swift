import SwiftUI
import AppKit
import AVFoundation
import MinesweeperCore

struct Preferences: Codable {
    var configuration = Configuration()
    var appearance = "system"
    var animationSpeed = "medium"
    var celebration = true
    var music = true
    var effects = true
    var musicVolume = 0.15
    var effectsVolume = 0.45
    var colorThemes = ColorThemes()
    init() {}
    enum CodingKeys: String, CodingKey { case configuration, appearance, animationSpeed, celebration, music, effects, musicVolume, effectsVolume, colorThemes }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        configuration = try c.decodeIfPresent(Configuration.self, forKey: .configuration) ?? Configuration()
        appearance = try c.decodeIfPresent(String.self, forKey: .appearance) ?? "system"
        animationSpeed = try c.decodeIfPresent(String.self, forKey: .animationSpeed) ?? "medium"
        celebration = try c.decodeIfPresent(Bool.self, forKey: .celebration) ?? true
        music = try c.decodeIfPresent(Bool.self, forKey: .music) ?? true
        effects = try c.decodeIfPresent(Bool.self, forKey: .effects) ?? true
        musicVolume = try c.decodeIfPresent(Double.self, forKey: .musicVolume) ?? 0.15
        effectsVolume = try c.decodeIfPresent(Double.self, forKey: .effectsVolume) ?? 0.45
        colorThemes = (try? c.decode(ColorThemes.self, forKey: .colorThemes)) ?? ColorThemes()
    }
    var duration: Double { switch animationSpeed { case "none": 0; case "slow": 0.24; case "fast": 0.08; default: 0.15 } }
    var celebrationDuration: Double { switch animationSpeed { case "none": 0; case "slow": 2.4; case "fast": 0.8; default: 1.6 } }
}
struct Record: Codable, Identifiable {
    var id: UUID
    var configuration: Configuration
    var date: Date
    var result: String
    var seconds: Double
}
struct SavedState: Codable {
    var version = 1
    var preferences: Preferences
    var game: Game
    var elapsed: Double
    var history: [Record]
}

@MainActor final class AudioController {
    var music: AVAudioPlayer?
    var effect: AVAudioPlayer?
    init() {
        if let url = Bundle.module.url(forResource: "background", withExtension: "mp3", subdirectory: "Audio") {
            music = try? AVAudioPlayer(contentsOf: url); music?.numberOfLoops = -1; music?.prepareToPlay()
        }
    }
    func update(_ preferences: Preferences, playing: Bool) {
        music?.volume = Float(preferences.musicVolume)
        if preferences.music && playing { music?.play() } else { music?.pause() }
        if !preferences.effects { effect?.stop(); effect = nil }
        effect?.volume = Float(preferences.effectsVolume)
    }
    func play(_ name: String, preferences: Preferences) {
        guard preferences.effects else { return }
        effect?.stop()
        guard let url = Bundle.module.url(forResource: name, withExtension: "wav", subdirectory: "Audio") else { return }
        effect = try? AVAudioPlayer(contentsOf: url); effect?.volume = Float(preferences.effectsVolume); effect?.play()
    }
    func reset() { effect?.stop(); music?.currentTime = 0 }
}

@MainActor final class Session: ObservableObject {
    @Published var game: Game
    @Published var preferences: Preferences
    @Published var history: [Record]
    @Published var elapsed: Double
    @Published var paused = false
    @Published var active = true
    @Published var busy = false
    @Published private(set) var showWorkHint = false
    @Published var settingsVisible = false
    @Published var settingsRequested = false
    @Published var settingsPage: SettingsPage = .game
    @Published var pendingNew: Configuration?
    @Published var error: String?
    @Published var lastMove: [Int] = []
    @Published var animationDate = Date.distantPast
    @Published var animationRunning = false
    @Published var flagAnimation: Int?
    @Published var focused = 0
    @Published var showKeyboardFocus = false
    let audio = AudioController()
    let directory: URL
    private var generation = UUID()
    private var lastTick = ProcessInfo.processInfo.systemUptime
    private var lastSave = ProcessInfo.processInfo.systemUptime
    private var ticker: Timer?
    private var work: Task<(Game, Move), Never>?
    private var hintTask: Task<Void, Never>?
    private let workDelay: Duration
    private var colorSaveTask: Task<Void, Never>?
    private var animationTask: Task<Void, Never>?
    var terminal: Bool { game.outcome == .won || game.outcome == .lost }
    var blocked: Bool { paused || !active || busy || settingsVisible }
    var animationDuration: Double { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0 : preferences.duration }
    var scheme: ColorScheme? { preferences.appearance == "dark" ? .dark : preferences.appearance == "light" ? .light : nil }
    var status: String {
        if showWorkHint { return "正在推理安全布局…" }
        if paused || !active { return "已暂停" }
        switch game.outcome { case .ready: return "点击任意方格开始"; case .playing: return game.configuration.easy ? "存在安全可能，点击就安全" : "仔细观察，谨慎揭格"; case .won: return "胜利！"; case .lost: return "触雷了，再来一局" }
    }
    init(workDelay: Duration = .zero) {
        self.workDelay = workDelay
        let verification = CommandLine.arguments.contains("--verification")
        let arguments = CommandLine.arguments
        if verification, let index = arguments.firstIndex(of: "--verification-directory"), index + 1 < arguments.count {
            directory = URL(fileURLWithPath: arguments[index + 1], isDirectory: true)
        } else {
            directory = verification ? FileManager.default.temporaryDirectory.appendingPathComponent("Minesweeper-Verification") : FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0].appendingPathComponent("local.fungleo.Minesweeper")
        }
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
        preferences.musicVolume = min(1, max(0, preferences.musicVolume.isFinite ? preferences.musicVolume : 0.15))
        preferences.effectsVolume = min(1, max(0, preferences.effectsVolume.isFinite ? preferences.effectsVolume : 0.45))
        if !["none", "slow", "medium", "fast"].contains(preferences.animationSpeed) { preferences.animationSpeed = "medium" }
        ticker = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
        syncAudio()
    }
    func tick() {
        accountTime()
        if ProcessInfo.processInfo.systemUptime - lastSave > 5 { save() }
    }
    func accountTime() {
        let now = ProcessInfo.processInfo.systemUptime
        let delta = now - lastTick
        if game.outcome == .playing && !paused && active && !busy && delta >= 0 && delta < 2 { elapsed += delta }
        lastTick = now
    }
    func syncAudio() { audio.update(preferences, playing: active && !paused && !terminal && !settingsVisible) }
    func palette(for scheme: ColorScheme) -> GamePalette {
        let mode: ThemeMode = scheme == .dark ? .dark : .light
        return GamePalette(palette: preferences.colorThemes[mode], mode: mode)
    }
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
    func preferencesChanged() { syncAudio(); save() }
    func setActive(_ value: Bool) { accountTime(); active = value; syncAudio(); save() }
    func togglePause() {
        guard !terminal, !busy, !settingsVisible else { return }
        accountTime(); paused.toggle(); audio.play(paused ? "pause" : "resume", preferences: preferences); syncAudio(); save()
    }
    func openSettings() { accountTime(); settingsVisible = true; if !terminal { paused = true }; syncAudio(); save() }
    func closeSettings() { settingsVisible = false; syncAudio(); save() }
    func requestNew(_ config: Configuration? = nil) {
        let config = config ?? preferences.configuration
        guard config.valid else { error = "棋盘参数无效。"; return }
        if game.outcome == .playing { pendingNew = config } else { newGame(config) }
    }
    func newGame(_ config: Configuration) {
        guard config.valid else { return }
        accountTime()
        if game.outcome == .playing { record("放弃") }
        generation = UUID(); work?.cancel(); work = nil; hintTask?.cancel(); showWorkHint = false; animationTask?.cancel(); animationRunning = false; busy = false; paused = settingsVisible
        withAnimation(.easeInOut(duration: animationDuration)) { game = Game(configuration: config) }
        preferences.configuration = config
        elapsed = 0; focused = 0; lastMove = []; flagAnimation = nil; animationDate = .distantPast
        pendingNew = nil; audio.reset(); audio.play("new", preferences: preferences); syncAudio(); save()
    }
    func flag(_ index: Int) {
        guard !blocked else { return }
        accountTime()
        let wasFlag = game.flags.contains(index)
        if game.toggleFlag(index) {
            focused = index; feedback(revealed: [], flag: index)
            audio.play(wasFlag ? "unflag" : "flag", preferences: preferences); save()
        }
    }
    func reveal(_ index: Int, chord: Bool = false) {
        guard !blocked, !terminal, (0..<game.configuration.count).contains(index) else { return }
        if chord && !game.canChord(index) { return }
        if !chord && (game.flags.contains(index) || game.revealed.contains(index)) { return }
        accountTime(); focused = index
        // All rule work runs away from the UI. Discard a result if a new game started.
        busy = true
        let current = game, token = generation, delay = workDelay
        hintTask?.cancel(); showWorkHint = false
        hintTask = Task {
            try? await Task.sleep(for: .milliseconds(300))
            guard !Task.isCancelled, generation == token, busy else { return }
            showWorkHint = true
        }
        let task = Task.detached(priority: .userInitiated) {
                if delay > .zero { try? await Task.sleep(for: delay) }
                var updated = current
                let move = chord ? updated.chord(index) : updated.reveal(index)
                return (updated, move)
        }
        work = task
        Task {
            let result = await task.value
            guard generation == token else { return }
            work = nil; hintTask?.cancel(); showWorkHint = false
            game = result.0; busy = false; lastTick = ProcessInfo.processInfo.systemUptime
            if terminal { paused = false }
            let move = result.1
            if move.changed {
                feedback(revealed: move.revealed)
                if game.outcome == .won { record("胜利"); audio.play("win", preferences: preferences) }
                else if game.outcome == .lost { record("失败"); audio.play("lose", preferences: preferences) }
                else { audio.play(chord || move.revealed.count > 1 ? "expand" : "click", preferences: preferences) }
            }
            syncAudio(); save()
        }
    }
    func record(_ result: String) {
        guard let start = game.startedAt, !history.contains(where: { $0.id == game.id }) else { return }
        history.insert(Record(id: game.id, configuration: game.configuration, date: start, result: result, seconds: elapsed), at: 0)
    }
    func feedback(revealed: [Int], flag: Int? = nil) {
        animationTask?.cancel()
        lastMove = revealed; flagAnimation = flag; animationDate = Date()
        animationRunning = animationDuration > 0
        let duration = game.outcome == .won && animationDuration > 0 ? preferences.celebrationDuration : animationDuration * 2.5
        animationTask = Task {
            try? await Task.sleep(for: .seconds(duration + 0.05))
            guard !Task.isCancelled else { return }
            animationRunning = false
        }
    }
    var personalBest: Double? { history.filter { $0.configuration.key == game.configuration.key && $0.result == "胜利" }.map(\.seconds).min() }
    var isRecord: Bool { game.outcome == .won && history.contains(where: { $0.id == game.id }) && history.filter { $0.configuration.key == game.configuration.key && $0.result == "胜利" && $0.id != game.id }.allSatisfy { elapsed < $0.seconds } }
    func clearHistory() {
        history.removeAll()
        save()
    }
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
    func key(_ keyCode: UInt16, characters: String?) {
        guard !blocked else { return }
        let c = game.configuration.columns, count = game.configuration.count
        showKeyboardFocus = true
        switch keyCode {
        case 123: focused = max(0, focused - 1)
        case 124: focused = min(count - 1, focused + 1)
        case 125: focused = min(count - 1, focused + c)
        case 126: focused = max(0, focused - c)
        case 49: reveal(focused)
        case 36: reveal(focused, chord: game.revealed.contains(focused))
        default: if characters?.lowercased() == "f" { flag(focused) }
        }
    }
}

func timeString(_ seconds: Double) -> String {
    let value = Int(max(0, seconds))
    return value >= 3600 ? String(format: "%d:%02d:%02d", value / 3600, value / 60 % 60, value % 60) : String(format: "%02d:%02d", value / 60, value % 60)
}
