import SwiftUI
import AppKit

/// Procedural, static meadow texture. No downloaded images or animation overhead.
struct MeadowBackground: View {
    @Environment(\.colorScheme) var scheme
    var body: some View {
        ZStack {
            if scheme == .dark {
                LinearGradient(colors: [Color(red: 0.11, green: 0.14, blue: 0.15), Color(red: 0.09, green: 0.11, blue: 0.12)], startPoint: .topLeading, endPoint: .bottomTrailing)
            } else {
                LinearGradient(colors: [Color(red: 0.75, green: 0.84, blue: 0.78), Color(red: 0.63, green: 0.77, blue: 0.70), Color(red: 0.70, green: 0.80, blue: 0.68)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Canvas { context, size in
                    for i in 0..<200 {
                        let n = Double(i)
                        let x = (sin(n * 127.1) * 43758.5453).fraction * size.width
                        let y = (sin(n * 311.7) * 19341.719).fraction * size.height
                        var blade = Path()
                        blade.move(to: CGPoint(x: x, y: y))
                        blade.addQuadCurve(to: CGPoint(x: x + sin(n) * 8, y: y - 12 - Double(i % 11)), control: CGPoint(x: x + 5, y: y - 8))
                        context.stroke(blade, with: .color(Color(red: 0.24, green: 0.43, blue: 0.31).opacity(0.055)), lineWidth: 1)
                    }
                }
            }
        }.ignoresSafeArea().allowsHitTesting(false).accessibilityHidden(true)
    }
}
private extension Double { var fraction: Double { self - floor(self) } }

/// Cmd+C only cancels while the new-game alert is visible; normal Copy remains untouched.
struct NewGameShortcuts: NSViewRepresentable {
    var session: Session
    func makeCoordinator() -> Coordinator { Coordinator(session: session) }
    func makeNSView(context: Context) -> NSView { context.coordinator.install(); return NSView() }
    func updateNSView(_ view: NSView, context: Context) {}
    static func dismantleNSView(_ view: NSView, coordinator: Coordinator) { coordinator.remove() }
    @MainActor final class Coordinator {
        weak var session: Session?
        var monitor: Any?
        init(session: Session) { self.session = session }
        func install() {
            monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { [weak self] event in
                let cancelled = MainActor.assumeIsolated {
                    guard let session = self?.session, session.pendingNew != nil, !session.settingsRequested,
                          event.modifierFlags.intersection([.command, .shift, .option, .control]) == .command,
                          event.charactersIgnoringModifiers?.lowercased() == "c" else { return false }
                    session.pendingNew = nil
                    return true
                }
                return cancelled ? nil : event
            }
        }
        func remove() { if let monitor { NSEvent.removeMonitor(monitor) }; monitor = nil }
    }
}
