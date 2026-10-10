import SwiftUI
import Foundation
import MinesweeperCore
extension Bundle { static var module: Bundle { .main } }
@main struct SessionChecks {
    @MainActor static func main() async {
        let session = Session()
        session.preferences.music = false; session.preferences.effects = false
        session.newGame(Configuration(columns: 9, rows: 9, mines: 80, easy: true))
        session.reveal(0)
        while session.busy { try? await Task.sleep(for: .milliseconds(10)) }
        precondition(session.game.outcome == .won && session.history.count == 1)
        session.reveal(1); session.record("胜利")
        precondition(session.history.count == 1)
        session.save()
        let restored = Session()
        precondition(restored.game.id == session.game.id && restored.game.outcome == .won && restored.history.count == 1 && !restored.preferences.music)
        restored.newGame(Configuration())
        restored.reveal(0)
        while restored.busy { try? await Task.sleep(for: .milliseconds(10)) }
        restored.elapsed = 12.5; restored.openSettings(); restored.closeSettings(); restored.save()
        let paused = Session()
        precondition(paused.paused && paused.elapsed == restored.elapsed && paused.game.outcome == .playing)
        paused.newGame(Configuration())
        precondition(paused.history.count == 2 && paused.history.first?.result == "放弃")
        paused.clearHistory(); precondition(paused.history.isEmpty && paused.game.outcome == .ready)
        // Back-to-back reset invalidates in-flight work.
        paused.reveal(0); paused.newGame(Configuration.presets[2])
        try? await Task.sleep(for: .milliseconds(100))
        precondition(paused.game.configuration.columns == 30 && paused.game.outcome == .ready && !paused.busy)
        // Invalid chords do not start background work or visible feedback.
        paused.reveal(0, chord: true)
        precondition(!paused.busy && !paused.showWorkHint)
        let slow = Session(workDelay: .milliseconds(400))
        slow.newGame(Configuration(columns: 9, rows: 9, mines: 80, easy: true))
        slow.reveal(0)
        precondition(slow.busy && !slow.showWorkHint)
        try? await Task.sleep(for: .milliseconds(340))
        precondition(slow.busy && slow.showWorkHint)
        while slow.busy { try? await Task.sleep(for: .milliseconds(10)) }
        precondition(!slow.showWorkHint && slow.game.outcome == .won)
        slow.newGame(Configuration()); slow.reveal(0); slow.newGame(Configuration.presets[2])
        try? await Task.sleep(for: .milliseconds(450))
        precondition(!slow.busy && !slow.showWorkHint && slow.game.outcome == .ready)
        // Legacy state and malformed color entries preserve all gameplay data.
        slow.save()
        let stateURL = slow.directory.appendingPathComponent("state-v1.json")
        var json = try! JSONSerialization.jsonObject(with: Data(contentsOf: stateURL)) as! [String: Any]
        var prefs = json["preferences"] as! [String: Any]
        prefs.removeValue(forKey: "colorThemes"); json["preferences"] = prefs
        try! JSONSerialization.data(withJSONObject: json).write(to: stateURL)
        let legacy = Session()
        precondition(legacy.game.id == slow.game.id && legacy.history.count == slow.history.count && legacy.error == nil)
        prefs["colorThemes"] = ["light": ["covered": ["red": 0.2, "green": 0.4, "blue": 0.6], "revealed": ["red": 2, "green": 0, "blue": 0], "flag": "invalid"], "dark": "invalid"]
        json["preferences"] = prefs
        try! JSONSerialization.data(withJSONObject: json).write(to: stateURL)
        let partial = Session()
        precondition(partial.error == nil && partial.game.id == slow.game.id && partial.history.count == slow.history.count)
        precondition(partial.preferences.colorThemes.light.overrides == ["covered": RGB(0.2,0.4,0.6)])
        precondition(partial.preferences.colorThemes.dark.overrides.isEmpty)
        let rgb = RGB(hex: "#123ABC")!
        precondition(rgb.hex == "#123ABC" && (try! JSONDecoder().decode(RGB.self, from: JSONEncoder().encode(rgb))) == rgb)
        precondition(RGB(hex: "#GG0011") == nil && RGB(hex: "#123") == nil)
        for mode in ThemeMode.allCases { for id in GameColor.allCases { precondition(id.defaultValue(mode).valid) } }
        let gameID = partial.game.id, historyCount = partial.history.count, oldPreferences = partial.preferences
        partial.setColor(rgb, id: .covered, mode: .light)
        partial.setColor(RGB(0.3,0.2,0.1), id: .flag, mode: .dark)
        try? await Task.sleep(for: .milliseconds(350))
        let colored = Session()
        precondition(colored.preferences.colorThemes == partial.preferences.colorThemes)
        partial.setColor(nil, id: .covered, mode: .light)
        precondition(partial.preferences.colorThemes.light.overrides.isEmpty && !partial.preferences.colorThemes.dark.overrides.isEmpty)
        partial.setColor(rgb, id: .flag, mode: .light); partial.resetColors(.light)
        precondition(partial.preferences.colorThemes.light.overrides.isEmpty && !partial.preferences.colorThemes.dark.overrides.isEmpty)
        for mode in ThemeMode.allCases {
            for (index, id) in GameColor.allCases.enumerated() {
                let sample = RGB(Double(index) / 50, 0.25, 0.75)
                partial.setColor(sample, id: id, mode: mode)
                precondition(partial.preferences.colorThemes[mode].value(id, mode: mode) == sample)
            }
        }
        precondition(GameColor.allCases.count == 42 && GameColor.allCases.allSatisfy { !$0.title.isEmpty })
        let intact = partial.preferences.colorThemes
        partial.setColor(RGB(-1, 0, 0), id: .flag, mode: .light)
        precondition(partial.preferences.colorThemes == intact)
        partial.resetColors()
        precondition(partial.preferences.colorThemes == ColorThemes() && partial.game.id == gameID && partial.history.count == historyCount)
        precondition(partial.preferences.configuration == oldPreferences.configuration && partial.preferences.music == oldPreferences.music && partial.preferences.animationSpeed == oldPreferences.animationSpeed && partial.preferences.effects == oldPreferences.effects && partial.preferences.musicVolume == oldPreferences.musicVolume && partial.preferences.effectsVolume == oldPreferences.effectsVolume && partial.preferences.appearance == oldPreferences.appearance && partial.preferences.celebration == oldPreferences.celebration)
        // Invalid storage preserves its bytes before replacement.
        try! Data("invalid".utf8).write(to: paused.directory.appendingPathComponent("state-v1.json"))
        let repaired = Session()
        precondition(repaired.error != nil && repaired.game.outcome == .ready)
        print("通过会话检查：偏好和历史恢复、进行中暂停恢复、结局去重、放弃记录、清空、旧求解失效、损坏存档保留、旧配色迁移、单项损坏回退、颜色往返与持久化、亮暗隔离及重置范围。")
    }
}
