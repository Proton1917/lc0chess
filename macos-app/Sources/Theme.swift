import SwiftUI

extension Color {
    init(hex: Int, alpha: Double = 1.0) {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        self.init(.sRGB, red: r, green: g, blue: b, opacity: alpha)
    }
}

struct ThemePalette {
    let appBackground: Color
    let appBackground2: Color
    let surface: Color
    let surfaceElevated: Color
    let border: Color
    let textPrimary: Color
    let textSecondary: Color
    let textMuted: Color
    let accent: Color
    let accentSoft: Color
    let warning: Color
    let danger: Color
    let boardLight: Color
    let boardDark: Color
    let boardFrame: Color
    let highlightGreen: Color
    let highlightRed: Color
    let highlightBlue: Color
}

struct Theme {
    static func palette(for scheme: ColorScheme) -> ThemePalette {
        if scheme == .light {
            return ThemePalette(
                appBackground: Color(hex: 0xF6F7F5),
                appBackground2: Color(hex: 0xE9ECE9),
                surface: Color.white,
                surfaceElevated: Color(hex: 0xF2F4F2),
                border: Color.black.opacity(0.08),
                textPrimary: Color(hex: 0x0B0F0E),
                textSecondary: Color(hex: 0x303634),
                textMuted: Color(hex: 0x5A615E),
                accent: Color(hex: 0x10A37F),
                accentSoft: Color(hex: 0x10A37F, alpha: 0.18),
                warning: Color(hex: 0xF5A524, alpha: 0.25),
                danger: Color(hex: 0xE5484D, alpha: 0.85),
                boardLight: Color(hex: 0xEFE4CF),
                boardDark: Color(hex: 0xB8906A),
                boardFrame: Color(hex: 0xD7DBD7),
                highlightGreen: Color(hex: 0x10A37F),
                highlightRed: Color(hex: 0xE5484D, alpha: 0.55),
                highlightBlue: Color(hex: 0x10A37F)
            )
        }

        return ThemePalette(
            appBackground: Color(hex: 0x0B0F0E),
            appBackground2: Color(hex: 0x141A18),
            surface: Color(hex: 0x151A19),
            surfaceElevated: Color(hex: 0x1B2221),
            border: Color.white.opacity(0.08),
            textPrimary: Color.white,
            textSecondary: Color.white.opacity(0.7),
            textMuted: Color.white.opacity(0.5),
            accent: Color(hex: 0x10A37F),
            accentSoft: Color(hex: 0x10A37F, alpha: 0.18),
            warning: Color(hex: 0xF5A524, alpha: 0.25),
            danger: Color(hex: 0xE5484D, alpha: 0.8),
            boardLight: Color(hex: 0xE6D9C3),
            boardDark: Color(hex: 0xB18762),
            boardFrame: Color(hex: 0x0E1413),
            highlightGreen: Color(hex: 0x10A37F),
            highlightRed: Color(hex: 0xE5484D, alpha: 0.55),
            highlightBlue: Color(hex: 0x10A37F)
        )
    }
}

private struct ThemePaletteKey: EnvironmentKey {
    static let defaultValue = Theme.palette(for: .dark)
}

extension EnvironmentValues {
    var themePalette: ThemePalette {
        get { self[ThemePaletteKey.self] }
        set { self[ThemePaletteKey.self] = newValue }
    }
}
