import SwiftUI
import Charts

/// Overall performance. Reading order: what the numbers cover → headline metrics against the comparison →
/// the selected metric by post → best posts → patterns and experiments. Definitions live behind info buttons.
struct InsightsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let report = model.insights(model.insightFilters)
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                PageHeader(title: "Insights") {
                    FilterButton(active: model.insightFilters.isFiltered) { model.sheet = .filters }
                }
                if model.data.posts.isEmpty {
                    EmptyStateView(title: "Nothing to analyze yet",
                                   message: "Add a published TikTok post. Views are enough to start.",
                                   actionTitle: "Add a post") { model.sheet = .addPost }
                } else {
                    InsightsOverview(report: report)
                }
            }
            .foregroundStyle(PL.ink)
            .padding(.horizontal, Space.margin)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .debugScroll(proxy)
        }
        .background(StarCanvas())
        .toolbar(.hidden, for: .navigationBar)
    }
}

// MARK: - Overview

struct InsightsOverview: View {
    @Environment(AppModel.self) private var model
    let report: InsightsReport

    var body: some View {
        VStack(alignment: .leading, spacing: 26) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 4) {
                    ScopeLine(text: report.scopeSummary)
                    MetricInfoButton(term: report.filters.effectiveBasis == .previousPeriod ? .previousPeriod : .typical)
                }
                if report.readings.isEmpty {
                    emptyRange
                } else {
                    MetricGrid(report: report)
                }
            }
            if !report.readings.isEmpty {
                TrendSection(report: report).id("trend")
                TopPosts(report: report).id("posts")
                if !report.insights.isEmpty { takeaways.id("takeaways") }
                groupsSection.id("groups")
                shapeSection.id("shape")
                ExperimentResults(report: report).id("quests")
                coverageSection.id("coverage")
            } else {
                TopPosts(report: report)
            }
        }
    }

    private var emptyRange: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(report.pending.isEmpty ? "No posts match these filters." : "\(InsightsEngine.posts(report.pending.count)) still under a day old.")
                .font(.label(.body))
            Text(report.pending.isEmpty ? "Try a longer range or clear the filters." : "Posts join the dashboard after 24 hours so they're compared at a similar age.")
                .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
            if model.insightFilters.isFiltered || report.filters.range != .all {
                Button("Show all time, all posts") {
                    var f = model.insightFilters.reset
                    f.range = .all
                    model.applyFilters(f)
                }
                .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.white))
    }

    private var takeaways: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Takeaways")
            Surface(padding: 0) {
                ForEach(Array(report.insights.prefix(3).enumerated()), id: \.element.id) { i, insight in
                    if i > 0 { Hairline().padding(.leading, 14) }
                    InsightRow(insight: insight)
                }
            }
        }
    }

    @ViewBuilder private var groupsSection: some View {
        let m = report.filters.metric
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: "By format", term: m.term) {
                if report.unlabeledCount > 0 {
                    InlineLink(title: "Label \(report.unlabeledCount)") { model.sheet = .labelPosts }
                }
            }
            if report.formats.isEmpty {
                Surface {
                    HStack(spacing: 10) {
                        Text("Label posts with a format to compare kinds of videos.").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                        Spacer(minLength: 6)
                        Button("Label") { model.sheet = .labelPosts }
                            .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
                    }
                }
            } else {
                GroupBars(groups: report.formats, metric: m)
            }
            if !report.topics.isEmpty {
                SectionTitle("By topic").padding(.top, 10)
                GroupBars(groups: report.topics, metric: m)
            }
        }
    }

    /// Spread, outliers, and watch share as one aligned strip with a single observation.
    @ViewBuilder private var shapeSection: some View {
        let m = report.filters.metric
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Consistency", term: .consistency)
            Surface(padding: 0) {
                HStack(alignment: .top, spacing: 0) {
                    stat("Middle half", report.consistency.map { "\(m.format($0.low))–\(m.format($0.high))" }, note: report.consistency?.label ?? "Needs 5 posts", term: .consistency)
                    Rectangle().fill(PL.hairline).frame(width: 1)
                    stat("Top post's views", report.outlier.map { Fmt.percent($0.topShare) }, note: report.outlier.map { $0.isDriving ? "Carrying the total" : "No single post dominates" } ?? "Needs 4 posts", term: .outlier)
                    Rectangle().fill(PL.hairline).frame(width: 1)
                    stat("Watched", report.watch.medianShare.map { Fmt.percent($0) }, note: report.watch.medianShare == nil ? "Add watch time" : "of the video, median", term: .watchShare)
                }
                .fixedSize(horizontal: false, vertical: true)
                if let line = shapeLine {
                    Hairline()
                    Text(line).font(.copy(.footnote)).padding(12).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private var shapeLine: String? {
        if let o = report.outlier, o.isDriving { return "“\(o.topTitle)” is carrying your total. Medians keep it from inflating your typical." }
        if let share = report.watch.medianShare, share < 0.4 { return "Viewers typically leave before the halfway point." }
        if report.differentAgeCount > 0 { return "\(InsightsEngine.posts(report.differentAgeCount)) were read at a different age. Compare those loosely." }
        return nil
    }

    private func stat(_ label: String, _ value: String?, note: String, term: MetricTerm) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.label(.caption)).foregroundStyle(PL.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
            Text(value ?? "—").font(value == nil ? .label(.headline) : .number(.headline)).foregroundStyle(value == nil ? PL.inkFaint : PL.ink)
                .monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(note).font(.copy(.caption2)).foregroundStyle(PL.inkSoft).lineLimit(2).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(12)
        .accessibilityElement(children: .combine)
    }

    private var coverageSection: some View {
        let unlocked = report.coverage.filter(\.isUnlocked).count
        return Surface(padding: 0) {
            DisclosureRow(title: "Data coverage", trailing: "\(unlocked) of \(report.coverage.count) metrics") {
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(Array(report.coverage.enumerated()), id: \.element.id) { i, c in
                        if i > 0 { Hairline() }
                        HStack(spacing: 10) {
                            TermText(text: c.metric.title, term: c.metric.term, font: .copy(.footnote))
                            Spacer()
                            Text("\(c.have) of \(c.total)").font(.label(.footnote)).monospacedDigit()
                                .foregroundStyle(c.isUnlocked ? PL.ink : PL.inkFaint)
                        }
                        .padding(.vertical, 7)
                    }
                    Text("Metrics unlock with 3 posts that include them. Blank never counts as zero.")
                        .font(.copy(.caption)).foregroundStyle(PL.inkSoft).padding(.top, 6)
                }
            }
            .padding(.horizontal, 14)
        }
    }
}

// MARK: - Headline metrics

/// Every dashboard metric with its change. Tapping one charts it.
struct MetricGrid: View {
    @Environment(AppModel.self) private var model
    let report: InsightsReport

    var body: some View {
        let goal = DashMetric.forGoal(model.profile.goal)
        let order: [DashMetric] = [.views, goal] + DashMetric.allCases.filter { $0 != .views && $0 != goal && $0 != .commentsPerK }
        KPIGrid {
            ForEach(order) { m in
                if let c = report.table.first(where: { $0.metric == m }) {
                    KPITile(label: m.chipTitle, value: display(c), change: change(c), caption: caption(c),
                            selected: report.filters.metric == m) {
                        withAnimation(.snappy(duration: 0.25)) { model.setInsightMetric(m) }
                    }
                }
            }
        }
    }

    private func display(_ c: MetricChange) -> ValueDisplay {
        if let v = c.current.value { return .value(c.metric.format(v)) }
        return c.current.missing > 0 && c.current.count == 0 ? .missing : .tooFew(c.current.count)
    }

    private func change(_ c: MetricChange) -> (text: String, up: Bool)? {
        guard let t = c.changeText else { return nil }
        return (t, c.isUp)
    }

    private func caption(_ c: MetricChange) -> String? {
        if c.changeText != nil { return c.comparison.value.map { "from \(c.metric.format($0))" } }
        if c.current.value == nil { return nil }
        return "Too few to compare"
    }
}

// MARK: - Trend chart

struct TrendSection: View {
    @Environment(AppModel.self) private var model
    let report: InsightsReport
    @State private var selected: Date?

    var body: some View {
        let m = report.filters.metric
        let points = report.series
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: "\(m.chipTitle) by post", term: m.term) {
                Menu {
                    Picker("Metric", selection: Binding(get: { m }, set: { model.setInsightMetric($0) })) {
                        ForEach(DashMetric.allCases) { Text($0.title).tag($0) }
                    }
                } label: {
                    HStack(spacing: 3) {
                        Text("Metric")
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 10, weight: .heavy))
                    }
                    .font(.label(.footnote)).foregroundStyle(PL.violet).frame(minHeight: 32)
                }
            }
            Surface {
                if points.count < 2 {
                    Text(points.isEmpty ? "No posts here have \(m.requiredInputs) yet." : "One post so far. The chart starts at two.")
                        .font(.copy(.subheadline)).foregroundStyle(PL.inkSoft).padding(.vertical, 8)
                } else {
                    let focus = nearest(points)
                    callout(focus, points: points, m: m)
                        .frame(minHeight: 44, alignment: .topLeading)
                        .padding(.bottom, 8)
                    Chart {
                        ForEach(points) { p in
                            BarMark(x: .value("Posted", p.date, unit: .day), y: .value(m.unit, p.value), width: .ratio(0.7))
                                .foregroundStyle(color(p, focus: focus))
                                .cornerRadius(4)
                        }
                        ForEach(points.filter { $0.typical != nil }) { p in
                            LineMark(x: .value("Posted", p.date, unit: .day), y: .value("Typical", p.typical ?? 0))
                                .foregroundStyle(PL.ink.opacity(0.55))
                                .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [3, 4]))
                                .interpolationMethod(.stepCenter)
                        }
                        if let focus {
                            RuleMark(x: .value("Posted", focus.date, unit: .day))
                                .foregroundStyle(PL.violet.opacity(0.25))
                                .lineStyle(StrokeStyle(lineWidth: 1))
                        }
                    }
                    .chartXSelection(value: $selected)
                    .chartXAxis {
                        AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                            AxisGridLine().foregroundStyle(PL.hairline)
                            AxisValueLabel(format: .dateTime.month(.abbreviated).day()).font(.system(.caption2, design: .rounded, weight: .bold))
                        }
                    }
                    .chartYAxis {
                        AxisMarks(position: .leading, values: .automatic(desiredCount: 4)) { v in
                            AxisGridLine().foregroundStyle(PL.hairline)
                            AxisValueLabel { if let d = v.as(Double.self) { Text(m.format(d)) } }
                                .font(.system(.caption2, design: .rounded, weight: .bold))
                        }
                    }
                    .frame(height: 200)
                    .locksPaging()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(accessibilitySummary(points, m))
                    .accessibilityChartDescriptor(TrendDescriptor(points: points, metric: m))
                    legend(points)
                        .padding(.top, 10)
                }
            }
        }
    }

    @ViewBuilder private func callout(_ focus: SeriesPoint?, points: [SeriesPoint], m: DashMetric) -> some View {
        if let focus {
            HStack(alignment: .top, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(focus.title).font(.label(.subheadline)).lineLimit(1)
                    HStack(spacing: 6) {
                        Text(m.format(focus.value)).font(.number(.subheadline)).monospacedDigit()
                        if let t = focus.typical, t > 0 {
                            let r = focus.value / t
                            DeltaChip(text: Fmt.multiplier(r) + " typical", up: r >= 1, neutral: abs(r - 1) < 0.1)
                        }
                        Text(Fmt.day(focus.date, tz: model.profile.schedule.timeZone)).font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                    }
                }
                Spacer(minLength: 6)
                Button { model.postsPath.append(.post(focus.id)) } label: {
                    Text("Open").font(.label(.footnote)).foregroundStyle(PL.violet)
                        .padding(.horizontal, 12).frame(minHeight: 32)
                        .background(Capsule().fill(PL.lavenderSoft))
                }
                .buttonStyle(.plain)
            }
        } else {
            let (above, compared) = aboveCount(points)
            VStack(alignment: .leading, spacing: 2) {
                Text(compared > 0 ? "\(above) of \(compared) above your typical" : "\(points.count) posts")
                    .font(.label(.subheadline))
                Text("Touch the chart to inspect a post").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
            }
        }
    }

    private func legend(_ points: [SeriesPoint]) -> some View {
        HStack(spacing: 14) {
            key(color: PL.violet, "Above typical")
            key(color: PL.lavenderLip, "Below")
            HStack(spacing: 5) {
                Capsule().fill(PL.ink.opacity(0.55)).frame(width: 14, height: 2)
                Text("Typical before each post")
            }
        }
        .font(.copy(.caption2)).foregroundStyle(PL.inkSoft)
        .accessibilityHidden(true)
    }

    private func key(color: Color, _ text: String) -> some View {
        HStack(spacing: 5) {
            RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 9, height: 9)
            Text(text)
        }
    }

    private func color(_ p: SeriesPoint, focus: SeriesPoint?) -> Color {
        if let focus, focus.id != p.id { return (p.typical.map { p.value >= $0 } ?? true) ? PL.violet.opacity(0.35) : PL.lavender }
        guard let t = p.typical else { return PL.violet.opacity(0.7) }
        return p.value >= t ? PL.violet : PL.lavenderLip
    }

    private func nearest(_ points: [SeriesPoint]) -> SeriesPoint? {
        guard let selected else { return nil }
        return points.min { abs($0.date.timeIntervalSince(selected)) < abs($1.date.timeIntervalSince(selected)) }
    }

    private func aboveCount(_ points: [SeriesPoint]) -> (above: Int, compared: Int) {
        let withTypical = points.filter { $0.typical != nil }
        return (withTypical.filter { $0.value >= ($0.typical ?? 0) }.count, withTypical.count)
    }

    private func accessibilitySummary(_ points: [SeriesPoint], _ m: DashMetric) -> String {
        let values = points.map(\.value)
        let (above, compared) = aboveCount(points)
        return "Bar chart of \(m.title) for \(points.count) posts, from \(m.format(values.min() ?? 0)) to \(m.format(values.max() ?? 0)) \(m.unit). \(above) of \(compared) were above your typical."
    }
}

struct TrendDescriptor: AXChartDescriptorRepresentable {
    let points: [SeriesPoint]
    let metric: DashMetric

    func makeChartDescriptor() -> AXChartDescriptor {
        let values = points.map(\.value)
        let x = AXCategoricalDataAxisDescriptor(title: "Post", categoryOrder: points.map(\.title))
        let y = AXNumericDataAxisDescriptor(title: metric.title, range: (values.min() ?? 0)...(max(values.max() ?? 1, (values.min() ?? 0) + 0.0001)),
                                            gridlinePositions: []) { metric.format($0) }
        let series = AXDataSeriesDescriptor(name: metric.title, isContinuous: false,
                                            dataPoints: points.map { AXDataPoint(x: $0.title, y: $0.value) })
        return AXChartDescriptor(title: "\(metric.title) by post", summary: nil, xAxis: x, yAxis: y, additionalAxes: [], series: [series])
    }
}

// MARK: - Top posts

/// The best posts in the current view for the selected metric, each against the typical at the time.
struct TopPosts: View {
    @Environment(AppModel.self) private var model
    let report: InsightsReport

    var body: some View {
        let m = report.filters.metric
        let ranked = report.series.sorted { $0.value > $1.value }.prefix(3)
        let all = PostsList.filtered(model.data.posts, filters: report.filters, now: model.now)
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: ranked.isEmpty ? "Posts" : "Top posts by \(m.chipTitle.lowercased())") {
                InlineLink(title: "All \(all.count)") { model.postsPath.append(.allPosts) }
            }
            Surface(padding: 0) {
                if ranked.isEmpty {
                    ForEach(Array(all.prefix(3).enumerated()), id: \.element.id) { i, post in
                        if i > 0 { Hairline().padding(.leading, 72) }
                        Button { model.postsPath.append(.post(post.id)) } label: { CompactPostRow(post: post, value: post.latestMetrics.map { Fmt.count($0.views) }, unit: "views") }
                            .buttonStyle(HubRowPress())
                    }
                    if all.isEmpty {
                        Text("No posts match these filters.").font(.copy(.footnote)).foregroundStyle(PL.inkSoft).padding(14)
                    }
                } else {
                    ForEach(Array(ranked.enumerated()), id: \.element.id) { i, p in
                        if i > 0 { Hairline().padding(.leading, 72) }
                        if let post = model.data.post(p.id) {
                            Button { model.postsPath.append(.post(post.id)) } label: {
                                CompactPostRow(post: post, rank: i + 1, value: m.format(p.value), unit: m == .views ? "views" : m.unit,
                                               ratio: p.typical.flatMap { $0 > 0 ? p.value / $0 : nil })
                            }
                            .buttonStyle(HubRowPress())
                        }
                    }
                }
            }
        }
    }
}

/// A dense post row: cover, title, state, and one number with its comparison.
struct CompactPostRow: View {
    @Environment(AppModel.self) private var model
    let post: Post
    var rank: Int? = nil
    var value: String?
    var unit: String
    var ratio: Double? = nil

    var body: some View {
        HStack(spacing: 12) {
            PostCover(post: post, width: 44, avatar: model.profile.avatar)
            VStack(alignment: .leading, spacing: 3) {
                Text(post.title).font(.label(.subheadline)).lineLimit(1)
                HStack(spacing: 6) {
                    OutcomePill(outcome: post.recap?.outcome, pendingLabel: "Recap soon")
                    Text(Fmt.day(post.publishedAt, tz: model.profile.schedule.timeZone)).font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                }
            }
            Spacer(minLength: 6)
            VStack(alignment: .trailing, spacing: 2) {
                Text(value ?? "—").font(.number(.subheadline)).monospacedDigit()
                if let ratio {
                    DeltaChip(text: Fmt.multiplier(ratio), up: ratio >= 1, neutral: abs(ratio - 1) < 0.1)
                } else {
                    Text(unit).font(.copy(.caption2)).foregroundStyle(PL.inkSoft)
                }
            }
            Image(systemName: "chevron.right").font(.system(size: 11, weight: .heavy)).foregroundStyle(PL.inkFaint)
        }
        .foregroundStyle(PL.ink)
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Takeaway rows

/// One observation in a line or two. Numbers, caveats, and what to try open on tap.
struct InsightRow: View {
    let insight: Insight
    @State private var open = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Button {
                withAnimation(.snappy(duration: 0.25)) { open.toggle() }
            } label: {
                HStack(alignment: .top, spacing: 10) {
                    Circle().fill(dot).frame(width: 8, height: 8).padding(.top, 6)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(insight.headline).font(.label(.subheadline)).multilineTextAlignment(.leading)
                        Text(insight.observation).font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                            .lineLimit(open ? nil : 2).multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 4)
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .heavy)).foregroundStyle(PL.inkFaint)
                        .rotationEffect(.degrees(open ? 180 : 0)).padding(.top, 4)
                }
                .foregroundStyle(PL.ink)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(open ? "Expanded" : "Collapsed")
            if open {
                VStack(alignment: .leading, spacing: 6) {
                    Label(insight.basis, systemImage: "number").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                    if let caveat = insight.caveat {
                        Label(caveat, systemImage: "exclamationmark.bubble").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                    }
                    if let s = insight.suggestion {
                        Label(s, systemImage: "flask").font(.copy(.caption)).foregroundStyle(PL.ink)
                    }
                }
                .padding(.leading, 18)
                .fixedSize(horizontal: false, vertical: true)
                .transition(.opacity)
            }
        }
        .padding(14)
    }

    private var dot: Color {
        switch insight.kind {
        case .improving: PL.up
        case .declining: PL.down
        case .test: PL.violet
        default: PL.lavenderLip
        }
    }
}

// MARK: - Experiments

/// Quest attempts compared with the creator's usual. Experiment tracking across posts.
struct ExperimentResults: View {
    @Environment(AppModel.self) private var model
    let report: InsightsReport

    var body: some View {
        let kept = report.quests.filter { $0.verdict == .above }.count
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: "Experiments") {
                if !report.quests.isEmpty {
                    Text("\(kept) of \(report.quests.count) above usual").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                }
            }
            Surface(padding: 0) {
                if report.quests.isEmpty {
                    HStack(spacing: 10) {
                        Image(systemName: "flask").foregroundStyle(PL.violet)
                        Text(model.data.activeQuest == nil ? "Accept a quest from a post, try it, and its result lands here."
                             : "Your active quest is waiting for your next post.")
                            .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                    }
                    .padding(14)
                } else {
                    ForEach(Array(report.quests.enumerated()), id: \.element.id) { i, q in
                        if i > 0 { Hairline().padding(.leading, 14) }
                        Button { model.postsPath.append(.post(q.post.id)) } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(QuestLibrary.template(q.quest.templateID).title).font(.label(.subheadline)).lineLimit(1)
                                    Text("“\(q.post.title)” · \(q.metric.title)").font(.copy(.caption)).foregroundStyle(PL.inkSoft).lineLimit(1)
                                }
                                Spacer(minLength: 6)
                                verdict(q)
                            }
                            .foregroundStyle(PL.ink)
                            .padding(.horizontal, 14).padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(HubRowPress())
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    @ViewBuilder private func verdict(_ q: QuestResult) -> some View {
        switch q.verdict {
        case .above: DeltaChip(text: q.comparison.flatMap(Fmt.change) ?? "Above", up: true)
        case .below: DeltaChip(text: q.comparison.flatMap(Fmt.change) ?? "Below", up: false)
        case .near: DeltaChip(text: "Near usual", up: true, neutral: true)
        case .unknown: Text(q.comparison == nil ? "Pending" : "Too few").font(.label(.caption)).foregroundStyle(PL.inkFaint)
        }
    }
}

// MARK: - Group bars

struct GroupBars: View {
    let groups: [GroupResult]
    let metric: DashMetric

    var body: some View {
        let maxV = groups.compactMap { $0.aggregate.count >= 2 ? $0.aggregate.value : nil }.max() ?? 1
        let top = groups.filter { $0.aggregate.count >= 2 }.max { ($0.aggregate.value ?? 0) < ($1.aggregate.value ?? 0) }?.id
        Surface {
            VStack(alignment: .leading, spacing: 12) {
                ForEach(groups) { g in
                    let ok = g.aggregate.count >= 2 && g.aggregate.value != nil
                    VStack(alignment: .leading, spacing: 5) {
                        HStack(spacing: 6) {
                            Text(g.title).font(.label(.footnote)).lineLimit(1)
                            Text("\(g.postCount)").font(.copy(.caption2)).foregroundStyle(PL.inkFaint).monospacedDigit()
                            Spacer()
                            Text(ok ? metric.format(g.aggregate.value ?? 0) : (g.aggregate.count < 2 ? "Too few" : "Not entered"))
                                .font(ok ? .number(.footnote) : .label(.caption)).monospacedDigit()
                                .foregroundStyle(ok ? PL.ink : PL.inkFaint)
                        }
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(PL.lavenderSoft)
                                if ok, let v = g.aggregate.value {
                                    Capsule().fill(g.id == top ? PL.violet : PL.lavenderLip)
                                        .frame(width: max(6, geo.size.width * CGFloat(v / max(maxV, 0.0001))))
                                }
                            }
                        }
                        .frame(height: 6)
                    }
                    .accessibilityElement(children: .combine)
                }
                Text("\(metric.aggregation.label.capitalizedFirst). Groups need 2 posts.").font(.copy(.caption2)).foregroundStyle(PL.inkSoft)
            }
        }
    }
}

// MARK: - Label posts

/// Quick labeling: set a format (and topic) on many posts without opening each one.
struct LabelPostsView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            SheetHeader(title: "Label your posts") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    Text("Formats let Postlore compare kinds of posts. Pick the closest one; you can change it any time.")
                        .font(.copy(.subheadline)).foregroundStyle(PL.inkSoft)
                    ForEach(model.data.posts.sorted { $0.publishedAt > $1.publishedAt }) { post in
                        HStack(spacing: 12) {
                            PostCover(post: post, width: 40, avatar: model.profile.avatar)
                            Text(post.title).font(.label(.subheadline)).lineLimit(2)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Menu {
                                Picker("Format", selection: Binding(
                                    get: { post.format },
                                    set: { model.setFormat($0, for: post.id) })) {
                                    Text("No format").tag(ContentFormat?.none)
                                    ForEach(ContentFormat.allCases.filter { $0 != .mixed }) { f in
                                        Label(f.title, systemImage: f.symbol).tag(Optional(f))
                                    }
                                }
                            } label: {
                                HStack(spacing: 4) {
                                    Text(post.format?.title ?? "Choose")
                                        .font(.label(.footnote)).lineLimit(1)
                                    Image(systemName: "chevron.up.chevron.down").font(.caption2.weight(.bold))
                                }
                                .foregroundStyle(post.format == nil ? PL.violet : PL.ink)
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(Capsule().fill(post.format == nil ? PL.violet.opacity(0.12) : PL.sky.opacity(0.35)))
                            }
                            .accessibilityLabel("Format for \(post.title)")
                            .accessibilityValue(post.format?.title ?? "None")
                        }
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white))
                        .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(PL.whiteLip, lineWidth: 2))
                    }
                }
                .foregroundStyle(PL.ink)
                .padding(.horizontal, Space.margin)
                .padding(.bottom, 32)
            }
        }
    }
}
