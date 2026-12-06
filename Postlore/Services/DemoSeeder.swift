import Foundation

/// Builds demo history by replaying each post through the real engine with a controlled clock,
/// so every sample state, comparison, quest, and Fuel event agrees with the actual rules.
///
/// Each post has a "performance factor" applied to every per-view rate the same way, so the
/// intended Lore States hold whichever goal the creator picked.
enum DemoSeeder {

    struct Spec {
        let title: String
        let daysAgo: Double
        let views: Int
        let factor: Double
        let completion: Double
        let duration: Int
        var acceptQuest = false
        var triedQuest: Bool? = nil
        var format: ContentFormat? = nil
        var topic: String? = nil
    }

    /// Full journey: learning period → Orbit, Galaxy, Supernova → an Eclipse with an accepted quest →
    /// a comeback that tried it → a recent Eclipse whose quest is waiting for the creator.
    static let fullJourney: [Spec] = [
        // Earlier history so period comparisons have something to compare with.
        Spec(title: "First thrift haul ever", daysAgo: 58.0, views: 9_800, factor: 0.95, completion: 0.37, duration: 33, format: .talkingToCamera, topic: "Thrift hauls"),
        Spec(title: "Three ways to cuff jeans", daysAgo: 53.5, views: 12_400, factor: 1.05, completion: 0.40, duration: 27, format: .tutorial, topic: "Styling"),
        Spec(title: "Story time: the $1 coat", daysAgo: 48.0, views: 11_100, factor: 1.00, completion: 0.42, duration: 36, format: .storytelling, topic: "Thrift hauls"),
        Spec(title: "Closet tour, part one", daysAgo: 42.5, views: 10_300, factor: 0.90, completion: 0.35, duration: 40, format: .voiceover, topic: "Closet"),
        Spec(title: "Belt hack in 20 seconds", daysAgo: 36.0, views: 13_600, factor: 1.00, completion: 0.44, duration: 22, format: .tutorial, topic: "Styling"),
        Spec(title: "Thrift haul: $40 challenge", daysAgo: 30.5, views: 18_400, factor: 1.00, completion: 0.41, duration: 32, format: .talkingToCamera, topic: "Thrift hauls"),
        Spec(title: "Closet before & after", daysAgo: 28.0, views: 15_200, factor: 0.90, completion: 0.39, duration: 28, format: .voiceover, topic: "Closet"),
        Spec(title: "Styling one blazer 3 ways", daysAgo: 25.5, views: 21_900, factor: 1.10, completion: 0.44, duration: 30, format: .tutorial, topic: "Styling"),
        Spec(title: "Mirror moment", daysAgo: 23.0, views: 19_600, factor: 1.00, completion: 0.40, duration: 25, format: .talkingToCamera),
        Spec(title: "Packing for a weekend", daysAgo: 20.5, views: 16_800, factor: 0.95, completion: 0.42, duration: 34, format: .voiceover, topic: "Styling"),
        Spec(title: "Rainy day thrift run", daysAgo: 18.0, views: 20_300, factor: 1.05, completion: 0.43, duration: 29, format: .storytelling, topic: "Thrift hauls"),
        Spec(title: "Corset top from a $3 shirt", daysAgo: 15.5, views: 38_700, factor: 1.60, completion: 0.48, duration: 31, format: .tutorial, topic: "Thrift flips"),
        Spec(title: "Wedding guest dress flip", daysAgo: 13.0, views: 142_600, factor: 2.60, completion: 0.55, duration: 27, format: .tutorial, topic: "Thrift flips"),
        Spec(title: "Rating your outfit ideas", daysAgo: 10.5, views: 24_100, factor: 1.10, completion: 0.42, duration: 30, format: .talkingToCamera, topic: "Styling"),
        Spec(title: "Closet clean-out (no talking)", daysAgo: 8.0, views: 12_900, factor: 0.50, completion: 0.27, duration: 41, acceptQuest: true, format: .voiceover, topic: "Closet"),
        Spec(title: "The $5 jacket fix", daysAgo: 5.5, views: 17_500, factor: 0.95, completion: 0.38, duration: 30, triedQuest: true, format: .tutorial, topic: "Thrift flips"),
        Spec(title: "Sunday reset outfits", daysAgo: 3.3, views: 21_200, factor: 1.15, completion: 0.41, duration: 28, format: .storytelling, topic: "Styling"),
        Spec(title: "Haul nobody asked for", daysAgo: 1.25, views: 11_800, factor: 0.55, completion: 0.29, duration: 38, format: .talkingToCamera, topic: "Thrift hauls"),
    ]

    /// A new creator: one recap that's still learning the baseline, one post waiting for its recap.
    static let newCreator: [Spec] = [
        Spec(title: "Hi, I'm new here", daysAgo: 3.0, views: 640, factor: 1.0, completion: 0.36, duration: 22),
        Spec(title: "First tutorial attempt", daysAgo: 0.25, views: 410, factor: 1.0, completion: 0.33, duration: 35),
    ]

    static func build(scenario: DemoScenario, profile: CreatorProfile, now: Date, config: PostloreConfig = .standard) -> PostloreData {
        var data = PostloreData(profile: profile, demoScenario: scenario)
        data.profile.notifications = NotificationPreferences()
        data.profile.schedule.isPaused = false
        let specs = scenario == .fullJourney ? fullJourney : newCreator

        for spec in specs {
            let published = now.addingTimeInterval(-spec.daysAgo * 86_400)
            // Numbers are "entered" 26 hours after publishing, or right now for very recent posts.
            let entered = min(now, published.addingTimeInterval(26 * 3600))
            let engine = PostloreEngine(config: config, clock: FixedClock(now: entered))
            engine.addPost(input(for: spec, published: published), source: .sample, questTried: spec.triedQuest, to: &data)

            if spec.acceptQuest, let added = data.posts.last, let qid = added.recap?.questID {
                PostloreEngine(config: config, clock: FixedClock(now: entered.addingTimeInterval(3600))).acceptQuest(qid, data: &data)
            }
        }
        if scenario == .fullJourney { addLaterReadings(to: &data, now: now, config: config) }
        PostloreEngine(config: config, clock: FixedClock(now: now)).refreshRecaps(&data)
        return data
    }

    /// The breakout post gets a few later readings, the way a creator would check back on a hit,
    /// so growth over time has real observations to show. Its recap keeps its original reading.
    private static func addLaterReadings(to data: inout PostloreData, now: Date, config: PostloreConfig) {
        guard let post = data.posts.first(where: { $0.title == "Wedding guest dress flip" }), let base = post.latestMetrics else { return }
        for (days, growth) in [(3.0, 2.1), (6.0, 2.9), (11.0, 3.2)] {
            let at = post.publishedAt.addingTimeInterval(days * 86_400)
            guard at < now else { continue }
            func grow(_ v: Int?) -> Int? { v.map { Int((Double($0) * growth).rounded()) } }
            var m = base
            m.views = Int((Double(base.views) * growth).rounded())
            m.likes = grow(base.likes); m.comments = grow(base.comments); m.shares = grow(base.shares)
            m.saves = grow(base.saves); m.followersGained = grow(base.followersGained)
            PostloreEngine(config: config, clock: FixedClock(now: at)).addReading(post.id, metrics: m, source: .sample, data: &data)
        }
    }

    static func input(for s: Spec, published: Date) -> PostInput {
        let v = Double(s.views)
        func rate(_ perK: Double) -> Int { Int((v / 1000 * perK * s.factor).rounded()) }
        let metrics = PostMetrics(
            views: s.views,
            likes: Int((v * 0.085).rounded()),
            comments: rate(3.2),
            shares: rate(6.0),
            saves: rate(12.0),
            averageWatchSeconds: (Double(s.duration) * (s.completion + 0.18) * 10).rounded() / 10,
            completionRate: s.completion,
            followersGained: rate(4.0),
            linkClicks: rate(10.0),
            attributedSales: rate(1.5))
        return PostInput(title: s.title, publishedAt: published, url: nil, durationSeconds: s.duration, metrics: metrics,
                         format: s.format, topic: s.topic)
    }
}
