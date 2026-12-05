import SwiftUI

// MARK: - The chunk

/// Postlore's signature surface: solid face, 2pt rim, raised lip in the rim color.
/// When `pressed`, the face sinks onto the lip.
struct Chunk: ViewModifier {
    let tone: Tone
    var radius: CGFloat = 20
    var lip: CGFloat = 4
    var pressed = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .background(shape.fill(tone.fill))
            .overlay(shape.strokeBorder(tone.rim, lineWidth: 2))
            .offset(y: pressed ? lip : 0)
            .background(shape.fill(tone.rim).offset(y: lip))
            .padding(.bottom, lip)
    }
}

extension View {
    func chunk(_ tone: Tone, radius: CGFloat = 20, lip: CGFloat = 4, pressed: Bool = false) -> some View {
        modifier(Chunk(tone: tone, radius: radius, lip: lip, pressed: pressed))
    }
}

// MARK: - Buttons

struct ChunkyButtonStyle: ButtonStyle {
    var tone: Tone = .lime
    var fullWidth = true
    var compact = false

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.system(compact ? .subheadline : .body, design: .rounded, weight: .heavy))
            .foregroundStyle(tone.text)
            .padding(.horizontal, compact ? 16 : 22)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: compact ? 40 : 54)
            .contentShape(Rectangle())
            .chunk(tone, radius: compact ? 14 : 18, lip: compact ? 3 : 5, pressed: configuration.isPressed)
            .animation(.spring(duration: 0.16, bounce: 0.2), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, new in new }
    }
}

extension ButtonStyle where Self == ChunkyButtonStyle {
    /// Primary action.
    static var plLime: ChunkyButtonStyle { ChunkyButtonStyle(tone: .lime) }
    /// Strong brand action.
    static var plInk: ChunkyButtonStyle { ChunkyButtonStyle(tone: .violet) }
    /// Secondary action.
    static var plQuiet: ChunkyButtonStyle { ChunkyButtonStyle(tone: .white) }
}

/// Wraps any custom content (rows, cards, tiles) in a pressable chunk.
struct ChunkPress: ButtonStyle {
    var tone: Tone = .white
    var radius: CGFloat = 22
    var lip: CGFloat = 4

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .contentShape(Rectangle())
            .chunk(tone, radius: radius, lip: lip, pressed: configuration.isPressed)
            .animation(.spring(duration: 0.16, bounce: 0.2), value: configuration.isPressed)
            .sensoryFeedback(.impact(weight: .light), trigger: configuration.isPressed) { _, new in new }
    }
}

/// For content that already draws its own surface (scenes, art).
struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .animation(.spring(duration: 0.2, bounce: 0.35), value: configuration.isPressed)
    }
}

/// Chunky "Back" pill. Words, not arrows.
struct BackPill: View {
    let action: () -> Void
    var body: some View {
        Button("Back", action: action)
            .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
            .accessibilityLabel("Back")
    }
}

/// Sheet header: title on the left, a chunky close action on the right.
struct SheetHeader: View {
    let title: String
    var closeTitle = "Done"
    let close: () -> Void
    var body: some View {
        HStack {
            Text(title).font(.display(.title2)).foregroundStyle(PL.ink)
            Spacer()
            Button(closeTitle, action: close).buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
        }
        .padding(.horizontal, Space.margin)
        .padding(.top, 18)
        .padding(.bottom, 8)
    }
}

// MARK: - Toggle

/// Custom switch: a chunky track with a star knob that slides onto lime.
struct ChunkyToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button {
            withAnimation(.spring(duration: 0.3, bounce: 0.35)) { configuration.isOn.toggle() }
        } label: {
            HStack(spacing: 12) {
                configuration.label
                Spacer(minLength: 8)
                ZStack(alignment: configuration.isOn ? .trailing : .leading) {
                    Capsule().fill(configuration.isOn ? PL.lime : PL.lavender)
                        .overlay(Capsule().strokeBorder(configuration.isOn ? PL.limeLip : PL.lavenderLip, lineWidth: 2))
                        .frame(width: 58, height: 34)
                    Circle().fill(Color.white)
                        .overlay(Circle().strokeBorder(configuration.isOn ? PL.limeLip : PL.lavenderLip, lineWidth: 2))
                        .overlay(
                            Sparkle().fill(configuration.isOn ? PL.violet : PL.lavenderLip)
                                .frame(width: 13, height: 13)
                                .rotationEffect(.degrees(configuration.isOn ? 90 : 0))
                        )
                        .frame(width: 28, height: 28)
                        .padding(3)
                }
                .background(Capsule().fill(configuration.isOn ? PL.limeLip : PL.lavenderLip).offset(y: 3))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .sensoryFeedback(.selection, trigger: configuration.isOn)
        .accessibilityElement(children: .combine)
        .accessibilityValue(configuration.isOn ? "On" : "Off")
        .accessibilityAddTraits(.isButton)
    }
}

// MARK: - Segmented choice

/// Options sit in a sunken tray; the selected one pops up as a raised sticker.
struct ChunkySegment<T: Hashable>: View {
    let options: [(T, String)]
    @Binding var selection: T
    @Namespace private var ns

    var body: some View {
        HStack(spacing: 4) {
            ForEach(options, id: \.0) { value, title in
                let on = value == selection
                Button {
                    withAnimation(.spring(duration: 0.3, bounce: 0.3)) { selection = value }
                } label: {
                    Text(title)
                        .font(.label(.subheadline))
                        .foregroundStyle(on ? PL.ink : PL.inkSoft)
                        .frame(maxWidth: .infinity, minHeight: 40)
                        .background {
                            if on {
                                RoundedRectangle(cornerRadius: 13, style: .continuous).fill(Color.white)
                                    .overlay(RoundedRectangle(cornerRadius: 13, style: .continuous).strokeBorder(PL.whiteLip, lineWidth: 2))
                                    .background(RoundedRectangle(cornerRadius: 13, style: .continuous).fill(PL.whiteLip).offset(y: 3))
                                    .matchedGeometryEffect(id: "sel", in: ns)
                            }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .padding(5)
        .padding(.bottom, 3)
        .background(RoundedRectangle(cornerRadius: 17, style: .continuous).fill(PL.lavender))
        .sensoryFeedback(.selection, trigger: selection)
    }
}

// MARK: - Stepper

struct ChunkyStepper: View {
    @Binding var value: Int
    let range: ClosedRange<Int>
    var unit: (Int) -> String

    var body: some View {
        HStack(spacing: 14) {
            roundButton(minus: true).disabled(value <= range.lowerBound)
            VStack(spacing: 0) {
                Text("\(value)").font(.number(.largeTitle)).monospacedDigit()
                    .contentTransition(.numericText(value: Double(value)))
                Text(unit(value)).font(.label(.footnote)).foregroundStyle(PL.inkSoft)
            }
            .frame(minWidth: 90)
            roundButton(minus: false).disabled(value >= range.upperBound)
        }
        .foregroundStyle(PL.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(unit(value))
        .accessibilityValue("\(value)")
        .accessibilityAdjustableAction { dir in
            switch dir {
            case .increment: if value < range.upperBound { value += 1 }
            case .decrement: if value > range.lowerBound { value -= 1 }
            @unknown default: break
            }
        }
    }

    private func roundButton(minus: Bool) -> some View {
        Button {
            withAnimation(.snappy) { value += minus ? -1 : 1 }
        } label: {
            PlusGlyph(minusOnly: minus).fill(PL.ink).frame(width: 18, height: 18).frame(width: 52, height: 48)
        }
        .buttonStyle(ChunkPress(tone: minus ? .white : .lime, radius: 24, lip: 4))
        .accessibilityLabel(minus ? "Fewer" : "More")
    }
}

// MARK: - Text field

struct ChunkyField: View {
    let label: String
    let placeholder: String
    @Binding var text: String
    var keyboard: UIKeyboardType = .default
    var hint: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(label).font(.label(.subheadline)).foregroundStyle(PL.ink)
            TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(PL.inkFaint))
                .font(.copy(.body))
                .foregroundStyle(PL.ink)
                .keyboardType(keyboard)
                .focused($focused)
                .padding(.horizontal, 14)
                .frame(minHeight: 50)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
                .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(focused ? PL.violet : PL.whiteLip, lineWidth: focused ? 2.5 : 2))
                .animation(.easeOut(duration: 0.15), value: focused)
            if let hint { Text(hint).font(.copy(.footnote)).foregroundStyle(PL.inkSoft) }
        }
    }
}

// MARK: - Choices

struct ChoiceChip: View {
    let title: String
    var symbol: String?
    let selected: Bool
    var tone: Tone = .lime
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).font(.system(.subheadline, design: .rounded, weight: .bold)) }
                Text(title).font(.label(.subheadline))
            }
            .foregroundStyle(selected ? tone.text : PL.ink)
            .padding(.horizontal, 15)
            .frame(minHeight: 42)
        }
        .buttonStyle(ChunkPress(tone: selected ? tone : .white, radius: 15, lip: 3))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct ChoiceCard: View {
    let title: String
    var subtitle: String?
    let symbol: String
    let selected: Bool
    var tone: Tone = .lime
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                IconSquare(symbol: symbol, tone: selected ? .white : tone, size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.label(.body))
                    if let subtitle { Text(subtitle).font(.copy(.subheadline)).opacity(0.75) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                StarCheck(on: selected)
            }
            .foregroundStyle(PL.ink)
            .padding(14)
        }
        .buttonStyle(ChunkPress(tone: selected ? tone : .white, radius: 22))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// Selection mark: an empty ring, or a filled violet badge with a sparkle.
struct StarCheck: View {
    let on: Bool
    var body: some View {
        ZStack {
            Circle().fill(on ? PL.violet : Color.white)
            Circle().strokeBorder(on ? PL.violetLip : PL.whiteLip, lineWidth: 2)
            if on { Sparkle().fill(Color.white).frame(width: 13, height: 13) }
        }
        .frame(width: 28, height: 28)
        .animation(.spring(duration: 0.25, bounce: 0.5), value: on)
        .accessibilityHidden(true)
    }
}

// MARK: - Panels, badges, tiles

/// A non-interactive chunk for grouping content.
struct Panel<Content: View>: View {
    var tone: Tone = .white
    var padding: CGFloat = 16
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 14) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .chunk(tone, radius: 24)
    }
}

struct IconSquare: View {
    let symbol: String
    var tone: Tone = .lavender
    var size: CGFloat = 44
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.4, weight: .bold, design: .rounded))
            .foregroundStyle(tone.text)
            .frame(width: size, height: size - 3)
            .chunk(tone, radius: size * 0.32, lip: 3)
            .accessibilityHidden(true)
    }
}

/// Change chip: lime when up, pink when down. Text only, no arrows.
struct DeltaChip: View {
    let text: String
    var up: Bool
    var body: some View {
        Text(text)
            .font(.system(.caption, design: .rounded, weight: .heavy))
            .monospacedDigit()
            .foregroundStyle(PL.ink)
            .padding(.horizontal, 9)
            .padding(.vertical, 3)
            .chunk(up ? .lime : .pink, radius: 10, lip: 2)
            .accessibilityLabel("\(up ? "Up" : "Down") \(text)")
    }
}

struct MetricTile: View {
    let symbol: String
    let value: String
    let label: String
    var tone: Tone = .lavender
    var delta: (text: String, up: Bool)?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Image(systemName: symbol).font(.system(.subheadline, design: .rounded, weight: .heavy))
            Text(value).font(.number(.title2)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(label).font(.label(.caption)).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 2)
            if let delta { DeltaChip(text: delta.text, up: delta.up) }
        }
        .foregroundStyle(tone.text)
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 116, alignment: .topLeading)
        .chunk(tone, radius: 20)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Progress

/// Chunky progress bar with a highlight stripe. `filled` of `total` steps.
struct SegmentedProgress: View {
    let filled: Int
    let total: Int
    var height: CGFloat = 16

    var body: some View {
        GeometryReader { g in
            let f = total > 0 ? min(1, CGFloat(filled) / CGFloat(total)) : 0
            ZStack(alignment: .leading) {
                Capsule().fill(PL.lavender)
                if f > 0 {
                    Capsule().fill(PL.lime)
                        .overlay(alignment: .top) {
                            Capsule().fill(Color.white.opacity(0.5)).frame(height: height * 0.24).padding(.horizontal, height * 0.4).padding(.top, height * 0.2)
                        }
                        .overlay(Capsule().strokeBorder(PL.limeLip, lineWidth: 2))
                        .frame(width: max(height, g.size.width * f))
                }
                // Step ticks
                HStack(spacing: 0) {
                    ForEach(1..<max(total, 1), id: \.self) { _ in
                        Spacer()
                        Capsule().fill(PL.ink.opacity(0.12)).frame(width: 2, height: height * 0.4)
                    }
                    Spacer()
                }
            }
        }
        .frame(height: height)
        .animation(.spring(duration: 0.5, bounce: 0.3), value: filled)
        .accessibilityElement()
        .accessibilityLabel("\(min(filled, total)) of \(total)")
    }
}

// MARK: - Badges

struct FuelBadge: View {
    let amount: Int
    var large = false

    var body: some View {
        HStack(spacing: large ? 6 : 4) {
            BoltMark().frame(width: large ? 15 : 10, height: large ? 21 : 14)
            Text("\(amount)")
                .font(.system(large ? .title2 : .subheadline, design: .rounded, weight: .black))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(amount)))
        }
        .foregroundStyle(PL.ink)
        .padding(.horizontal, large ? 14 : 10)
        .padding(.vertical, large ? 6 : 4)
        .chunk(.sun, radius: large ? 16 : 12, lip: 3)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(amount) Fuel")
    }
}

struct BoltMark: View {
    var color: Color = PL.ink
    var body: some View {
        Canvas { ctx, s in
            var p = Path()
            p.move(to: CGPoint(x: s.width * 0.62, y: 0))
            p.addLine(to: CGPoint(x: s.width * 0.05, y: s.height * 0.58))
            p.addLine(to: CGPoint(x: s.width * 0.46, y: s.height * 0.58))
            p.addLine(to: CGPoint(x: s.width * 0.34, y: s.height))
            p.addLine(to: CGPoint(x: s.width * 0.95, y: s.height * 0.38))
            p.addLine(to: CGPoint(x: s.width * 0.54, y: s.height * 0.38))
            p.closeSubpath()
            ctx.fill(p, with: .color(color))
        }
        .accessibilityHidden(true)
    }
}

struct DemoBadge: View {
    var body: some View {
        Text("Demo")
            .font(.system(.caption, design: .rounded, weight: .heavy))
            .foregroundStyle(.white)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .chunk(.violet, radius: 10, lip: 2)
            .accessibilityLabel("Showing demo data")
    }
}

struct OutcomePill: View {
    let outcome: RecapOutcome?
    var pendingLabel = "Recap soon"
    var onDark = false

    var body: some View {
        HStack(spacing: 5) {
            StateGlyph(outcome: outcome, size: 14)
            Text(label).font(.system(.caption, design: .rounded, weight: .heavy))
        }
        .foregroundStyle(PL.ink)
        .padding(.horizontal, 9)
        .padding(.vertical, 4)
        .chunk(onDark ? .white : (outcome == nil ? .lavender : SceneStyle.forOutcome(outcome).tone), radius: 10, lip: 2)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibility)
    }

    private var label: String {
        switch outcome {
        case .state(let s): s.title
        case .learningBaseline(let have, let need): "Learning \(have)/\(need)"
        case .insufficientData: "Not enough data"
        case nil: pendingLabel
        }
    }

    private var accessibility: String {
        switch outcome {
        case .state(let s): "Lore State \(s.title), \(s.meaning.lowercased())"
        case .learningBaseline(let have, let need): "Learning your baseline, \(have) of \(need) posts"
        case .insufficientData: "Not enough data for a Lore State"
        case nil: pendingLabel
        }
    }
}

// MARK: - Post thumbnail

struct PostThumb: View {
    let post: Post
    var size: CGFloat = 56
    var avatar = AvatarConfiguration()

    var body: some View {
        ZStack(alignment: .bottom) {
            LoreSceneView(kind: SceneKind(outcome: post.recap?.outcome), groundLevel: 0.82, animated: false)
            AvatarView(config: avatar, mood: .forOutcome(post.recap?.outcome), animated: false)
                .frame(width: size * 0.84)
                .offset(y: size * 0.1)
                .opacity(post.recap == nil ? 0.6 : 1)
        }
        .frame(width: size, height: size * 1.12)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: size * 0.28, style: .continuous).strokeBorder(PL.ink.opacity(0.15), lineWidth: 2))
        .accessibilityHidden(true)
    }
}

// MARK: - Headers

struct SectionHeader: View {
    let title: String
    var trailing: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.display(.title3)).foregroundStyle(PL.ink).accessibilityAddTraits(.isHeader)
            Spacer()
            if let trailing { Text(trailing).font(.label(.footnote)).foregroundStyle(PL.inkSoft) }
        }
    }
}

struct LinkLabel: View {
    let title: String
    var body: some View {
        Text(title)
            .font(.label(.subheadline))
            .foregroundStyle(PL.violet)
            .underline(true, color: PL.violet.opacity(0.4))
            .frame(minHeight: 44)
            .contentShape(Rectangle())
    }
}

// MARK: - Glyphs (drawn, not stock)

struct PlusGlyph: Shape {
    var minusOnly = false
    func path(in r: CGRect) -> Path {
        var p = Path()
        let t = r.width * 0.22
        p.addRoundedRect(in: CGRect(x: r.minX, y: r.midY - t / 2, width: r.width, height: t), cornerSize: CGSize(width: t / 2, height: t / 2))
        if !minusOnly {
            p.addRoundedRect(in: CGRect(x: r.midX - t / 2, y: r.minY, width: t, height: r.height), cornerSize: CGSize(width: t / 2, height: t / 2))
        }
        return p
    }
}

/// Home: a little planet with a ring.
struct HomeGlyph: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path(ellipseIn: r.insetBy(dx: r.width * 0.2, dy: r.height * 0.2))
        let ring = Path(ellipseIn: CGRect(x: r.minX, y: r.midY - r.height * 0.14, width: r.width, height: r.height * 0.28))
            .applying(CGAffineTransform(translationX: -r.midX, y: -r.midY).concatenating(CGAffineTransform(rotationAngle: -0.4)).concatenating(CGAffineTransform(translationX: r.midX, y: r.midY)))
        p.addPath(ring.strokedPath(StrokeStyle(lineWidth: r.width * 0.1)))
        return p
    }
}

/// Posts: three stacked cards.
struct PostsGlyph: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height
        p.addRoundedRect(in: CGRect(x: w * 0.28, y: 0, width: w * 0.62, height: h * 0.74), cornerSize: CGSize(width: w * 0.14, height: w * 0.14))
        p.addRoundedRect(in: CGRect(x: w * 0.1, y: h * 0.18, width: w * 0.62, height: h * 0.8), cornerSize: CGSize(width: w * 0.14, height: w * 0.14))
        return p
    }
}

/// Insights: three rising bars.
struct InsightsGlyph: Shape {
    func path(in r: CGRect) -> Path {
        var p = Path()
        let w = r.width, h = r.height, bw = w * 0.24, rad = CGSize(width: bw * 0.4, height: bw * 0.4)
        p.addRoundedRect(in: CGRect(x: w * 0.04, y: h * 0.52, width: bw, height: h * 0.46), cornerSize: rad)
        p.addRoundedRect(in: CGRect(x: w * 0.38, y: h * 0.28, width: bw, height: h * 0.70), cornerSize: rad)
        p.addRoundedRect(in: CGRect(x: w * 0.72, y: h * 0.04, width: bw, height: h * 0.94), cornerSize: rad)
        return p
    }
}

/// Journey: a flag on a winding path.
struct JourneyGlyph: Shape {
    func path(in r: CGRect) -> Path {
        let w = r.width, h = r.height
        var trail = Path()
        trail.move(to: CGPoint(x: w * 0.08, y: h * 0.94))
        trail.addCurve(to: CGPoint(x: w * 0.56, y: h * 0.56), control1: CGPoint(x: w * 0.5, y: h * 0.98), control2: CGPoint(x: w * 0.1, y: h * 0.6))
        var p = trail.strokedPath(StrokeStyle(lineWidth: w * 0.11, lineCap: .round, dash: [w * 0.12, w * 0.12]))
        p.addRoundedRect(in: CGRect(x: w * 0.54, y: 0, width: w * 0.1, height: h * 0.62), cornerSize: CGSize(width: w * 0.05, height: w * 0.05))
        var flag = Path()
        flag.move(to: CGPoint(x: w * 0.62, y: h * 0.02))
        flag.addLine(to: CGPoint(x: w * 0.98, y: h * 0.16))
        flag.addLine(to: CGPoint(x: w * 0.62, y: h * 0.32))
        flag.closeSubpath()
        p.addPath(flag)
        return p
    }
}

/// You: the co-pilot's own silhouette.
struct YouGlyph: Shape {
    func path(in r: CGRect) -> Path {
        let s = min(r.width, r.height) / 150
        return CharacterRenderer.bodyPath()
            .applying(CGAffineTransform(translationX: -25, y: -32).concatenating(CGAffineTransform(scaleX: s, y: s)))
            .applying(CGAffineTransform(translationX: r.minX + (r.width - 150 * s) / 2, y: r.minY))
    }
}

// MARK: - Layout

struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, maxX: CGFloat = 0
        for sv in subviews {
            let s = sv.sizeThatFits(.unspecified)
            if x + s.width > width, x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += s.width + spacing
            rowH = max(rowH, s.height)
            maxX = max(maxX, x - spacing)
        }
        return CGSize(width: proposal.width ?? maxX, height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for sv in subviews {
            let s = sv.sizeThatFits(.unspecified)
            if x + s.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            sv.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
    }
}

// MARK: - Empty state

struct EmptyStateView: View {
    let title: String
    let message: String
    var actionTitle: String?
    var action: (() -> Void)?

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                MascotBackdrop().frame(width: 170, height: 150)
                AvatarView(config: .init(), mood: .curious, animated: false).frame(width: 110).offset(y: 6)
            }
            Text(title).font(.display(.title2)).multilineTextAlignment(.center)
            Text(message).font(.copy(.subheadline)).foregroundStyle(PL.inkSoft).multilineTextAlignment(.center).frame(maxWidth: 300)
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(ChunkyButtonStyle(tone: .lime, fullWidth: false)).padding(.top, 4)
            }
        }
        .foregroundStyle(PL.ink)
        .padding(.vertical, 28)
        .frame(maxWidth: .infinity)
    }
}

struct Rule: View {
    var body: some View { Rectangle().fill(PL.ink.opacity(0.08)).frame(height: 2).accessibilityHidden(true) }
}

// MARK: - Confirmation card

/// Postlore's own confirmation: a chunky card over a dimmed canvas.
struct ChunkyConfirm: ViewModifier {
    @Binding var isPresented: Bool
    let title: String
    let message: String
    let confirmTitle: String
    var tone: Tone = .danger
    let action: () -> Void

    func body(content: Content) -> some View {
        content.overlay {
            if isPresented {
                ZStack {
                    PL.ink.opacity(0.45).ignoresSafeArea()
                        .onTapGesture { withAnimation(.snappy) { isPresented = false } }
                    VStack(alignment: .leading, spacing: 14) {
                        Text(title).font(.display(.title2))
                        Text(message).font(.copy(.body)).foregroundStyle(PL.inkSoft)
                        VStack(spacing: 10) {
                            Button(confirmTitle) {
                                withAnimation(.snappy) { isPresented = false }
                                action()
                            }
                            .buttonStyle(ChunkyButtonStyle(tone: tone))
                            Button("Keep it") { withAnimation(.snappy) { isPresented = false } }
                                .buttonStyle(.plQuiet)
                        }
                        .padding(.top, 4)
                    }
                    .foregroundStyle(PL.ink)
                    .padding(22)
                    .chunk(.white, radius: 30, lip: 6)
                    .padding(.horizontal, 22)
                    .transition(.scale(scale: 0.9).combined(with: .opacity))
                    .accessibilityAddTraits(.isModal)
                }
            }
        }
        .animation(.spring(duration: 0.35, bounce: 0.3), value: isPresented)
    }
}

extension View {
    func chunkyConfirm(_ isPresented: Binding<Bool>, title: String, message: String, confirm: String, tone: Tone = .danger, action: @escaping () -> Void) -> some View {
        modifier(ChunkyConfirm(isPresented: isPresented, title: title, message: message, confirmTitle: confirm, tone: tone, action: action))
    }
}
