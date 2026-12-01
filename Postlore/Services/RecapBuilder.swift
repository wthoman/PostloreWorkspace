import Foundation

/// Everything the recap screen shows, rebuilt deterministically from the stored recap inputs.
struct RecapPresentation {
    struct Best {
        let post: Post
        let value: Double
        let current: Double
        let metric: MetricKind
        var isNewBest: Bool { current > value }
    }

    struct CheckIn {
        let quest: Quest
        let sourcePost: Post
        let metric: CompareMetric
        let before: Double?
        let after: Double?
        let tried: Bool
    }

    struct ChartPoint: Identifiable {
        let id: UUID
        let label: String
        let value: Double
        let isCurrent: Bool
        let date: Date
    }

    let post: Post
    let record: RecapRecord
    let signals: PostSignals
    let secondary: [MetricComparison]
    let best: Best?
    let insights: [String]
    let quest: Quest?
    let checkIn: CheckIn?
    let chart: [ChartPoint]

    var input: ClassificationInput { record.input }
    var smallSample: Bool { input.baselineCount < 5 }
}

enum RecapBuilder {

    static func build(postID: UUID, data: PostloreData, config: PostloreConfig) -> RecapPresentation? {
        guard let post = data.post(postID), let record = post.recap else { return nil }
        let snapshot = post.snapshots.first { $0.id == record.snapshotID } ?? post.latestSnapshot
        guard let snapshot else { return nil }
        let signals = PostSignals.compute(for: post, snapshot: snapshot, history: data.posts, config: config)
        let primary = QuestEngine.compareMetric(for: record.input.metric)

        var order: [CompareMetric] = [.views, .completionRate, .averageWatch]
        switch data.profile.goal {
        case .growFollowers: order.append(.followersPerView)
        case .buildCredibility: order.append(.savesSharesPerView)
        case .driveSales: order += [.salesPerView, .clicksPerView]
        }
        order.append(.commentsPerView)
        let secondary = order.filter { $0 != primary }.compactMap { signals[$0] }.filter(\.hasBaseline).prefix(3)

        return RecapPresentation(
            post: post, record: record, signals: signals, secondary: Array(secondary),
            best: best(for: post, metric: record.input.metric, current: record.input.currentValue, data: data, config: config),
            insights: insights(signals: signals, goal: data.profile.goal, metric: record.input.metric),
            quest: data.quest(record.questID),
            checkIn: checkIn(for: post, data: data, config: config),
            chart: chart(post: post, record: record, data: data, config: config))
    }

    static func best(for post: Post, metric: MetricKind, current: Double, data: PostloreData, config: PostloreConfig) -> RecapPresentation.Best? {
        let candidates = data.posts.filter { $0.id != post.id && $0.publishedAt < post.publishedAt }.compactMap { p -> (Post, Double)? in
            guard let m = p.latestMetrics, let v = Analytics.value(metric, in: m, minViews: config.minimumViewsForRates) else { return nil }
            return (p, v)
        }
        guard let top = candidates.max(by: { $0.1 < $1.1 }) else { return nil }
        return .init(post: top.0, value: top.1, current: current, metric: metric)
    }

    static func insights(signals: PostSignals, goal: CreatorGoal, metric: MetricKind) -> [String] {
        var out: [String] = []

        let goalMetric: CompareMetric? = switch goal {
        case .growFollowers: .followersPerView
        case .buildCredibility: .savesSharesPerView
        case .driveSales: signals[.salesPerView]?.hasBaseline == true ? .salesPerView : .clicksPerView
        }
        if let gm = goalMetric, let c = signals[gm], c.hasBaseline, let base = c.baseline {
            let nums = "\(Fmt.value(c.current, for: gm)) vs your usual \(Fmt.value(base, for: gm))"
            switch gm {
            case .followersPerView:
                out.append(signals.isLow(gm) ? "Followers per 1K views: \(nums). People watched, but fewer chose to follow than usual."
                           : signals.isHigh(gm) ? "Followers per 1K views: \(nums). More viewers than usual decided to follow."
                           : "Followers per 1K views: \(nums), close to your usual.")
            case .savesSharesPerView:
                out.append((signals.isLow(gm) ? "Saves + shares per 1K views: \(nums). Fewer people kept or passed this one on."
                            : signals.isHigh(gm) ? "Saves + shares per 1K views: \(nums). People wanted to keep or pass this one on."
                            : "Saves + shares per 1K views: \(nums), close to your usual.") + " That's a stand-in for credibility, not proof of it.")
            default:
                out.append("\(gm.title): \(nums).")
            }
        }

        if let c = signals[.completionRate], c.hasBaseline, let base = c.baseline {
            let nums = "\(Fmt.percent(c.current)) vs your usual \(Fmt.percent(base))"
            if signals.isLow(.completionRate) {
                out.append("Fewer people watched to the end (\(nums)). This may suggest the opening promise or the pacing didn't hold attention as well this time.")
            } else if signals.isHigh(.completionRate) {
                out.append("More people watched to the end (\(nums)). Whatever kept them there may be worth repeating.")
            } else {
                out.append("Completion was close to your usual (\(nums)).")
            }
        }

        if let share = signals.watchShare, let avg = signals[.averageWatch]?.current {
            var s = "On average people watched \(Fmt.seconds(avg)) of \(signals.durationSeconds)s, about \(Fmt.percent(share))."
            if share < 0.35, signals.durationSeconds > 25 { s += " One possible explanation: the idea fits a shorter video." }
            out.append(s)
        }

        if signals.isLow(.commentsPerView, threshold: 0.7), let c = signals[.commentsPerView], let base = c.baseline {
            out.append("Comments per 1K views were \(Fmt.rate(c.current)) vs your usual \(Fmt.rate(base)). Fewer people jumped into the conversation.")
        }

        if signals.onlyViews {
            out.append("Only views were entered, so this recap can compare reach but can't tell how people watched. Add watch time or completion if you have them.")
        } else if out.isEmpty {
            out.append("There isn't enough earlier data on these metrics to compare yet. Each post you add sharpens the picture.")
        }
        return Array(out.prefix(3))
    }

    static func checkIn(for post: Post, data: PostloreData, config: PostloreConfig) -> RecapPresentation.CheckIn? {
        guard let attempt = data.attempt(forPost: post.id), let quest = data.quest(attempt.questID),
              let source = data.post(quest.sourcePostID) else { return nil }
        let before = source.latestMetrics.flatMap { Analytics.value(quest.compareMetric, in: $0, minViews: config.minimumViewsForRates) }
        let after = post.latestMetrics.flatMap { Analytics.value(quest.compareMetric, in: $0, minViews: config.minimumViewsForRates) }
        return .init(quest: quest, sourcePost: source, metric: quest.compareMetric, before: before, after: after, tried: attempt.tried)
    }

    static func chart(post: Post, record: RecapRecord, data: PostloreData, config: PostloreConfig) -> [RecapPresentation.ChartPoint] {
        let age = record.input.snapshotAgeHours * 3600
        var points: [RecapPresentation.ChartPoint] = record.input.baselinePostIDs.compactMap { id in
            guard let p = data.post(id), let snap = Analytics.closestSnapshot(in: p, toAge: age),
                  let v = Analytics.value(record.input.metric, in: snap.metrics, minViews: config.minimumViewsForRates) else { return nil }
            return .init(id: p.id, label: p.title, value: v, isCurrent: false, date: p.publishedAt)
        }
        points.append(.init(id: post.id, label: post.title, value: record.input.currentValue, isCurrent: true, date: post.publishedAt))
        return points.sorted { $0.date < $1.date }
    }
}
