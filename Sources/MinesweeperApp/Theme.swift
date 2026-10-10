import SwiftUI
import AppKit

// Store opaque sRGB components, never an archived platform color object.
struct RGB: Codable, Equatable {
    var red: Double
    var green: Double
    var blue: Double
    var valid: Bool { [red, green, blue].allSatisfy { $0.isFinite && (0...1).contains($0) } }
    var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: 1) }
    var hex: String { String(format: "#%02X%02X%02X", Int((red * 255).rounded()), Int((green * 255).rounded()), Int((blue * 255).rounded())) }
    init(_ r: Double, _ g: Double, _ b: Double) { red = r; green = g; blue = b }
    init?(hex: String) {
        let text = hex.trimmingCharacters(in: .whitespacesAndNewlines).replacingOccurrences(of: "#", with: "")
        guard text.count == 6, text.allSatisfy({ $0.isHexDigit }), let n = UInt32(text, radix: 16) else { return nil }
        self.init(Double(n >> 16) / 255, Double(n >> 8 & 255) / 255, Double(n & 255) / 255)
    }
    var luminance: Double {
        let c = [red, green, blue].map { $0 <= 0.04045 ? $0 / 12.92 : pow(($0 + 0.055) / 1.055, 2.4) }
        return c[0] * 0.2126 + c[1] * 0.7152 + c[2] * 0.0722
    }
    func contrast(_ other: RGB) -> Double { (max(luminance, other.luminance) + 0.05) / (min(luminance, other.luminance) + 0.05) }
}
enum ThemeMode: String, Codable, CaseIterable, Identifiable {
    case light, dark
    var id: Self { self }
    var title: String { self == .light ? "亮色方案" : "暗色方案" }
}
enum GameColor: String, CaseIterable, Identifiable {
    case backgroundStart, backgroundMiddle, backgroundEnd, grass, boardBase, boardBorder, shadow
    case covered, revealed, cellBorder, cellHighlight, number1, number2, number3, number4, number5, number6, number7, number8
    case flag, flagPole, mine, wrongFlag, explosion, hitHighlight, revealFeedback, focus, pauseCover
    case primaryText, secondaryText, accent, classicBadge, easyBadge, record
    case faceFill, faceBorder, faceFeatures, sunglasses, confetti1, confetti2, confetti3, confetti4
    var id: Self { self }
    var group: String {
        switch self {
        case .backgroundStart, .backgroundMiddle, .backgroundEnd, .grass, .boardBase, .boardBorder, .shadow: "背景与棋盘"
        case .covered, .revealed, .cellBorder, .cellHighlight, .number1, .number2, .number3, .number4, .number5, .number6, .number7, .number8: "方格与数字"
        case .flag, .flagPole, .mine, .wrongFlag, .explosion, .hitHighlight, .revealFeedback, .focus, .pauseCover: "标记与反馈"
        case .primaryText, .secondaryText, .accent, .classicBadge, .easyBadge, .record: "文字与强调"
        default: "笑脸与庆祝"
        }
    }
    var title: String {
        let names = ["背景起始", "背景中间", "背景末端", "草地纹理", "棋盘底座", "棋盘边框", "棋盘阴影", "未揭方格", "已揭方格", "方格边框", "方格高光", "数字 1", "数字 2", "数字 3", "数字 4", "数字 5", "数字 6", "数字 7", "数字 8", "旗帜", "旗杆", "地雷", "错误旗帜", "触雷方格", "触雷反馈", "展开反馈", "键盘焦点", "暂停遮罩", "主要文字", "次要文字", "强调色", "经典模式徽标", "容易模式徽标", "新纪录", "笑脸填充", "笑脸边框", "笑脸五官", "胜利墨镜", "彩纸 1", "彩纸 2", "彩纸 3", "彩纸 4"]
        return names[Self.allCases.firstIndex(of: self)!]
    }
    static var groups: [String] { ["背景与棋盘", "方格与数字", "标记与反馈", "文字与强调", "笑脸与庆祝"] }
    static let numbers: [Self] = [.number1, .number2, .number3, .number4, .number5, .number6, .number7, .number8]
    static let confetti: [Self] = [.confetti1, .confetti2, .confetti3, .confetti4]
    @MainActor func defaultValue(_ mode: ThemeMode) -> RGB {
        let dark = mode == .dark
        let primary = dark ? RGB(0.9, 0.9, 0.9) : RGB(0.12, 0.12, 0.12)
        func system(_ color: NSColor) -> RGB {
            var result = primary
            NSAppearance(named: dark ? .darkAqua : .aqua)!.performAsCurrentDrawingAppearance {
                let c = color.usingColorSpace(.sRGB)!
                result = RGB(c.redComponent, c.greenComponent, c.blueComponent)
            }
            return result
        }
        switch self {
        case .backgroundStart: return dark ? RGB(0.11,0.14,0.15) : RGB(0.75,0.84,0.78)
        case .backgroundMiddle: return dark ? RGB(0.10,0.125,0.135) : RGB(0.63,0.77,0.70)
        case .backgroundEnd: return dark ? RGB(0.09,0.11,0.12) : RGB(0.70,0.80,0.68)
        case .grass: return RGB(0.24,0.43,0.31)
        case .boardBase: return dark ? RGB(1,1,1) : RGB(0.36,0.48,0.43)
        case .covered: return dark ? RGB(0.29,0.30,0.34) : RGB(0.88,0.91,0.85)
        case .revealed: return dark ? RGB(0.18,0.18,0.21) : RGB(0.64,0.74,0.67)
        case .pauseCover: return dark ? RGB(0.16,0.16,0.18) : RGB(0.72,0.80,0.75)
        case .number1: return dark ? RGB(0.4,0.7,1) : system(.systemBlue)
        case .number2: return dark ? system(.systemMint) : RGB(0.05,0.45,0.22)
        case .number3, .flag, .wrongFlag, .explosion, .hitHighlight: return system(.systemRed)
        case .number4: return system(.systemIndigo)
        case .number5, .record, .confetti3: return system(.systemOrange)
        case .number6: return system(.systemTeal)
        case .number8, .secondaryText: return dark ? RGB(0.60,0.60,0.62) : RGB(0.42,0.42,0.44)
        case .accent, .classicBadge, .focus, .revealFeedback: return system(.controlAccentColor)
        case .easyBadge: return system(.systemGreen)
        case .confetti1: return system(.systemBlue)
        case .confetti2: return system(.systemMint)
        case .confetti4: return system(.systemPink)
        case .faceFill: return RGB(1,0.8,0.28)
        case .cellHighlight: return RGB(1,1,1)
        case .shadow, .faceFeatures, .sunglasses: return RGB(0,0,0)
        case .faceBorder: return system(.systemOrange)
        default: return primary
        }
    }
}
struct ColorPalette: Codable, Equatable {
    var overrides: [String: RGB] = [:]
    init() {}
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: Key.self)
        for key in container.allKeys where GameColor(rawValue: key.stringValue) != nil {
            if let value = try? container.decode(RGB.self, forKey: key), value.valid { overrides[key.stringValue] = value }
        }
    }
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: Key.self)
        for (key, value) in overrides where value.valid { try container.encode(value, forKey: Key(stringValue: key)!) }
    }
    private struct Key: CodingKey {
        var stringValue: String
        var intValue: Int? { nil }
        init?(stringValue: String) { self.stringValue = stringValue }
        init?(intValue: Int) { return nil }
    }
    @MainActor private static let defaults: [ThemeMode: [GameColor: RGB]] = Dictionary(uniqueKeysWithValues: ThemeMode.allCases.map { mode in
        (mode, Dictionary(uniqueKeysWithValues: GameColor.allCases.map { ($0, $0.defaultValue(mode)) }))
    })
    @MainActor func value(_ id: GameColor, mode: ThemeMode) -> RGB { overrides[id.rawValue] ?? Self.defaults[mode]![id]! }
}
struct ColorThemes: Codable, Equatable {
    var light = ColorPalette()
    var dark = ColorPalette()
    init() {}
    enum CodingKeys: String, CodingKey { case light, dark }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        light = (try? c.decode(ColorPalette.self, forKey: .light)) ?? ColorPalette()
        dark = (try? c.decode(ColorPalette.self, forKey: .dark)) ?? ColorPalette()
    }
    subscript(mode: ThemeMode) -> ColorPalette {
        get { mode == .light ? light : dark }
        set { if mode == .light { light = newValue } else { dark = newValue } }
    }
}
@MainActor struct GamePalette {
    var palette: ColorPalette
    var mode: ThemeMode
    func rgb(_ id: GameColor) -> RGB { palette.value(id, mode: mode) }
    func color(_ id: GameColor) -> Color { rgb(id).color }
}
