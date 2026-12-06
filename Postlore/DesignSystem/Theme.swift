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

/// Postlore's design language.
///
/// Canvas: lilac with a faint star grid. Ink: deep violet, never black.
/// Every interactive or grouped thing is a "chunk": a solid face, a 2pt rim, and a raised lip
/// in a darker shade of the same color. Pressing sinks the face onto the lip.
enum PL {
    // Canvas and ink
    static let canvas = Color(hex: 0xEEE8FF)
    static let canvasDot = Color(hex: 0xD9CCFF)
    static let ink = Color(hex: 0x24124F)
    static let inkSoft = Color(hex: 0x24124F, opacity: 0.66)
    static let inkFaint = Color(hex: 0x24124F, opacity: 0.38)

    // Brand colors
    static let violet = Color(hex: 0x7C4DFF)
    static let violetLip = Color(hex: 0x5530D0)
    static let lime = Color(hex: 0xC6F432)
    static let limeLip = Color(hex: 0x8DBE0A)
    static let pink = Color(hex: 0xFF8FD3)
    static let pinkLip = Color(hex: 0xE0529F)
    static let sky = Color(hex: 0x7FD3FF)
    static let skyLip = Color(hex: 0x3AA3DE)
    static let sun = Color(hex: 0xFFCB3D)
    static let sunLip = Color(hex: 0xE09A00)
    static let white = Color.white
    static let whiteLip = Color(hex: 0xD6C9FF)
    static let lavender = Color(hex: 0xDCD0FF)
    static let lavenderLip = Color(hex: 0xB9A6F5)

    static let danger = Color(hex: 0xE5484D)
    static let dangerLip = Color(hex: 0xB42328)

    // Aliases used by scene and chart code.
    static let paper = canvas
    static let surface = white
    static let hairline = Color(hex: 0x24124F, opacity: 0.10)
    static let limeSoft = Color(hex: 0xEAFCB4)
    static let lavenderSoft = Color(hex: 0xE7DEFF)

    // Performance states. Used only for change indicators and above/below marks, never decoration.
    static let up = Color(hex: 0x3E7400)
    static let upSoft = Color(hex: 0xE6F8B0)
    static let down = Color(hex: 0xB8236E)
    static let downSoft = Color(hex: 0xFFE2F1)
}

/// A color and its lip. Text color is chosen for contrast.
struct Tone: Equatable {
    let fill: Color
    let rim: Color
    let text: Color

    static let lime = Tone(fill: PL.lime, rim: PL.limeLip, text: PL.ink)
    static let violet = Tone(fill: PL.violet, rim: PL.violetLip, text: .white)
    static let white = Tone(fill: PL.white, rim: PL.whiteLip, text: PL.ink)
    static let pink = Tone(fill: PL.pink, rim: PL.pinkLip, text: PL.ink)
    static let sky = Tone(fill: PL.sky, rim: PL.skyLip, text: PL.ink)
    static let sun = Tone(fill: PL.sun, rim: PL.sunLip, text: PL.ink)
    static let lavender = Tone(fill: PL.lavender, rim: PL.lavenderLip, text: PL.ink)
    static let danger = Tone(fill: PL.danger, rim: PL.dangerLip, text: .white)

    /// Tiles cycle through these so neighbors never match.
    static let cycle: [Tone] = [.lavender, .lime, .pink, .sky, .sun]
}

/// The environment for each Lore State.
struct SceneStyle {
    let skyTop: Color
    let skyBottom: Color
    let ground: Color
    let groundRim: Color
    let accent: Color
    let tone: Tone
    let mark: Color
    let onSky: Color

    var tint: Color { tone.fill }

    static func forKind(_ kind: SceneKind) -> SceneStyle {
        switch kind {
        case .state(.eclipse):
            SceneStyle(skyTop: Color(hex: 0x2E2380), skyBottom: Color(hex: 0x7A5BE0), ground: Color(hex: 0x1F175E), groundRim: Color(hex: 0x4D3BB0),
                       accent: Color(hex: 0xFFE38A), tone: .lavender, mark: Color(hex: 0x5530D0), onSky: .white)
        case .state(.orbit):
            SceneStyle(skyTop: Color(hex: 0x3FA4F2), skyBottom: Color(hex: 0xA9DEFF), ground: Color(hex: 0x1C6FC4), groundRim: Color(hex: 0x4F9BE8),
                       accent: Color(hex: 0xFF7A59), tone: .sky, mark: Color(hex: 0x1C6FC4), onSky: .white)
        case .state(.galaxy):
            SceneStyle(skyTop: Color(hex: 0xC93CA0), skyBottom: Color(hex: 0xFF9AD5), ground: Color(hex: 0x8A1F75), groundRim: Color(hex: 0xC2479F),
                       accent: Color(hex: 0xFFF27A), tone: .pink, mark: Color(hex: 0xC2208F), onSky: .white)
        case .state(.supernova):
            SceneStyle(skyTop: Color(hex: 0xFF5A1F), skyBottom: Color(hex: 0xFFD23F), ground: Color(hex: 0xC23A10), groundRim: Color(hex: 0xEA6A2E),
                       accent: PL.lime, tone: .sun, mark: Color(hex: 0xD9480F), onSky: .white)
        case .learning:
            SceneStyle(skyTop: Color(hex: 0x9C86FF), skyBottom: Color(hex: 0xDCD2FF), ground: Color(hex: 0x6A4FE0), groundRim: Color(hex: 0x8A72F0),
                       accent: Color(hex: 0x2A1B7A), tone: .lavender, mark: Color(hex: 0x6A4FE0), onSky: .white)
        case .fresh:
            SceneStyle(skyTop: Color(hex: 0x7FCBFF), skyBottom: Color(hex: 0xFFE7B8), ground: Color(hex: 0x8B5CFF), groundRim: Color(hex: 0xAE8BFF),
                       accent: Color(hex: 0xFFC83D), tone: .sky, mark: PL.violet, onSky: Color(hex: 0x14234A))
        }
    }

    static func forOutcome(_ outcome: RecapOutcome?) -> SceneStyle { forKind(SceneKind(outcome: outcome)) }
}

// MARK: - Type

/// One rounded family, a fixed scale. Headlines are heavy, never uppercase.
extension Font {
    static func display(_ style: Font.TextStyle) -> Font { .system(style, design: .rounded, weight: .heavy) }
    static func number(_ style: Font.TextStyle) -> Font { .system(style, design: .rounded, weight: .black) }
    static func label(_ style: Font.TextStyle = .subheadline) -> Font { .system(style, design: .rounded, weight: .bold) }
    static func copy(_ style: Font.TextStyle = .body) -> Font { .system(style, design: .rounded, weight: .medium) }
}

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
        Text(text).font(.display(style)).foregroundStyle(color).fixedSize(horizontal: false, vertical: true)
    }
}

struct Eyebrow: View {
    let text: String
    var color: Color
    init(_ text: String, color: Color = PL.inkSoft) { self.text = text; self.color = color }
    var body: some View { Text(text).font(.label(.subheadline)).foregroundStyle(color) }
}

/// The logotype: rounded heavy "Postlore" with a lime sparkle for the dot of the brand.
struct Wordmark: View {
    var style: Font.TextStyle = .title2
    var body: some View {
        HStack(alignment: .top, spacing: 1) {
            Text("Postlore").font(.system(style, design: .rounded, weight: .black)).foregroundStyle(PL.ink)
            Sparkle().fill(PL.violet)
                .frame(width: 12, height: 12)
                .overlay(Sparkle().fill(PL.lime).frame(width: 6, height: 6))
                .padding(.top, 1)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Postlore")
        .accessibilityAddTraits(.isHeader)
    }
}

enum Space {
    static let margin: CGFloat = 18
    static let section: CGFloat = 28
}

// MARK: - Canvas

/// Lilac canvas with a faint, staggered star grid. Postlore's recognizable backdrop.
struct StarCanvas: View {
    var body: some View {
        Canvas { ctx, size in
            ctx.fill(Path(CGRect(origin: .zero, size: size)), with: .color(PL.canvas))
            let step: CGFloat = 34
            var row = 0
            var y: CGFloat = 12
            while y < size.height + step {
                var x: CGFloat = row.isMultiple(of: 2) ? 10 : 10 + step / 2
                while x < size.width + step {
                    let big = (Int(x / step) + row) % 5 == 0
                    let r: CGFloat = big ? 4 : 1.6
                    if big {
                        ctx.fill(CharacterRenderer.sparkle(center: CGPoint(x: x, y: y), radius: r), with: .color(PL.canvasDot))
                    } else {
                        ctx.fill(Path(ellipseIn: CGRect(x: x - r, y: y - r, width: r * 2, height: r * 2)), with: .color(PL.canvasDot))
                    }
                    x += step
                }
                y += step
                row += 1
            }
        }
        .ignoresSafeArea()
        .accessibilityHidden(true)
    }
}

// MARK: - Graphic shapes

struct Blob: Shape {
    var wobble: [CGFloat] = [1, 0.86, 1.04, 0.9, 1.06, 0.92]
    var rotation: Double = 0

    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let n = wobble.count
        let pts: [CGPoint] = (0..<n).map { i in
            let a = Double(i) / Double(n) * 2 * .pi + rotation
            return CGPoint(x: c.x + CGFloat(cos(a)) * wobble[i] * rect.width / 2,
                           y: c.y + CGFloat(sin(a)) * wobble[i] * rect.height / 2)
        }
        var p = Path()
        let mid = { (a: CGPoint, b: CGPoint) in CGPoint(x: (a.x + b.x) / 2, y: (a.y + b.y) / 2) }
        p.move(to: mid(pts[n - 1], pts[0]))
        for i in 0..<n { p.addQuadCurve(to: mid(pts[i], pts[(i + 1) % n]), control: pts[i]) }
        p.closeSubpath()
        return p
    }
}

struct Swoosh: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.minX, y: rect.maxY * 0.62))
        p.addCurve(to: CGPoint(x: rect.maxX, y: rect.minY + rect.height * 0.18),
                   control1: CGPoint(x: rect.width * 0.18, y: rect.minY - rect.height * 0.1),
                   control2: CGPoint(x: rect.width * 0.62, y: rect.minY - rect.height * 0.12))
        return p.strokedPath(StrokeStyle(lineWidth: rect.height * 0.32, lineCap: .round))
    }
}

struct Sparkle: Shape {
    func path(in rect: CGRect) -> Path {
        CharacterRenderer.sparkle(center: CGPoint(x: rect.midX, y: rect.midY), radius: min(rect.width, rect.height) / 2)
    }
}

/// Lime blob, violet swoosh, sparkles: the stage the character stands on.
struct MascotBackdrop: View {
    var blob: Color = PL.lime
    var swoosh: Color = PL.violet

    var body: some View {
        GeometryReader { g in
            let w = g.size.width, h = g.size.height
            ZStack {
                Swoosh().fill(swoosh)
                    .frame(width: w * 0.96, height: h * 0.3)
                    .rotationEffect(.degrees(-14))
                    .offset(x: -w * 0.1, y: -h * 0.3)
                Blob(wobble: [1, 0.9, 1.06, 0.86, 1.04, 0.92], rotation: 0.4)
                    .fill(blob)
                    .frame(width: w, height: h * 0.72)
                    .offset(x: w * 0.04, y: h * 0.12)
                Sparkle().fill(PL.ink).frame(width: w * 0.08, height: w * 0.08).offset(x: w * 0.4, y: -h * 0.06)
                Sparkle().fill(PL.pink).frame(width: w * 0.06, height: w * 0.06).offset(x: -w * 0.42, y: h * 0.34)
            }
            .frame(width: w, height: h)
        }
        .accessibilityHidden(true)
    }
}
