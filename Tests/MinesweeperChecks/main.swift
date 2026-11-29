import Foundation
import MinesweeperCore

var checks = 0
@MainActor func expect(_ value: Bool, _ message: String) {
    checks += 1
    if !value { fatalError("检查失败：\(message)") }
}
// Compare the exact solver to exhaustive enumeration on thousands of small systems.
for mask in 0..<256 where mask.nonzeroBitCount == 3 {
    let layout = Set((0..<8).filter { mask & (1 << $0) != 0 })
    for clueMask in [3, 15, 85, 170, 255] {
        let groups = [[0,1,2], [2,3,4], [4,5,6], [0,6,7]]
        let equations = groups.enumerated().filter { clueMask & (1 << $0.offset) != 0 }.map { Equation(cells: $0.element, target: Set($0.element).intersection(layout).count) }
        for clicked in 0..<8 {
            let valid = (0..<256).filter { candidate in
                candidate.nonzeroBitCount == 3 && candidate & (1 << clicked) == 0 && equations.allSatisfy { eq in eq.cells.filter { candidate & (1 << $0) != 0 }.count == eq.target }
            }
            let solved = MineSolver.solve(count: 8, total: 3, equations: equations, safe: [clicked])
            expect((solved != nil) == !valid.isEmpty, "穷举可满足性")
            let preferred = MineSolver.solve(count: 8, total: 3, equations: equations, safe: [clicked], preferred: layout, seed: UInt64(mask * 8 + clicked))
            expect((preferred != nil) == !valid.isEmpty, "随机与原布局偏好不改变可满足性")
            if let preferred { expect(preferred.count == 3 && !preferred.contains(clicked) && equations.allSatisfy { Set($0.cells).intersection(preferred).count == $0.target }, "偏好求解仍符合所有约束") }
            if let solved { expect(solved.count == 3 && !solved.contains(clicked) && equations.allSatisfy { Set($0.cells).intersection(solved).count == $0.target }, "布局符合约束") }
        }
    }
}
// Regression: unconstrained mines must not fill the first rows by index.
var regions = [0, 0, 0, 0]
for seed in 0..<64 {
    let layout = MineSolver.solve(count: 480, total: 99, equations: [], safe: [479], seed: UInt64(seed))!
    expect(layout.count == 99 && !layout.contains(479), "随机补雷满足总数和安全约束")
    for mine in layout { regions[mine / 120] += 1 }
}
expect(regions.allSatisfy { (1100...2100).contains($0) }, "补雷无固定顶部偏向")
print("64 个固定种子，四个横向区域累计雷数：\(regions)")
let original = Set(0..<99)
let relocated = MineSolver.solve(count: 480, total: 99, equations: [], safe: [0], preferred: original, seed: 42)!
expect(relocated.intersection(original).count == 98, "无约束时仅移动必要的一颗雷")
// Preference is a search order, never an extra rule: impossible preferences cannot reject a safe layout.
let forcedChange = MineSolver.solve(count: 4, total: 2, equations: [Equation(cells: [0, 1], target: 1), Equation(cells: [1, 2], target: 1)], safe: [0], preferred: [0, 2], seed: 7)
expect(forcedChange == Set([1, 3]), "布局偏好不能覆盖数字约束")
for config in Configuration.presets {
    for easy in [false, true] {
        var chosen = config; chosen.easy = easy
        for _ in 0..<10 {
            var game = Game(configuration: chosen)
            expect(game.toggleFlag(1), "首击前插旗")
            let move = game.reveal(0)
            expect(move.changed && game.outcome != .lost && game.revealed.contains(0), "首击安全")
            expect(game.mines.count == chosen.mines && !game.revealed.contains(1), "雷数及旗帜")
            let data = try JSONEncoder().encode(game)
            let decoded = try JSONDecoder().decode(Game.self, from: data)
            expect(decoded.structurallyValid && decoded.id == game.id, "存档往返")
            if easy {
                let before = Dictionary(uniqueKeysWithValues: game.revealed.map { ($0, game.number($0)) })
                let safeMine = game.mines.first { game.safeLayout(at: $0) != nil }
                if let cell = safeMine {
                    if game.flags.contains(cell) { _ = game.toggleFlag(cell) }
                    _ = game.reveal(cell)
                    expect(game.outcome != .lost, "不确定雷安全揭开")
                    expect(before.allSatisfy { game.number($0.key) == $0.value }, "已揭数字不变")
                }
                var unflagged = game
                for flag in game.flags { _ = unflagged.toggleFlag(flag) }
                expect(game.safeLayout(at: 2) == unflagged.safeLayout(at: 2), "旗帜不影响算法")
            }
        }
    }
}
for _ in 0..<10 {
    var game = Game(configuration: Configuration(columns: 30, rows: 16, mines: 99, easy: true))
    _ = game.reveal(0)
    if let mine = game.mines.first(where: { game.neighbors($0).allSatisfy { !game.revealed.contains($0) } }),
       let layout = game.safeLayout(at: mine),
       (0..<480).contains(where: { !game.mines.contains($0) && !game.revealed.contains($0) && game.neighbors($0).allSatisfy { !game.revealed.contains($0) } }) {
        expect(layout.symmetricDifference(game.mines).count == 2, "局部换雷不重排整个未知区域")
        let numbers = Dictionary(uniqueKeysWithValues: game.revealed.map { ($0, game.number($0)) })
        _ = game.reveal(mine)
        expect(game.outcome != .lost && numbers.allSatisfy { game.number($0.key) == $0.value }, "局部换雷保持安全和全部数字")
    }
}
// A zero opening works at the corner, edge and center in both modes.
for preset in Configuration.presets {
    for easy in [false, true] {
        var config = preset
        config.easy = easy
        for first in [0, config.columns / 2, (config.rows / 2) * config.columns + config.columns / 2] {
            var game = Game(configuration: config)
            let move = game.reveal(first)
            expect(game.number(first) == 0 && game.neighbors(first).allSatisfy { game.revealed.contains($0) }, "首击空白并展开相邻格")
            expect(move.revealed.count > 1 && game.mines.count == config.mines && game.structurallyValid, "首击保留总雷数和有效布局")
        }
    }
}
for mineCount in [72, 73, 79, 80] {
    var game = Game(configuration: Configuration(columns: 9, rows: 9, mines: mineCount))
    _ = game.reveal(40)
    expect(game.number(40) == max(0, mineCount - 72) && game.revealed.contains(40), "密集棋盘尽量保护首击邻格")
    expect(game.mines.count == mineCount && game.structurallyValid, "密集棋盘保持总雷数")
}
var won = Game(configuration: Configuration(columns: 9, rows: 9, mines: 1))
_ = won.reveal(0)
for cell in 0..<81 where !won.mines.contains(cell) { _ = won.reveal(cell) }
expect(won.outcome == .won && won.structurallyValid, "完整胜局")
var lost = Game(configuration: Configuration())
_ = lost.reveal(0)
_ = lost.reveal(lost.mines.first!)
expect(lost.outcome == .lost && lost.structurallyValid, "经典触雷")
expect(!lost.toggleFlag(2) && !lost.reveal(2).changed, "结局锁定")
expect(MineSolver.solve(count: 2, total: 1, equations: [Equation(cells: [0], target: 1)], safe: [0]) == nil, "必然雷")
// Exercise complete easy games and prove every chosen safe possibility remains safe.
for preset in Configuration.presets {
    let start = Date()
    for _ in 0..<3 {
        var config = preset; config.easy = true
        var game = Game(configuration: config)
        _ = game.reveal(config.count / 2)
        for cell in 0..<config.count where !game.revealed.contains(cell) {
            if game.outcome != .playing { break }
            let before = Dictionary(uniqueKeysWithValues: game.revealed.map { ($0, game.number($0)) })
            if game.safeLayout(at: cell) != nil {
                _ = game.reveal(cell)
                expect(game.outcome != .lost && game.revealed.contains(cell), "安全可能始终安全")
                expect(before.allSatisfy { game.number($0.key) == $0.value }, "完整容易局数字不变")
            }
        }
        // Every remaining cell must be a mine once all safe possibilities are exhausted.
        expect(game.outcome == .won, "完整容易模式胜局")
    }
    print("\(preset.difficulty) 容易模式三局：\(String(format: "%.3f", Date().timeIntervalSince(start))) 秒")
}
for mineCount in [1, 215, 719] {
    var game = Game(configuration: Configuration(columns: 30, rows: 24, mines: mineCount, easy: true))
    _ = game.reveal(0)
    expect(game.outcome != .lost && game.structurallyValid, "自定义边界")
}
// A wrong flag enables a chord but does not change the actual numbered rule.
var chordGame = Game(configuration: Configuration())
_ = chordGame.reveal(0)
if let clue = chordGame.revealed.first(where: { chordGame.number($0) > 0 && chordGame.neighbors($0).contains(where: { !chordGame.revealed.contains($0) && !chordGame.mines.contains($0) }) }) {
    let targets = chordGame.neighbors(clue).filter { !chordGame.revealed.contains($0) }.sorted { (!chordGame.mines.contains($0) ? 0 : 1) < (!chordGame.mines.contains($1) ? 0 : 1) }
    for cell in targets.prefix(chordGame.number(clue)) { _ = chordGame.toggleFlag(cell) }
    _ = chordGame.chord(clue)
    expect(chordGame.outcome == .lost, "错误旗帜快速揭格触雷")
}
print("通过 \(checks) 项断言：穷举求解、首击安全、数字不变、旗帜独立、保存与完整胜负。")
