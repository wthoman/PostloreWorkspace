import Foundation

/// One metric on this post compared with the creator's own recent median.
struct MetricComparison: Equatable {
    let metric: CompareMetric
    let current: Double
    let baseline: Double?
    let baselineCount: Int
    let comparableCount: Int

    var ratio: Double? { Analytics.ratio(current, to: baseline) }

    /// Percentage-point change, only meaningful for metrics stored as fractions.
    var deltaPoints: Double? {
        guard metric == .completionRate, let baseline else { return nil }
        return (current - baseline) * 100
    }

    /// Enough history to say anything at all.
    var hasBaseline: Bool { baseline != nil && baselineCount >= 3 }
}

/// Every comparison the recap and quest rules use, computed once from stored data.
struct PostSignals: Equatable {
    var comparisons: [CompareMetric: MetricComparison] = [:]
    /// Average watch time as a share of video length, when both are known.
    var watchShare: Double?
    var durationSeconds: Int

    subscript(_ m: CompareMetric) -> MetricComparison? { comparisons[m] }

    /// Below the usual median by at least `threshold` (ratio), with enough history.
    func isLow(_ m: CompareMetric, threshold: Double = 0.85) -> Bool {
        guard let c = comparisons[m], c.hasBaseline else { return false }
        if m == .completionRate, let pts = c.deltaPoints { return pts <= -5 }
        guard let r = c.ratio else { return false }
        return r <= threshold
    }

    func isHigh(_ m: CompareMetric, threshold: Double = 1.15) -> Bool {
        guard let c = comparisons[m], c.hasBaseline else { return false }
        if m == .completionRate, let pts = c.deltaPoints { return pts >= 5 }
        guard let r = c.ratio else { return false }
        return r >= threshold
    }

    /// Only views were provided, so no watch-behavior conclusions are allowed.
    var onlyViews: Bool {
        comparisons.keys.allSatisfy { $0 == .views }
    }

    static let tracked: [CompareMetric] = [.views, .completionRate, .averageWatch, .followersPerView, .savesSharesPerView, .commentsPerView, .clicksPerView, .salesPerView]

    static func compute(for post: Post, snapshot: MetricSnapshot, history: [Post], config: PostloreConfig) -> PostSignals {
        let age = Analytics.age(of: snapshot, in: post)
        var out = PostSignals(durationSeconds: post.durationSeconds)
        for metric in tracked {
            guard let current = Analytics.value(metric, in: snapshot.metrics, minViews: config.minimumViewsForRates) else { continue }
            let samples = Analytics.baselineSamples(for: post, history: history, age: age, config: config) {
                Analytics.value(metric, in: $0, minViews: config.minimumViewsForRates)
            }
            out.comparisons[metric] = MetricComparison(
                metric: metric,
                current: current,
                baseline: Analytics.median(samples.map(\.value)),
                baselineCount: samples.count,
                comparableCount: samples.filter(\.comparable).count
            )
        }
        if let avg = snapshot.metrics.averageWatchSeconds, post.durationSeconds > 0 {
            out.watchShare = min(1, avg / Double(post.durationSeconds))
        }
        return out
    }
}
