import SwiftUI

extension Color {
    init(hex: UInt32, opacity: Double = 1) {
        self.init(.sRGB,
                  red: Double((hex >> 16) & 0xFF) / 255,
                  green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255,
                  opacity: opacity)
    }
}

/// Postlore's palette, by role.
///
/// - Neutrals carry the interface: warm paper, a deep violet-black ink, one hairline.
/// - Lime has one job: your effort and your next move (Fuel, the active quest).
/// - Primary actions are ink.
/// - Lore State colors appear only as environments and small state marks.
enum PL {
    // Neutrals
    static let paper = Color(hex: 0xF5F1EA)
    static let surface = Color(hex: 0xFFFCF7)
    static let sunken = Color(hex: 0xECE6DB)
    static let ink = Color(hex: 0x1D1930)
    static let inkSoft = Color(hex: 0x1D1930, opacity: 0.64)
    static let inkFaint = Color(hex: 0x1D1930, opacity: 0.38)
    static let hairline = Color(hex: 0x1D1930, opacity: 0.10)

    // Effort
    static let lime = Color(hex: 0xD4FF3A)
    static let limeDeep = Color(hex: 0xA8D400)
    static let limeSoft = Color(hex: 0xF0FBC4)

    // Brand character
    static let violet = Color(hex: 0x9573F5)

    // Soft neutral tints.
    static let lavenderSoft = Color(hex: 0xECE6FB)
    static let pinkSoft = Color(hex: 0xFBE3EE)
    static let skySoft = Color(hex: 0xE1EFF8)

    static let danger = Color(hex: 0xB3261E)
}

/// The environment for each Lore State: flat, art-directed color fields.
struct SceneStyle {
    let skyTop: Color
    let skyBottom: Color
    let ground: Color
    let groundRim: Color
    let accent: Color
    /// Soft tint for small state marks and backgrounds on paper.
    let tint: Color
    /// The mark color on paper (readable on light backgrounds).
    let mark: Color
    /// Text color on the sky.
    let onSky: Color

    static func forKind(_ kind: SceneKind) -> SceneStyle {
        switch kind {
        case .state(.eclipse):
            SceneStyle(skyTop: Color(hex: 0x34367E), skyBottom: Color(hex: 0x6C69B6), ground: Color(hex: 0x262766), groundRim: Color(hex: 0x4A4C9E),
                       accent: Color(hex: 0xFFE3A3), tint: Color(hex: 0xE5E4F6), mark: Color(hex: 0x4A4C9E), onSky: .white)
        case .state(.orbit):
            SceneStyle(skyTop: Color(hex: 0x5FB2EC), skyBottom: Color(hex: 0xBDE3F8), ground: Color(hex: 0x2B79B4), groundRim: Color(hex: 0x58A3DA),
                       accent: Color(hex: 0xFF8E6E), tint: Color(hex: 0xDCEFFA), mark: Color(hex: 0x1F6EA8), onSky: Color(hex: 0x0E2A44))
        case .state(.galaxy):
            SceneStyle(skyTop: Color(hex: 0xD9559F), skyBottom: Color(hex: 0xF4AACF), ground: Color(hex: 0x9C2F72), groundRim: Color(hex: 0xC4508F),
                       accent: Color(hex: 0xFFF0B8), tint: Color(hex: 0xFADDEC), mark: Color(hex: 0xB0337E), onSky: .white)
        case .state(.supernova):
            SceneStyle(skyTop: Color(hex: 0xFF7A2F), skyBottom: Color(hex: 0xFFC65C), ground: Color(hex: 0xC94A1E), groundRim: Color(hex: 0xE8693A),
                       accent: Color(hex: 0xFFF3C4), tint: Color(hex: 0xFFE6CC), mark: Color(hex: 0xC2491B), onSky: Color(hex: 0x3A1606))
        case .learning:
            SceneStyle(skyTop: Color(hex: 0xA79DE8), skyBottom: Color(hex: 0xE2DCFA), ground: Color(hex: 0x6E63BE), groundRim: Color(hex: 0x8D83D6),
                       accent: Color(hex: 0x2E2766), tint: Color(hex: 0xEAE6FA), mark: Color(hex: 0x5D52AE), onSky: Color(hex: 0x231C55))
        case .fresh:
            SceneStyle(skyTop: Color(hex: 0x9FD2EE), skyBottom: Color(hex: 0xF7E7CF), ground: Color(hex: 0x8F7FDB), groundRim: Color(hex: 0xAEA1EC),
                       accent: Color(hex: 0xFFC65C), tint: Color(hex: 0xEDEAF8), mark: Color(hex: 0x6D5FC4), onSky: Color(hex: 0x1D2A44))
        }
    }

    static func forOutcome(_ outcome: RecapOutcome?) -> SceneStyle { forKind(SceneKind(outcome: outcome)) }
}

// MARK: - Type

extension Font {
    /// Editorial serif (New York) for headlines and key numbers. Scales with Dynamic Type.
    static func display(_ style: Font.TextStyle) -> Font {
        .system(style, design: .serif).weight(.bold)
    }

    static func label(_ style: Font.TextStyle = .footnote) -> Font {
        .system(style, design: .default).weight(.medium)
    }
}

/// Serif headline in sentence case.
struct DisplayText: View {
    let text: String
    var style: Font.TextStyle
    var color: Color

    init(_ text: String, style: Font.TextStyle = .largeTitle, color: Color = PL.ink) {
        self.text = text
        self.style = style
        self.color = color
    }

    var body: some View {
        Text(text)
            .font(.display(style))
            .foregroundStyle(color)
            .fixedSize(horizontal: false, vertical: true)
    }
}

/// Small context line above a heading. Sentence case, no tracking.
struct Eyebrow: View {
    let text: String
    var color: Color
    init(_ text: String, color: Color = PL.inkSoft) { self.text = text; self.color = color }
    var body: some View {
        Text(text).font(.label(.subheadline)).foregroundStyle(color)
    }
}

struct Wordmark: View {
    var body: some View {
        HStack(alignment: .top, spacing: 2) {
            Text("Postlore").font(.system(.title2, design: .serif).weight(.bold)).foregroundStyle(PL.ink)
            Canvas { ctx, size in
                ctx.fill(CharacterRenderer.sparkle(center: CGPoint(x: size.width / 2, y: size.height / 2), radius: size.width / 2), with: .color(PL.ink))
            }
            .frame(width: 10, height: 10)
            .padding(.top, 3)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Postlore")
        .accessibilityAddTraits(.isHeader)
    }
}

enum Space {
    static let margin: CGFloat = 20
    static let section: CGFloat = 36
}
