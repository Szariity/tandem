import SwiftUI

// MARK: - Calm Glass tokens (port of design/mockups/tandem.css — 09-design.md §4)

extension Color {
    init(hex: UInt, alpha: Double = 1.0) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: alpha)
    }

    /// Adaptive color: light value in light mode, dark value in dark mode.
    static func td(light: UInt, dark: UInt, alpha: Double = 1.0) -> Color {
        Color(uiColor: UIColor { t in
            let hex = t.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: CGFloat((hex >> 16) & 0xFF) / 255,
                           green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255,
                           alpha: alpha)
        })
    }
}

enum TDC {
    // surfaces & chrome
    static let bg = Color.td(light: 0xF5F6FA, dark: 0x0B0E14)
    static let surfaceFill = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor.white.withAlphaComponent(0.055)
            : UIColor.white.withAlphaComponent(0.75)
    })
    static let surface2 = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor.white.withAlphaComponent(0.09)
            : UIColor.white.withAlphaComponent(0.95)
    })
    static let hairline = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor.white.withAlphaComponent(0.10)
            : UIColor(red: 11/255, green: 14/255, blue: 20/255, alpha: 0.09)
    })
    static let hairlineTop = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor.white.withAlphaComponent(0.16)
            : UIColor.white.withAlphaComponent(0.9)
    })
    static let track = Color(uiColor: UIColor { t in
        t.userInterfaceStyle == .dark
            ? UIColor.white.withAlphaComponent(0.10)
            : UIColor(red: 11/255, green: 14/255, blue: 20/255, alpha: 0.10)
    })
    static let hole = Color.td(light: 0xF2F3F8, dark: 0x141A28)

    // text
    static let text = Color.td(light: 0x0E1320, dark: 0xF3F5F9)
    static let text2 = Color.td(light: 0x4A5568, dark: 0xA7B0C0)
    static let text3 = Color.td(light: 0x8A93A6, dark: 0x6B7588)

    // semantic
    static let positive = Color.td(light: 0x0FA47F, dark: 0x2DD4A7)
    static let warning = Color.td(light: 0xC98A0A, dark: 0xF5B544)
    static let negative = Color.td(light: 0xE04848, dark: 0xFF6B6B)
    static let info = Color.td(light: 0x2F6BE0, dark: 0x5B8DEF)

    // brand + modules
    static let brand1 = Color(hex: 0x18A5FF)
    static let brand2 = Color(hex: 0x8B2FE8)
    static let plan = Color.td(light: 0xD63A5E, dark: 0xFF6E8E)
    static let focus = Color.td(light: 0x7A56F0, dark: 0x9B7BFF)
    static let money = Color.td(light: 0x0FA47F, dark: 0x2DD4A7)
    static let train = Color.td(light: 0xF06A35, dark: 0xFF8A5B)

    // quadrants
    static let q1 = Color.td(light: 0xE04848, dark: 0xFF6B6B)
    static let q2 = Color.td(light: 0x2F6BE0, dark: 0x5B8DEF)
    static let q3 = Color.td(light: 0xC98A0A, dark: 0xF5B544)
    static let q4 = Color.td(light: 0x8A93A6, dark: 0x7A8496)
    static let violet = Color.td(light: 0x9A68E8, dark: 0xB07BFF)

    /// colorKey strings used by seed data → palette
    static func key(_ k: String) -> Color {
        switch k {
        case "money": return money
        case "info": return info
        case "q1": return q1
        case "q3": return q3
        case "q4": return q4
        case "violet": return violet
        case "warning": return warning
        case "negative": return negative
        case "positive": return positive
        default: return info
        }
    }
}

// MARK: - Modules

enum TDModule: String, CaseIterable, Identifiable {
    case home, plan, focus, money, train, settings
    var id: String { rawValue }

    var label: String {
        switch self {
        case .home: return "Home"
        case .plan: return "Plan"
        case .focus: return "Focus"
        case .money: return "Money"
        case .train: return "Train"
        case .settings: return "Settings"
        }
    }

    var icon: String {
        switch self {
        case .home: return "house.fill"
        case .plan: return "checklist"
        case .focus: return "timer"
        case .money: return "banknote.fill"
        case .train: return "dumbbell.fill"
        case .settings: return "gearshape.fill"
        }
    }

    var accent: Color {
        switch self {
        case .home: return TDC.brand1
        case .plan: return TDC.plan
        case .focus: return TDC.focus
        case .money: return TDC.money
        case .train: return TDC.train
        case .settings: return TDC.text3
        }
    }

    /// Button gradient pair (mockup --mod1/--mod2)
    var gradient: (Color, Color) {
        switch self {
        case .home: return (Color(hex: 0x18A5FF), Color(hex: 0x8B2FE8))
        case .plan: return (Color(hex: 0xFF8FA8), Color(hex: 0xD63A5E))
        case .focus: return (Color(hex: 0xAB8DFF), Color(hex: 0x7A56F0))
        case .money: return (Color(hex: 0x2DD4A7), Color(hex: 0x1A9E8A))
        case .train: return (Color(hex: 0xFF9D6E), Color(hex: 0xF06A35))
        case .settings: return (Color(hex: 0x6B7588), Color(hex: 0x4A5568))
        }
    }

    /// Ambient glow pair (mockup --glow1/--glow2)
    var glow: (Color, Color) {
        switch self {
        case .home: return (TDC.brand2, TDC.brand1)
        case .plan: return (TDC.plan, Color(hex: 0xB83A5A))
        case .focus: return (TDC.focus, Color(hex: 0x5F4BC9))
        case .money: return (TDC.money, Color(hex: 0x17A37C))
        case .train: return (TDC.train, Color(hex: 0xD9653A))
        case .settings: return (TDC.text3, Color(hex: 0x3A4458))
        }
    }
}
