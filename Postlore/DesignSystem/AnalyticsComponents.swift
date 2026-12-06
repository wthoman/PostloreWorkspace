import SwiftUI

// MARK: - KPI tile

/// One headline number. Label, value, its comparison, and a quiet caption such as "usual 12K".
/// When `action` is set the tile is a selector (e.g. for the chart metric) and shows its selected state.
struct KPITile: View {
    let label: String
    let value: ValueDisplay
    var change: (text: String, up: Bool)? = nil
    var caption: String? = nil
    var selected = false
    var action: (() -> Void)? = nil

    var body: some View {
        if let action {
            Button(action: action) { content }
                .buttonStyle(PressableStyle())
                .accessibilityAddTraits(selected ? [.isSelected] : [])
                .accessibilityHint("Shows this metric in the chart")
        } else {
            content
        }
    }

    private var content: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.label(.caption)).foregroundStyle(selected ? PL.violet : PL.inkSoft)
                .lineLimit(1).minimumScaleFactor(0.8)
            Text(value.text)
                .font(value.isValue ? .number(.title3) : .label(.subheadline))
                .foregroundStyle(value.isValue ? PL.ink : PL.inkFaint)
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            HStack(spacing: 6) {
                if let change { DeltaChip(text: change.text, up: change.up) }
                if let caption {
                    Text(caption).font(.copy(.caption2)).foregroundStyle(PL.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            .frame(minHeight: 18)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous)
            .strokeBorder(selected ? PL.violet : PL.whiteLip, lineWidth: selected ? 2 : 1.5))
        .accessibilityElement(children: .combine)
    }
}

/// Two-column grid for KPI tiles.
struct KPIGrid<Content: View>: View {
    @ViewBuilder var content: Content
    var body: some View {
        LazyVGrid(columns: [GridItem(.flexible(), spacing: 10), GridItem(.flexible(), spacing: 10)], spacing: 10) { content }
    }
}

// MARK: - Segmented pills

/// A compact segmented control in Postlore's style. Selection is the only thing that's colored.
struct PillSegments<T: Hashable>: View {
    let options: [(T, String)]
    @Binding var selection: T

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options, id: \.0) { value, title in
                let on = value == selection
                Button { selection = value } label: {
                    Text(title).font(.label(.footnote)).lineLimit(1).minimumScaleFactor(0.8)
                        .foregroundStyle(on ? .white : PL.inkSoft)
                        .padding(.horizontal, 10).frame(maxWidth: .infinity, minHeight: 30)
                        .background(Capsule().fill(on ? PL.violet : .clear))
                        .contentShape(Capsule())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
        .padding(3)
        .background(Capsule().fill(PL.lavenderSoft))
        .sensoryFeedback(.selection, trigger: selection)
    }
}

/// Scrollable metric choices for a chart.
struct MetricChips<T: Hashable>: View {
    let options: [(T, String)]
    @Binding var selection: T

    var body: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(options, id: \.0) { value, title in
                    let on = value == selection
                    Button { selection = value } label: {
                        Text(title).font(.label(.footnote))
                            .foregroundStyle(on ? .white : PL.ink)
                            .padding(.horizontal, 12).frame(minHeight: 32)
                            .background(Capsule().fill(on ? PL.violet : Color.white))
                            .overlay(Capsule().strokeBorder(on ? PL.violet : PL.whiteLip, lineWidth: 1.5))
                            .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? [.isSelected] : [])
                }
            }
            .padding(.vertical, 1)
        }
        .sensoryFeedback(.selection, trigger: selection)
        .locksPaging()
    }
}

// MARK: - Disclosure

/// A quiet expandable row for secondary detail: methodology, raw numbers, metadata.
struct DisclosureRow<Content: View>: View {
    let title: String
    var trailing: String? = nil
    @ViewBuilder var content: Content
    #if DEBUG
    /// `-PLOpenAll` opens every disclosure for QA screenshots.
    @State private var open = ProcessInfo.processInfo.arguments.contains("-PLOpenAll")
    #else
    @State private var open = false
    #endif

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Button {
                withAnimation(.snappy(duration: 0.25)) { open.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Text(title).font(.label(.subheadline)).foregroundStyle(PL.ink)
                    Spacer(minLength: 8)
                    if let trailing { Text(trailing).font(.copy(.footnote)).foregroundStyle(PL.inkSoft) }
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .heavy)).foregroundStyle(PL.inkFaint)
                        .rotationEffect(.degrees(open ? 180 : 0))
                }
                .frame(minHeight: 46)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(open ? "Expanded" : "Collapsed")
            if open {
                content.padding(.bottom, 12).transition(.opacity)
            }
        }
    }
}

// MARK: - Filter button

/// The one entry point to dashboard filters. A dot marks non-default filters.
struct FilterButton: View {
    let active: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 5) {
                Image(systemName: "line.3.horizontal.decrease").font(.system(size: 13, weight: .heavy))
                Text("Filter").font(.label(.subheadline))
            }
            .foregroundStyle(active ? PL.violet : PL.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 36)
            .background(Capsule().fill(Color.white))
            .overlay(Capsule().strokeBorder(active ? PL.violet : PL.whiteLip, lineWidth: active ? 2 : 1.5))
            .overlay(alignment: .topTrailing) {
                if active { Circle().fill(PL.violet).frame(width: 9, height: 9).overlay(Circle().stroke(Color.white, lineWidth: 2)).offset(x: 1, y: -1) }
            }
            .contentShape(Capsule())
        }
        .buttonStyle(PressableStyle())
        .accessibilityLabel(active ? "Filter, filters applied" : "Filter")
    }
}

/// A compact line that says what the numbers below cover.
struct ScopeLine: View {
    let text: String
    var symbol = "calendar"
    var body: some View {
        Label(text, systemImage: symbol)
            .font(.label(.caption))
            .foregroundStyle(PL.inkSoft)
            .labelStyle(TightLabel())
            .lineLimit(2)
    }
}

struct TightLabel: LabelStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 5) {
            configuration.icon.font(.system(size: 11, weight: .bold))
            configuration.title
        }
    }
}

/// A section title with an optional info button and a trailing action.
struct SectionTitle<Trailing: View>: View {
    let title: String
    var term: MetricTerm? = nil
    @ViewBuilder var trailing: Trailing

    var body: some View {
        HStack(alignment: .center, spacing: 2) {
            Text(title).font(.display(.headline)).foregroundStyle(PL.ink).accessibilityAddTraits(.isHeader)
            if let term { MetricInfoButton(term: term) }
            Spacer(minLength: 8)
            trailing
        }
        .frame(minHeight: 30)
    }
}

extension SectionTitle where Trailing == EmptyView {
    init(_ title: String, term: MetricTerm? = nil) { self.init(title: title, term: term) { EmptyView() } }
}

/// A text button used for "See all" style links in section titles.
struct InlineLink: View {
    let title: String
    let action: () -> Void
    var body: some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Text(title)
                Image(systemName: "chevron.right").font(.system(size: 10, weight: .heavy))
            }
            .font(.label(.footnote)).foregroundStyle(PL.violet)
            .frame(minHeight: 32).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The plain white surface used for charts and grouped rows. Flat, with a hairline edge.
struct Surface<Content: View>: View {
    var padding: CGFloat = 14
    @ViewBuilder var content: Content
    var body: some View {
        VStack(alignment: .leading, spacing: 0) { content }
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(PL.whiteLip, lineWidth: 1.5))
    }
}
