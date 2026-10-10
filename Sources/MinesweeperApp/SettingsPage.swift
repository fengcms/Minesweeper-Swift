import Foundation

enum SettingsPage: String, CaseIterable, Identifiable {
    case game, appearance, colors, sound, about
    var id: String { rawValue }
    var title: String {
        switch self { case .game: "游戏"; case .appearance: "外观与动画"; case .colors: "颜色"; case .sound: "声音"; case .about: "关于" }
    }
}
