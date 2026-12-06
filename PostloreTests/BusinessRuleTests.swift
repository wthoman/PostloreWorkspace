import Testing
import Foundation
@testable import Postlore

// MARK: - Helpers

private let t0 = Date(timeIntervalSince1970: 1_780_000_000) // fixed reference time
private let day: TimeInterval = 86_400

private func metrics(views: Int, followers: Int? = nil, completion: Double? = nil, saves: Int? = nil, shares: Int? = nil) -> PostMetrics {
    PostMetrics(views: views, likes: nil, comments: nil, shares: shares, saves: saves, averageWatchSeconds: nil,
                completionRate: completion, followersGained: followers, linkClicks: nil, attributedSales: nil)
}

private func input(_ title: String, at date: Date, _ m: PostMetrics) -> PostInput {
    PostInput(title: title, publishedAt: date, url: nil, durationSeconds: 30, metrics: m)
}

/// Adds a post 26h after publishing, the way a creator would after the recap window.
@discardableResult
private func add(_ data: inout PostloreData, _ title: String, daysAfterStart: Double, _ m: PostMetrics, tried: Bool? = nil) -> Post {
    let published = t0.addingTimeInterval(daysAfterStart * day)
    let engine = PostloreEngine(clock: FixedClock(now: published.addingTimeInterval(26 * 3600)))
    return engine.addPost(input(title, at: published, m), source: .manual, questTried: tried, to: &data).post
}

private func followersData(_ factors: [Double], views: Int = 10_000) -> PostloreData {
    var d = PostloreData()
    d.profile.goal = .growFollowers
    d.profile.schedule.postsPerWeek = 7
    for (i, f) in factors.enumerated() {
        add(&d, "p\(i)", daysAfterStart: Double(i) * 2, metrics(views: views, followers: Int(40 * f)))
    }
    return d
}

// MARK: - Lore State thresholds & insufficient data

@Suite struct LoreStateTests {
    @Test func thresholdBoundaries() {
        let t = LoreThresholds.standard
        #expect(t.state(for: 0.69) == .eclipse)
        #expect(t.state(for: 0.70) == .orbit)
        #expect(t.state(for: 1.249) == .orbit)
        #expect(t.state(for: 1.25) == .galaxy)
        #expect(t.state(for: 1.99) == .galaxy)
        #expect(t.state(for: 2.0) == .supernova)
    }

    @Test func fewerThanFivePriorPostsIsLearning() {
        let d = followersData([1, 1, 1, 1, 3])
        let last = d.postsByDate.last!
        #expect(last.recap?.outcome == .learningBaseline(have: 4, need: 5))
        #expect(last.recap?.input.ratio == nil)
        #expect(d.quest(last.recap?.questID)?.evidence == .learning)
    }

    @Test func classifiesOnceFiveBaselinePostsExist() {
        let cases: [(Double, LoreState)] = [(0.5, .eclipse), (1.0, .orbit), (1.5, .galaxy), (2.5, .supernova)]
        for (factor, expected) in cases {
            let d = followersData([1, 1, 1, 1, 1, factor])
            #expect(d.postsByDate.last?.recap?.outcome == .state(expected))
        }
    }

    @Test func zeroBaselineIsInsufficientNotInfinite() {
        var d = PostloreData()
        d.profile.goal = .growFollowers
        for i in 0..<5 { add(&d, "z\(i)", daysAfterStart: Double(i), metrics(views: 5_000, followers: 0)) }
        let p = add(&d, "spike", daysAfterStart: 6, metrics(views: 5_000, followers: 50))
        #expect(d.post(p.id)?.recap?.outcome == .insufficientData(.zeroBaseline))
        #expect(d.post(p.id)?.recap?.input.ratio == nil)
    }
}

// MARK: - Baselines & missing metrics

@Suite struct BaselineTests {
    @Test func currentPostIsExcludedFromItsBaseline() {
        let d = followersData([1, 1, 1, 1, 1, 2.5])
        let last = d.postsByDate.last!
        #expect(!(last.recap?.input.baselinePostIDs.contains(last.id) ?? true))
        #expect(last.recap?.input.baselineValue == 4.0) // 40 followers / 10K views = 4 per 1K, unaffected by the spike
    }

    @Test func laterPostsAreNotInEarlierBaselines() {
        let d = followersData([1, 1, 1, 1, 1, 1, 5])
        let sixth = d.postsByDate[5]
        let seventh = d.postsByDate[6]
        #expect(!(sixth.recap?.input.baselinePostIDs.contains(seventh.id) ?? true))
    }

    @Test func missingGoalMetricFallsBackToViewsWithANote() {
        var d = PostloreData()
        d.profile.goal = .growFollowers
        for i in 0..<5 { add(&d, "v\(i)", daysAfterStart: Double(i), metrics(views: 1_000 + i * 10)) }
        let p = add(&d, "no followers", daysAfterStart: 6, metrics(views: 3_000))
        let recap = d.post(p.id)?.recap
        #expect(recap?.input.metric == .views)
        #expect(recap?.input.fallbackNote?.contains("followers gained") == true)
        #expect(recap?.outcome == .state(.supernova))
    }

    @Test func missingValuesStayMissing() throws {
        #expect(try MetricParser.count("", field: "Likes") == nil)
        #expect(try MetricParser.count("  ", field: "Likes") == nil)
        #expect(try MetricParser.count("0", field: "Likes") == 0)
        #expect(try MetricParser.count("12.3K", field: "Views") == 12_300)
        #expect(try MetricParser.count("1,204", field: "Views") == 1_204)
        #expect(try MetricParser.percent("41%", field: "Completion") == 0.41)
        #expect(try MetricParser.seconds("1:05", field: "Watch") == 65)
        #expect(throws: MetricParser.ParseError.self) { try MetricParser.percent("140", field: "Completion") }
    }

    @Test func viewsOnlyPostNeverGetsARetentionDiagnosis() {
        var d = PostloreData()
        for i in 0..<6 { add(&d, "v\(i)", daysAfterStart: Double(i), metrics(views: 1_000)) }
        let p = add(&d, "low", daysAfterStart: 7, metrics(views: 300))
        let quest = d.quest(d.post(p.id)?.recap?.questID)
        #expect(quest?.templateID == .clearerFirstLine)
        #expect(quest?.evidence == .learning)
        let presentation = RecapBuilder.build(postID: p.id, data: d, config: .standard)
        #expect(presentation?.insights.contains { $0.contains("Only views") } == true)
        #expect(presentation?.insights.contains { $0.lowercased().contains("watched to the end") } == false)
    }
}

// MARK: - Zero & tiny denominators

@Suite struct DenominatorTests {
    @Test func zeroAndTinyViewsGiveNoRate() {
        #expect(Analytics.perThousand(5, views: 0, minViews: 200) == nil)
        #expect(Analytics.perThousand(5, views: 50, minViews: 200) == nil)
        #expect(Analytics.perThousand(5, views: 1_000, minViews: 200) == 5)
        #expect(Analytics.ratio(3, to: 0) == nil)
        #expect(Analytics.ratio(3, to: nil) == nil)
    }

    @Test func tinyViewPostFallsBackInsteadOfExtremeMultiplier() {
        var d = followersData([1, 1, 1, 1, 1])
        let p = add(&d, "tiny", daysAfterStart: 12, metrics(views: 40, followers: 20)) // 500 per 1K if computed naively
        let recap = d.post(p.id)?.recap
        #expect(recap?.input.metric == .views)
        #expect(recap?.input.fallbackNote?.contains("200 views") == true)
    }

    @Test func percentagePointsVsPercentChange() {
        let pts = MetricComparison(metric: .completionRate, current: 0.27, baseline: 0.41, baselineCount: 5, comparableCount: 5)
        #expect(Fmt.change(pts) == "−14 pts")
        let pct = MetricComparison(metric: .views, current: 15_000, baseline: 10_000, baselineCount: 5, comparableCount: 5)
        #expect(Fmt.change(pct) == "+50%")
    }
}

// MARK: - Fuel deduplication

@Suite struct FuelTests {
    @Test func reAddingTheSameVideoDoesNotPayTwice() {
        var d = PostloreData()
        d.profile.schedule.postsPerWeek = 5
        let engine = PostloreEngine(clock: FixedClock(now: t0.addingTimeInterval(3600)))
        let first = engine.addPost(input("Same video", at: t0, metrics(views: 1_000)), source: .manual, questTried: nil, to: &d)
        #expect(first.fuel.map(\.amount) == [FuelRules.postRecorded])
        engine.deletePost(first.post.id, data: &d)
        let again = engine.addPost(input("Same video", at: t0, metrics(views: 1_000)), source: .manual, questTried: nil, to: &d)
        #expect(again.fuel.isEmpty)
        #expect(d.totalFuel == FuelRules.postRecorded) // earned Fuel survives the delete
    }

    @Test func editingNeverAwardsFuel() {
        var d = PostloreData()
        let engine = PostloreEngine(clock: FixedClock(now: t0.addingTimeInterval(3600)))
        let p = engine.addPost(input("Edit me", at: t0, metrics(views: 1_000)), source: .manual, questTried: nil, to: &d).post
        let before = d.fuelEvents.count
        engine.updatePost(p.id, with: input("Edited title", at: t0, metrics(views: 2_000)), data: &d)
        #expect(d.fuelEvents.count == before)
        #expect(d.post(p.id)?.snapshots.count == 2) // new numbers are a new timestamped snapshot
    }

    @Test func historicalImportsDoNotEarnBacklogFuel() {
        var d = PostloreData()
        let engine = PostloreEngine(clock: FixedClock(now: t0))
        for i in 1...6 {
            engine.addPost(input("old \(i)", at: t0.addingTimeInterval(-Double(10 + i) * day), metrics(views: 1_000)), source: .manual, questTried: nil, to: &d)
        }
        #expect(d.totalFuel == 0)
    }

    @Test func weeklyScheduleCapsPostFuel() {
        var d = PostloreData()
        d.profile.schedule.postsPerWeek = 2
        let monday = d.profile.schedule.calendar.dateInterval(of: .weekOfYear, for: t0)!.start.addingTimeInterval(3600 * 10)
        for i in 0..<4 {
            let at = monday.addingTimeInterval(Double(i) * 3600)
            PostloreEngine(clock: FixedClock(now: at.addingTimeInterval(60))).addPost(input("w\(i)", at: at, metrics(views: 500)), source: .manual, questTried: nil, to: &d)
        }
        #expect(d.fuelEvents.filter { $0.reason == .postRecorded }.count == 2)
    }

    @Test func ledgerRejectsDuplicateKeys() {
        var d = PostloreData()
        #expect(FuelLedger.award(.comeback, amount: 20, key: "k", now: t0, note: "", into: &d) != nil)
        #expect(FuelLedger.award(.comeback, amount: 20, key: "k", now: t0, note: "", into: &d) == nil)
        #expect(d.totalFuel == 20)
    }
}

// MARK: - Quests linked to later posts

@Suite struct QuestTests {
    private func eclipseData() -> (PostloreData, Post) {
        var d = PostloreData()
        d.profile.goal = .growFollowers
        d.profile.schedule.postsPerWeek = 7
        for i in 0..<5 { add(&d, "b\(i)", daysAfterStart: Double(i) * 2, metrics(views: 10_000, followers: 40, completion: 0.42)) }
        let e = add(&d, "eclipse", daysAfterStart: 10, metrics(views: 10_000, followers: 15, completion: 0.25))
        return (d, d.post(e.id)!)
    }

    @Test func eclipseRecommendsAWatchQuestFromRealEvidence() {
        let (d, e) = eclipseData()
        #expect(e.recap?.outcome == .state(.eclipse))
        let q = d.quest(e.recap?.questID)
        #expect(q?.templateID == .problemOpening) // default format is "mixed"
        #expect(q?.compareMetric == .completionRate)
        #expect(q?.status == .suggested)
    }

    @Test func onlyOneActiveQuest() {
        var (d, e) = eclipseData()
        let engine = PostloreEngine(clock: FixedClock(now: t0.addingTimeInterval(12 * day)))
        let first = d.postsByDate[4].recap!.questID!
        engine.acceptQuest(first, data: &d)
        engine.acceptQuest(e.recap!.questID!, data: &d)
        #expect(d.quests.filter { $0.status == .accepted }.count == 1)
        #expect(d.quest(first)?.status == .replaced)
    }

    @Test func attemptLinksToLaterPostAndRewardsTryingNotResults() {
        var (d, e) = eclipseData()
        let qid = e.recap!.questID!
        PostloreEngine(clock: FixedClock(now: t0.addingTimeInterval(11.5 * day))).acceptQuest(qid, data: &d)
        // The next post performs worse, but trying still earns Fuel.
        let next = add(&d, "tried it", daysAfterStart: 12, metrics(views: 8_000, followers: 10, completion: 0.2), tried: true)
        let attempt = d.attempt(forPost: next.id)
        #expect(attempt?.questID == qid)
        #expect(attempt?.tried == true)
        #expect(d.quest(qid)?.status == .attempted)
        #expect(d.fuelEvents.contains { $0.reason == .questAttempted && $0.questID == qid })
        #expect(d.fuelEvents.contains { $0.reason == .comeback })
    }

    @Test func notTryingRecordsNoReward() {
        var (d, e) = eclipseData()
        let qid = e.recap!.questID!
        PostloreEngine(clock: FixedClock(now: t0.addingTimeInterval(11.5 * day))).acceptQuest(qid, data: &d)
        let next = add(&d, "skipped", daysAfterStart: 12, metrics(views: 9_000, followers: 30), tried: false)
        #expect(d.attempt(forPost: next.id)?.tried == false)
        #expect(d.quest(qid)?.status == .accepted)
        #expect(!d.fuelEvents.contains { $0.reason == .questAttempted })
    }

    @Test func acceptingAloneEarnsNothing() {
        var (d, e) = eclipseData()
        let before = d.totalFuel
        PostloreEngine(clock: FixedClock(now: t0.addingTimeInterval(11.5 * day))).acceptQuest(e.recap!.questID!, data: &d)
        #expect(d.totalFuel == before)
    }
}

// MARK: - Comeback & schedule transitions

@Suite struct JourneyTests {
    @Test func newCreatorIsDockedWithNoPosts() {
        #expect(JourneyService.status(PostloreData(), now: t0) == .docked(.noPosts))
    }

    @Test func meetingTheWeeklyTargetIsCruisingAndPausingDocks() {
        var d = PostloreData()
        d.profile.schedule.postsPerWeek = 2
        let start = d.profile.schedule.calendar.dateInterval(of: .weekOfYear, for: t0)!.start
        add(&d, "a", daysAfterStart: start.addingTimeInterval(day).timeIntervalSince(t0) / day, metrics(views: 100))
        let now = start.addingTimeInterval(3 * day)
        #expect(JourneyService.status(d, now: now) == .docked(.behindSchedule))
        add(&d, "b", daysAfterStart: start.addingTimeInterval(2 * day).timeIntervalSince(t0) / day, metrics(views: 100))
        #expect(JourneyService.status(d, now: now) == .cruising)
        d.profile.schedule.isPaused = true
        #expect(JourneyService.status(d, now: now) == .docked(.paused))
    }

    @Test func liftoffRequiresTryingTheEclipseQuestAndEndsWithTheNextPost() {
        var d = PostloreData()
        d.profile.goal = .growFollowers
        d.profile.schedule.postsPerWeek = 7
        for i in 0..<5 { add(&d, "b\(i)", daysAfterStart: Double(i), metrics(views: 10_000, followers: 40, completion: 0.42)) }
        let e = add(&d, "eclipse", daysAfterStart: 6, metrics(views: 10_000, followers: 12, completion: 0.25))
        let qid = d.post(e.id)!.recap!.questID!
        PostloreEngine(clock: FixedClock(now: t0.addingTimeInterval(7.2 * day))).acceptQuest(qid, data: &d)
        let back = add(&d, "back", daysAfterStart: 8, metrics(views: 10_000, followers: 38), tried: true)
        let soon = t0.addingTimeInterval(9.5 * day)
        #expect(JourneyService.status(d, now: soon) == .liftoff(postID: back.id))
        // Liftoff is a milestone, not a permanent status.
        #expect(JourneyService.status(d, now: t0.addingTimeInterval(16 * day)) != .liftoff(postID: back.id))
        add(&d, "after", daysAfterStart: 10, metrics(views: 10_000, followers: 40))
        #expect(JourneyService.status(d, now: t0.addingTimeInterval(11.2 * day)) != .liftoff(postID: back.id))
        #expect(JourneyService.comebacks(d, now: soon.addingTimeInterval(10 * day)).first?.triedQuest == true)
    }

    @Test func returningWithoutTryingTheQuestIsNotLiftoff() {
        var d = PostloreData()
        d.profile.goal = .growFollowers
        for i in 0..<5 { add(&d, "b\(i)", daysAfterStart: Double(i), metrics(views: 10_000, followers: 40)) }
        add(&d, "eclipse", daysAfterStart: 6, metrics(views: 10_000, followers: 12))
        add(&d, "back", daysAfterStart: 8, metrics(views: 10_000, followers: 38))
        if case .liftoff = JourneyService.status(d, now: t0.addingTimeInterval(9.2 * day)) { Issue.record("Liftoff without a quest attempt") }
        #expect(d.fuelEvents.contains { $0.reason == .comeback }) // coming back is still rewarded
    }
}

// MARK: - Demo data agrees with the rules

@Suite struct DemoTests {
    @Test(arguments: CreatorGoal.allCases)
    func fullJourneyShowsEveryStateForEveryGoal(goal: CreatorGoal) {
        var profile = CreatorProfile()
        profile.goal = goal
        let d = DemoSeeder.build(scenario: .fullJourney, profile: profile, now: t0)
        let states = Set(d.posts.compactMap { $0.recap?.outcome.loreState })
        #expect(states == Set(LoreState.allCases))
        #expect(d.posts.contains { if case .learningBaseline = $0.recap?.outcome { true } else { false } })
        let latest = d.postsByDate.last!
        #expect(latest.recap?.outcome == .state(.eclipse))
        #expect(d.quest(latest.recap?.questID)?.status == .suggested) // the loop is left for the creator
        #expect(d.attempts.contains { $0.tried })
        #expect(d.fuelEvents.contains { $0.reason == .comeback })
        #expect(d.fuelEvents.contains { $0.reason == .questAttempted })
        #expect(JourneyService.comebacks(d, now: t0).contains { $0.triedQuest })
    }

    @Test func demoLoopReachesLiftoff() {
        var d = DemoSeeder.build(scenario: .fullJourney, profile: CreatorProfile(), now: t0)
        let eclipse = d.postsByDate.last!
        let engine = PostloreEngine(clock: FixedClock(now: t0.addingTimeInterval(600)))
        engine.acceptQuest(eclipse.recap!.questID!, data: &d)
        let r = engine.addPost(input("New try", at: t0, metrics(views: 15_000)), source: .sample, questTried: true, to: &d)
        #expect(r.fuel.contains { $0.reason == .questAttempted })
        #expect(r.fuel.contains { $0.reason == .comeback })
        #expect(JourneyService.status(d, now: t0.addingTimeInterval(3600)) == .liftoff(postID: r.post.id))
    }

    @Test func newCreatorScenarioIsLearningAndPending() {
        let d = DemoSeeder.build(scenario: .newCreator, profile: CreatorProfile(), now: t0)
        #expect(d.postsByDate.first?.recap?.outcome == .learningBaseline(have: 0, need: 5))
        #expect(d.postsByDate.last?.recap == nil)
    }
}

// MARK: - Persistence

@Suite struct PersistenceTests {
    @Test func dataSurvivesARoundTrip() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let store = JSONStore(directory: dir)
        let d = DemoSeeder.build(scenario: .fullJourney, profile: CreatorProfile(), now: t0)
        try store.save(d, name: "demo.json")
        let loaded = try store.load(PostloreData.self, name: "demo.json")
        #expect(loaded == d)
    }
}

// MARK: - Relaunch

@Suite struct RelaunchTests {
    @MainActor @Test func appStateSurvivesRelaunchAndModesStaySeparate() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let store = JSONStore(directory: dir)

        let first = AppModel(store: store, notifications: nil)
        var profile = CreatorProfile()
        profile.goal = .buildCredibility
        first.completeOnboarding(profile: profile)
        first.addPost(PostInput(title: "My real post", publishedAt: Date().addingTimeInterval(-3600), url: nil, durationSeconds: 20,
                                metrics: PostMetrics(views: 900)), questTried: nil)
        // Simulate a creator who left the old demo mode switched on before updating.
        first.setMode(.demo)
        #expect(first.isDemo)

        let second = AppModel(store: store, notifications: nil) // simulated relaunch after the update
        #expect(second.settings.hasOnboarded)
        #expect(second.mode == .personal, "Demo mode was removed; a relaunch must open the creator's own data")
        #expect(!second.isDemo)
        #expect(second.data.posts.map(\.title) == ["My real post"])
        #expect(second.personal.profile.goal == .buildCredibility)
        #expect(second.personal.totalFuel == FuelRules.postRecorded)
        #expect(!second.data.posts.contains { $0.source == .sample }, "Sample data must never appear as personal analytics")

        let third = AppModel(store: store, notifications: nil) // the migration sticks
        #expect(third.mode == .personal)
    }

    @MainActor @Test func filtersPersistAcrossRelaunch() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let store = JSONStore(directory: dir)
        let first = AppModel(store: store, notifications: nil)
        first.applyFilters(InsightFilters(range: .days90, basis: .typical, format: .format(.tutorial), metric: .followersPerK, topic: "Styling"))
        let second = AppModel(store: store, notifications: nil)
        #expect(second.insightFilters == InsightFilters(range: .days90, basis: .typical, format: .format(.tutorial), metric: .followersPerK, topic: "Styling"))
        #expect(second.insightFilters.isFiltered)
        #expect(!second.insightFilters.reset.isFiltered)
        #expect(second.insightFilters.reset.metric == .followersPerK, "Reset keeps the chart metric")
    }

    @MainActor @Test func olderSettingsWithoutFiltersStillLoad() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        try Data(#"{"hasOnboarded":true,"creatorSetupVersion":1,"mode":"personal"}"#.utf8).write(to: dir.appendingPathComponent("settings.json"))
        try Data(#"{"schemaVersion":1,"profile":{"goal":"growFollowers","niche":"lifestyle","customNiche":"","format":"mixed","schedule":{"postsPerWeek":3,"preferredDays":[2],"reminderHour":18,"isPaused":false,"timeZoneID":"UTC"},"avatar":{"color":"purple","accessory":"headphones","clothing":"none"},"notifications":{"recapReminders":false,"scheduleReminders":false}},"posts":[],"quests":[],"attempts":[],"fuelEvents":[],"clockOffset":0}"#.utf8)
            .write(to: dir.appendingPathComponent("personal.json"))
        let m = AppModel(store: JSONStore(directory: dir), notifications: nil)
        #expect(m.errorMessage == nil)
        #expect(m.settings.hasOnboarded)
        #expect(m.insightFilters == InsightFilters())
        #expect(m.personal.targetHistory == nil)
    }
}
