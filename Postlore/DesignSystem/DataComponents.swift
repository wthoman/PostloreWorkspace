import SwiftUI
import UIKit

// MARK: - Metric definitions

/// A small "i" that opens the plain-language definition of a metric.
struct MetricInfoButton: View {
    let term: MetricTerm
    var tint: Color = PL.inkSoft
    @State private var shown = false

    var body: some View {
        Button { shown = true } label: {
            Image(systemName: "info.circle")
                .font(.system(.footnote, design: .rounded, weight: .bold))
                .foregroundStyle(tint)
                .frame(width: 28, height: 28)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("What is \(term.title)?")
        .sheet(isPresented: $shown) { MetricInfoSheet(term: term) }
    }
}

/// Text that reads as a definable term: tap to learn what it means.
struct TermText: View {
    let text: String
    let term: MetricTerm
    var font: Font = .label(.subheadline)
    @State private var shown = false

    var body: some View {
        Button { shown = true } label: {
            Text(text)
                .font(font)
                .foregroundStyle(PL.ink)
                .underline(true, pattern: .dot, color: PL.inkFaint)
                .multilineTextAlignment(.leading)
        }
        .buttonStyle(.plain)
        .accessibilityHint("Explains \(term.title)")
        .sheet(isPresented: $shown) { MetricInfoSheet(term: term) }
    }
}

struct MetricInfoSheet: View {
    @Environment(\.dismiss) private var dismiss
    let term: MetricTerm
    var config: PostloreConfig = .standard

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: term.title) { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    Text(term.short).font(.copy(.title3)).foregroundStyle(PL.ink)
                    block("How it's calculated", "function", term.howCalculated(config))
                    block("What it can tell you", "lightbulb", term.whatItTells)
                    block("Keep in mind", "exclamationmark.bubble", term.limits)
                }
                .padding(.horizontal, Space.margin)
                .padding(.bottom, 28)
            }
        }
        .fontDesign(.rounded)
        .background(PL.canvas.ignoresSafeArea())
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    private func block(_ title: String, _ symbol: String, _ body: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Label(title, systemImage: symbol).font(.label(.subheadline)).foregroundStyle(PL.violetLip)
            Text(body).font(.copy(.body)).foregroundStyle(PL.ink).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(PL.whiteLip, lineWidth: 1.5))
    }
}

// MARK: - Dashboard structure

/// Notion-style section heading: a clear title, an optional one-line purpose, and a quiet trailing note.
struct DashHeader: View {
    let title: String
    var subtitle: String? = nil
    var trailing: String? = nil
    var term: MetricTerm? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(title).font(.display(.title3)).foregroundStyle(PL.ink).accessibilityAddTraits(.isHeader)
                if let term { MetricInfoButton(term: term) }
                Spacer(minLength: 8)
                if let trailing { Text(trailing).font(.label(.footnote)).foregroundStyle(PL.inkSoft) }
            }
            if let subtitle {
                Text(subtitle).font(.copy(.footnote)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A flat white group with hairline dividers. Restrained: one surface for many rows.
struct DataGroup<Content: View>: View {
    var padding: CGFloat = 14
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(.vertical, 4)
            .padding(.horizontal, padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(PL.whiteLip, lineWidth: 2))
            .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(PL.whiteLip).offset(y: 3))
            .padding(.bottom, 3)
    }
}

struct Hairline: View {
    var body: some View { Rectangle().fill(PL.hairline).frame(height: 1).accessibilityHidden(true) }
}

/// Distinguishes the three kinds of "no number" so a gap is never read as zero.
enum ValueDisplay {
    case value(String)
    case missing
    case pending(String)
    case tooFew(Int)

    var text: String {
        switch self {
        case .value(let s): s
        case .missing: "Not entered"
        case .pending(let s): s
        case .tooFew: "Too few posts"
        }
    }

    var isValue: Bool { if case .value = self { true } else { false } }
}

/// One aligned KPI in a strip: label, big number, unit, comparison.
struct StatCell: View {
    let label: String
    let value: ValueDisplay
    var unit: String? = nil
    var change: (text: String, up: Bool)? = nil
    var note: String? = nil
    var term: MetricTerm? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 2) {
                Text(label).font(.label(.caption)).foregroundStyle(PL.inkSoft).lineLimit(2).minimumScaleFactor(0.85)
                if let term { MetricInfoButton(term: term).frame(width: 22, height: 22) }
            }
            Text(value.text)
                .font(value.isValue ? .number(.title2) : .label(.subheadline))
                .foregroundStyle(value.isValue ? PL.ink : PL.inkFaint)
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            if let unit, value.isValue { Text(unit).font(.copy(.caption2)).foregroundStyle(PL.inkSoft).lineLimit(1) }
            if let change { DeltaChip(text: change.text, up: change.up).padding(.top, 2) }
            if let note { Text(note).font(.copy(.caption2)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .accessibilityElement(children: .combine)
    }
}

/// Filter control: a compact chip that opens a menu and always shows its current value.
struct FilterMenu<T: Hashable>: View {
    let label: String
    let options: [(T, String)]
    @Binding var selection: T

    var body: some View {
        Menu {
            Picker(label, selection: $selection) {
                ForEach(options, id: \.0) { value, title in Text(title).tag(value) }
            }
        } label: {
            HStack(spacing: 5) {
                Text(options.first { $0.0 == selection }?.1 ?? label).font(.label(.footnote)).lineLimit(1)
                Image(systemName: "chevron.down").font(.system(size: 9, weight: .heavy))
            }
            .foregroundStyle(PL.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 34)
            .background(Capsule().fill(Color.white))
            .overlay(Capsule().strokeBorder(PL.whiteLip, lineWidth: 2))
            .contentShape(Capsule())
        }
        .accessibilityLabel(label)
        .accessibilityValue(options.first { $0.0 == selection }?.1 ?? "")
    }
}

// MARK: - Insight card

/// Progressive disclosure: the takeaway first, its numbers next, then what to try and why it's tentative.
struct InsightCard: View {
    let insight: Insight
    var compact = false
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                kindChip
                Spacer(minLength: 0)
                if let m = insight.metric { MetricInfoButton(term: m.term) }
            }
            Text(insight.headline).font(.display(.headline)).foregroundStyle(PL.ink).fixedSize(horizontal: false, vertical: true)
            Text(insight.observation).font(.copy(.subheadline)).foregroundStyle(PL.ink.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
            if open {
                VStack(alignment: .leading, spacing: 8) {
                    Label(insight.basis, systemImage: "number").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                    if let caveat = insight.caveat {
                        Label(caveat, systemImage: "exclamationmark.bubble").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                    }
                    if let s = insight.suggestion {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("Try next").font(.label(.caption)).foregroundStyle(PL.violetLip)
                            Text(s).font(.copy(.subheadline)).foregroundStyle(PL.ink)
                        }
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(PL.limeSoft))
                    }
                }
                .fixedSize(horizontal: false, vertical: true)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
            Button {
                withAnimation(.snappy(duration: 0.25)) { open.toggle() }
            } label: {
                Text(open ? "Show less" : "Numbers and what to try").font(.label(.footnote)).foregroundStyle(PL.violet)
                    .frame(minHeight: 30).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(open ? "Expanded" : "Collapsed")
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(Color.white))
        .overlay(alignment: .leading) {
            RoundedRectangle(cornerRadius: 2).fill(kindTone.rim).frame(width: 4).padding(.vertical, 16)
        }
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(PL.whiteLip, lineWidth: 2))
        .background(RoundedRectangle(cornerRadius: 22, style: .continuous).fill(PL.whiteLip).offset(y: 3))
        .padding(.bottom, 3)
    }

    private var kindTone: Tone {
        switch insight.kind {
        case .improving: .lime
        case .declining: .pink
        case .pattern: .sky
        case .steady: .lavender
        case .test: .sun
        case .unlock: .lavender
        }
    }

    private var kindLabel: String {
        switch insight.kind {
        case .improving: "Improving"
        case .declining: "Below usual"
        case .pattern: "Pattern"
        case .steady: "Steady"
        case .test: "Worth testing"
        case .unlock: "Getting started"
        }
    }

    private var kindChip: some View {
        Text(kindLabel)
            .font(.system(.caption, design: .rounded, weight: .heavy))
            .foregroundStyle(PL.ink)
            .padding(.horizontal, 9).padding(.vertical, 3)
            .background(Capsule().fill(kindTone.fill))
    }
}

// MARK: - Hub rows (You)

/// A labeled group of navigation rows, Duolingo-settings style.
struct HubGroup<Content: View>: View {
    let title: String
    @ViewBuilder var content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.label(.subheadline)).foregroundStyle(PL.inkSoft).padding(.leading, 4).accessibilityAddTraits(.isHeader)
            DataGroup(padding: 0) { content }
        }
    }
}

struct HubRow: View {
    let symbol: String
    let tone: Tone
    let title: String
    var summary: String? = nil
    var showsDivider = true
    let action: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            Button(action: action) {
                HStack(spacing: 12) {
                    // One quiet icon style for every row; color is reserved for state and selection.
                    Image(systemName: symbol)
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundStyle(PL.violet)
                        .frame(width: 34, height: 34)
                        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(PL.lavenderSoft))
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title).font(.label(.body)).foregroundStyle(PL.ink)
                        if let summary {
                            Text(summary).font(.copy(.footnote)).foregroundStyle(PL.inkSoft).lineLimit(2).multilineTextAlignment(.leading)
                        }
                    }
                    Spacer(minLength: 8)
                    Image(systemName: "chevron.right").font(.system(.footnote, weight: .heavy)).foregroundStyle(PL.inkFaint)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 11)
                .contentShape(Rectangle())
            }
            .buttonStyle(HubRowPress())
            if showsDivider { Hairline().padding(.leading, 60) }
        }
    }
}

struct HubRowPress: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background(configuration.isPressed ? PL.lavenderSoft : Color.clear)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

/// Page scaffold for focused destinations pushed from hubs: a Back pill, a large title, and a purpose line.
struct DetailPage<Content: View>: View {
    @Environment(\.dismiss) private var dismiss
    let title: String
    var subtitle: String? = nil
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                VStack(alignment: .leading, spacing: 6) {
                    BackPill { dismiss() }.padding(.bottom, 4)
                    Text(title).font(.display(.title)).foregroundStyle(PL.ink)
                    if let subtitle { Text(subtitle).font(.copy(.footnote)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true) }
                }
                content
            }
            .foregroundStyle(PL.ink)
            .padding(.horizontal, Space.margin)
            .padding(.top, 8)
            .padding(.bottom, 36)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(StarCanvas())
        .toolbar(.hidden, for: .navigationBar)
    }
}

// MARK: - Covers

/// The post's real cover when one exists; otherwise its Lore scene with the co-pilot, clearly a placeholder.
struct PostCover: View {
    let post: Post
    var width: CGFloat = 56
    var aspect: CGFloat = 4.0 / 3.0
    var avatar = AvatarConfiguration()

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: width * 0.24, style: .continuous)
        Group {
            if let image = ImageStore.image(named: post.coverFileName) {
                Image(uiImage: image).resizable().scaledToFill()
            } else {
                ZStack(alignment: .bottom) {
                    LoreSceneView(kind: SceneKind(outcome: post.recap?.outcome), groundLevel: 0.82, animated: false)
                    AvatarView(config: avatar, mood: .forOutcome(post.recap?.outcome), animated: false)
                        .frame(width: width * 0.84)
                        .offset(y: width * 0.1)
                        .opacity(post.recap == nil ? 0.6 : 1)
                }
            }
        }
        .frame(width: width, height: width * aspect)
        .clipShape(shape)
        .overlay(shape.strokeBorder(PL.ink.opacity(0.15), lineWidth: 2))
        .accessibilityHidden(true)
    }
}

// MARK: - Paging lock

/// Lets charts and sliders pause page swiping while a finger is down on them.
private struct PagingLockKey: EnvironmentKey {
    static let defaultValue: (Bool) -> Void = { _ in }
}

extension EnvironmentValues {
    var pagingLock: (Bool) -> Void {
        get { self[PagingLockKey.self] }
        set { self[PagingLockKey.self] = newValue }
    }
}

private struct LocksPaging: ViewModifier {
    @Environment(\.pagingLock) private var lock
    func body(content: Content) -> some View {
        content.simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in lock(true) }
                .onEnded { _ in lock(false) }
        )
        .onDisappear { lock(false) }
    }
}

extension View {
    /// Touching this view stops horizontal page swipes until the finger lifts.
    func locksPaging() -> some View { modifier(LocksPaging()) }
}

// MARK: - Debug scrolling

#if DEBUG
/// Debug-only: `-PLScroll <id>` scrolls a page to a section for visual QA screenshots.
struct DebugScroll: ViewModifier {
    let proxy: ScrollViewProxy
    func body(content: Content) -> some View {
        content.onAppear {
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-PLScroll"), i + 1 < args.count {
                let target = args[i + 1]
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { proxy.scrollTo(target, anchor: .top) }
            }
        }
    }
}
#endif

extension View {
    func debugScroll(_ proxy: ScrollViewProxy) -> some View {
        #if DEBUG
        modifier(DebugScroll(proxy: proxy))
        #else
        self
        #endif
    }
}
