import Testing
import Foundation
@testable import Postlore

private let t0 = Date(timeIntervalSince1970: 1_780_000_000)
private let day: TimeInterval = 86_400
private let hour: TimeInterval = 3_600

private func engine(at offset: TimeInterval = 0) -> PostloreEngine { PostloreEngine(clock: FixedClock(now: t0 + offset)) }

/// Numbers with TikTok Studio detail (watch time and completion), which a public link can't provide.
private func studio(_ views: Int, watch: Double = 9) -> PostMetrics {
    PostMetrics(views: views, likes: views / 10, averageWatchSeconds: watch, completionRate: 0.3)
}

private func add(_ d: inout PostloreData, publishedDaysAgo: Double, metrics: PostMetrics = PostMetrics(views: 10_000),
                 stats: TikTokPublicStats? = nil, at offset: TimeInterval = 0) -> PostloreEngine.AddResult {
    let id = UInt64.random(in: 7_300_000_000_000_000_000...7_399_999_999_999_999_999)
    return engine(at: offset).addPost(PostInput(title: "Video", publishedAt: t0 - publishedDaysAgo * day,
                                                url: "https://www.tiktok.com/@me/video/\(id)",
                                                durationSeconds: 30, metrics: metrics, publicStats: stats),
                                      source: .manual, questTried: nil, to: &d)
}

struct CheckInFuelTests {
    @Test func milestonesPayOnceEachAndNeedStudioNumbers() {
        var d = PostloreData()
        let post = add(&d, publishedDaysAgo: 0.1).post   // brand new: posting Fuel, no check-in yet
        #expect(d.fuelEvents.map(\.reason) == [.postRecorded])

        // Day 1, public counts only: the link already provides those, so no Fuel.
        let publicOnly = engine(at: day).addReading(post.id, metrics: PostMetrics(views: 5_000, likes: 400), source: .manual, data: &d)
        #expect(publicOnly.added && publicOnly.fuel.isEmpty)

        // Day 1 with Studio numbers: one check-in.
        let first = engine(at: day + hour).addReading(post.id, metrics: studio(6_000), source: .screenshot, data: &d)
        #expect(first.fuel.map(\.amount) == [FuelRules.checkIn])
        #expect(first.fuel.first?.reason == .checkIn)

        // Saving again in the same milestone, even with grown numbers, never pays again.
        let again = engine(at: day + 2 * hour).addReading(post.id, metrics: studio(7_000), source: .screenshot, data: &d)
        #expect(again.added && again.fuel.isEmpty)

        // Week 1 opens a new milestone.
        let week = engine(at: 6.5 * day).addReading(post.id, metrics: studio(20_000, watch: 8), source: .screenshot, data: &d)
        #expect(week.fuel.count == 1)
        #expect(d.fuelEvents.filter { $0.reason == .checkIn }.count == 2)
    }

    @Test func nothingMovedEarnsNothing() {
        var d = PostloreData()
        let post = add(&d, publishedDaysAgo: 0.1, metrics: studio(6_000)).post
        // Same Studio numbers with only a like changed: the reading saves, but nothing moved worth a check-in.
        var same = studio(6_000); same.likes = 601
        let r = engine(at: day).addReading(post.id, metrics: same, source: .manual, data: &d)
        #expect(r.added && r.fuel.isEmpty)
    }

    @Test func addingAnOlderPostCountsAsItsCheckIn() {
        var d = PostloreData()
        let old = add(&d, publishedDaysAgo: 40, metrics: studio(80_000))
        #expect(old.fuel.map(\.reason) == [.checkIn])   // too old for posting Fuel, but Month 1 check-in
        #expect(old.fuel.first?.note.hasPrefix("Month 1") == true)
        let plain = add(&d, publishedDaysAgo: 40)
        #expect(plain.fuel.isEmpty)
    }

    @Test func backfillCrossingTwoMilestonesWaitsBeforeTheSecond() {
        var d = PostloreData()
        let post = add(&d, publishedDaysAgo: 5.9, metrics: studio(10_000)).post   // Day 1 milestone on add
        #expect(d.fuelEvents.filter { $0.reason == .checkIn }.count == 1)
        // Two hours later Week 1 is open, but it's too soon after the last check-in.
        let soon = engine(at: 3 * hour).addReading(post.id, metrics: studio(11_000), source: .manual, data: &d)
        #expect(soon.fuel.isEmpty)
        let later = engine(at: 21 * hour).addReading(post.id, metrics: studio(12_000), source: .manual, data: &d)
        #expect(later.fuel.count == 1)
    }

    @Test func upkeepFuelHasAWeeklyCap() {
        var d = PostloreData()
        for _ in 0..<12 { _ = add(&d, publishedDaysAgo: 40, metrics: studio(5_000)) }
        let upkeep = d.fuelEvents.filter(\.reason.isUpkeep).reduce(0) { $0 + $1.amount }
        #expect(upkeep == FuelRules.weeklyUpkeepCap)
        #expect(CheckIns.upkeepLeft(now: t0, data: d) == 0)
        // Next week there's room again.
        #expect(CheckIns.upkeepLeft(now: t0 + 8 * day, data: d) == FuelRules.weeklyUpkeepCap)
    }

    @Test func deletingAndReAddingNeverPaysTwice() {
        var d = PostloreData()
        let first = add(&d, publishedDaysAgo: 40, metrics: studio(5_000))
        let url = first.post.url
        engine().deletePost(first.post.id, data: &d)
        let again = engine(at: hour).addPost(PostInput(title: "Again", publishedAt: first.post.publishedAt, url: url, durationSeconds: 30,
                                                       metrics: studio(6_000)), source: .manual, questTried: nil, to: &d)
        #expect(again.fuel.isEmpty)
    }

    @Test func retentionAndSkipRatePayOncePerPost() {
        var d = PostloreData()
        let post = add(&d, publishedDaysAgo: 3).post
        let curve = RetentionCurve(points: [RetentionPoint(second: 3, percent: 60), RetentionPoint(second: 15, percent: 40),
                                            RetentionPoint(second: 30, percent: 20)], source: .screenshot, recordedAt: t0, durationSeconds: 30)
        #expect(engine().setRetention(post.id, curve, data: &d).map(\.amount) == [FuelRules.retentionCurve])
        #expect(engine().setSkipRate(post.id, 30, data: &d).map(\.amount) == [FuelRules.skipRate])
        #expect(engine().setRetention(post.id, nil, data: &d).isEmpty)
        var withSkip = curve; withSkip.skipRate = 25
        #expect(engine().setRetention(post.id, withSkip, data: &d).isEmpty)
        // Too few points to be a real curve: no Fuel.
        let other = add(&d, publishedDaysAgo: 3).post
        let thin = RetentionCurve(points: [RetentionPoint(second: 30, percent: 20)], source: .manual, recordedAt: t0, durationSeconds: 30)
        #expect(engine().setRetention(other.id, thin, data: &d).isEmpty)
    }

    @Test func checkInListPutsMilestonesFirst() {
        var d = PostloreData()
        let due = add(&d, publishedDaysAgo: 2).post
        #expect(CheckIns.ready(due, now: t0, data: d)?.milestone == .day1)
        #expect(CheckIns.retentionFuelLeft(due, data: d) == FuelRules.retentionCurve + FuelRules.skipRate)
        let fresh = add(&d, publishedDaysAgo: 0.2).post
        #expect(CheckIns.ready(fresh, now: t0, data: d) == nil)
        #expect(CheckIns.nextDate(fresh, now: t0)?.milestone == .day1)
    }
}

struct ReadingCheckTests {
    private func stats(_ views: Int, likes: Int? = nil, at offset: TimeInterval = 0) -> TikTokPublicStats {
        TikTokPublicStats(views: views, likes: likes, comments: nil, shares: nil, saves: nil, readAt: t0 + offset)
    }

    @Test func exactNumbersWinWithinRounding() {
        var d = PostloreData()
        let post = add(&d, publishedDaysAgo: 2, metrics: PostMetrics(views: 12_345, likes: 1_302), stats: stats(12_300, likes: 1_300)).post
        let saved = d.post(post.id)!.latestSnapshot!
        #expect(saved.metrics.views == 12_345 && saved.typed == nil)
        #expect(ReadingCheck.roundingTolerance(12_300) == 50)
        #expect(ReadingCheck.roundingTolerance(1_200_000) == 50_000)
        #expect(ReadingCheck.roundingTolerance(9_876) == 0)
    }

    @Test func aFarOffNumberFallsBackToTikToksCountAndEarnsNothing() {
        var d = PostloreData()
        let post = add(&d, publishedDaysAgo: 2).post
        let r = engine(at: hour).addReading(post.id, metrics: studio(123_000), source: .manual, publicStats: stats(12_300, at: hour), data: &d)
        let saved = d.post(post.id)!.latestSnapshot!
        #expect(saved.metrics.views == 12_300)
        #expect(saved.typed?.views == 123_000)
        #expect(saved.metrics.averageWatchSeconds == 9)   // Studio-only numbers are kept as entered
        #expect(r.replaced.map(\.field) == [.views])
        #expect(r.fuel.isEmpty)
    }

    @Test func laterPublicCountsCatchAnInflatedReading() {
        var d = PostloreData()
        let post = add(&d, publishedDaysAgo: 2).post
        engine(at: hour).addReading(post.id, metrics: PostMetrics(views: 50_000), source: .manual, data: &d)
        #expect(d.post(post.id)!.latestSnapshot!.typed == nil)
        // Two days later TikTok shows fewer views than were entered: the entered number can't have been right.
        engine(at: 2 * day).recordPublicCounts(post.id, stats(20_000, at: 2 * day), data: &d)
        let fixed = d.post(post.id)!.latestSnapshot!
        #expect(fixed.typed?.views == 50_000 && fixed.metrics.views == 20_000)
        #expect(fixed.adjustedAt == t0 + 2 * day)
        // Re-checking again changes nothing.
        var copy = d.post(post.id)!
        ReadingCheck.reconcile(&copy, now: t0 + 3 * day)
        #expect(copy == d.post(post.id)!)
    }

    @Test func slowGrowthAndSmallCountsAreNotFlagged() {
        let autos = [PublicReading(recordedAt: t0, views: 10_000, likes: 4), PublicReading(recordedAt: t0 + 3 * day, views: 40_000, likes: 9)]
        #expect(ReadingCheck.mismatches(PostMetrics(views: 25_000, likes: 20), at: t0 + day, against: autos).isEmpty)
        let found = ReadingCheck.mismatches(PostMetrics(views: 2_500), at: t0 + day, against: autos)
        #expect(found.first?.field == .views)
        #expect(found.first?.publicValue == 10_000)   // the real reading closest in time, never an in-between guess
    }

    @Test func aMissingOrExtraDigitIsCaughtFromOneSide() {
        let before = [PublicReading(recordedAt: t0 - 2 * hour, views: 8_000)]
        #expect(ReadingCheck.mismatches(PostMetrics(views: 80_000), at: t0, against: before).count == 1)
        #expect(ReadingCheck.mismatches(PostMetrics(views: 9_500), at: t0, against: before).isEmpty)
        let after = [PublicReading(recordedAt: t0 + 2 * hour, views: 8_000)]
        #expect(ReadingCheck.mismatches(PostMetrics(views: 800), at: t0, against: after).count == 1)
    }

    @Test func correctingAReadingStartsFromTheNewNumbers() {
        var d = PostloreData()
        let post = add(&d, publishedDaysAgo: 2).post
        engine(at: hour).addReading(post.id, metrics: PostMetrics(views: 123_000), source: .manual, publicStats: stats(12_300, at: hour), data: &d)
        let sid = d.post(post.id)!.latestSnapshot!.id
        #expect(engine(at: 2 * hour).correctReading(post.id, snapshotID: sid, metrics: PostMetrics(views: 12_310), data: &d))
        let fixed = d.post(post.id)!.latestSnapshot!
        #expect(fixed.metrics.views == 12_310 && fixed.typed == nil)
    }

    @Test func automaticReadingsThatRepeatOrUndercutExactOnesAreHidden() {
        var p = Post(title: "P", publishedAt: t0 - 2 * day, url: nil, durationSeconds: 30,
                     snapshots: [MetricSnapshot(recordedAt: t0, metrics: PostMetrics(views: 12_345), source: .manual)],
                     source: .manual, createdAt: t0, fingerprint: "x")
        p.publicReadings = [PublicReading(recordedAt: t0 + hour, views: 12_300),        // same moment, rounded
                            PublicReading(recordedAt: t0 + 10 * hour, views: 12_000),   // lower than exact
                            PublicReading(recordedAt: t0 + day, views: 15_100)]         // real growth
        #expect(ReadingCheck.usefulPublicReadings(p).map(\.views) == [15_100])
    }
}
