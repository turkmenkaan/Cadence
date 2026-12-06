import CoreText
import SwiftUI

/// Colors and type from the screen sketches (dark, activity-focused).
enum Theme {
    static let ground = Color(hex: 0x0E0F12)
    static let surface = Color(hex: 0x1A1C21)
    static let raised = Color(hex: 0x23262D)
    static let text = Color(hex: 0xF4F4F2)
    static let secondary = Color(hex: 0xA3A7B0)
    static let tertiary = Color(hex: 0x8A8F99)
    static let accent = Color(hex: 0xD4FF3A)
    static let onAccent = Color(hex: 0x0E0F12)
    static let heart = Color(hex: 0xFF7A59)
    /// Strava's orange, which its guidelines require for "View on Strava" links.
    static let strava = Color(hex: 0xFC5200)
    static let mutedBar = Color(hex: 0x3A3F49)

    /// Space Grotesk, the display face for headings and big numbers.
    static func display(_ size: CGFloat, weight: Font.Weight = .bold) -> Font {
        .custom("Space Grotesk", size: size).weight(weight)
    }

    /// Space Mono, for the small "data" stats on some graphics.
    static func mono(_ size: CGFloat, bold: Bool = false) -> Font {
        .custom(bold ? "SpaceMono-Bold" : "SpaceMono-Regular", size: size)
    }

    /// Registers the bundled fonts once, before any view draws.
    static func registerFonts() {
        let urls = Bundle.main.urls(forResourcesWithExtension: "ttf", subdirectory: nil) ?? []
        for url in urls {
            CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        }
    }
}

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

/// Strava's "Powered by Strava" logo, unmodified. Kept small so it never outranks the app's name.
struct PoweredByStrava: View {
    var body: some View {
        Image("PoweredByStrava")
            .resizable()
            .scaledToFit()
            .frame(height: 11)
            .accessibilityLabel("Powered by Strava")
    }
}

/// The full-width primary button: accent fill, dark label.
struct PrimaryButtonStyle: ButtonStyle {
    var fill: Color = Theme.accent
    var label: Color = Theme.onAccent

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 17, weight: .bold))
            .foregroundStyle(label)
            .frame(maxWidth: .infinity, minHeight: 56)
            .background(fill.opacity(configuration.isPressed ? 0.8 : 1), in: .rect(cornerRadius: 14))
    }
}

/// A filled secondary button on the surface color.
struct SurfaceButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 15, weight: .semibold))
            .foregroundStyle(Theme.text)
            .frame(maxWidth: .infinity, minHeight: 50)
            .background(Theme.surface.opacity(configuration.isPressed ? 0.7 : 1), in: .rect(cornerRadius: 14))
    }
}

/// Pill used for filters and the stat switches. `isOn` draws the selected state.
struct PillButtonStyle: ButtonStyle {
    var isOn: Bool
    var minHeight: CGFloat = 36
    var fillsWidth = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(size: 14, weight: .semibold))
            .foregroundStyle(isOn ? Theme.onAccent : Theme.secondary)
            .padding(.horizontal, 16)
            .frame(maxWidth: fillsWidth ? .infinity : nil, minHeight: minHeight)
            .background(isOn ? Theme.text : Theme.surface, in: .capsule)
            .opacity(configuration.isPressed ? 0.8 : 1)
    }
}
