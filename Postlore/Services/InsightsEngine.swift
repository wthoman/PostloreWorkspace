import Foundation

// MARK: - Filters

enum InsightRange: String, CaseIterable, Identifiable, Codable {
    case days7, days30, days90, all
    var id: String { rawValue }

    var days: Int? {
        switch self {
        case .days7: 7
        case .days30: 30
        case .days90: 90
        case .all: nil
        }
    }

    var title: String {
        switch self {
        case .days7: "Last 7 days"
        case .days30: "Last 30 days"
        case .days90: "Last 90 days"
        case .all: "All time"
        }
    }

    var short: String {
        switch self {
        case .days7: "7 days"
        case .days30: "30 days"
        case .days90: "90 days"
        case .all: "All time"
        }
    }
}

enum ComparisonBasis: String, CaseIterable, Identifiable, Codable {
    case previousPeriod, typical
    var id: String { rawValue }

    var title: String {
        switch self {
        case .previousPeriod: "Previous period"
        case .typical: "Your typical"
        }
    }
}

enum FormatFilter: Hashable, Identifiable, Codable {
    case all, format(ContentFormat), unlabeled
    var id: String {
        switch self {
        case .all: "all"
        case .format(let f): f.rawValue
        case .unlabeled: "unlabeled"
        }
    }

    var title: String {
        switch self {
        case .all: "All formats"
        case .format(let f): f.title
        case .unlabeled: "Unlabeled"
        }
    }

    func matches(_ post: Post) -> Bool {
        switch self {
        case .all: true
        case .format(let f): post.format == f
        case .unlabeled: post.format == nil
        }
    }

    init(from decoder: Decoder) throws {
        let raw = try decoder.singleValueContainer().decode(String.self)
        switch raw {
        case "all": self = .all
        case "unlabeled": self = .unlabeled
        default: self = ContentFormat(rawValue: raw).map(FormatFilter.format) ?? .all
        }
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.singleValueContainer()
        try c.encode(id)
    }
}

/// How a metric is combined across posts. Shown next to every aggregate so nobody mistakes a median for a total.
enum Aggregation {
    case medianPerPost, weightedPerThousand, viewWeighted

    var label: String {
        switch self {
        case .medianPerPost: "median post"
        case .weightedPerThousand: "per 1K views, all posts combined"
        case .viewWeighted: "share of all views"
        }
    }
}

/// The measures the dashboard can chart and compare. Each is built only from fields creators enter.
enum DashMetric: String, CaseIterable, Identifiable, Codable {
    case views, engagementPerK, savesSharesPerK, followersPerK, commentsPerK, completion, watchShare
    var id: String { rawValue }

    var title: String {
        switch self {
        case .views: "Views"
        case .engagementPerK: "Engagement per 1K views"
        case .savesSharesPerK: "Saves + shares per 1K views"
        case .followersPerK: "Follows per 1K views"
        case .commentsPerK: "Comments per 1K views"
        case .completion: "Watched to the end"
        case .watchShare: "Watch time vs length"
        }
    }

    var chipTitle: String {
        switch self {
        case .views: "Views"
        case .engagementPerK: "Engagement"
        case .savesSharesPerK: "Saves + shares"
        case .followersPerK: "Follows"
        case .commentsPerK: "Comments"
        case .completion: "Completion"
        case .watchShare: "Watch share"
        }
    }

    /// Unit shown beside numbers and on chart axes.
    var unit: String {
        switch self {
        case .views: "views"
        case .engagementPerK, .savesSharesPerK, .followersPerK, .commentsPerK: "per 1K views"
        case .completion: "of viewers"
        case .watchShare: "of the video"
        }
    }

    var aggregation: Aggregation {
        switch self {
        case .views, .watchShare: .medianPerPost
        case .engagementPerK, .savesSharesPerK, .followersPerK, .commentsPerK: .weightedPerThousand
        case .completion: .viewWeighted
        }
    }

    var isFraction: Bool { self == .completion || self == .watchShare }

    var term: MetricTerm {
        switch self {
        case .views: .medianViews
        case .engagementPerK: .engagementPerK
        case .savesSharesPerK: .savesSharesPerK
        case .followersPerK: .followersPerK
        case .commentsPerK: .commentsPerK
        case .completion: .completion
        case .watchShare: .watchShare
        }
    }

    /// What has to be entered on a post for it to count.
    var requiredInputs: String {
        switch self {
        case .views: "views"
        case .engagementPerK: "likes, comments, shares, and saves"
        case .savesSharesPerK: "saves and shares"
        case .followersPerK: "followers gained"
        case .commentsPerK: "comments"
        case .completion: "the watched-full-video percentage"
        case .watchShare: "average watch time and video length"
        }
    }

    func format(_ v: Double) -> String {
        switch self {
        case .views: Fmt.count(v)
        case .completion, .watchShare: Fmt.percent(v)
        default: Fmt.rate(v)
        }
    }

    static func forGoal(_ goal: CreatorGoal) -> DashMetric {
        switch goal {
        case .growFollowers: .followersPerK
        case .buildCredibility: .savesSharesPerK
        case .driveSales: .engagementPerK
        }
    }

    /// Per-post value, or nil when inputs are missing or views are too few for a stable rate.
    func value(_ m: PostMetrics, durationSeconds: Int, minViews: Int) -> Double? {
        switch self {
        case .views: return Double(m.views)
        case .completion: return m.completionRate
        case .watchShare:
            guard let avg = m.averageWatchSeconds, durationSeconds > 0 else { return nil }
            return min(1, avg / Double(durationSeconds))
        default:
            guard let n = numerator(m), m.views > 0, m.views >= minViews else { return nil }
            return Double(n) / Double(m.views) * 1000
        }
    }

    /// The count behind a per-1K-views rate.
    func numerator(_ m: PostMetrics) -> Int? {
        switch self {
        case .engagementPerK:
            guard let l = m.likes, let c = m.comments, let s = m.shares, let sv = m.saves else { return nil }
            return l + c + s + sv
        case .savesSharesPerK:
            guard let s = m.shares, let sv = m.saves else { return nil }
            return s + sv
        case .followersPerK: return m.followersGained
        case .commentsPerK: return m.comments
        default: return nil
        }
    }
}

struct InsightFilters: Equatable, Codable {
    var range: InsightRange = .days30
    var basis: ComparisonBasis = .previousPeriod
    var format: FormatFilter = .all
    var metric: DashMetric = .views
    /// Creator topic label, or nil for every topic.
    var topic: String? = nil

    /// Format and topic together. Date range is applied separately.
    func matches(_ post: Post) -> Bool {
        guard format.matches(post) else { return false }
        if let topic { return post.topic == topic }
        return true
    }

    /// True when anything other than the chart metric differs from the defaults.
    var isFiltered: Bool {
        var a = self; a.metric = .views
        return a != InsightFilters()
    }

    /// Defaults for everything the filter sheet controls, keeping the chart metric.
    var reset: InsightFilters { InsightFilters(metric: metric) }

    /// "All time" has no earlier period of the same length, so it always compares with your typical.
    var effectiveBasis: ComparisonBasis { range == .all ? .typical : basis }
}

// MARK: - Results

/// One post measured at a comparable age.
struct PostReading: Identifiable {
    let post: Post
    let snapshot: MetricSnapshot
    /// Hours after publishing when this reading was taken.
    let ageHours: Double
    /// Within the comparable-age window of the standard observation age.
    let comparable: Bool
    var id: UUID { post.id }
    var metrics: PostMetrics { snapshot.metrics }
}

struct Aggregate: Equatable {
    let value: Double?
    /// Posts that had the inputs.
    let count: Int
    /// Posts in the set that were missing the inputs.
    let missing: Int
}

struct MetricChange: Equatable {
    let metric: DashMetric
    let current: Aggregate
    let comparison: Aggregate
    let basis: ComparisonBasis
    let basisDescription: String

    /// Needs at least 3 posts on each side.
    var isComparable: Bool { current.value != nil && comparison.value != nil && current.count >= 3 && comparison.count >= 3 }

    /// Percent change for counts and rates, percentage points for fractions.
    var changeValue: Double? {
        guard isComparable, let c = current.value, let b = comparison.value else { return nil }
        if metric.isFraction { return (c - b) * 100 }
        guard b > 0 else { return nil }
        return (c / b - 1) * 100
    }

    var changeText: String? {
        guard let v = changeValue else { return nil }
        let sign = v >= 0 ? "+" : "−"
        return metric.isFraction ? String(format: "%@%.0f pts", sign, abs(v)) : String(format: "%@%.0f%%", sign, abs(v))
    }

    var isMeaningful: Bool {
        guard let v = changeValue else { return false }
        return metric.isFraction ? abs(v) >= 3 : abs(v) >= 15
    }

    var isUp: Bool { (changeValue ?? 0) >= 0 }
}

struct SeriesPoint: Identifiable {
    let id: UUID
    let date: Date
    let title: String
    let value: Double
    /// Median (or weighted rate) of up to 10 earlier posts, when at least 3 exist.
    let typical: Double?
}

struct Consistency: Equatable {
    let low: Double
    let median: Double
    let high: Double
    let count: Int

    enum Level { case steady, mixed, wide }

    var spread: Double { low > 0 ? high / low : .infinity }
    var level: Level { spread <= 1.5 ? .steady : spread <= 2.5 ? .mixed : .wide }

    var label: String {
        switch level {
        case .steady: "Steady"
        case .mixed: "Some variation"
        case .wide: "Widely varied"
        }
    }
}

struct OutlierCheck: Equatable {
    let topPostID: UUID
    let topTitle: String
    let topShare: Double
    let count: Int
    let mean: Double
    let median: Double

    /// One post accounts for an outsized share of the total.
    var isDriving: Bool { count >= 4 && (topShare >= 0.35 || (median > 0 && mean / median >= 1.6)) }
}

struct GroupResult: Identifiable {
    let id: String
    let title: String
    let symbol: String
    let aggregate: Aggregate
    let postCount: Int
}

struct QuestResult: Identifiable {
    let attempt: QuestAttempt
    let quest: Quest
    let post: Post
    let metric: CompareMetric
    let comparison: MetricComparison?
    var id: UUID { attempt.id }

    enum Verdict { case above, near, below, unknown }

    var verdict: Verdict {
        guard let c = comparison, c.hasBaseline else { return .unknown }
        if let pts = c.deltaPoints { return pts >= 3 ? .above : pts <= -3 ? .below : .near }
        guard let r = c.ratio else { return .unknown }
        return r >= 1.1 ? .above : r <= 0.9 ? .below : .near
    }
}

struct Coverage: Identifiable {
    let metric: DashMetric
    let have: Int
    let total: Int
    var id: String { metric.rawValue }
    var isUnlocked: Bool { have >= 3 }
}

struct Insight: Identifiable {
    enum Kind { case improving, declining, pattern, steady, test, unlock }

    let id: String
    let kind: Kind
    /// The takeaway in one line.
    let headline: String
    /// What the numbers show. Never a cause.
    let observation: String
    /// Baseline and sample size behind it.
    let basis: String
    /// A separate, optional idea to test.
    let suggestion: String?
    var metric: DashMetric? = nil
    var caveat: String? = nil
}

struct InsightsReport {
    let filters: InsightFilters
    let periodLabel: String
    let comparisonLabel: String
    /// Posts in the range and format filter that are old enough to compare.
    let readings: [PostReading]
    /// Posts in range that are under a day old: pending, not missing.
    let pending: [Post]
    let differentAgeCount: Int
    let selected: MetricChange
    let table: [MetricChange]
    let series: [SeriesPoint]
    let consistency: Consistency?
    let outlier: OutlierCheck?
    let formats: [GroupResult]
    let unlabeledCount: Int
    let topics: [GroupResult]
    let watch: (medianShare: Double?, medianSeconds: Double?, count: Int)
    let quests: [QuestResult]
    let coverage: [Coverage]
    var insights: [Insight]
    let totalViews: Int

    var isEmpty: Bool { readings.isEmpty }
}

// MARK: - Engine

/// Derived analysis from stored readings only. Deterministic; no invented values.
enum InsightsEngine {

    /// Posts are measured at the reading closest to this age, so newer and older posts are compared fairly.
    static func observationAge(_ config: PostloreConfig) -> TimeInterval { config.recapDelay }

    static func reading(for post: Post, config: PostloreConfig) -> PostReading? {
        let target = observationAge(config)
        guard let snap = Analytics.closestSnapshot(in: post, toAge: target) else { return nil }
        let age = Analytics.age(of: snap, in: post)
        return PostReading(post: post, snapshot: snap, ageHours: age / 3600,
                           comparable: Analytics.isComparable(age, target, factor: config.comparableAgeFactor))
    }

    static func aggregate(_ metric: DashMetric, _ readings: [PostReading], config: PostloreConfig) -> Aggregate {
        let minViews = config.minimumViewsForRates
        switch metric.aggregation {
        case .medianPerPost:
            let values = readings.compactMap { metric.value($0.metrics, durationSeconds: $0.post.durationSeconds, minViews: minViews) }
            return Aggregate(value: Analytics.median(values), count: values.count, missing: readings.count - values.count)
        case .weightedPerThousand:
            var num = 0, views = 0, n = 0
            for r in readings {
                guard let x = metric.numerator(r.metrics), r.metrics.views >= minViews, r.metrics.views > 0 else { continue }
                num += x; views += r.metrics.views; n += 1
            }
            return Aggregate(value: views > 0 ? Double(num) / Double(views) * 1000 : nil, count: n, missing: readings.count - n)
        case .viewWeighted:
            var weighted = 0.0, views = 0, n = 0
            for r in readings {
                guard let c = r.metrics.completionRate, r.metrics.views > 0 else { continue }
                weighted += c * Double(r.metrics.views); views += r.metrics.views; n += 1
            }
            return Aggregate(value: views > 0 ? weighted / Double(views) : nil, count: n, missing: readings.count - n)
        }
    }

    static func build(data: PostloreData, filters: InsightFilters, now: Date, config: PostloreConfig) -> InsightsReport {
        let published = data.posts.filter { $0.publishedAt <= now }.sorted { $0.publishedAt < $1.publishedAt }
        let matching = published.filter { filters.matches($0) }
        let isPending: (Post) -> Bool = { now.timeIntervalSince($0.publishedAt) < config.recapDelay || $0.latestSnapshot == nil }

        let start: Date? = filters.range.days.map { now.addingTimeInterval(-Double($0) * 86_400) }
        let inRange = matching.filter { p in start.map { p.publishedAt >= $0 } ?? true }
        let pending = inRange.filter(isPending)
        let readings = inRange.filter { !isPending($0) }.compactMap { reading(for: $0, config: config) }

        // Comparison set
        let basis = filters.effectiveBasis
        let comparisonReadings: [PostReading]
        let comparisonLabel: String
        if basis == .previousPeriod, let days = filters.range.days, let start {
            let prevStart = start.addingTimeInterval(-Double(days) * 86_400)
            comparisonReadings = matching.filter { $0.publishedAt >= prevStart && $0.publishedAt < start && !isPending($0) }
                .compactMap { reading(for: $0, config: config) }
            comparisonLabel = "the previous \(days) days"
        } else {
            let cutoff = readings.first?.post.publishedAt ?? now
            let prior = matching.filter { $0.publishedAt < cutoff && !isPending($0) }.suffix(config.baselineWindow)
            if filters.range == .all {
                // All time: your typical is the most recent 10 posts, compared with everything.
                comparisonReadings = Array(readings.suffix(config.baselineWindow))
                comparisonLabel = "your last \(min(config.baselineWindow, readings.count)) posts"
            } else {
                comparisonReadings = prior.compactMap { reading(for: $0, config: config) }
                comparisonLabel = "your typical (up to \(config.baselineWindow) posts before this period)"
            }
        }

        func change(_ m: DashMetric) -> MetricChange {
            MetricChange(metric: m, current: aggregate(m, readings, config: config),
                         comparison: aggregate(m, comparisonReadings, config: config), basis: basis, basisDescription: comparisonLabel)
        }
        let table = DashMetric.allCases.map(change)
        let selected = change(filters.metric)

        // Series with a rolling typical drawn from all earlier matching posts.
        let allReadings = matching.filter { !isPending($0) }.compactMap { reading(for: $0, config: config) }
        let series: [SeriesPoint] = readings.compactMap { r in
            guard let v = filters.metric.value(r.metrics, durationSeconds: r.post.durationSeconds, minViews: config.minimumViewsForRates) else { return nil }
            let prior = allReadings.filter { $0.post.publishedAt < r.post.publishedAt }.suffix(config.baselineWindow)
            let typicalAgg = aggregate(filters.metric, Array(prior), config: config)
            return SeriesPoint(id: r.post.id, date: r.post.publishedAt, title: r.post.title, value: v,
                               typical: typicalAgg.count >= 3 ? typicalAgg.value : nil)
        }

        // Consistency across per-post values of the selected metric.
        let perPost = readings.compactMap { filters.metric.value($0.metrics, durationSeconds: $0.post.durationSeconds, minViews: config.minimumViewsForRates) }
        let consistency: Consistency? = perPost.count >= 5 ? {
            let s = perPost.sorted()
            return Consistency(low: quantile(s, 0.25), median: quantile(s, 0.5), high: quantile(s, 0.75), count: s.count)
        }() : nil

        // Outliers on views.
        let totalViews = readings.reduce(0) { $0 + $1.metrics.views }
        let outlier: OutlierCheck? = {
            guard readings.count >= 4, totalViews > 0, let top = readings.max(by: { $0.metrics.views < $1.metrics.views }) else { return nil }
            let views = readings.map { Double($0.metrics.views) }
            return OutlierCheck(topPostID: top.post.id, topTitle: top.post.title, topShare: Double(top.metrics.views) / Double(totalViews),
                                count: readings.count, mean: views.reduce(0, +) / Double(views.count), median: Analytics.median(views) ?? 0)
        }()

        // Formats and topics ignore the format filter so groups can be compared side by side.
        let rangeAll = published.filter { p in (start.map { p.publishedAt >= $0 } ?? true) && !isPending(p) }
            .compactMap { reading(for: $0, config: config) }
        let formats: [GroupResult] = Dictionary(grouping: rangeAll.filter { $0.post.format != nil }, by: { $0.post.format! })
            .map { f, rs in GroupResult(id: f.rawValue, title: f.title, symbol: f.symbol, aggregate: aggregate(filters.metric, rs, config: config), postCount: rs.count) }
            .sorted { ($0.aggregate.value ?? -1) > ($1.aggregate.value ?? -1) }
        let unlabeled = rangeAll.filter { $0.post.format == nil }.count
        let topics: [GroupResult] = Dictionary(grouping: readings.filter { !($0.post.topic ?? "").isEmpty }, by: { $0.post.topic! })
            .map { t, rs in GroupResult(id: t, title: t, symbol: "number", aggregate: aggregate(filters.metric, rs, config: config), postCount: rs.count) }
            .sorted { ($0.aggregate.value ?? -1) > ($1.aggregate.value ?? -1) }

        // Watch time vs length.
        let shares = readings.compactMap { DashMetric.watchShare.value($0.metrics, durationSeconds: $0.post.durationSeconds, minViews: 0) }
        let seconds = readings.compactMap { $0.metrics.averageWatchSeconds }
        let watch = (medianShare: Analytics.median(shares), medianSeconds: Analytics.median(seconds), count: shares.count)

        // Quest results, all time: quests are rare and each one matters.
        let quests: [QuestResult] = data.attempts.filter(\.tried).sorted { $0.recordedAt > $1.recordedAt }.compactMap { a in
            guard let q = data.quest(a.questID), let post = data.post(a.postID) else { return nil }
            var comparison: MetricComparison?
            if let snap = post.recap.flatMap({ r in post.snapshots.first { $0.id == r.snapshotID } }) ?? post.latestSnapshot, !isPending(post) {
                comparison = PostSignals.compute(for: post, snapshot: snap, history: data.posts, config: config)[q.compareMetric]
            }
            return QuestResult(attempt: a, quest: q, post: post, metric: q.compareMetric, comparison: comparison)
        }

        let coverage = DashMetric.allCases.filter { $0 != .views }.map { m in
            Coverage(metric: m, have: readings.filter { m.value($0.metrics, durationSeconds: $0.post.durationSeconds, minViews: config.minimumViewsForRates) != nil }.count,
                     total: readings.count)
        }

        let periodLabel = filters.range.title.lowercased()
        var report = InsightsReport(
            filters: filters, periodLabel: periodLabel, comparisonLabel: comparisonLabel,
            readings: readings, pending: pending, differentAgeCount: readings.filter { !$0.comparable }.count,
            selected: selected, table: table, series: series, consistency: consistency, outlier: outlier,
            formats: formats, unlabeledCount: unlabeled, topics: topics, watch: watch, quests: quests, coverage: coverage,
            insights: [], totalViews: totalViews)
        report.insights = insights(for: report, goal: data.profile.goal)
        return report
    }

    /// Linear-interpolated quantile of sorted values.
    static func quantile(_ sorted: [Double], _ q: Double) -> Double {
        guard !sorted.isEmpty else { return 0 }
        let pos = q * Double(sorted.count - 1)
        let lo = Int(pos.rounded(.down)), hi = Int(pos.rounded(.up))
        return sorted[lo] + (sorted[hi] - sorted[lo]) * (pos - Double(lo))
    }

    // MARK: Takeaways

    static func posts(_ n: Int) -> String { n == 1 ? "1 post" : "\(n) posts" }

    static func insights(for r: InsightsReport, goal: CreatorGoal) -> [Insight] {
        var out: [Insight] = []
        let period = r.filters.range == .all ? "overall" : "in the \(r.periodLabel)"

        func changeInsight(_ c: MetricChange, id: String) -> Insight? {
            guard c.isMeaningful, let cur = c.current.value, let base = c.comparison.value, let text = c.changeText else { return nil }
            let m = c.metric
            let what: String = switch m.aggregation {
            case .medianPerPost: "Median \(m.title.lowercased()) per post"
            case .weightedPerThousand: "Your \(m.title.lowercased())"
            case .viewWeighted: "The share of views that watched to the end"
            }
            return Insight(
                id: id, kind: c.isUp ? .improving : .declining,
                headline: "\(m.chipTitle) \(c.isUp ? "up" : "down") \(text.replacingOccurrences(of: "+", with: "").replacingOccurrences(of: "−", with: ""))",
                observation: "\(what) was \(m.format(cur)) \(period), \(c.isUp ? "up" : "down") from \(m.format(base)) for \(c.basisDescription).",
                basis: "\(posts(c.current.count)) vs \(posts(c.comparison.count)). \(m.aggregation.label.capitalizedFirst).",
                suggestion: c.isUp ? "Look at what these recent posts have in common, then repeat one of those choices on purpose."
                                   : "Pick one recent post to compare with an earlier one you liked, and change one thing next time.",
                metric: m,
                caveat: min(c.current.count, c.comparison.count) < 5 ? "Small sample, so treat this as a hint, not a trend." : nil)
        }

        if let i = changeInsight(r.selected, id: "selected") { out.append(i) }
        let goalMetric = DashMetric.forGoal(goal)
        if goalMetric != r.filters.metric, let c = r.table.first(where: { $0.metric == goalMetric }), let i = changeInsight(c, id: "goal") {
            out.append(i)
        }

        if let o = r.outlier, o.isDriving {
            out.append(Insight(
                id: "outlier", kind: .pattern,
                headline: "One post is carrying the total",
                observation: "“\(o.topTitle)” brought in \(Fmt.percent(o.topShare)) of all views \(period).",
                basis: "\(posts(o.count)). Average \(Fmt.count(o.mean)) views vs median \(Fmt.count(o.median)).",
                suggestion: "Postlore uses medians, so your typical isn't inflated by it. Try another post in the same spirit to see if it repeats.",
                metric: .views))
        }

        let labeled = r.formats.filter { $0.aggregate.count >= 3 && $0.aggregate.value != nil }
        if labeled.count >= 2, let top = labeled.first, let next = labeled.dropFirst().first,
           let a = top.aggregate.value, let b = next.aggregate.value, b > 0, a / b >= 1.2 {
            let m = r.filters.metric
            out.append(Insight(
                id: "format", kind: .pattern,
                headline: "\(top.title) lead on \(m.chipTitle.lowercased())",
                observation: "Your \(top.title.lowercased()) posts had \(m.format(a)) \(m.unit) vs \(m.format(b)) for \(next.title.lowercased()).",
                basis: "\(posts(top.aggregate.count)) vs \(posts(next.aggregate.count)) \(period). \(m.aggregation.label.capitalizedFirst).",
                suggestion: "Try another post in that format to see whether the pattern holds.",
                metric: m,
                caveat: "Formats differ in topic and timing too, so this isn't proof that the format caused it."))
        }

        let repeatable = r.quests.filter { $0.verdict == .above }
        if let best = repeatable.first {
            let t = QuestLibrary.template(best.quest.templateID)
            out.append(Insight(
                id: "quest", kind: .test,
                headline: "“\(t.title)” is worth another try",
                observation: "On “\(best.post.title)”, \(best.metric.title.lowercased()) came in above your usual after you tried this quest.",
                basis: best.comparison.map { c in "\(Fmt.value(c.current, for: c.metric)) vs usual \(c.baseline.map { Fmt.value($0, for: c.metric) } ?? "–") across \(posts(c.baselineCount))." } ?? "",
                suggestion: "Run it once more. Two results pointing the same way say more than one.",
                caveat: "One post can't show the quest caused the change."))
        }

        if let c = r.consistency, out.count < 3 {
            let m = r.filters.metric
            out.append(Insight(
                id: "consistency", kind: c.level == .steady ? .steady : .pattern,
                headline: c.level == .steady ? "Your \(m.chipTitle.lowercased()) are steady" : "Your \(m.chipTitle.lowercased()) vary a lot",
                observation: "The middle half of your posts landed between \(m.format(c.low)) and \(m.format(c.high)) \(m.unit).",
                basis: "\(posts(c.count)) \(period). Median \(m.format(c.median)).",
                suggestion: c.level == .steady ? "A steady base is a good time to test one bolder idea." : "Wide swings are normal on TikTok. Compare your top and bottom posts for one difference to test.",
                metric: m))
        }

        if out.isEmpty, !r.readings.isEmpty {
            let c = r.selected
            if c.isComparable, let cur = c.current.value, let base = c.comparison.value {
                out.append(Insight(
                    id: "flat", kind: .steady,
                    headline: "\(c.metric.chipTitle) close to \(c.basis == .typical ? "your typical" : "last period")",
                    observation: "\(c.metric.title) was \(c.metric.format(cur)) \(period) vs \(c.metric.format(base)) for \(c.basisDescription).",
                    basis: "\(posts(c.current.count)) vs \(posts(c.comparison.count)).",
                    suggestion: "No big change either way. A deliberate experiment is the fastest way to learn something new.",
                    metric: c.metric))
            } else {
                out.append(Insight(
                    id: "learning", kind: .unlock,
                    headline: "More posts will sharpen the picture",
                    observation: "There \(r.readings.count == 1 ? "is 1 post" : "are \(r.readings.count) posts") \(period) with \(c.metric.requiredInputs).",
                    basis: "Comparisons start at 3 posts on each side; this has \(c.current.count) vs \(c.comparison.count).",
                    suggestion: r.filters.range == .days7 ? "Try a longer date range." : "Keep logging posts. Each one adds to your baseline.",
                    metric: c.metric))
            }
        }
        return Array(out.prefix(4))
    }
}

extension String {
    var capitalizedFirst: String { prefix(1).uppercased() + dropFirst() }

}
