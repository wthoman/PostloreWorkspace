import Foundation

/// Pure metric math. No view code, no randomness.
enum Analytics {

    // MARK: Values

    /// Value of a classification metric. Rates are per 1,000 views and return `nil`
    /// when the inputs are missing or views are too few for a stable rate.
    static func value(_ kind: MetricKind, in m: PostMetrics, minViews: Int) -> Double? {
        switch kind {
        case .views:
            return Double(m.views)
        case .followersPerView:
            return perThousand(m.followersGained, views: m.views, minViews: minViews)
        case .savesSharesPerView:
            guard let saves = m.saves, let shares = m.shares else { return nil }
            return perThousand(saves + shares, views: m.views, minViews: minViews)
        case .salesPerView:
            return perThousand(m.attributedSales, views: m.views, minViews: minViews)
        case .clicksPerView:
            return perThousand(m.linkClicks, views: m.views, minViews: minViews)
        }
    }

    static func value(_ metric: CompareMetric, in m: PostMetrics, minViews: Int) -> Double? {
        switch metric {
        case .completionRate: return m.completionRate
        case .averageWatch: return m.averageWatchSeconds
        case .followersPerView: return value(MetricKind.followersPerView, in: m, minViews: minViews)
        case .savesSharesPerView: return value(MetricKind.savesSharesPerView, in: m, minViews: minViews)
        case .clicksPerView: return value(MetricKind.clicksPerView, in: m, minViews: minViews)
        case .salesPerView: return value(MetricKind.salesPerView, in: m, minViews: minViews)
        case .commentsPerView: return perThousand(m.comments, views: m.views, minViews: minViews)
        case .views: return Double(m.views)
        }
    }

    /// Safe per-1K-views rate. Zero or tiny denominators give `nil`, never infinity.
    static func perThousand(_ numerator: Int?, views: Int, minViews: Int) -> Double? {
        guard let numerator, views > 0, views >= minViews else { return nil }
        return Double(numerator) / Double(views) * 1000
    }

    /// (likes + comments + shares + saves) / views, only when all four were provided.
    static func engagementRate(_ m: PostMetrics, minViews: Int) -> Double? {
        guard let l = m.likes, let c = m.comments, let s = m.shares, let sv = m.saves, m.views > 0, m.views >= minViews else { return nil }
        return Double(l + c + s + sv) / Double(m.views)
    }

    static func median(_ values: [Double]) -> Double? {
        guard !values.isEmpty else { return nil }
        let s = values.sorted()
        let mid = s.count / 2
        return s.count % 2 == 0 ? (s[mid - 1] + s[mid]) / 2 : s[mid]
    }

    /// `nil` when the baseline is zero or missing, so we never show an extreme multiplier.
    static func ratio(_ current: Double, to baseline: Double?) -> Double? {
        guard let baseline, baseline > 0, current.isFinite else { return nil }
        return current / baseline
    }

    // MARK: Snapshots & baselines

    static func age(of snapshot: MetricSnapshot, in post: Post) -> TimeInterval {
        max(0, snapshot.recordedAt.timeIntervalSince(post.publishedAt))
    }

    static func closestSnapshot(in post: Post, toAge age: TimeInterval) -> MetricSnapshot? {
        post.snapshots.min { abs(self.age(of: $0, in: post) - age) < abs(self.age(of: $1, in: post) - age) }
    }

    static func isComparable(_ a: TimeInterval, _ b: TimeInterval, factor: Double) -> Bool {
        if abs(a - b) <= 6 * 3600 { return true }
        let lo = max(min(a, b), 1), hi = max(a, b)
        return hi / lo <= factor
    }

    struct BaselineSample: Equatable {
        let postID: UUID
        let value: Double
        let comparable: Bool
    }

    /// The most recent prior posts that have a value for the metric. The current post is always excluded.
    /// For each prior post, the snapshot recorded closest to the same post age is used.
    static func baselineSamples(for post: Post, history: [Post], age: TimeInterval, config: PostloreConfig,
                                value: (PostMetrics) -> Double?) -> [BaselineSample] {
        let prior = history
            .filter { $0.id != post.id && $0.publishedAt < post.publishedAt }
            .sorted { $0.publishedAt > $1.publishedAt }
        var samples: [BaselineSample] = []
        for p in prior {
            guard let snap = closestSnapshot(in: p, toAge: age), let v = value(snap.metrics) else { continue }
            let comparable = isComparable(self.age(of: snap, in: p), age, factor: config.comparableAgeFactor)
            samples.append(BaselineSample(postID: p.id, value: v, comparable: comparable))
            if samples.count == config.baselineWindow { break }
        }
        return samples
    }

    static func isRecapEligible(_ post: Post, now: Date, config: PostloreConfig) -> Bool {
        post.latestSnapshot != nil && now >= post.publishedAt.addingTimeInterval(config.recapDelay)
    }

    static func recapAvailableAt(_ post: Post, config: PostloreConfig) -> Date {
        post.publishedAt.addingTimeInterval(config.recapDelay)
    }
}
