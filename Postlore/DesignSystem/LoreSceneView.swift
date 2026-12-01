import SwiftUI
import Darwin

enum SceneKind: Equatable, Hashable {
    case state(LoreState)
    case learning
    case fresh

    init(outcome: RecapOutcome?) {
        switch outcome {
        case .state(let s): self = .state(s)
        case .learningBaseline, .insufficientData: self = .learning
        case nil: self = .fresh
        }
    }

    var loreState: LoreState? { if case .state(let s) = self { s } else { nil } }
}

/// A Lore State environment: sky, a motif, and a small planet surface to stand on.
/// Flat, crisp shapes; slow motion that stops with Reduce Motion.
struct LoreSceneView: View {
    let kind: SceneKind
    var groundLevel: CGFloat = 0.82
    /// Where the sky motif (moon, planet) sits, as fractions of the frame.
    var motifAnchor = CGPoint(x: 0.78, y: 0.24)
    var animated = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let live = animated && !reduceMotion
        TimelineView(.animation(minimumInterval: 1 / 20, paused: !live)) { timeline in
            let t = live ? timeline.date.timeIntervalSinceReferenceDate : 0
            Canvas { ctx, size in
                var context = ctx
                SceneRenderer.draw(
                    &context,
                    size: size,
                    kind: kind,
                    groundLevel: groundLevel,
                    motif: motifAnchor,
                    t: t
                )
            }
        }
        .accessibilityHidden(true)
    }
}

enum SceneRenderer {
    private static let starField: [(CGFloat, CGFloat, CGFloat)] = {
        var seed: UInt64 = 0x51F15EED
        func next() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat(seed >> 33) / CGFloat(UInt32.max >> 1)
        }
        return (0..<28).map { _ in (next(), next() * 0.62, 1 + next() * 1.6) }
    }()

    static func draw(_ ctx: inout GraphicsContext, size: CGSize, kind: SceneKind, groundLevel: CGFloat, motif: CGPoint = CGPoint(x: 0.78, y: 0.24), t: Double) {
        let w = size.width, h = size.height
        let st = SceneStyle.forKind(kind)
        let groundY = h * groundLevel

        ctx.fill(Path(CGRect(origin: .zero, size: size)),
                 with: .linearGradient(Gradient(colors: [st.skyTop, st.skyBottom]), startPoint: .zero, endPoint: CGPoint(x: 0, y: groundY)))

        switch kind {
        case .state(.eclipse), .state(.galaxy):
            for s in starField {
                ctx.fill(Path(ellipseIn: CGRect(x: s.0 * w, y: s.1 * h, width: s.2, height: s.2)), with: .color(.white.opacity(0.75)))
            }
        default: break
        }

        switch kind {
        case .state(.eclipse):
            let c = CGPoint(x: w * motif.x, y: h * motif.y), r = w * 0.10
            ctx.stroke(circle(c, r * 1.22), with: .color(st.accent.opacity(0.35)), lineWidth: 1.5)
            ctx.fill(circle(c, r), with: .color(st.accent))
            ctx.fill(circle(CGPoint(x: c.x + r * 0.38, y: c.y - r * 0.12), r * 0.96), with: .color(st.skyTop))
            for (x, y, s) in [(0.14, 0.18, 6.0), (0.3, 0.1, 4.0), (0.6, 0.14, 5.0)] {
                ctx.fill(CharacterRenderer.sparkle(center: CGPoint(x: w * x, y: h * y), radius: s), with: .color(st.accent))
            }
        case .state(.orbit):
            cloud(&ctx, at: CGPoint(x: w * 0.18, y: h * 0.2), scale: w / 380, color: .white.opacity(0.85))
            cloud(&ctx, at: CGPoint(x: w * 0.42, y: h * 0.34), scale: w / 560, color: .white.opacity(0.6))
            let path = CGRect(x: w * 0.08, y: h * 0.12, width: w * 0.84, height: h * 0.36)
            ctx.stroke(Path(ellipseIn: path), with: .color(.white.opacity(0.65)), style: StrokeStyle(lineWidth: 1.5, dash: [2, 6]))
            let a = t * 0.25 + 0.6
            let moon = CGPoint(x: path.midX + cos(a) * path.width / 2, y: path.midY + sin(a) * path.height / 2)
            ctx.fill(circle(moon, 4.5), with: .color(.white))
            let p = CGPoint(x: w * (motif.x + 0.02), y: h * (motif.y - 0.04)), pr = w * 0.065
            ctx.fill(circle(p, pr), with: .color(st.accent))
            var shade = ctx
            shade.clip(to: circle(p, pr))
            shade.fill(circle(CGPoint(x: p.x + pr * 0.45, y: p.y + pr * 0.4), pr), with: .color(Color(hex: 0xE5674A)))
            var ring = Path(ellipseIn: CGRect(x: -pr * 1.8, y: -pr * 0.42, width: pr * 3.6, height: pr * 0.84))
            ring = ring.applying(CGAffineTransform(rotationAngle: -0.3)).applying(CGAffineTransform(translationX: p.x, y: p.y))
            ctx.stroke(ring, with: .color(Color(hex: 0xFFF3D6)), lineWidth: 3)
        case .state(.galaxy):
            let c = CGPoint(x: w * 0.5, y: h * 0.3)
            let spin = t * 0.03
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - w * 0.16, y: c.y - w * 0.05, width: w * 0.32, height: w * 0.1)), with: .color(st.accent.opacity(0.25)))
            for arm in 0..<3 {
                for i in 0..<44 {
                    let f = Double(i) / 44
                    let ang = spin + Double(arm) * 2 * .pi / 3 + f * 4.2
                    let rad = (0.03 + f * 0.46) * Double(w)
                    let pt = CGPoint(x: c.x + CGFloat(cos(ang) * rad), y: c.y + CGFloat(sin(ang) * rad * 0.36))
                    let d = CGFloat(3.8 - f * 2.4)
                    ctx.fill(circle(pt, d / 2 + 0.5), with: .color((i % 4 == 0 ? st.accent : Color.white).opacity(0.95 - f * 0.55)))
                }
            }
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - 11, y: c.y - 5, width: 22, height: 10)), with: .color(st.accent))
            for (x, y, s) in [(0.12, 0.14, 7.0), (0.88, 0.1, 6.0), (0.84, 0.5, 5.0)] {
                ctx.fill(CharacterRenderer.sparkle(center: CGPoint(x: w * x, y: h * y), radius: s), with: .color(.white))
            }
        case .state(.supernova):
            let c = CGPoint(x: w * 0.5, y: groundY - h * 0.3)
            var rays = ctx
            rays.translateBy(x: c.x, y: c.y)
            rays.rotate(by: .radians(t * 0.02))
            let R = max(w, h) * 1.2
            for i in 0..<14 {
                let a0 = Double(i) / 14 * 2 * .pi, a1 = a0 + .pi / 14
                var ray = Path()
                ray.move(to: .zero)
                ray.addLine(to: CGPoint(
                    x: CGFloat(Darwin.cos(a0)) * R,
                    y: CGFloat(Darwin.sin(a0)) * R
                ))

                ray.addLine(to: CGPoint(
                    x: CGFloat(Darwin.cos(a1)) * R,
                    y: CGFloat(Darwin.sin(a1)) * R
                ))

                ray.closeSubpath()
                rays.fill(ray, with: .color(st.accent.opacity(0.28)))
            }
            ctx.fill(circle(c, w * 0.16), with: .color(st.accent.opacity(0.55)))
            let confetti: [(CGFloat, CGFloat, Color)] = [(0.12, 0.16, PL.lime), (0.86, 0.12, .white), (0.2, 0.44, .white), (0.82, 0.4, PL.lime), (0.5, 0.06, Color(hex: 0xFF6FA8))]
            for (x, y, col) in confetti {
                ctx.fill(CharacterRenderer.sparkle(center: CGPoint(x: w * x, y: h * y), radius: 7), with: .color(col))
            }
        case .learning:
            let pts = [CGPoint(x: 0.12, y: 0.24), CGPoint(x: 0.26, y: 0.12), CGPoint(x: 0.42, y: 0.22), CGPoint(x: 0.62, y: 0.1), CGPoint(x: 0.78, y: 0.2), CGPoint(x: 0.9, y: 0.32)]
                .map { CGPoint(x: $0.x * w, y: $0.y * h) }
            // The constellation draws itself in, a line at a time.
            let drawn = t == 0 ? pts.count : 2 + Int(t / 1.2) % (pts.count - 1)
            var line = Path()
            line.addLines(Array(pts.prefix(drawn)))
            ctx.stroke(line, with: .color(st.accent.opacity(0.5)), style: StrokeStyle(lineWidth: 1.4, lineCap: .round, dash: [3, 5]))
            for (i, p) in pts.enumerated() {
                ctx.fill(CharacterRenderer.sparkle(center: p, radius: i < drawn ? 6 : 4), with: .color(st.accent.opacity(i < drawn ? 1 : 0.4)))
            }
        case .fresh:
            ctx.fill(circle(CGPoint(x: w * 0.2, y: h * 0.3), w * 0.07), with: .color(st.accent))
            cloud(&ctx, at: CGPoint(x: w * 0.62, y: h * 0.18), scale: w / 400, color: .white.opacity(0.9))
            cloud(&ctx, at: CGPoint(x: w * 0.84, y: h * 0.36), scale: w / 600, color: .white.opacity(0.7))
        }

        // Planet surface
        let R = w * 1.6
        let center = CGPoint(x: w / 2, y: groundY + R)
        ctx.fill(circle(center, R), with: .color(st.ground))
        ctx.stroke(circle(center, R), with: .color(st.groundRim), lineWidth: 3)
        var craters = ctx
        craters.clip(to: circle(center, R))
        for (x, dy, cw) in [(0.16, 0.06, 0.12), (0.8, 0.09, 0.09), (0.36, 0.14, 0.06)] {
            craters.fill(Path(ellipseIn: CGRect(x: w * x, y: groundY + h * dy, width: w * cw, height: w * cw * 0.32)), with: .color(st.groundRim.opacity(0.7)))
        }
    }

    private static func circle(_ c: CGPoint, _ r: CGFloat) -> Path {
        Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2))
    }

    private static func cloud(_ ctx: inout GraphicsContext, at p: CGPoint, scale s: CGFloat, color: Color) {
        var c = Path()
        c.addRoundedRect(in: CGRect(x: p.x - 40 * s, y: p.y, width: 80 * s, height: 18 * s), cornerSize: CGSize(width: 9 * s, height: 9 * s))
        c.addEllipse(in: CGRect(x: p.x - 26 * s, y: p.y - 12 * s, width: 28 * s, height: 26 * s))
        c.addEllipse(in: CGRect(x: p.x - 6 * s, y: p.y - 20 * s, width: 34 * s, height: 34 * s))
        ctx.fill(c, with: .color(color))
    }
}

/// The mascot standing on its Lore State planet.
struct AvatarScene: View {
    let avatar: AvatarConfiguration
    let outcome: RecapOutcome?
    var characterHeight: CGFloat = 0.62
    var groundLevel: CGFloat = 0.84
    var horizontalPosition: CGFloat = 0.5
    var animated = true
    /// 0...1, lets screens choreograph the character's entrance.
    var entrance: CGFloat = 1
    /// Overrides for moments that aren't a Lore State, like a Liftoff.
    var kindOverride: SceneKind?
    var moodOverride: AvatarMood?
    var motifAnchor = CGPoint(x: 0.78, y: 0.24)

    var body: some View {
        let kind = kindOverride ?? SceneKind(outcome: outcome)
        GeometryReader { geo in
            let side = geo.size.height * characterHeight
            // Feet sit at y = footline / 200 of the character frame; plant them slightly into the surface.
            let footOffset = side * (CharacterRenderer.footline / 200)
            ZStack(alignment: .topLeading) {
                LoreSceneView(kind: kind, groundLevel: groundLevel, motifAnchor: motifAnchor, animated: animated)
                AvatarView(config: avatar, mood: moodOverride ?? .forOutcome(outcome), animated: animated)
                    .frame(width: side, height: side)
                    .offset(x: geo.size.width * horizontalPosition - side / 2,
                            y: geo.size.height * groundLevel - footOffset + side * 0.03 + (1 - entrance) * 24)
                    .opacity(Double(entrance))
            }
        }
        .clipped()
    }
}

/// Small custom mark for a state, used in lists and tags. Shape carries meaning, not just color.
struct StateGlyph: View {
    let outcome: RecapOutcome?
    var size: CGFloat = 18

    var body: some View {
        let st = SceneStyle.forOutcome(outcome)
        Canvas { ctx, sz in
            let c = CGPoint(x: sz.width / 2, y: sz.height / 2), r = sz.width / 2
            let ink = outcome == nil ? PL.inkFaint : st.mark
            switch outcome {
            case .state(.eclipse):
                var moon = ctx
                let disc = Path(ellipseIn: CGRect(x: c.x - r * 0.8, y: c.y - r * 0.8, width: r * 1.6, height: r * 1.6))
                moon.fill(disc, with: .color(ink))
                moon.blendMode = .destinationOut
                moon.fill(Path(ellipseIn: CGRect(x: c.x - r * 0.4, y: c.y - r * 1.0, width: r * 1.6, height: r * 1.6)), with: .color(.black))
            case .state(.orbit):
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - r * 0.42, y: c.y - r * 0.42, width: r * 0.84, height: r * 0.84)), with: .color(ink))
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r * 0.95, y: c.y - r * 0.32, width: r * 1.9, height: r * 0.64)), with: .color(ink), lineWidth: max(1.2, r * 0.16))
            case .state(.galaxy):
                ctx.fill(CharacterRenderer.sparkle(center: c, radius: r * 0.95), with: .color(ink))
            case .state(.supernova):
                ctx.fill(CharacterRenderer.starPath(center: c, radius: r * 0.98, rotation: 0), with: .color(ink))
            case .learningBaseline, .insufficientData:
                let pts = [CGPoint(x: c.x - r * 0.7, y: c.y + r * 0.5), CGPoint(x: c.x, y: c.y - r * 0.7), CGPoint(x: c.x + r * 0.7, y: c.y + r * 0.4)]
                var l = Path(); l.addLines(pts)
                ctx.stroke(l, with: .color(ink.opacity(0.6)), lineWidth: max(1, r * 0.12))
                for p in pts { ctx.fill(Path(ellipseIn: CGRect(x: p.x - r * 0.22, y: p.y - r * 0.22, width: r * 0.44, height: r * 0.44)), with: .color(ink)) }
            case nil:
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r * 0.75, y: c.y - r * 0.75, width: r * 1.5, height: r * 1.5)), with: .color(ink), style: StrokeStyle(lineWidth: max(1.2, r * 0.16), dash: [2, 2.5]))
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

#Preview("Scenes") {
    ScrollView {
        VStack(spacing: 12) {
            ForEach([RecapOutcome.state(.eclipse), .state(.orbit), .state(.galaxy), .state(.supernova), .learningBaseline(have: 2, need: 5)], id: \.label) { o in
                AvatarScene(avatar: .init(), outcome: o).frame(height: 300).clipShape(RoundedRectangle(cornerRadius: 28))
            }
        }
        .padding()
    }
}
