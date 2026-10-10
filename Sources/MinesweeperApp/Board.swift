import SwiftUI
import AppKit
import MinesweeperCore

struct Board: View {
    @ObservedObject var session: Session
    @Environment(\.colorScheme) var scheme
    var body: some View {
        GeometryReader { geometry in
            let config = session.game.configuration
            let cell = max(18, min(44, floor(min((geometry.size.width - 32) / Double(config.columns), (geometry.size.height - 32) / Double(config.rows)))))
            let size = CGSize(width: cell * Double(config.columns), height: cell * Double(config.rows))
            ZStack {
                RoundedRectangle(cornerRadius: 14).fill(scheme == .dark ? Color.white.opacity(0.04) : Color(red: 0.36, green: 0.48, blue: 0.43).opacity(0.5))
                    .overlay(RoundedRectangle(cornerRadius: 14).stroke(Color.primary.opacity(0.08)))
                    .frame(width: size.width + 20, height: size.height + 20)
                    .shadow(color: .black.opacity(scheme == .dark ? 0.15 : 0.07), radius: 18, y: 8)
                TimelineView(.animation(minimumInterval: 1.0 / 30, paused: !session.animationRunning || session.animationDuration == 0)) { timeline in
                    Canvas { context, _ in draw(context: &context, cell: cell, date: timeline.date) }
                        .frame(width: size.width, height: size.height)
                }
                BoardInput(session: session, cell: cell, focus: session.focused, revision: session.game.revealed.count + session.game.flags.count, hidden: session.paused || !session.active)
                    .frame(width: size.width, height: size.height)
                if session.paused || !session.active {
                    RoundedRectangle(cornerRadius: 12).fill(scheme == .dark ? Color(red: 0.16, green: 0.16, blue: 0.18) : Color(red: 0.72, green: 0.80, blue: 0.75))
                        .frame(width: size.width + 8, height: size.height + 8)
                    VStack(spacing: 16) {
                        Image(systemName: "pause.circle").font(.system(size: 36, weight: .light)).foregroundStyle(.secondary)
                        Text("已暂停").font(.title3.weight(.medium))
                        if session.active { Button("继续游戏") { session.togglePause() }.buttonStyle(.borderedProminent) }
                    }
                }
                if session.busy {
                    VStack(spacing: 10) { ProgressView(); Text("正在推理…").font(.caption) }
                        .padding(18).background(.regularMaterial, in: RoundedRectangle(cornerRadius: 12))
                }
            }.frame(maxWidth: .infinity, maxHeight: .infinity)
                .animation(.easeInOut(duration: session.animationDuration), value: session.paused)
        }
    }
    func draw(context: inout GraphicsContext, cell: Double, date: Date) {
        let game = session.game, config = game.configuration, dark = scheme == .dark
        let age = date.timeIntervalSince(session.animationDate), duration = session.animationDuration
        let colors: [Color] = [.clear, dark ? Color(red: 0.4, green: 0.7, blue: 1) : .blue, dark ? .mint : Color(red: 0.05, green: 0.45, blue: 0.22), .red, .indigo, .orange, .teal, .primary, .secondary]
        for i in 0..<config.count {
            let x = Double(i % config.columns) * cell, y = Double(i / config.columns) * cell
            var rect = CGRect(x: x + 1, y: y + 1, width: cell - 2, height: cell - 2)
            let open = game.revealed.contains(i)
            let hit = game.exploded == i
            let flag = game.flags.contains(i)
            if duration > 0 && session.flagAnimation == i && age < duration {
                let scale = 0.94 + 0.06 * min(1, age / duration)
                rect = rect.insetBy(dx: cell * (1 - scale) / 2, dy: cell * (1 - scale) / 2)
            }
            let shape = Path(roundedRect: rect, cornerRadius: 3)
            let base = open ? (dark ? Color(red: 0.18, green: 0.18, blue: 0.21) : Color(red: 0.64, green: 0.74, blue: 0.67)) : (dark ? Color(red: 0.29, green: 0.30, blue: 0.34) : Color(red: 0.88, green: 0.91, blue: 0.85))
            context.fill(shape, with: .color(hit ? .red.opacity(0.7) : base))
            context.stroke(shape, with: .color(.primary.opacity(open ? 0.025 : 0.12)), lineWidth: 0.6)
            if !open && !hit {
                var edge = Path(); edge.move(to: CGPoint(x: rect.minX + 3, y: rect.minY + 1)); edge.addLine(to: CGPoint(x: rect.maxX - 3, y: rect.minY + 1))
                context.stroke(edge, with: .color(.white.opacity(dark ? 0.16 : 0.55)), lineWidth: 1)
            }
            if open {
                let n = game.number(i)
                if n > 0 {
                    context.draw(Text("\(n)").font(.system(size: cell * 0.53, weight: .bold, design: .rounded)).foregroundColor(colors[n]), at: CGPoint(x: x + cell / 2, y: y + cell / 2))
                }
                let anchor = session.lastMove.first ?? i
                let distance = abs(i % config.columns - anchor % config.columns) + abs(i / config.columns - anchor / config.columns)
                let revealAge = age - min(duration * 1.5, Double(distance) * duration * 0.12)
                if duration > 0 && revealAge >= 0 && revealAge < duration && session.lastMove.contains(i) {
                    // Reveal feedback never obscures the new number.
                    context.stroke(shape, with: .color(Color.accentColor.opacity((1 - revealAge / duration) * 0.7)), lineWidth: 2)
                }
            } else if game.outcome == .lost && game.mines.contains(i) {
                let center = CGPoint(x: x + cell / 2, y: y + cell / 2)
                context.fill(Path(ellipseIn: CGRect(x: center.x - cell * 0.15, y: center.y - cell * 0.15, width: cell * 0.3, height: cell * 0.3)), with: .color(.primary))
                for angle in 0..<8 {
                    let a = Double(angle) * .pi / 4
                    var ray = Path(); ray.move(to: CGPoint(x: center.x + cos(a) * cell * 0.12, y: center.y + sin(a) * cell * 0.12)); ray.addLine(to: CGPoint(x: center.x + cos(a) * cell * 0.25, y: center.y + sin(a) * cell * 0.25))
                    context.stroke(ray, with: .color(.primary), lineWidth: 1.8)
                }
            } else if flag || game.outcome == .won && game.mines.contains(i) {
                var pole = Path(); pole.move(to: CGPoint(x: x + cell * 0.43, y: y + cell * 0.25)); pole.addLine(to: CGPoint(x: x + cell * 0.43, y: y + cell * 0.76)); pole.move(to: CGPoint(x: x + cell * 0.3, y: y + cell * 0.76)); pole.addLine(to: CGPoint(x: x + cell * 0.66, y: y + cell * 0.76))
                context.stroke(pole, with: .color(.primary.opacity(0.8)), lineWidth: 1.7)
                var pennant = Path(); pennant.move(to: CGPoint(x: x + cell * 0.44, y: y + cell * 0.25)); pennant.addLine(to: CGPoint(x: x + cell * 0.72, y: y + cell * 0.37)); pennant.addLine(to: CGPoint(x: x + cell * 0.44, y: y + cell * 0.5)); pennant.closeSubpath()
                context.fill(pennant, with: .color(.red))
                if game.outcome == .lost && !game.mines.contains(i) {
                    var cross = Path(); cross.move(to: CGPoint(x: x + 5, y: y + 5)); cross.addLine(to: CGPoint(x: x + cell - 5, y: y + cell - 5)); cross.move(to: CGPoint(x: x + cell - 5, y: y + 5)); cross.addLine(to: CGPoint(x: x + 5, y: y + cell - 5)); context.stroke(cross, with: .color(.red), lineWidth: 2)
                }
            }
            if session.showKeyboardFocus && session.focused == i { context.stroke(shape, with: .color(.accentColor), lineWidth: 2) }
            if hit && duration > 0 && age < duration * 2 {
                context.stroke(shape, with: .color(Color.red.opacity((1 - age / (duration * 2)) * 0.9)), lineWidth: 4)
            }
        }
        if game.outcome == .won && session.preferences.celebration && duration > 0 {
            let life = session.preferences.celebrationDuration, progress = age / life
            if progress >= 0 && progress < 1 {
                for n in 0..<36 {
                    let seed = Double(n)
                    let x = (sin(seed * 17.1) + 1) / 2 * cell * Double(config.columns)
                    let y = progress * cell * Double(config.rows) * 0.85 + cos(seed * 4) * 24
                    let rect = CGRect(x: x, y: y, width: 5, height: 8)
                    context.fill(Path(roundedRect: rect, cornerRadius: 1), with: .color([Color.blue, .mint, .orange, .pink][n % 4].opacity(1 - progress)))
                }
            }
        }
    }
}

struct BoardInput: NSViewRepresentable {
    var session: Session
    var cell: Double
    var focus: Int
    var revision: Int
    var hidden: Bool
    func makeNSView(context: Context) -> InputView { let view = InputView(); view.session = session; view.cell = cell; return view }
    func updateNSView(_ view: InputView, context: Context) { view.session = session; view.cell = cell; view.updateAccessibility() }
}
@MainActor final class InputView: NSView {
    weak var session: Session?
    var cell: Double = 28
    override var isFlipped: Bool { true }
    override var acceptsFirstResponder: Bool { true }
    override func mouseDown(with event: NSEvent) {
        window?.makeFirstResponder(self)
        guard let session, let i = index(event) else { return }
        session.showKeyboardFocus = false
        if event.modifierFlags.contains(.control) { session.flag(i) }
        else { session.reveal(i, chord: event.clickCount >= 2 && session.game.revealed.contains(i)) }
    }
    override func rightMouseDown(with event: NSEvent) { window?.makeFirstResponder(self); if let i = index(event) { session?.showKeyboardFocus = false; session?.flag(i) } }
    override func keyDown(with event: NSEvent) {
        if [123,124,125,126,49,36].contains(event.keyCode) || event.charactersIgnoringModifiers?.lowercased() == "f" { session?.key(event.keyCode, characters: event.charactersIgnoringModifiers) } else { super.keyDown(with: event) }
    }
    func index(_ event: NSEvent) -> Int? {
        guard let session else { return nil }
        let p = convert(event.locationInWindow, from: nil)
        guard bounds.contains(p) else { return nil }
        return Int(p.y / cell) * session.game.configuration.columns + Int(p.x / cell)
    }
    func updateAccessibility() {
        guard let session else { return }
        setAccessibilityElement(true); setAccessibilityRole(.group)
        setAccessibilityLabel("扫雷棋盘，\(session.game.configuration.columns) 列，\(session.game.configuration.rows) 行。方向键移动，空格揭格，F 插旗，回车快速揭格。")
        let i = session.focused
        let value = session.paused || !session.active ? "已暂停" : session.game.revealed.contains(i) ? "数字 \(session.game.number(i))" : session.game.flags.contains(i) ? "已插旗" : "未揭开"
        setAccessibilityValue("第 \(i / session.game.configuration.columns + 1) 行，第 \(i % session.game.configuration.columns + 1) 列，\(value)")
    }
}
