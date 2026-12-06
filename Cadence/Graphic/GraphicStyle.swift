import SwiftUI

/// The graphic's colors: the background when there is no photo, the text, the accent used
/// for routes and highlights, and the solid panel some templates sit on.
enum GraphicStyle: String, CaseIterable, Identifiable, Codable {
    case slate = "Slate", midnight = "Midnight", paper = "Paper", ember = "Ember", forest = "Forest", clay = "Clay"

    var id: String { rawValue }

    /// Top-to-bottom background colors when there is no photo.
    var backdrop: [Color] {
        switch self {
        case .slate: [Color(hex: 0x4A5262), Color(hex: 0x262A33)]
        case .midnight: [Color(hex: 0x1D2757), Color(hex: 0x070A1A)]
        case .paper: [Color(hex: 0xF6F3EC), Color(hex: 0xE9E4D8)]
        case .ember: [Color(hex: 0xC2410C), Color(hex: 0x2A0E07)]
        case .forest: [Color(hex: 0x3B6B52), Color(hex: 0x0D1C15)]
        case .clay: [Color(hex: 0x8C3B2B), Color(hex: 0x1A1110)]
        }
    }

    /// Text on the backdrop and on the panel.
    var ink: Color {
        switch self {
        case .paper: Color(hex: 0x15161A)
        case .forest: Color(hex: 0xF3F1E7)
        case .clay: Color(hex: 0xFFF1EC)
        default: .white
        }
    }

    /// Route lines, the fastest split, chart lines.
    var accent: Color {
        switch self {
        case .slate: Theme.accent
        case .midnight: Color(hex: 0x7CC8FF)
        case .paper: Color(hex: 0xF0531C)
        case .ember: Color(hex: 0xFFC46B)
        case .forest: Color(hex: 0xE4F28A)
        case .clay: Color(hex: 0xA0CFD4)
        }
    }

    /// Solid panel for templates that put the stats on a block of color.
    var panel: Color {
        switch self {
        case .slate: Color(hex: 0x16181D)
        case .midnight: Color(hex: 0x0A0E24)
        case .paper: Color(hex: 0xFBF9F4)
        case .ember: Color(hex: 0x1F0A05)
        case .forest: Color(hex: 0x0F2018)
        case .clay: Color(hex: 0x231715)
        }
    }

    var isLight: Bool { self == .paper }
}
