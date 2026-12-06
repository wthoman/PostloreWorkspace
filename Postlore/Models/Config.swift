import Foundation

/// Lore State cut-offs: the selected metric divided by its recent baseline (median).
/// These are Postlore product defaults, not validated industry standards.
struct LoreThresholds: Codable, Equatable {
    var orbitFloor: Double = 0.70
    var galaxyFloor: Double = 1.25
    var supernovaFloor: Double = 2.00

    static let standard = LoreThresholds()

    func state(for ratio: Double) -> LoreState {
        if ratio < orbitFloor { return .eclipse }
        if ratio < galaxyFloor { return .orbit }
        if ratio < supernovaFloor { return .galaxy }
        return .supernova
    }
}

/// Every tunable product rule lives here so behavior is explainable and testable.
struct PostloreConfig: Equatable {
    var thresholds = LoreThresholds.standard
    /// Prior posts with the selected metric needed before a Lore State is assigned.
    var minimumBaselinePosts = 5
    /// How many of the most recent eligible prior posts form the baseline.
    var baselineWindow = 10
    /// Postlore's recap timing. Not a claim that performance has settled.
    var recapDelay: TimeInterval = 24 * 3600
    /// Per-view rates are unstable below this many views, so those posts are skipped for rate metrics.
    var minimumViewsForRates = 200
    /// Snapshots count as "similar post age" when their ages are within this factor of each other.
    var comparableAgeFactor: Double = 1.5

    static let standard = PostloreConfig()
}

enum FuelRules {
    static let postRecorded = 10
    static let questAttempted = 15
    static let comeback = 20
    /// Only posts published this recently earn "new post" Fuel. Older posts still build the baseline.
    static let newPostWindow: TimeInterval = 7 * 24 * 3600

    /// A check-in: newer numbers with TikTok Studio detail at one of the post's milestones (see `CheckIns`).
    static let checkIn = 3
    /// Once per post: a retention curve, and separately its skip rate.
    static let retentionCurve = 5
    static let skipRate = 2
    /// Check-in and retention Fuel together, per week, so upkeep never outweighs posting.
    static let weeklyUpkeepCap = 24
    /// Two check-ins on the same post are at least this far apart, even when a backfill crosses two milestones.
    static let checkInGap: TimeInterval = 20 * 3600
}

/// One earning rule, described from the constants above so the copy can't drift from the logic.
struct FuelRuleInfo: Identifiable {
    let reason: FuelReason
    let amount: Int
    let detail: String
    var id: String { reason.rawValue }
}

extension FuelRules {
    static func info(postsPerWeek: Int) -> [FuelRuleInfo] {
        let cap = max(1, postsPerWeek)
        let windowDays = Int(newPostWindow / 86_400)
        return [
            FuelRuleInfo(reason: .postRecorded, amount: postRecorded,
                         detail: "For each new post published in the last \(windowDays) days, up to your target of \(cap) a week. Older posts still build your history."),
            FuelRuleInfo(reason: .questAttempted, amount: questAttempted,
                         detail: "When you try your active quest on a later post, whatever the results. Once per quest."),
            FuelRuleInfo(reason: .comeback, amount: comeback,
                         detail: "When you post again after a post landed in Eclipse. Once per Eclipse."),
            FuelRuleInfo(reason: .checkIn, amount: checkIn,
                         detail: "When you update a post at \(CheckInMilestone.allCases.map(\.label).joined(separator: ", ")) with TikTok Studio numbers like watch time, completion, or new followers. Once per milestone, older posts included."),
            FuelRuleInfo(reason: .retentionAdded, amount: retentionCurve,
                         detail: "When you add a post's retention graph, plus \(skipRate) for its skip rate. Once per post."),
        ]
    }
}

enum JourneyRules {
    /// How long a Liftoff lasts if no newer post replaces it.
    static let liftoffDuration: TimeInterval = 7 * 24 * 3600
}
