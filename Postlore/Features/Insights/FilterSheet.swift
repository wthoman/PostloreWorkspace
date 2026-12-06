import SwiftUI

/// Every dashboard filter in one place. Edits stay in a draft until Apply.
struct FilterSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft: InsightFilters

    init(current: InsightFilters) { _draft = State(initialValue: current) }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Cancel") { dismiss() }.font(.label(.body)).foregroundStyle(PL.inkSoft).frame(minHeight: 44)
                Spacer()
                Text("Filters").font(.display(.headline))
                Spacer()
                Button("Reset") { withAnimation(.snappy) { draft = draft.reset } }
                    .font(.label(.body)).foregroundStyle(draft.isFiltered ? PL.violet : PL.inkFaint)
                    .disabled(!draft.isFiltered).frame(minHeight: 44)
            }
            .padding(.horizontal, Space.margin)
            .padding(.top, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    group("Date range") {
                        FlowLayout(spacing: 8) {
                            ForEach(InsightRange.allCases) { r in
                                option(r.title, on: draft.range == r) { draft.range = r }
                            }
                        }
                    }
                    group("Compare with", note: draft.range == .all ? "All time compares with your last 10 posts." : nil) {
                        VStack(spacing: 0) {
                            row(title: "Previous period", detail: draft.range.days.map { "The \($0) days before" } ?? "Not available for all time",
                                on: draft.effectiveBasis == .previousPeriod, disabled: draft.range == .all) { draft.basis = .previousPeriod }
                            Hairline()
                            row(title: "Your typical", detail: "Up to 10 posts before this range",
                                on: draft.effectiveBasis == .typical) { draft.basis = .typical }
                        }
                        .padding(.horizontal, 14)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
                    }
                    group("Format") {
                        FlowLayout(spacing: 8) {
                            ForEach(formatOptions, id: \.self) { f in
                                option(f.title, on: draft.format == f) { draft.format = f }
                            }
                        }
                    }
                    if !topics.isEmpty {
                        group("Topic") {
                            FlowLayout(spacing: 8) {
                                option("All topics", on: draft.topic == nil) { draft.topic = nil }
                                ForEach(topics, id: \.self) { t in
                                    option(t, on: draft.topic == t) { draft.topic = t }
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, Space.margin)
                .padding(.vertical, 18)
            }

            VStack(spacing: 6) {
                Button(matchLabel) {
                    model.applyFilters(draft)
                    dismiss()
                }
                .buttonStyle(.plLime)
            }
            .padding(.horizontal, Space.margin)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background(Color.white.overlay(alignment: .top) { Hairline() }.ignoresSafeArea(edges: .bottom))
        }
        .foregroundStyle(PL.ink)
        .presentationDetents([.large])
    }

    private var matchCount: Int {
        PostsList.filtered(model.data.posts, filters: draft, now: model.now).count
    }

    private var matchLabel: String {
        let n = matchCount
        return "Apply · \(n) post\(n == 1 ? "" : "s")"
    }

    private var formatOptions: [FormatFilter] {
        let used = Set(model.data.posts.compactMap(\.format))
        var out: [FormatFilter] = [.all]
        out += ContentFormat.allCases.filter { used.contains($0) }.map(FormatFilter.format)
        if model.data.posts.contains(where: { $0.format == nil }) { out.append(.unlabeled) }
        if case .format(let f) = draft.format, !used.contains(f) { out.append(draft.format) }
        return out
    }

    private var topics: [String] {
        Array(Set(model.data.posts.compactMap { $0.topic?.nilIfBlank } + model.profile.topicList)).sorted()
    }

    private func group<C: View>(_ title: String, note: String? = nil, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.label(.subheadline)).foregroundStyle(PL.inkSoft).accessibilityAddTraits(.isHeader)
            content()
            if let note { Text(note).font(.copy(.caption)).foregroundStyle(PL.inkSoft) }
        }
    }

    private func option(_ title: String, on: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title).font(.label(.subheadline))
                .foregroundStyle(on ? .white : PL.ink)
                .padding(.horizontal, 14).frame(minHeight: 38)
                .background(Capsule().fill(on ? PL.violet : Color.white))
                .overlay(Capsule().strokeBorder(on ? PL.violet : PL.whiteLip, lineWidth: 1.5))
                .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }

    private func row(title: String, detail: String, on: Bool, disabled: Bool = false, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(title).font(.label(.subheadline))
                    Text(detail).font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                }
                Spacer()
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 20, weight: .semibold)).foregroundStyle(on ? PL.violet : PL.inkFaint)
            }
            .foregroundStyle(PL.ink)
            .frame(minHeight: 54)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.45 : 1)
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }
}

extension InsightsReport {
    /// What the dashboard numbers cover, in one line: range, comparison, filters, sample.
    var scopeSummary: String {
        var parts = [filters.range.title]
        parts.append("vs \(filters.effectiveBasis == .previousPeriod ? (filters.range.days.map { "previous \($0) days" } ?? "typical") : "your typical")")
        if filters.format != .all { parts.append(filters.format.title) }
        if let t = filters.topic { parts.append(t) }
        parts.append(InsightsEngine.posts(readings.count))
        if !pending.isEmpty { parts.append("\(pending.count) pending") }
        return parts.joined(separator: " · ")
    }
}
