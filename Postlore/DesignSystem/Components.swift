import SwiftUI

// MARK: - Buttons

struct PLButtonStyle: ButtonStyle {
    enum Kind { case ink, lime, quiet }
    var kind: Kind = .ink
    var fullWidth = true

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .padding(.horizontal, 22)
            .frame(maxWidth: fullWidth ? .infinity : nil, minHeight: 52)
            .foregroundStyle(kind == .ink ? PL.surface : PL.ink)
            .background {
                Capsule().fill(kind == .ink ? PL.ink : kind == .lime ? PL.lime : PL.surface)
            }
            .overlay { if kind == .quiet { Capsule().strokeBorder(PL.hairline, lineWidth: 1) } }
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .brightness(configuration.isPressed ? -0.04 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
            .contentShape(Capsule())
    }
}

extension ButtonStyle where Self == PLButtonStyle {
    static var plInk: PLButtonStyle { PLButtonStyle(kind: .ink) }
    static var plLime: PLButtonStyle { PLButtonStyle(kind: .lime) }
    static var plQuiet: PLButtonStyle { PLButtonStyle(kind: .quiet) }
}

struct PressableStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : 1)
            .opacity(configuration.isPressed ? 0.82 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Text-style link with an arrow, for secondary navigation inside content.
struct LinkLabel: View {
    let title: String
    var body: some View {
        HStack(spacing: 4) {
            Text(title)
            Image(systemName: "arrow.right").imageScale(.small)
        }
        .font(.subheadline.weight(.semibold))
        .foregroundStyle(PL.ink)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
    }
}

// MARK: - State tag

/// A state mark plus its name. Shape and label carry the meaning, color supports it.
struct OutcomePill: View {
    let outcome: RecapOutcome?
    var pendingLabel = "Recap soon"
    var onDark = false

    var body: some View {
        HStack(spacing: 6) {
            StateGlyph(outcome: outcome, size: 15)
            Text(label).font(.label(.footnote))
        }
        .foregroundStyle(onDark ? Color.white : PL.ink)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibility)
    }

    private var label: String {
        switch outcome {
        case .state(let s): s.title
        case .learningBaseline(let have, let need): "Learning · \(have) of \(need)"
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

// MARK: - Progress

struct SegmentedProgress: View {
    let filled: Int
    let total: Int

    var body: some View {
        HStack(spacing: 3) {
            ForEach(0..<max(total, 1), id: \.self) { i in
                Capsule()
                    .fill(i < filled ? PL.limeDeep : PL.sunken)
                    .frame(height: 6)
            }
        }
        .accessibilityElement()
        .accessibilityLabel("\(min(filled, total)) of \(total)")
    }
}

struct FuelBadge: View {
    let amount: Int
    var large = false

    var body: some View {
        HStack(spacing: large ? 6 : 3) {
            BoltMark().frame(width: large ? 16 : 11, height: large ? 22 : 15)
            Text("\(amount)")
                .font(large ? .display(.title2) : .subheadline.weight(.bold))
                .monospacedDigit()
                .contentTransition(.numericText(value: Double(amount)))
        }
        .padding(.horizontal, large ? 14 : 9)
        .padding(.vertical, large ? 7 : 4)
        .foregroundStyle(PL.ink)
        .background(Capsule().fill(PL.lime))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(amount) Fuel")
    }
}

/// Postlore's Fuel mark: a drawn bolt rather than a stock icon.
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
            .font(.label(.caption))
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Capsule().fill(PL.sunken))
            .foregroundStyle(PL.inkSoft)
            .accessibilityLabel("Showing demo data")
    }
}

// MARK: - Post thumbnail

/// A tiny scene of the post's Lore State. Postlore never pulls video frames.
struct PostThumb: View {
    let post: Post
    var size: CGFloat = 52

    var body: some View {
        ZStack(alignment: .bottom) {
            LoreSceneView(kind: SceneKind(outcome: post.recap?.outcome), groundLevel: 0.8, animated: false)
            AvatarView(config: .init(), mood: .forOutcome(post.recap?.outcome), animated: false)
                .frame(width: size * 0.82)
                .offset(y: size * 0.12)
                .opacity(post.recap == nil ? 0.55 : 1)
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.26, style: .continuous))
        .accessibilityHidden(true)
    }
}

// MARK: - Section header

struct SectionHeader: View {
    let title: String
    var trailing: String?

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.display(.title3)).foregroundStyle(PL.ink)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            if let trailing {
                Text(trailing).font(.footnote).foregroundStyle(PL.inkSoft)
            }
        }
    }
}

// MARK: - Choices

struct ChoiceChip: View {
    let title: String
    var symbol: String?
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let symbol { Image(systemName: symbol).imageScale(.small) }
                Text(title)
            }
            .font(.subheadline.weight(.medium))
            .padding(.horizontal, 15)
            .frame(minHeight: 44)
            .foregroundStyle(selected ? PL.surface : PL.ink)
            .background(Capsule().fill(selected ? PL.ink : PL.surface))
            .overlay(Capsule().strokeBorder(selected ? .clear : PL.hairline, lineWidth: 1))
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

struct ChoiceCard: View {
    let title: String
    var subtitle: String?
    let symbol: String
    let selected: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.body.weight(.medium))
                    .frame(width: 40, height: 40)
                    .background(Circle().fill(selected ? PL.lime : PL.sunken))
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.body.weight(.semibold))
                    if let subtitle { Text(subtitle).font(.subheadline).foregroundStyle(PL.inkSoft) }
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                if selected {
                    Image(systemName: "checkmark").font(.body.weight(.bold))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .foregroundStyle(PL.ink)
            .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(PL.surface))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(selected ? PL.ink : PL.hairline, lineWidth: selected ? 2 : 1))
        }
        .buttonStyle(PressableStyle())
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Flow layout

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
            AvatarView(config: .init(), mood: .curious, animated: false)
                .frame(width: 92)
            Text(title).font(.display(.title2)).multilineTextAlignment(.center)
            Text(message)
                .font(.subheadline)
                .foregroundStyle(PL.inkSoft)
                .multilineTextAlignment(.center)
                .frame(maxWidth: 300)
            if let actionTitle, let action {
                Button(actionTitle, action: action).buttonStyle(PLButtonStyle(kind: .ink, fullWidth: false))
                    .padding(.top, 4)
            }
        }
        .foregroundStyle(PL.ink)
        .padding(.vertical, 32)
        .frame(maxWidth: .infinity)
    }
}

/// Hairline divider in the palette.
struct Rule: View {
    var body: some View { Rectangle().fill(PL.hairline).frame(height: 1).accessibilityHidden(true) }
}
