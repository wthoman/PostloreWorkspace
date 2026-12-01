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
}

enum JourneyRules {
    /// How long a Liftoff lasts if no newer post replaces it.
    static let liftoffDuration: TimeInterval = 7 * 24 * 3600
}
