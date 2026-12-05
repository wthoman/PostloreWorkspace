import Testing
import Foundation
@testable import Postlore

private let t0 = Date(timeIntervalSince1970: 1_780_000_000)
private let day: TimeInterval = 86_400

struct TikTokLinkTests {
    @Test func parsesFullVideoLinks() throws {
        let l = try #require(TikTokLink.parse("https://www.tiktok.com/@scout2015/video/6718335390845095173?is_from_webapp=1"))
        #expect(l.kind == .post)
        #expect(l.videoID == "6718335390845095173")
        #expect(l.username == "scout2015")
        #expect(l.canonicalURL == "https://www.tiktok.com/@scout2015/video/6718335390845095173")
    }

    @Test func acceptsShareTextAndMissingScheme() {
        #expect(TikTokLink.parse("Check this out! https://www.tiktok.com/@me/video/7300000000000000000 #fyp")?.videoID == "7300000000000000000")
        #expect(TikTokLink.parse("tiktok.com/@me/video/7300000000000000000")?.videoID == "7300000000000000000")
        #expect(TikTokLink.parse("https://m.tiktok.com/v/7300000000000000000.html")?.videoID == "7300000000000000000")
    }

    @Test func recognizesShortLinksWithoutAnID() {
        #expect(TikTokLink.parse("https://vm.tiktok.com/ZMabc123/")?.kind == .short)
        #expect(TikTokLink.parse("https://www.tiktok.com/t/ZTabc123/")?.kind == .short)
    }

    @Test func rejectsOtherSitesAndNonPostPages() {
        #expect(TikTokLink.parse("https://example.com/@me/video/7300000000000000000") == nil)
        #expect(TikTokLink.parse("https://www.tiktok.com/@me") == nil)
        #expect(TikTokLink.parse("https://tiktok.com.evil.example/@me/video/7300000000000000000") == nil)
    }

    @Test func estimatesPublishDateFromID() throws {
        let l = try #require(TikTokLink.parse("https://www.tiktok.com/@scout2015/video/6718335390845095173"))
        let date = try #require(l.estimatedPublishDate)
        #expect(abs(date.timeIntervalSince1970 - 1_564_234_353) < 1)
    }

    @Test func readsCoverAndDetailsFromPublicPage() throws {
        let html = #"""
        <html><head><meta property="og:image" content="https://example.tiktokcdn.com/og.jpg"></head><body>
        <script id="__UNIVERSAL_DATA_FOR_REHYDRATION__" type="application/json">{"__DEFAULT_SCOPE__":{"webapp.video-detail":{"itemInfo":{"itemStruct":{"id":"7300000000000000000","desc":"My video","createTime":"1700000000","author":{"uniqueId":"me"},"video":{"duration":34,"cover":"https://p16.tiktokcdn.com/cover.jpg","originCover":"https://p16.tiktokcdn.com/origin.jpg"}}}}}}</script>
        </body></html>
        """#
        let p = try #require(TikTokPreviewService.parsePage(html, videoID: "7300000000000000000"))
        #expect(p.thumbnailURL?.absoluteString == "https://p16.tiktokcdn.com/cover.jpg")
        #expect(p.title == "My video")
        #expect(p.durationSeconds == 34)
        #expect(p.postedAt == Date(timeIntervalSince1970: 1_700_000_000))
        #expect(p.authorHandle == "me")
    }

    @Test func pageParsingIgnoresOtherVideosAndFallsBackToOGImage() throws {
        let html = #"""
        <meta property="og:image" content="https://example.tiktokcdn.com/og.jpg?a=1&amp;b=2">
        <script id="__UNIVERSAL_DATA_FOR_REHYDRATION__">{"x":{"id":"111","video":{"cover":"https://wrong.example/c.jpg"}}}</script>
        """#
        let p = try #require(TikTokPreviewService.parsePage(html, videoID: "7300000000000000000"))
        #expect(p.thumbnailURL?.absoluteString == "https://example.tiktokcdn.com/og.jpg?a=1&b=2")
        #expect(TikTokPreviewService.parsePage("<html>nothing</html>", videoID: "1") == nil)
    }

    @Test func fingerprintUsesVideoIDAcrossLinkForms() {
        let a = Post.fingerprint(title: "A", publishedAt: t0, url: "https://www.tiktok.com/@me/video/7300000000000000000")
        let b = Post.fingerprint(title: "B", publishedAt: t0 + 60, url: "https://m.tiktok.com/v/7300000000000000000.html")
        #expect(a == b)
    }
}

struct InsightsEngineTests {
    private func add(_ d: inout PostloreData, _ title: String, daysAgo: Double, _ m: PostMetrics, format: ContentFormat? = nil) {
        let published = t0 - daysAgo * day
        let engine = PostloreEngine(clock: FixedClock(now: min(t0, published + day + 3600)))
        engine.addPost(PostInput(title: title, publishedAt: published, url: nil, durationSeconds: 30, metrics: m, format: format),
                       source: .manual, questTried: nil, to: &d)
    }

    @Test func ratesAreWeightedNotAveraged() {
        var d = PostloreData()
        // 1,000 views with 100 saves+shares (100/1K) and 100,000 views with 1,000 (10/1K).
        add(&d, "small", daysAgo: 5, PostMetrics(views: 1_000, shares: 50, saves: 50))
        add(&d, "big", daysAgo: 4, PostMetrics(views: 100_000, shares: 500, saves: 500))
        let readings = d.posts.compactMap { InsightsEngine.reading(for: $0, config: .standard) }
        let agg = InsightsEngine.aggregate(.savesSharesPerK, readings, config: .standard)
        // Weighted: 1,100 / 101,000 × 1,000 ≈ 10.9. A plain average of rates would be 55.
        #expect(abs((agg.value ?? 0) - 10.89) < 0.05)
        #expect(agg.count == 2)
    }

    @Test func missingIsNotZeroAndPendingIsSeparate() {
        var d = PostloreData()
        add(&d, "zero follows", daysAgo: 6, PostMetrics(views: 5_000, followersGained: 0))
        add(&d, "no follows entered", daysAgo: 5, PostMetrics(views: 5_000))
        add(&d, "brand new", daysAgo: 0.2, PostMetrics(views: 300))
        let r = InsightsEngine.build(data: d, filters: InsightFilters(range: .days30), now: t0, config: .standard)
        #expect(r.pending.count == 1)
        #expect(r.readings.count == 2)
        let follows = r.table.first { $0.metric == .followersPerK }
        #expect(follows?.current.value == 0)
        #expect(follows?.current.count == 1)
        #expect(follows?.current.missing == 1)
    }

    @Test func changesNeedThreePostsEachSide() {
        var d = PostloreData()
        for i in 0..<3 { add(&d, "old \(i)", daysAgo: 40 + Double(i), PostMetrics(views: 1_000)) }
        for i in 0..<2 { add(&d, "new \(i)", daysAgo: 5 + Double(i), PostMetrics(views: 4_000)) }
        var r = InsightsEngine.build(data: d, filters: InsightFilters(range: .days30), now: t0, config: .standard)
        #expect(r.selected.changeText == nil)
        add(&d, "new 2", daysAgo: 3, PostMetrics(views: 4_000))
        r = InsightsEngine.build(data: d, filters: InsightFilters(range: .days30), now: t0, config: .standard)
        #expect(r.selected.changeText == "+300%")
        #expect(r.insights.first?.kind == .improving)
    }

    @Test func formatFilterAndGroups() {
        var d = PostloreData()
        for i in 0..<3 { add(&d, "tut \(i)", daysAgo: 2 + Double(i), PostMetrics(views: 1_000, shares: 20, saves: 20), format: .tutorial) }
        for i in 0..<3 { add(&d, "story \(i)", daysAgo: 6 + Double(i), PostMetrics(views: 1_000, shares: 5, saves: 5), format: .storytelling) }
        add(&d, "unlabeled", daysAgo: 10, PostMetrics(views: 1_000))
        let f = InsightFilters(range: .days30, basis: .typical, format: .format(.tutorial), metric: .savesSharesPerK)
        let r = InsightsEngine.build(data: d, filters: f, now: t0, config: .standard)
        #expect(r.readings.count == 3)
        #expect(r.formats.first?.id == ContentFormat.tutorial.rawValue)
        #expect(r.unlabeledCount == 1)
        #expect(r.insights.contains { $0.id == "format" })
    }
}

struct ReadingTests {
    @Test func newReadingKeepsHistoryAndCorrectionEditsInPlace() throws {
        var d = PostloreData()
        let published = t0 - 2 * day
        let r = PostloreEngine(clock: FixedClock(now: t0 - day)).addPost(
            PostInput(title: "Video", publishedAt: published, url: "https://www.tiktok.com/@me/video/7300000000000000000",
                      durationSeconds: 20, metrics: PostMetrics(views: 1_000)), source: .manual, questTried: nil, to: &d)
        let fuelBefore = d.totalFuel
        let engine = PostloreEngine(clock: FixedClock(now: t0))
        #expect(engine.addReading(r.post.id, metrics: PostMetrics(views: 3_000), source: .manual, data: &d))
        #expect(d.posts.count == 1)
        #expect(d.post(r.post.id)?.snapshots.count == 2)
        let latest = try #require(d.post(r.post.id)?.latestSnapshot)
        #expect(engine.correctReading(r.post.id, snapshotID: latest.id, metrics: PostMetrics(views: 2_900), data: &d))
        let fixed = try #require(d.post(r.post.id)?.latestSnapshot)
        #expect(fixed.metrics.views == 2_900)
        #expect(fixed.recordedAt == latest.recordedAt)
        #expect(fixed.correctedAt != nil)
        #expect(d.post(r.post.id)?.snapshots.count == 2)
        #expect(d.totalFuel == fuelBefore)
        #expect(d.post(r.post.id)?.videoID == "7300000000000000000")
    }

    @Test func legacyProfileAndPostDecode() throws {
        let profile = #"{"goal":"growFollowers","niche":"lifestyle","customNiche":"","format":"mixed","schedule":{"postsPerWeek":3,"preferredDays":[2],"reminderHour":18,"isPaused":false,"timeZoneID":"UTC"},"avatar":{"color":"purple","accessory":"headphones","clothing":"none"},"notifications":{"recapReminders":false,"scheduleReminders":false}}"#
        let p = try JSONDecoder().decode(CreatorProfile.self, from: Data(profile.utf8))
        #expect(p.bio == nil && p.topics == nil && p.imageFileName == nil)
        let post = #"{"id":"6F9619FF-8B86-D011-B42D-00C04FC964FF","title":"Old","publishedAt":0,"url":"https://www.tiktok.com/@me/video/7300000000000000000","durationSeconds":20,"snapshots":[],"source":"manual","createdAt":0,"fingerprint":"t:old|0"}"#
        let decoded = try JSONDecoder().decode(Post.self, from: Data(post.utf8))
        #expect(decoded.videoID == nil)
        #expect(decoded.resolvedVideoID == "7300000000000000000")
        #expect(decoded.needsLink == false)
    }
}
