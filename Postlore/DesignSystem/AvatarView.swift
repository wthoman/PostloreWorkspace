import SwiftUI

/// Expression + pose, driven by Lore State. Eclipse is calm and supported, never sad or hurt.
enum AvatarMood: String, CaseIterable {
    case calm, steady, happy, starstruck, curious

    static func forOutcome(_ outcome: RecapOutcome?) -> AvatarMood {
        switch outcome?.loreState {
        case .eclipse: .calm
        case .orbit: .steady
        case .galaxy: .happy
        case .supernova: .starstruck
        case nil: .curious
        }
    }

    var description: String {
        switch self {
        case .calm: "sitting calmly with a small lantern"
        case .steady: "giving a relaxed wave"
        case .happy: "smiling with its arms up"
        case .starstruck: "jumping with excitement"
        case .curious: "thinking, curious"
        }
    }
}

/// Tonal palette for the character. Contours use a deep tone of the body color, not black.
struct CharacterPalette {
    let base: Color
    let shade: Color
    let light: Color
    let line: Color

    static func forColor(_ c: AvatarColor) -> CharacterPalette {
        switch c {
        case .purple: CharacterPalette(base: Color(hex: 0x9573F5), shade: Color(hex: 0x7553DB), light: Color(hex: 0xBBA6FF), line: Color(hex: 0x3A2475))
        case .grape: CharacterPalette(base: Color(hex: 0x7158E3), shade: Color(hex: 0x553DC4), light: Color(hex: 0x9C8AF5), line: Color(hex: 0x271A6E))
        case .orchid: CharacterPalette(base: Color(hex: 0xC97DE8), shade: Color(hex: 0xA65ACB), light: Color(hex: 0xE6ACF7), line: Color(hex: 0x5B2273))
        case .lilac: CharacterPalette(base: Color(hex: 0xB3A2F4), shade: Color(hex: 0x907DDC), light: Color(hex: 0xD8CDFF), line: Color(hex: 0x41347C))
        case .ice: CharacterPalette(base: Color(hex: 0x7DB1EF), shade: Color(hex: 0x5A8DD5), light: Color(hex: 0xB3D3FA), line: Color(hex: 0x21426F))
        }
    }
}

/// Postlore's mascot: a hand-authored vector character with state-specific poses.
struct AvatarView: View {
    var config: AvatarConfiguration
    var mood: AvatarMood = .steady
    var animated: Bool = true
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        let live = animated && !reduceMotion
        TimelineView(.animation(minimumInterval: 1 / 30, paused: !live)) { timeline in
            let t = live ? timeline.date.timeIntervalSinceReferenceDate : 0
            Canvas { ctx, size in
                CharacterRenderer.draw(&ctx, size: size, config: config, mood: mood, t: t)
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Your co-pilot, \(mood.description)\(config.accessory == .none ? "" : ", wearing a \(config.accessory.title.lowercased())")")
        .accessibilityAddTraits(.isImage)
    }
}

/// Draws in a 200×200 artboard. Feet rest on y = 178 so scenes can ground the character.
enum CharacterRenderer {
    static let footline: CGFloat = 178
    private static let eyeInk = Color(hex: 0x1E1833)
    private static let blush = Color(hex: 0xFF8FB8)

    struct Arm { let start: CGPoint; let control: CGPoint; let end: CGPoint; let front: Bool }

    static func draw(_ ctx: inout GraphicsContext, size: CGSize, config: AvatarConfiguration, mood: AvatarMood, t: Double) {
        let s = min(size.width, size.height) / 200
        ctx.translateBy(x: (size.width - 200 * s) / 2, y: (size.height - 200 * s) / 2)
        ctx.scaleBy(x: s, y: s)
        let p = CharacterPalette.forColor(config.color)

        // Gentle breathing, anchored at the feet. Supernova sits a little higher: it's mid-jump.
        let breath = 1 + sin(t * 1.6) * 0.012
        let lift: CGFloat = mood == .starstruck ? -10 : 0

        // Contact shadow stays on the ground; it narrows when the character is airborne.
        let shadowW: CGFloat = mood == .starstruck ? 70 : 96
        ctx.fill(Path(ellipseIn: CGRect(x: 100 - shadowW / 2, y: footline - 5, width: shadowW, height: 10)),
                 with: .color(Color.black.opacity(mood == .starstruck ? 0.12 : 0.18)))

        var c = ctx
        c.translateBy(x: 100, y: footline + lift)
        c.scaleBy(x: 2 - breath, y: breath)
        c.translateBy(x: -100, y: -footline)

        let arms = pose(mood, t: t)
        if config.accessory == .antenna { drawAntenna(&c, p: p) }
        for arm in arms where !arm.front { drawArm(&c, arm, p: p) }
        drawBody(&c, p: p)
        drawClothing(&c, config.clothing, p: p)
        drawFace(&c, mood: mood, p: p, t: t, eyeStyle: config.eyeStyle, mouthStyle: config.mouthStyle)
        drawAccessory(&c, config.accessory, p: p)
        for arm in arms where arm.front { drawArm(&c, arm, p: p) }
        if mood == .calm { drawLantern(&c, t: t) }
        if mood == .starstruck { drawSparkles(&c, t: t) }
    }

    // MARK: Body

    static func bodyPath() -> Path {
        var b = Path()
        b.move(to: CGPoint(x: 40, y: 158))
        b.addCurve(to: CGPoint(x: 100, y: 38), control1: CGPoint(x: 28, y: 100), control2: CGPoint(x: 42, y: 38))
        b.addCurve(to: CGPoint(x: 160, y: 158), control1: CGPoint(x: 158, y: 38), control2: CGPoint(x: 172, y: 100))
        // Scalloped hem: four rounded toes.
        let xs: [CGFloat] = [160, 130, 100, 70, 40]
        for i in 0..<4 {
            let a = xs[i], z = xs[i + 1], w = a - z
            b.addCurve(to: CGPoint(x: z, y: 158),
                       control1: CGPoint(x: a + 1, y: footline + 2),
                       control2: CGPoint(x: z + w * 0.08, y: footline + 2))
        }
        b.closeSubpath()
        return b
    }

    private static func drawBody(_ ctx: inout GraphicsContext, p: CharacterPalette) {
        let body = bodyPath()
        // Cel shading: shadow everywhere, then the lit form from the upper left.
        // Glossy volume: light from the upper left, rolling into a deep shade at the far edge.
        ctx.fill(body, with: .radialGradient(Gradient(stops: [
            .init(color: p.light, location: 0),
            .init(color: p.base, location: 0.42),
            .init(color: p.shade, location: 0.86),
            .init(color: p.line.opacity(0.9), location: 1.1),
        ]), center: CGPoint(x: 78, y: 70), startRadius: 4, endRadius: 150))
        var lit = ctx
        lit.clip(to: body)
        // Bounce light along the lower right rim.
        var rim = Path()
        rim.move(to: CGPoint(x: 150, y: 96))
        rim.addCurve(to: CGPoint(x: 150, y: 158), control1: CGPoint(x: 158, y: 116), control2: CGPoint(x: 158, y: 140))
        lit.stroke(rim, with: .color(Color(hex: 0xF3B8FF).opacity(0.55)), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        // Toe separations, drawn as soft tonal grooves.
        for x in [CGFloat(130), 100, 70] {
            var g = Path()
            g.move(to: CGPoint(x: x, y: 150))
            g.addQuadCurve(to: CGPoint(x: x, y: 166), control: CGPoint(x: x - 1, y: 159))
            lit.stroke(g, with: .color(p.shade), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
        }
        // Highlight and specular.
        var hl = Path()
        hl.move(to: CGPoint(x: 54, y: 80))
        hl.addCurve(to: CGPoint(x: 90, y: 50), control1: CGPoint(x: 56, y: 62), control2: CGPoint(x: 72, y: 52))
        hl.addCurve(to: CGPoint(x: 63, y: 86), control1: CGPoint(x: 74, y: 58), control2: CGPoint(x: 64, y: 70))
        hl.closeSubpath()
        lit.fill(hl, with: .color(.white.opacity(0.55)))
        lit.fill(Path(ellipseIn: CGRect(x: 94, y: 48, width: 12, height: 7)), with: .color(.white.opacity(0.85)))
        ctx.stroke(body, with: .color(p.line), style: StrokeStyle(lineWidth: 3, lineJoin: .round))
    }

    // MARK: Clothing

    private static func drawClothing(_ ctx: inout GraphicsContext, _ clothing: AvatarClothing, p: CharacterPalette) {
        switch clothing {
        case .none:
            return
        case .hoodie:
            // A hood and torso garment
            let torso = Path(roundedRect: CGRect(x: 50, y: 86, width: 100, height: 60), cornerRadius: 16, style: .continuous)
            ctx.fill(torso, with: .color(Color(hex: 0x6B7EFF)))
            ctx.stroke(torso, with: .color(p.line), lineWidth: 2.6)
            let hood = Path(roundedRect: CGRect(x: 64, y: 58, width: 72, height: 40), cornerRadius: 18, style: .continuous)
            ctx.stroke(hood, with: .color(p.line), lineWidth: 2.2)
        case .graphicTee:
            let tee = Path(roundedRect: CGRect(x: 56, y: 92, width: 88, height: 52), cornerRadius: 12, style: .continuous)
            ctx.fill(tee, with: .color(Color(hex: 0xFFFFFF)))
            ctx.stroke(tee, with: .color(p.line), lineWidth: 2.2)
            ctx.fill(starPath(center: CGPoint(x: 100, y: 116), radius: 7, rotation: 0), with: .color(PL.violet))
        case .varsityJacket:
            let jacket = Path(roundedRect: CGRect(x: 54, y: 86, width: 92, height: 64), cornerRadius: 14, style: .continuous)
            ctx.fill(jacket, with: .color(Color(hex: 0xFF8FD3)))
            ctx.stroke(jacket, with: .color(p.line), lineWidth: 2.6)
            ctx.stroke(Path(roundedRect: CGRect(x: 54, y: 86, width: 92, height: 64), cornerRadius: 14, style: .continuous), with: .color(Color.white.opacity(0.4)), lineWidth: 3)
        case .babyTee:
            let tee = Path(roundedRect: CGRect(x: 60, y: 98, width: 80, height: 44), cornerRadius: 10, style: .continuous)
            ctx.fill(tee, with: .color(Color(hex: 0xFFD27A)))
            ctx.stroke(tee, with: .color(p.line), lineWidth: 2.2)
        case .zipUp:
            let zip = Path(roundedRect: CGRect(x: 56, y: 90, width: 88, height: 58), cornerRadius: 12, style: .continuous)
            ctx.fill(zip, with: .color(Color(hex: 0xB3D3FA)))
            ctx.stroke(zip, with: .color(p.line), lineWidth: 2.2)
            var seam = Path(); seam.move(to: CGPoint(x: 100, y: 90)); seam.addLine(to: CGPoint(x: 100, y: 148))
            ctx.stroke(seam, with: .color(p.line), lineWidth: 2)
        case .spaceSuit:
            let suit = Path(roundedRect: CGRect(x: 48, y: 84, width: 104, height: 70), cornerRadius: 18, style: .continuous)
            ctx.fill(suit, with: .color(Color(hex: 0xE7DEFF)))
            ctx.stroke(suit, with: .color(p.line), lineWidth: 2.6)
            ctx.fill(Path(ellipseIn: CGRect(x: 86, y: 106, width: 28, height: 20)), with: .color(PL.sky))
        case .pufferVest:
            let vest = Path(roundedRect: CGRect(x: 58, y: 92, width: 84, height: 50), cornerRadius: 12, style: .continuous)
            ctx.fill(vest, with: .color(Color(hex: 0xFFCB3D)))
            ctx.stroke(vest, with: .color(p.line), lineWidth: 2.4)
            for y in stride(from: 104, through: 132, by: 12) {
                ctx.stroke(Path(CGRect(x: 60, y: CGFloat(y), width: 80, height: 0)), with: .color(p.line.opacity(0.5)), lineWidth: 2)
            }
        case .tennisDress:
            let bodice = Path(roundedRect: CGRect(x: 60, y: 90, width: 80, height: 46), cornerRadius: 12, style: .continuous)
            ctx.fill(bodice, with: .color(Color(hex: 0xFFFFFF)))
            ctx.stroke(bodice, with: .color(p.line), lineWidth: 2.2)
            var skirt = Path(); skirt.move(to: CGPoint(x: 60, y: 134)); skirt.addQuadCurve(to: CGPoint(x: 140, y: 134), control: CGPoint(x: 100, y: 156))
            ctx.stroke(skirt, with: .color(p.line), lineWidth: 2)
        case .oversizedSweater:
            let sw = Path(roundedRect: CGRect(x: 48, y: 86, width: 104, height: 68), cornerRadius: 18, style: .continuous)
            ctx.fill(sw, with: .color(Color(hex: 0xB9DE1E)))
            ctx.stroke(sw, with: .color(p.line), lineWidth: 2.6)
        }
    }

    // MARK: Arms

    private static func pose(_ mood: AvatarMood, t: Double) -> [Arm] {
        let sway = CGFloat(sin(t * 1.3)) * 2.5
        switch mood {
        case .calm:
            return [Arm(start: CGPoint(x: 62, y: 146), control: CGPoint(x: 70, y: 166), end: CGPoint(x: 90, y: 160), front: true),
                    Arm(start: CGPoint(x: 140, y: 146), control: CGPoint(x: 132, y: 166), end: CGPoint(x: 112, y: 160), front: true)]
        case .steady:
            return [Arm(start: CGPoint(x: 52, y: 126), control: CGPoint(x: 36, y: 140), end: CGPoint(x: 38, y: 160), front: false),
                    Arm(start: CGPoint(x: 148, y: 118), control: CGPoint(x: 176, y: 112), end: CGPoint(x: 172 + sway, y: 82), front: false)]
        case .happy:
            return [Arm(start: CGPoint(x: 52, y: 118), control: CGPoint(x: 28, y: 110), end: CGPoint(x: 30 - sway, y: 80), front: false),
                    Arm(start: CGPoint(x: 148, y: 118), control: CGPoint(x: 172, y: 110), end: CGPoint(x: 170 + sway, y: 80), front: false)]
        case .starstruck:
            return [Arm(start: CGPoint(x: 50, y: 120), control: CGPoint(x: 26, y: 112), end: CGPoint(x: 18, y: 70), front: false),
                    Arm(start: CGPoint(x: 150, y: 120), control: CGPoint(x: 174, y: 112), end: CGPoint(x: 182, y: 70), front: false)]
        case .curious:
            return [Arm(start: CGPoint(x: 52, y: 126), control: CGPoint(x: 38, y: 142), end: CGPoint(x: 40, y: 160), front: false),
                    Arm(start: CGPoint(x: 148, y: 140), control: CGPoint(x: 146, y: 156), end: CGPoint(x: 124, y: 140), front: true)]
        }
    }

    private static func drawArm(_ ctx: inout GraphicsContext, _ arm: Arm, p: CharacterPalette) {
        var path = Path()
        path.move(to: arm.start)
        path.addQuadCurve(to: arm.end, control: arm.control)
        ctx.stroke(path, with: .color(p.line), style: StrokeStyle(lineWidth: 18, lineCap: .round))
        ctx.stroke(path, with: .color(p.base), style: StrokeStyle(lineWidth: 12, lineCap: .round))
        // A thin lit edge along the arm.
        var edge = Path()
        edge.move(to: CGPoint(x: arm.start.x, y: arm.start.y - 2))
        edge.addQuadCurve(to: CGPoint(x: arm.end.x, y: arm.end.y - 2), control: CGPoint(x: arm.control.x, y: arm.control.y - 2))
        ctx.stroke(edge, with: .color(p.light.opacity(0.8)), style: StrokeStyle(lineWidth: 3, lineCap: .round))
    }

    // MARK: Face

    private static func drawFace(_ ctx: inout GraphicsContext, mood: AvatarMood, p: CharacterPalette, t: Double, eyeStyle: AvatarEyeStyle?, mouthStyle: AvatarMouthStyle?) {
        // If explicit styles are provided, draw those; else fall back to mood-based rendering.
        if eyeStyle != nil || mouthStyle != nil {
            drawEyes(&ctx, style: eyeStyle, p: p, t: t)
            drawMouth(&ctx, style: mouthStyle, p: p)
            return
        }
        // Fallback to existing mood-driven face
        let blinking = t > 0 && t.truncatingRemainder(dividingBy: 4.6) < 0.12
        let eyes = [CGPoint(x: 82, y: 94), CGPoint(x: 120, y: 94)]

        // Cheeks
        for (i, e) in eyes.enumerated() {
            let x = e.x + (i == 0 ? -13 : 13)
            ctx.fill(Path(ellipseIn: CGRect(x: x - 9, y: 110, width: 18, height: 9)), with: .color(blush.opacity(0.55)))
        }

        for (i, e) in eyes.enumerated() {
            if mood == .happy || blinking {
                var arc = Path()
                arc.move(to: CGPoint(x: e.x - 9, y: e.y + 3))
                arc.addQuadCurve(to: CGPoint(x: e.x + 9, y: e.y + 3), control: CGPoint(x: e.x, y: blinking && mood != .happy ? e.y + 8 : e.y - 9))
                ctx.stroke(arc, with: .color(eyeInk), style: StrokeStyle(lineWidth: 4, lineCap: .round))
                continue
            }
            let h: CGFloat = mood == .curious ? 27 : 24
            let w: CGFloat = mood == .curious ? 20 : 18
            let rect = CGRect(x: e.x - w / 2, y: e.y - h / 2, width: w, height: h)
            let eye = Path(ellipseIn: rect)
            ctx.fill(eye, with: .color(eyeInk))
            if mood == .starstruck {
                ctx.fill(starPath(center: CGPoint(x: e.x, y: e.y - 1), radius: 7.5, rotation: 0), with: .color(Color(hex: 0xFFE27A)))
            } else {
                ctx.fill(Path(ellipseIn: CGRect(x: e.x - 6, y: e.y - 9, width: 8, height: 9)), with: .color(.white))
                ctx.fill(Path(ellipseIn: CGRect(x: e.x + 2, y: e.y + 3, width: 4, height: 4)), with: .color(.white.opacity(0.85)))
            }
            // Lids: a body-colored curve settling over the top of the eye.
            let lid: CGFloat = mood == .calm ? 0.34 : mood == .steady ? 0.26 : 0
            if lid > 0 {
                var lc = ctx
                lc.clip(to: eye)
                var shape = Path()
                let y = rect.minY + rect.height * lid
                shape.move(to: CGPoint(x: rect.minX - 2, y: rect.minY - 2))
                shape.addLine(to: CGPoint(x: rect.maxX + 2, y: rect.minY - 2))
                shape.addLine(to: CGPoint(x: rect.maxX + 2, y: y))
                shape.addQuadCurve(to: CGPoint(x: rect.minX - 2, y: y), control: CGPoint(x: e.x, y: y + 5))
                shape.closeSubpath()
                lc.fill(shape, with: .color(p.base))
                var edge = Path()
                edge.move(to: CGPoint(x: rect.maxX + 2, y: y))
                edge.addQuadCurve(to: CGPoint(x: rect.minX - 2, y: y), control: CGPoint(x: e.x, y: y + 5))
                lc.stroke(edge, with: .color(p.line), lineWidth: 2.6)
            }
            // Brows carry most of the expression.
            var brow = Path()
            let by = e.y - 20
            let dir: CGFloat = i == 0 ? -1 : 1
            switch mood {
            case .curious:
                brow.move(to: CGPoint(x: e.x - 7, y: by + (i == 1 ? -4 : 0)))
                brow.addQuadCurve(to: CGPoint(x: e.x + 7, y: by + (i == 1 ? -4 : 0)), control: CGPoint(x: e.x, y: by - 6))
            case .calm:
                // Soft, slightly raised brows: settled and content, not stern.
                brow.move(to: CGPoint(x: e.x - 6, y: by - 1 - dir * 1.5))
                brow.addQuadCurve(to: CGPoint(x: e.x + 6, y: by - 1 + dir * 1.5), control: CGPoint(x: e.x, y: by - 5))
            case .starstruck:
                brow.move(to: CGPoint(x: e.x - 7, y: by - 3))
                brow.addQuadCurve(to: CGPoint(x: e.x + 7, y: by - 3), control: CGPoint(x: e.x, y: by - 9))
            default:
                brow.move(to: CGPoint(x: e.x - 6, y: by))
                brow.addQuadCurve(to: CGPoint(x: e.x + 6, y: by), control: CGPoint(x: e.x, y: by - 4))
            }
            ctx.stroke(brow, with: .color(p.line), style: StrokeStyle(lineWidth: 3, lineCap: .round))
        }
        drawMouth(&ctx, mood: mood, p: p)
    }

    private static func drawEyes(_ ctx: inout GraphicsContext, style: AvatarEyeStyle?, p: CharacterPalette, t: Double) {
        let centers = [CGPoint(x: 82, y: 94), CGPoint(x: 120, y: 94)]
        guard let style else { return }
        switch style {
        case .sleepy:
            for e in centers { var arc = Path(); arc.move(to: CGPoint(x: e.x - 9, y: e.y + 3)); arc.addQuadCurve(to: CGPoint(x: e.x + 9, y: e.y + 3), control: CGPoint(x: e.x, y: e.y + 8)); ctx.stroke(arc, with: .color(eyeInk), style: StrokeStyle(lineWidth: 4, lineCap: .round)) }
        case .happy, .closedSmiling:
            for e in centers { var arc = Path(); arc.move(to: CGPoint(x: e.x - 9, y: e.y + 3)); arc.addQuadCurve(to: CGPoint(x: e.x + 9, y: e.y + 3), control: CGPoint(x: e.x, y: e.y - 9)); ctx.stroke(arc, with: .color(eyeInk), style: StrokeStyle(lineWidth: 4, lineCap: .round)) }
        case .sparkly:
            for e in centers { ctx.fill(sparkle(center: e, radius: 9), with: .color(Color(hex: 0xFFE27A))) }
        case .star:
            for e in centers { ctx.fill(starPath(center: e, radius: 7.5, rotation: 0), with: .color(Color(hex: 0xFFE27A))) }
        case .heart:
            for e in centers { var heart = Path(); heart.addRoundedRect(in: CGRect(x: e.x - 6, y: e.y - 6, width: 12, height: 12), cornerSize: CGSize(width: 6, height: 6)); ctx.fill(heart, with: .color(PL.pink)) }
        case .sideEye:
            for (i, e) in centers.enumerated() { let dir: CGFloat = i == 0 ? -1 : 1; let rect = CGRect(x: e.x - 9, y: e.y - 10, width: 18, height: 20); ctx.fill(Path(ellipseIn: rect), with: .color(eyeInk)); ctx.fill(Path(ellipseIn: CGRect(x: e.x + 2 * dir, y: e.y + 2, width: 5, height: 5)), with: .color(.white)) }
        case .confident:
            for e in centers { let rect = CGRect(x: e.x - 9, y: e.y - 10, width: 18, height: 20); ctx.fill(Path(ellipseIn: rect), with: .color(eyeInk)) }
        case .sad:
            for e in centers { var arc = Path(); arc.move(to: CGPoint(x: e.x - 9, y: e.y + 5)); arc.addQuadCurve(to: CGPoint(x: e.x + 9, y: e.y + 5), control: CGPoint(x: e.x, y: e.y + 0)); ctx.stroke(arc, with: .color(eyeInk), style: StrokeStyle(lineWidth: 4, lineCap: .round)) }
        case .angry:
            for (i, e) in centers.enumerated() { let by = e.y - 20; var brow = Path(); brow.move(to: CGPoint(x: e.x - 9, y: by - (i == 0 ? -3 : 3))); brow.addQuadCurve(to: CGPoint(x: e.x + 9, y: by + (i == 0 ? 3 : -3)), control: CGPoint(x: e.x, y: by - 6)); ctx.stroke(brow, with: .color(eyeInk), style: StrokeStyle(lineWidth: 3, lineCap: .round)) }
        }
    }

    private static func drawMouth(_ ctx: inout GraphicsContext, style: AvatarMouthStyle?, p: CharacterPalette) {
        let cx: CGFloat = 101, cy: CGFloat = 116
        guard let style else { return }
        switch style {
        case .softSmile:
            var m = Path(); m.move(to: CGPoint(x: cx - 7, y: cy - 1)); m.addQuadCurve(to: CGPoint(x: cx + 7, y: cy - 1), control: CGPoint(x: cx, y: cy + 6)); ctx.stroke(m, with: .color(eyeInk), style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
        case .bigSmile:
            var m = Path(); m.move(to: CGPoint(x: cx - 10, y: cy - 3)); m.addCurve(to: CGPoint(x: cx + 10, y: cy - 3), control1: CGPoint(x: cx - 8, y: cy + 12), control2: CGPoint(x: cx + 8, y: cy + 12)); m.closeSubpath(); ctx.fill(m, with: .color(eyeInk))
        case .smirk:
            var m = Path(); m.move(to: CGPoint(x: cx - 8, y: cy - 1)); m.addQuadCurve(to: CGPoint(x: cx + 9, y: cy - 3), control: CGPoint(x: cx + 2, y: cy + 7)); ctx.stroke(m, with: .color(eyeInk), style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
        case .openHappy:
            let r = CGRect(x: cx - 6, y: cy - 4, width: 12, height: 13); ctx.fill(Path(ellipseIn: r), with: .color(eyeInk))
        case .surprised:
            ctx.fill(Path(ellipseIn: CGRect(x: cx - 4, y: cy - 6, width: 8, height: 12)), with: .color(eyeInk))
        case .pout:
            var m = Path(); m.move(to: CGPoint(x: cx - 6, y: cy)); m.addQuadCurve(to: CGPoint(x: cx + 6, y: cy), control: CGPoint(x: cx, y: cy + 6)); ctx.stroke(m, with: .color(eyeInk), style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
        case .wavyWorried:
            var m = Path(); m.move(to: CGPoint(x: cx - 8, y: cy)); m.addQuadCurve(to: CGPoint(x: cx - 2, y: cy + 2), control: CGPoint(x: cx - 6, y: cy + 4)); m.addQuadCurve(to: CGPoint(x: cx + 4, y: cy - 2), control: CGPoint(x: cx, y: cy - 6)); m.addQuadCurve(to: CGPoint(x: cx + 8, y: cy), control: CGPoint(x: cx + 6, y: cy + 4)); ctx.stroke(m, with: .color(eyeInk), style: StrokeStyle(lineWidth: 2.4, lineCap: .round))
        case .laughing:
            var m = Path(); m.move(to: CGPoint(x: cx - 10, y: cy - 3)); m.addCurve(to: CGPoint(x: cx + 10, y: cy - 3), control1: CGPoint(x: cx - 8, y: cy + 12), control2: CGPoint(x: cx + 8, y: cy + 12)); m.closeSubpath(); ctx.fill(m, with: .color(eyeInk))
        }
    }

    private static func drawMouth(_ ctx: inout GraphicsContext, mood: AvatarMood, p: CharacterPalette) {
        let cx: CGFloat = 101, cy: CGFloat = 116
        switch mood {
        case .calm:
            var m = Path()
            m.move(to: CGPoint(x: cx - 7, y: cy - 1))
            m.addQuadCurve(to: CGPoint(x: cx + 7, y: cy - 1), control: CGPoint(x: cx, y: cy + 6))
            ctx.stroke(m, with: .color(eyeInk), style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
        case .steady:
            var m = Path()
            m.move(to: CGPoint(x: cx - 8, y: cy - 1))
            m.addQuadCurve(to: CGPoint(x: cx + 9, y: cy - 3), control: CGPoint(x: cx + 2, y: cy + 7))
            ctx.stroke(m, with: .color(eyeInk), style: StrokeStyle(lineWidth: 2.8, lineCap: .round))
        case .happy:
            var m = Path()
            m.move(to: CGPoint(x: cx - 10, y: cy - 3))
            m.addCurve(to: CGPoint(x: cx + 10, y: cy - 3), control1: CGPoint(x: cx - 8, y: cy + 12), control2: CGPoint(x: cx + 8, y: cy + 12))
            m.closeSubpath()
            ctx.fill(m, with: .color(eyeInk))
            var tc = ctx
            tc.clip(to: m)
            tc.fill(Path(ellipseIn: CGRect(x: cx - 6, y: cy + 2, width: 12, height: 8)), with: .color(blush))
        case .starstruck:
            let r = CGRect(x: cx - 6, y: cy - 4, width: 12, height: 13)
            ctx.fill(Path(ellipseIn: r), with: .color(eyeInk))
            var tc = ctx
            tc.clip(to: Path(ellipseIn: r))
            tc.fill(Path(ellipseIn: CGRect(x: cx - 5, y: cy + 3, width: 10, height: 7)), with: .color(blush))
        case .curious:
            ctx.fill(Path(ellipseIn: CGRect(x: cx - 3.5, y: cy - 2, width: 7, height: 7)), with: .color(eyeInk))
        }
    }

    // MARK: Accessories

    private static let cream = Color(hex: 0xFFF6E6)
    private static let creamShade = Color(hex: 0xE5D9C3)

    private static func drawAccessory(_ ctx: inout GraphicsContext, _ a: AvatarAccessory, p: CharacterPalette) {
        switch a {
        case .headphones:
            var band = Path()
            band.move(to: CGPoint(x: 46, y: 96))
            band.addCurve(to: CGPoint(x: 154, y: 96), control1: CGPoint(x: 44, y: 22), control2: CGPoint(x: 156, y: 22))
            ctx.stroke(band, with: .color(p.line), style: StrokeStyle(lineWidth: 11, lineCap: .round))
            ctx.stroke(band, with: .color(cream), style: StrokeStyle(lineWidth: 6, lineCap: .round))
            for (x, flip) in [(CGFloat(42), false), (158, true)] {
                let cup = Path(roundedRect: CGRect(x: x - 11, y: 82, width: 22, height: 34), cornerRadius: 10, style: .continuous)
                ctx.fill(cup, with: .color(cream))
                var sc = ctx
                sc.clip(to: cup)
                sc.fill(Path(CGRect(x: flip ? x - 11 : x + 2, y: 82, width: 9, height: 34)), with: .color(creamShade))
                ctx.stroke(cup, with: .color(p.line), lineWidth: 2.8)
                ctx.fill(Path(ellipseIn: CGRect(x: x - 3, y: 95, width: 6, height: 6)), with: .color(PL.lime))
            }
        case .cap:
            var dome = Path()
            dome.move(to: CGPoint(x: 52, y: 66))
            dome.addCurve(to: CGPoint(x: 148, y: 66), control1: CGPoint(x: 56, y: 22), control2: CGPoint(x: 144, y: 22))
            dome.addQuadCurve(to: CGPoint(x: 52, y: 66), control: CGPoint(x: 100, y: 74))
            ctx.fill(dome, with: .color(PL.lime))
            var brim = Path()
            brim.move(to: CGPoint(x: 112, y: 64))
            brim.addQuadCurve(to: CGPoint(x: 170, y: 70), control: CGPoint(x: 150, y: 58))
            brim.addQuadCurve(to: CGPoint(x: 116, y: 72), control: CGPoint(x: 146, y: 78))
            brim.closeSubpath()
            ctx.fill(brim, with: .color(Color(hex: 0xB9DE1E)))
            ctx.stroke(brim, with: .color(p.line), style: StrokeStyle(lineWidth: 2.6, lineJoin: .round))
            ctx.stroke(dome, with: .color(p.line), style: StrokeStyle(lineWidth: 2.6, lineJoin: .round))
            ctx.fill(starPath(center: CGPoint(x: 100, y: 48), radius: 7, rotation: 0), with: .color(p.line))
        case .starClip:
            let star = starPath(center: CGPoint(x: 140, y: 50), radius: 12, rotation: 0.2)
            ctx.fill(star, with: .color(Color(hex: 0xFFD23F)))
            ctx.stroke(star, with: .color(p.line), style: StrokeStyle(lineWidth: 2.4, lineJoin: .round))
        case .helmet:
            let bubble = Path(ellipseIn: CGRect(x: 16, y: 16, width: 168, height: 150))
            ctx.fill(bubble, with: .color(Color.white.opacity(0.14)))
            ctx.stroke(bubble, with: .color(Color.white.opacity(0.9)), lineWidth: 3)
            var glare = Path()
            glare.addArc(center: CGPoint(x: 100, y: 87), radius: 64, startAngle: .degrees(205), endAngle: .degrees(240), clockwise: false)
            ctx.stroke(glare, with: .color(.white), style: StrokeStyle(lineWidth: 5, lineCap: .round))
        case .none, .antenna:
            break
        }
    }

    private static func drawAntenna(_ ctx: inout GraphicsContext, p: CharacterPalette) {
        var stalk = Path()
        stalk.move(to: CGPoint(x: 104, y: 36))
        stalk.addQuadCurve(to: CGPoint(x: 120, y: 10), control: CGPoint(x: 104, y: 16))
        ctx.stroke(stalk, with: .color(p.line), style: StrokeStyle(lineWidth: 4, lineCap: .round))
        ctx.stroke(Path(ellipseIn: CGRect(x: 109, y: -2, width: 22, height: 22)), with: .color(PL.lime.opacity(0.5)), lineWidth: 3)
        let bulb = Path(ellipseIn: CGRect(x: 113, y: 2, width: 14, height: 14))
        ctx.fill(bulb, with: .color(PL.lime))
        ctx.stroke(bulb, with: .color(p.line), lineWidth: 2.4)
    }

    // MARK: Props

    private static func drawLantern(_ ctx: inout GraphicsContext, t: Double) {
        let c = CGPoint(x: 101, y: 156)
        let flicker = 1 + CGFloat(sin(t * 5)) * 0.04
        for (r, o) in [(CGFloat(30), 0.10), (22, 0.16)] {
            let rr = r * flicker
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - rr, y: c.y - rr, width: rr * 2, height: rr * 2)), with: .color(Color(hex: 0xFFD27A).opacity(o)))
        }
        let line = Color(hex: 0x3B2A1A)
        var handle = Path()
        handle.addArc(center: CGPoint(x: c.x, y: c.y - 10), radius: 7, startAngle: .degrees(180), endAngle: .degrees(0), clockwise: false)
        ctx.stroke(handle, with: .color(line), lineWidth: 2.4)
        let glass = Path(roundedRect: CGRect(x: c.x - 9, y: c.y - 10, width: 18, height: 20), cornerRadius: 6)
        ctx.fill(glass, with: .color(Color(hex: 0xFFE7A6)))
        ctx.fill(Path(ellipseIn: CGRect(x: c.x - 4, y: c.y - 4, width: 8, height: 10)), with: .color(Color(hex: 0xFFB648)))
        ctx.stroke(glass, with: .color(line), lineWidth: 2.4)
        ctx.fill(Path(roundedRect: CGRect(x: c.x - 11, y: c.y + 9, width: 22, height: 5), cornerRadius: 2), with: .color(line))
    }

    private static func drawSparkles(_ ctx: inout GraphicsContext, t: Double) {
        let spots: [(CGFloat, CGFloat, CGFloat)] = [(24, 40, 7), (178, 34, 8), (186, 120, 5), (14, 118, 5)]
        for (i, s) in spots.enumerated() {
            let pulse = t == 0 ? 1 : 0.8 + 0.2 * CGFloat(sin(t * 2 + Double(i)))
            ctx.fill(sparkle(center: CGPoint(x: s.0, y: s.1), radius: s.2 * pulse), with: .color(.white))
        }
    }

    // MARK: Shapes

    static func starPath(center: CGPoint, radius: CGFloat, rotation: Double) -> Path {
        var path = Path()
        for i in 0..<10 {
            let r = i.isMultiple(of: 2) ? radius : radius * 0.48
            let a = Double(i) * .pi / 5 - .pi / 2 + rotation
            let pt = CGPoint(x: center.x + CGFloat(cos(a)) * r, y: center.y + CGFloat(sin(a)) * r)
            i == 0 ? path.move(to: pt) : path.addLine(to: pt)
        }
        path.closeSubpath()
        return path
    }

    /// Four-point sparkle with concave sides.
    static func sparkle(center c: CGPoint, radius r: CGFloat) -> Path {
        var path = Path()
        path.move(to: CGPoint(x: c.x, y: c.y - r))
        path.addQuadCurve(to: CGPoint(x: c.x + r, y: c.y), control: c)
        path.addQuadCurve(to: CGPoint(x: c.x, y: c.y + r), control: c)
        path.addQuadCurve(to: CGPoint(x: c.x - r, y: c.y), control: c)
        path.addQuadCurve(to: CGPoint(x: c.x, y: c.y - r), control: c)
        path.closeSubpath()
        return path
    }
}

/// Kept for scene code that references the old name.
typealias AvatarRenderer = CharacterRenderer

#Preview("Poses") {
    LazyVGrid(columns: [GridItem(), GridItem(), GridItem()]) {
        ForEach(AvatarMood.allCases, id: \.self) { mood in
            AvatarView(config: .init(color: .purple, accessory: .headphones), mood: mood)
        }
    }
    .padding()
    .background(Color(hex: 0xF5F2EC))
}
