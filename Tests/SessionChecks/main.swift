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
        // Invalid storage preserves its bytes before replacement.
        try! Data("invalid".utf8).write(to: paused.directory.appendingPathComponent("state-v1.json"))
        let repaired = Session()
        precondition(repaired.error != nil && repaired.game.outcome == .ready)
        print("通过会话检查：偏好和历史恢复、进行中暂停恢复、结局去重、放弃记录、清空、旧求解失效、损坏存档保留。")
    }
}
