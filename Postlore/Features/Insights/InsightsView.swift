import SwiftUI
import Charts

/// The analytics home: takeaways first, the numbers behind them next, details on demand.
/// The full post list is its own page, opened from "Your posts", with the same filters.
struct InsightsView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        @Bindable var model = model
        let report = model.insights(model.insightFilters)
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                AppHeader()
                VStack(alignment: .leading, spacing: 4) {
                    Text("Insights").font(.display(.largeTitle))
                    Text("Your posts compared with your own history, never other creators.")
                        .font(.copy(.subheadline)).foregroundStyle(PL.inkSoft)
                }
                FilterBar(report: report)

                if model.data.posts.isEmpty {
                    EmptyStateView(title: "Nothing to analyze yet",
                                   message: "Add a post you've published. Views is all Postlore needs to start; every extra number unlocks more.",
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

// MARK: - Filters

struct FilterBar: View {
    @Environment(AppModel.self) private var model
    let report: InsightsReport
    var showsMetric = true

    var body: some View {
        @Bindable var model = model
        let f = model.insightFilters
        VStack(alignment: .leading, spacing: 10) {
            FlowLayout(spacing: 8) {
                FilterMenu(label: "Date range", options: InsightRange.allCases.map { ($0, $0.title) }, selection: $model.insightFilters.range)
                if showsMetric {
                    FilterMenu(label: "Compare with",
                               options: f.range == .all ? [(ComparisonBasis.typical, "vs your typical")]
                                                        : ComparisonBasis.allCases.map { ($0, "vs " + $0.title.lowercased()) },
                               selection: Binding(get: { f.effectiveBasis }, set: { model.insightFilters.basis = $0 }))
                }
                FilterMenu(label: "Format", options: formatOptions, selection: $model.insightFilters.format)
            }
            if showsMetric {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(DashMetric.allCases) { m in
                            ChoiceChip(title: m.chipTitle, selected: f.metric == m, tone: .violet) {
                                withAnimation(.snappy) { model.insightFilters.metric = m }
                            }
                        }
                    }
                    .padding(.vertical, 2)
                    .padding(.bottom, 3)
                }
                .accessibilityLabel("Metric")
            }
            if showsMetric {
                Text(summary).font(.label(.caption)).foregroundStyle(PL.inkSoft)
                    .accessibilityLabel("Showing \(summary)")
            }
        }
    }

    private var formatOptions: [(FormatFilter, String)] {
        var out: [(FormatFilter, String)] = [(.all, "All formats")]
        let used = Set(model.data.posts.compactMap(\.format))
        for f in ContentFormat.allCases where used.contains(f) { out.append((.format(f), f.title)) }
        out.append((.unlabeled, "Unlabeled"))
        return out
    }

    private var summary: String {
        var parts = [report.filters.range.title]
        if showsMetric { parts.append("vs \(report.comparisonLabel)") }
        if report.filters.format != .all { parts.append(report.filters.format.title) }
        parts.append(InsightsEngine.posts(report.readings.count))
        if !report.pending.isEmpty { parts.append("\(report.pending.count) pending") }
        return parts.joined(separator: " · ")
    }
}

// MARK: - Overview

struct InsightsOverview: View {
    @Environment(AppModel.self) private var model
    let report: InsightsReport

    var body: some View {
        VStack(alignment: .leading, spacing: Space.section) {
            if report.readings.isEmpty {
                emptyRange
                postsSection
            } else {
                takeaways
                postsSection.id("posts")
                TrendSection(report: report).id("trend")
                ComparisonTable(report: report).id("table")
                shapeSection.id("shape")
                groupsSection.id("groups")
                watchSection.id("watch")
                questSection.id("quests")
                coverageSection.id("coverage")
                Text("Every number here comes from what you entered or confirmed. Patterns describe what happened; they don't show what caused it.")
                    .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
            }
        }
    }

    private var emptyRange: some View {
        VStack(alignment: .leading, spacing: 10) {
            DashHeader(title: "No posts in this view")
            Text(report.pending.isEmpty
                 ? "Nothing matches \(report.filters.range.title.lowercased())\(report.filters.format == .all ? "" : " and \(report.filters.format.title.lowercased())"). Try a longer range or another format."
                 : "\(InsightsEngine.posts(report.pending.count)) in this range \(report.pending.count == 1 ? "is" : "are") under a day old. Postlore waits a day so posts are compared at a similar age.")
                .font(.copy(.subheadline)).foregroundStyle(PL.inkSoft)
            Button("Show all time") {
                model.insightFilters.range = .all
                model.insightFilters.format = .all
            }
            .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
        }
    }

    private var postsSection: some View {
        let posts = PostsList.filtered(model.data.posts, filters: report.filters, now: model.now)
        return VStack(alignment: .leading, spacing: 10) {
            DashHeader(title: "Your posts", trailing: posts.count == model.data.posts.count ? InsightsEngine.posts(posts.count) : "\(posts.count) of \(model.data.posts.count) posts")
            ForEach(posts.prefix(3)) { post in
                Button { model.postsPath.append(.post(post.id)) } label: { PostRow(post: post) }
                    .buttonStyle(ChunkPress(tone: .white, radius: 24))
            }
            Button { model.postsPath.append(.allPosts) } label: {
                HStack {
                    Text("See all posts").font(.label(.subheadline))
                    Spacer()
                    Image(systemName: "chevron.right").font(.footnote.weight(.heavy)).foregroundStyle(PL.inkFaint)
                }
                .foregroundStyle(PL.violet)
                .padding(.horizontal, 16).frame(minHeight: 50)
            }
            .buttonStyle(ChunkPress(tone: .white, radius: 20, lip: 3))
            .accessibilityHint("Opens the full list of posts")
        }
    }

    private var takeaways: some View {
        VStack(alignment: .leading, spacing: 10) {
            DashHeader(title: "Key takeaways")
            ForEach(report.insights) { InsightCard(insight: $0) }
        }
    }

    // Consistency and outliers share one group: both are about the shape of your results.
    @ViewBuilder private var shapeSection: some View {
        let m = report.filters.metric
        VStack(alignment: .leading, spacing: 10) {
            DashHeader(title: "How spread out your results are", term: .consistency)
            DataGroup {
                if let c = report.consistency {
                    row(title: "Middle half of posts", value: "\(m.format(c.low))–\(m.format(c.high))", detail: "\(c.label). Median \(m.format(c.median)) \(m.unit), \(InsightsEngine.posts(c.count)).")
                } else {
                    row(title: "Middle half of posts", value: "Too few posts", detail: "Needs 5 posts with \(m.requiredInputs) in this view.", muted: true)
                }
                Hairline()
                if let o = report.outlier {
                    row(title: "Top post's share of views", value: Fmt.percent(o.topShare),
                        detail: o.isDriving ? "“\(o.topTitle)” is carrying the total. Medians keep it from inflating your typical." : "No single post dominates. Average \(Fmt.count(o.mean)), median \(Fmt.count(o.median)).")
                } else {
                    row(title: "Top post's share of views", value: "Too few posts", detail: "Needs 4 posts in this view.", muted: true)
                }
                if report.differentAgeCount > 0 {
                    Hairline()
                    HStack(alignment: .top, spacing: 8) {
                        Text("\(InsightsEngine.posts(report.differentAgeCount)) were read at a different age than the others, so compare those loosely.")
                            .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                        MetricInfoButton(term: .observationAge)
                    }
                    .padding(.vertical, 10)
                }
            }
        }
    }

    private func row(title: String, value: String, detail: String, muted: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.label(.subheadline))
                Spacer()
                Text(value).font(muted ? .label(.subheadline) : .number(.headline)).foregroundStyle(muted ? PL.inkFaint : PL.ink).monospacedDigit()
            }
            Text(detail).font(.copy(.footnote)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 10)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private var groupsSection: some View {
        let m = report.filters.metric
        VStack(alignment: .leading, spacing: 10) {
            DashHeader(title: "By format", subtitle: "\(m.title), \(m.aggregation.label). Groups need 2 or more posts to show a value.")
            if report.formats.isEmpty {
                unlock(text: "Label your posts with a format (tutorial, storytelling…) to see which kinds of posts do best for you.",
                       action: "Label posts") { model.sheet = .labelPosts }
            } else {
                GroupBars(groups: report.formats, metric: m)
                if report.unlabeledCount > 0 {
                    Button { model.sheet = .labelPosts } label: {
                        Text("\(InsightsEngine.posts(report.unlabeledCount)) unlabeled. Label them").font(.label(.footnote)).foregroundStyle(PL.violet)
                            .frame(minHeight: 32).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            if !report.topics.isEmpty {
                DashHeader(title: "By topic").padding(.top, 8)
                GroupBars(groups: report.topics, metric: m)
            }
        }
    }

    private var watchSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            DashHeader(title: "Watch time vs length", term: .watchShare)
            DataGroup {
                if let share = report.watch.medianShare {
                    row(title: "Median post watched", value: Fmt.percent(share),
                        detail: "\(report.watch.medianSeconds.map { "Median average watch \(Fmt.seconds($0))." } ?? "") Based on \(InsightsEngine.posts(report.watch.count)) with average watch time and length.")
                    Hairline()
                    Text(share < 0.4 ? "Viewers typically leave before the halfway point. Getting to the point sooner is one thing to test."
                         : share < 0.7 ? "Viewers typically stay for a good part of the video."
                         : "Viewers typically stay for most of the video.")
                        .font(.copy(.footnote)).padding(.vertical, 10)
                } else {
                    row(title: "Median post watched", value: "Not entered",
                        detail: "Add average watch time to posts (it's in TikTok Studio under Video analytics) to unlock this.", muted: true)
                }
            }
        }
    }

    private var questSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            DashHeader(title: "Quest results", subtitle: "Posts where you tried a quest, compared with your usual. All time.")
            if report.quests.isEmpty {
                Text(model.data.activeQuest == nil ? "Accept a quest from a recap, try it on a post, and its result appears here."
                     : "Your active quest is waiting. Try it on your next post.")
                    .font(.copy(.subheadline)).foregroundStyle(PL.inkSoft)
            } else {
                DataGroup {
                    ForEach(Array(report.quests.enumerated()), id: \.element.id) { i, q in
                        if i > 0 { Hairline() }
                        Button { model.postsPath.append(.post(q.post.id)) } label: {
                            HStack(spacing: 12) {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(QuestLibrary.template(q.quest.templateID).title).font(.label(.subheadline))
                                    Text("On “\(q.post.title)” · \(q.metric.title)").font(.copy(.footnote)).foregroundStyle(PL.inkSoft).lineLimit(1)
                                }
                                Spacer(minLength: 6)
                                verdict(q)
                            }
                            .padding(.vertical, 10)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityElement(children: .combine)
                    }
                }
                Text("One post can't show a quest caused a result. A quest that lands above usual twice is worth keeping.")
                    .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
            }
        }
    }

    @ViewBuilder private func verdict(_ q: QuestResult) -> some View {
        switch q.verdict {
        case .above: DeltaChip(text: q.comparison.flatMap(Fmt.change) ?? "Above", up: true)
        case .below: DeltaChip(text: q.comparison.flatMap(Fmt.change) ?? "Below", up: false)
        case .near: Text("Near usual").font(.label(.caption)).foregroundStyle(PL.inkSoft)
        case .unknown: Text(q.comparison == nil ? "Pending" : "Not enough data").font(.label(.caption)).foregroundStyle(PL.inkFaint)
        }
    }

    private var coverageSection: some View {
        let locked = report.coverage.filter { !$0.isUnlocked }
        return VStack(alignment: .leading, spacing: 10) {
            DashHeader(title: "Data coverage", subtitle: "Which numbers your posts include. Blank is never counted as zero.")
            DataGroup {
                ForEach(Array(report.coverage.enumerated()), id: \.element.id) { i, c in
                    if i > 0 { Hairline() }
                    HStack(spacing: 10) {
                        TermText(text: c.metric.title, term: c.metric.term, font: .copy(.subheadline))
                        Spacer()
                        Text("\(c.have) of \(c.total)").font(.label(.footnote)).monospacedDigit()
                            .foregroundStyle(c.isUnlocked ? PL.ink : PL.inkFaint)
                        Image(systemName: c.isUnlocked ? "checkmark.circle.fill" : "lock.fill")
                            .font(.footnote).foregroundStyle(c.isUnlocked ? PL.limeLip : PL.inkFaint)
                            .accessibilityLabel(c.isUnlocked ? "Unlocked" : "Needs 3 posts")
                    }
                    .padding(.vertical, 8)
                }
            }
            if let first = locked.first {
                unlock(text: "\(first.metric.title) needs \(first.metric.requiredInputs) on at least 3 posts. Add them when you update a post.",
                       action: "See your posts") { model.postsPath = [.allPosts] }
            }
        }
    }

    private func unlock(text: String, action: String, perform: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 10) {
                Image(systemName: "lock.open.fill").foregroundStyle(PL.violet)
                Text(text).font(.copy(.footnote)).fixedSize(horizontal: false, vertical: true)
            }
            Button(action, action: perform).buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(PL.lavenderSoft))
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
        VStack(alignment: .leading, spacing: 10) {
            DashHeader(title: "\(m.title) by post", subtitle: "Each bar is one post (\(m.unit)). The line is your typical before that post.", term: m.term)
            DataGroup {
                if points.count < 2 {
                    Text(points.isEmpty ? "No posts here have \(m.requiredInputs) yet." : "One post so far. The trend appears with two or more.")
                        .font(.copy(.subheadline)).foregroundStyle(PL.inkSoft).padding(.vertical, 14)
                } else {
                    let focus = nearest(points)
                    VStack(alignment: .leading, spacing: 4) {
                        if let focus {
                            Text(focus.title).font(.label(.subheadline)).lineLimit(1)
                            Text("\(m.format(focus.value)) \(m.unit)\(focus.typical.map { " · typical \(m.format($0))" } ?? "") · \(Fmt.day(focus.date, tz: model.profile.schedule.timeZone))")
                                .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                        } else {
                            Text("Touch and drag across the chart to see each post.").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                        }
                    }
                    .frame(minHeight: 40, alignment: .topLeading)
                    .padding(.top, 10)
                    Chart {
                        ForEach(points) { p in
                            BarMark(x: .value("Posted", p.date, unit: .day), y: .value(m.unit, p.value), width: .ratio(0.7))
                                .foregroundStyle(focus?.id == p.id ? PL.violet : PL.lavenderLip)
                                .cornerRadius(5)
                        }
                        ForEach(points.filter { $0.typical != nil }) { p in
                            LineMark(x: .value("Posted", p.date, unit: .day), y: .value("Typical", p.typical ?? 0))
                                .foregroundStyle(PL.ink.opacity(0.55))
                                .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [3, 4]))
                                .interpolationMethod(.monotone)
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
                    .frame(height: 190)
                    .padding(.bottom, 10)
                    .locksPaging()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(accessibilitySummary(points, m))
                    .accessibilityChartDescriptor(TrendDescriptor(points: points, metric: m))
                    Hairline()
                    Text(takeaway(points, m)).font(.copy(.footnote)).padding(.vertical, 10).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func nearest(_ points: [SeriesPoint]) -> SeriesPoint? {
        guard let selected else { return nil }
        return points.min { abs($0.date.timeIntervalSince(selected)) < abs($1.date.timeIntervalSince(selected)) }
    }

    private func aboveCount(_ points: [SeriesPoint]) -> (above: Int, compared: Int) {
        let withTypical = points.filter { $0.typical != nil }
        return (withTypical.filter { $0.value > ($0.typical ?? 0) }.count, withTypical.count)
    }

    private func takeaway(_ points: [SeriesPoint], _ m: DashMetric) -> String {
        let (above, compared) = aboveCount(points)
        guard compared > 0 else { return "Your typical line appears once 3 earlier posts have \(m.requiredInputs)." }
        return "\(above) of \(compared) posts with enough history landed above your typical at the time."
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

// MARK: - Comparison table

struct ComparisonTable: View {
    @Environment(AppModel.self) private var model
    let report: InsightsReport

    var body: some View {
        let label = report.filters.effectiveBasis == .previousPeriod ? "Previous" : "Typical"
        VStack(alignment: .leading, spacing: 10) {
            DashHeader(title: "Compared with \(report.comparisonLabel)",
                       subtitle: "Changes appear when both sides have at least 3 posts. Post counts in brackets.",
                       term: report.filters.effectiveBasis == .previousPeriod ? .previousPeriod : .typical)
            DataGroup {
                HStack {
                    Text("Measure").frame(maxWidth: .infinity, alignment: .leading)
                    Text("Now").frame(width: 66, alignment: .trailing)
                    Text(label).frame(width: 66, alignment: .trailing)
                    Text("Change").frame(width: 62, alignment: .trailing)
                }
                .font(.label(.caption)).foregroundStyle(PL.inkSoft)
                .padding(.vertical, 8)
                .accessibilityHidden(true)
                ForEach(report.table, id: \.metric) { c in
                    Hairline()
                    tableRow(c)
                }
            }
            if report.selected.comparison.count < 3 {
                VStack(alignment: .leading, spacing: 8) {
                    Text(report.filters.effectiveBasis == .previousPeriod
                         ? "Only \(InsightsEngine.posts(report.selected.comparison.count)) in the previous period. Try a longer range or compare with your typical."
                         : "Only \(InsightsEngine.posts(report.selected.comparison.count)) before this period. A shorter range leaves more history to compare with.")
                        .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                    HStack(spacing: 8) {
                        if report.filters.range != .days90 && report.filters.range != .all {
                            Button("Use last 90 days") { model.insightFilters.range = .days90 }
                                .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
                        }
                        if report.filters.range != .days7 {
                            Button("Use last 7 days") { model.insightFilters.range = .days7 }
                                .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
                        }
                    }
                }
            }
        }
    }

    private func cell(_ a: Aggregate, _ m: DashMetric) -> some View {
        VStack(alignment: .trailing, spacing: 0) {
            Text(a.value.map(m.format) ?? "—").font(a.value == nil ? .label(.footnote) : .number(.subheadline))
                .foregroundStyle(a.value == nil ? PL.inkFaint : PL.ink).monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
            Text("(\(a.count))").font(.copy(.caption2)).foregroundStyle(PL.inkFaint).monospacedDigit()
        }
        .frame(width: 66, alignment: .trailing)
    }

    private func tableRow(_ c: MetricChange) -> some View {
        HStack(alignment: .center) {
            TermText(text: c.metric.title, term: c.metric.term, font: .copy(.footnote))
                .frame(maxWidth: .infinity, alignment: .leading)
            cell(c.current, c.metric)
            cell(c.comparison, c.metric)
            Group {
                if let t = c.changeText {
                    Text(t).font(.system(.caption, design: .rounded, weight: .heavy)).monospacedDigit()
                        .foregroundStyle(PL.ink)
                        .padding(.horizontal, 6).padding(.vertical, 2)
                        .background(Capsule().fill(c.isMeaningful ? (c.isUp ? PL.lime : PL.pink) : PL.lavenderSoft))
                } else {
                    Text(c.current.value == nil && c.current.missing > 0 ? "Not entered" : "Too few")
                        .font(.copy(.caption2)).foregroundStyle(PL.inkFaint).multilineTextAlignment(.trailing)
                }
            }
            .frame(width: 62, alignment: .trailing)
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibility(c))
    }

    private func accessibility(_ c: MetricChange) -> String {
        let m = c.metric
        let now = c.current.value.map { "\(m.format($0)) from \(InsightsEngine.posts(c.current.count))" } ?? "not available"
        let then = c.comparison.value.map { "\(m.format($0)) from \(InsightsEngine.posts(c.comparison.count))" } ?? "not available"
        return "\(m.title): now \(now), compared with \(then). \(c.changeText.map { "Change \($0)" } ?? "No change shown, too few posts")."
    }
}

// MARK: - Group bars

struct GroupBars: View {
    let groups: [GroupResult]
    let metric: DashMetric

    var body: some View {
        let maxV = groups.compactMap { $0.aggregate.count >= 2 ? $0.aggregate.value : nil }.max() ?? 1
        DataGroup {
            ForEach(Array(groups.enumerated()), id: \.element.id) { i, g in
                if i > 0 { Hairline() }
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Label(g.title, systemImage: g.symbol).font(.label(.subheadline)).lineLimit(1)
                        Spacer()
                        if let v = g.aggregate.value, g.aggregate.count >= 2 {
                            Text(metric.format(v)).font(.number(.subheadline)).monospacedDigit()
                        } else {
                            Text(g.aggregate.count < 2 ? "Too few posts" : "Not entered").font(.label(.caption)).foregroundStyle(PL.inkFaint)
                        }
                    }
                    if let v = g.aggregate.value, g.aggregate.count >= 2 {
                        GeometryReader { geo in
                            ZStack(alignment: .leading) {
                                Capsule().fill(PL.lavenderSoft)
                                Capsule().fill(PL.violet).frame(width: max(8, geo.size.width * CGFloat(v / max(maxV, 0.0001))))
                            }
                        }
                        .frame(height: 8)
                    }
                    Text("\(InsightsEngine.posts(g.postCount)) · \(g.aggregate.count) with \(metric.requiredInputs)")
                        .font(.copy(.caption2)).foregroundStyle(PL.inkSoft)
                }
                .padding(.vertical, 10)
                .accessibilityElement(children: .combine)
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
