import Foundation

/// Deterministic Lore State classification.
///
/// 1. Pick the goal's metric (followers per view, saves+shares per view, or sales/clicks per view).
/// 2. If this post or too few earlier posts have it, fall back to views and say so.
/// 3. Baseline = median of the metric over the last `baselineWindow` earlier posts (never this post).
/// 4. With fewer than `minimumBaselinePosts`, the outcome is "Learning your baseline".
/// 5. A zero baseline gives "Not enough data" instead of an extreme multiplier.
/// 6. Otherwise ratio = this post / baseline, mapped through `LoreThresholds`.
enum LoreClassifier {

    static func goalMetrics(for goal: CreatorGoal) -> [MetricKind] {
        switch goal {
        case .growFollowers: [.followersPerView]
        case .buildCredibility: [.savesSharesPerView]
        case .driveSales: [.salesPerView, .clicksPerView]
        }
    }

    struct Result: Equatable {
        let input: ClassificationInput
        let outcome: RecapOutcome
        let snapshotID: UUID
    }

    static func classify(post: Post, history: [Post], goal: CreatorGoal, config: PostloreConfig) -> Result? {
        guard let snap = post.latestSnapshot else { return nil }
        let age = Analytics.age(of: snap, in: post)
        let m = snap.metrics
        var fallbackReasons: [String] = []

        for kind in goalMetrics(for: goal) {
            let label = fieldName(for: kind)
            guard let current = Analytics.value(kind, in: m, minViews: config.minimumViewsForRates) else {
                if m.views < config.minimumViewsForRates && hasField(kind, m) {
                    fallbackReasons.append("Per-view rates need at least \(config.minimumViewsForRates) views to be stable")
                } else {
                    fallbackReasons.append("This post doesn't have \(label) yet")
                }
                continue
            }
            let samples = Analytics.baselineSamples(for: post, history: history, age: age, config: config) {
                Analytics.value(kind, in: $0, minViews: config.minimumViewsForRates)
            }
            if samples.count >= config.minimumBaselinePosts {
                return finish(kind: kind, current: current, samples: samples, fallbackNote: nil, age: age, snapshotID: snap.id, config: config)
            }
            fallbackReasons.append("Only \(samples.count) earlier post\(samples.count == 1 ? " has" : "s have") \(label)")
        }

        let note = fallbackReasons.isEmpty ? nil : fallbackReasons.joined(separator: ". ") + ", so this recap compares views instead."
        let samples = Analytics.baselineSamples(for: post, history: history, age: age, config: config) { Double($0.views) }
        return finish(kind: .views, current: Double(m.views), samples: samples, fallbackNote: note, age: age, snapshotID: snap.id, config: config)
    }

    private static func finish(kind: MetricKind, current: Double, samples: [Analytics.BaselineSample], fallbackNote: String?,
                               age: TimeInterval, snapshotID: UUID, config: PostloreConfig) -> Result {
        let baseline = Analytics.median(samples.map(\.value))
        let ratio = Analytics.ratio(current, to: baseline)
        let input = ClassificationInput(
            metric: kind,
            currentValue: current,
            baselineValue: baseline,
            baselinePostIDs: samples.map(\.postID),
            ratio: samples.count >= config.minimumBaselinePosts ? ratio : nil,
            fallbackNote: fallbackNote,
            comparableSnapshotCount: samples.filter(\.comparable).count,
            snapshotAgeHours: age / 3600
        )
        let outcome: RecapOutcome
        if samples.count < config.minimumBaselinePosts {
            outcome = .learningBaseline(have: samples.count, need: config.minimumBaselinePosts)
        } else if let ratio {
            outcome = .state(config.thresholds.state(for: ratio))
        } else {
            outcome = .insufficientData(.zeroBaseline)
        }
        return Result(input: input, outcome: outcome, snapshotID: snapshotID)
    }

    private static func hasField(_ kind: MetricKind, _ m: PostMetrics) -> Bool {
        switch kind {
        case .followersPerView: m.followersGained != nil
        case .savesSharesPerView: m.saves != nil && m.shares != nil
        case .salesPerView: m.attributedSales != nil
        case .clicksPerView: m.linkClicks != nil
        case .views: true
        }
    }

    private static func fieldName(for kind: MetricKind) -> String {
        switch kind {
        case .followersPerView: "followers gained"
        case .savesSharesPerView: "both saves and shares"
        case .salesPerView: "attributed sales"
        case .clicksPerView: "link clicks"
        case .views: "views"
        }
    }
}
