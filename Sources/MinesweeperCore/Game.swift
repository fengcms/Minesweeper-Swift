import Foundation

public struct Configuration: Codable, Hashable, Sendable {
    public var columns: Int
    public var rows: Int
    public var mines: Int
    public var easy: Bool
    public init(columns: Int = 9, rows: Int = 9, mines: Int = 10, easy: Bool = false) {
        self.columns = columns; self.rows = rows; self.mines = mines; self.easy = easy
    }
    public var count: Int { columns * rows }
    public var valid: Bool { (9...30).contains(columns) && (9...24).contains(rows) && mines > 0 && mines < count }
    public var difficulty: String {
        switch (columns, rows, mines) {
        case (9, 9, 10): "初级"
        case (16, 16, 40): "中级"
        case (30, 16, 99): "高级"
        default: "自定义"
        }
    }
    public var key: String { "\(columns)x\(rows)-\(mines)-\(easy)" }
    public static let presets = [Configuration(), Configuration(columns: 16, rows: 16, mines: 40), Configuration(columns: 30, rows: 16, mines: 99)]
}

public enum Outcome: String, Codable, Sendable { case ready, playing, won, lost }
public struct Move: Sendable {
    public var revealed: [Int] = []
    public var exploded: Int?
    public var changed: Bool = false
    public init() {}
}
public struct Game: Codable, Sendable {
    public let id: UUID
    public let configuration: Configuration
    public private(set) var mines: Set<Int> = []
    public private(set) var revealed: Set<Int> = []
    public private(set) var flags: Set<Int> = []
    public private(set) var outcome: Outcome = .ready
    public private(set) var exploded: Int?
    public private(set) var startedAt: Date?
    public init(configuration: Configuration) { self.id = UUID(); self.configuration = configuration }
    public func neighbors(_ index: Int) -> [Int] {
        let x = index % configuration.columns, y = index / configuration.columns
        return (-1...1).flatMap { dy in (-1...1).compactMap { dx in
            let nx = x + dx, ny = y + dy
            return (dx != 0 || dy != 0) && nx >= 0 && ny >= 0 && nx < configuration.columns && ny < configuration.rows ? ny * configuration.columns + nx : nil
        }}
    }
    public func number(_ index: Int) -> Int { neighbors(index).filter { mines.contains($0) }.count }
    public mutating func toggleFlag(_ index: Int) -> Bool {
        guard index >= 0, index < configuration.count, !revealed.contains(index), outcome == .ready || outcome == .playing else { return false }
        if flags.contains(index) { flags.remove(index) } else { flags.insert(index) }
        return true
    }
    public mutating func reveal(_ index: Int) -> Move {
        var move = Move()
        guard index >= 0, index < configuration.count, !flags.contains(index), !revealed.contains(index), outcome == .ready || outcome == .playing else { return move }
        if outcome == .ready {
            let adjacent = Set(neighbors(index))
            let outside = (0..<configuration.count).filter { $0 != index && !adjacent.contains($0) }
            var layout = outside.shuffled().prefix(configuration.mines)
            // Dense custom boards may need some of the neighbors to hold mines.
            if layout.count < configuration.mines {
                layout.append(contentsOf: adjacent.shuffled().prefix(configuration.mines - layout.count))
            }
            mines = Set(layout)
            outcome = .playing; startedAt = Date()
        }
        if configuration.easy, mines.contains(index), let layout = safeLayout(at: index) { mines = layout }
        move.changed = true
        if mines.contains(index) { outcome = .lost; exploded = index; move.exploded = index; return move }
        var pending = [index]
        while let next = pending.popLast() {
            guard !revealed.contains(next), !flags.contains(next), !mines.contains(next) else { continue }
            revealed.insert(next); move.revealed.append(next)
            if number(next) == 0 { pending.append(contentsOf: neighbors(next)) }
        }
        if revealed.count == configuration.count - configuration.mines { outcome = .won; flags = mines }
        return move
    }
    public func canChord(_ index: Int) -> Bool {
        guard outcome == .playing, revealed.contains(index), number(index) > 0 else { return false }
        let adjacent = neighbors(index)
        return adjacent.filter { flags.contains($0) }.count == number(index)
            && adjacent.contains { !revealed.contains($0) && !flags.contains($0) }
    }
    public mutating func chord(_ index: Int) -> Move {
        var result = Move()
        guard canChord(index) else { return result }
        for next in neighbors(index).sorted() where !flags.contains(next) && !revealed.contains(next) {
            if Task.isCancelled { break }
            let move = reveal(next)
            result.changed = result.changed || move.changed
            result.revealed += move.revealed
            if let hit = move.exploded { result.exploded = hit; break }
            if outcome == .won { break }
        }
        return result
    }
    public func safeLayout(at index: Int) -> Set<Int>? {
        guard index >= 0, index < configuration.count else { return nil }
        if outcome == .ready {
            return MineSolver.solve(count: configuration.count, total: configuration.mines, equations: [], safe: [index], seed: UInt64(index))
        }
        if !mines.contains(index) { return mines }
        var seed = UInt64(index + 1)
        for byte in id.uuidString.utf8 { seed = (seed ^ UInt64(byte)) &* 1099511628211 }
        for cell in mines.sorted() { seed = (seed ^ UInt64(cell)) &* 1099511628211 }
        var random = LayoutRandom(seed: seed)
        // A two-cell swap is enough when both cells touch exactly the same clues.
        // This preserves the entire existing layout except for the necessary move.
        let clues = Set(neighbors(index).filter { revealed.contains($0) })
        let destinations = (0..<configuration.count).filter {
            !revealed.contains($0) && !mines.contains($0) && Set(neighbors($0).filter { revealed.contains($0) }) == clues
        }
        if let destination = destinations.shuffled(using: &random).first {
            var layout = mines; layout.remove(index); layout.insert(destination); return layout
        }
        let constraints = revealed.sorted().map { Equation(cells: neighbors($0).filter { !revealed.contains($0) }, target: number($0)) }
        return MineSolver.solve(count: configuration.count, total: configuration.mines, equations: constraints, safe: revealed.union([index]), preferred: mines, seed: seed)
    }
    public var structurallyValid: Bool {
        guard configuration.valid, revealed.allSatisfy({ (0..<configuration.count).contains($0) }), flags.allSatisfy({ (0..<configuration.count).contains($0) }), mines.allSatisfy({ (0..<configuration.count).contains($0) }), revealed.isDisjoint(with: flags), revealed.isDisjoint(with: mines) else { return false }
        if outcome == .ready { return mines.isEmpty && revealed.isEmpty && startedAt == nil && exploded == nil }
        guard mines.count == configuration.mines, startedAt != nil else { return false }
        if outcome == .lost { return exploded.map { mines.contains($0) } == true }
        guard exploded == nil else { return false }
        return outcome == .won ? revealed.count == configuration.count - configuration.mines : revealed.count < configuration.count - configuration.mines
    }
}

public struct Equation: Sendable {
    public var cells: [Int]
    public var target: Int
    public init(cells: [Int], target: Int) { self.cells = cells; self.target = target }
}

struct LayoutRandom: RandomNumberGenerator {
    var state: UInt64
    init(seed: UInt64) { state = seed }
    mutating func next() -> UInt64 {
        state &+= 0x9E3779B97F4A7C15
        var value = state
        value = (value ^ (value >> 30)) &* 0xBF58476D1CE4E5B9
        value = (value ^ (value >> 27)) &* 0x94D049BB133111EB
        return value ^ (value >> 31)
    }
}

/// Exact feasibility solver. Preferences and random ordering never exclude legal solutions.
/// Randomized search removes index bias; it is not uniform sampling of all constrained layouts.
public enum MineSolver {
    public static func solve(count: Int, total: Int, equations: [Equation], safe: Set<Int>, preferred: Set<Int>? = nil, seed: UInt64 = 0) -> Set<Int>? {
        guard count > 0, total >= 0, total <= count, safe.allSatisfy({ (0..<count).contains($0) }), equations.allSatisfy({ $0.target >= 0 && $0.target <= $0.cells.count && $0.cells.allSatisfy { (0..<count).contains($0) } }) else { return nil }
        var values = Array(repeating: Int8(-1), count: count)
        for i in safe { values[i] = 0 }
        let all = equations + [Equation(cells: Array(0..<count), target: total)]
        var random = LayoutRandom(seed: seed)
        let order = Array(0..<count).shuffled(using: &random)
        let frontierCells = Set(equations.flatMap(\.cells))
        let frontier = order.filter { frontierCells.contains($0) }
        var weights = Array(repeating: 0, count: count)
        for eq in equations { for cell in eq.cells { weights[cell] += 1 } }
        func search(_ input: [Int8]) -> [Int8]? {
            if Task.isCancelled { return nil }
            var values = input
            var changed = true
            while changed {
                changed = false
                for eq in all {
                    var sum = 0, unknown: [Int] = []
                    for cell in eq.cells {
                        if values[cell] < 0 { unknown.append(cell) } else { sum += Int(values[cell]) }
                    }
                    let remaining = eq.target - sum
                    if remaining < 0 || remaining > unknown.count { return nil }
                    if !unknown.isEmpty && (remaining == 0 || remaining == unknown.count) {
                        for cell in unknown { values[cell] = remaining == 0 ? 0 : 1 }
                        changed = true
                    }
                }
            }
            // Variables outside the numbered frontier share only the global count.
            guard let branch = frontier.filter({ values[$0] < 0 }).max(by: { weights[$0] < weights[$1] }) else {
                let assigned = values.filter { $0 == 1 }.count
                let free = order.filter { values[$0] < 0 }
                let prioritized = preferred.map { mines in free.filter { mines.contains($0) } + free.filter { !mines.contains($0) } } ?? free
                let remaining = total - assigned
                guard remaining >= 0 && remaining <= free.count else { return nil }
                for (offset, cell) in prioritized.enumerated() { values[cell] = offset < remaining ? 1 : 0 }
                return values
            }
            let first: Int8 = preferred.map { $0.contains(branch) ? 1 : 0 } ?? Int8(order.firstIndex(of: branch)! % 2)
            for choice: Int8 in [first, 1 - first] {
                var candidate = values; candidate[branch] = choice
                if let solution = search(candidate) { return solution }
            }
            return nil
        }
        return search(values).map { result in Set(result.indices.filter { result[$0] == 1 }) }
    }
}
