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

    @Test func readsPublicCountsCreatorAndHashtags() throws {
        // Shape matches TikTok's public page as of December 2026; statsV2 (exact strings) wins over stats.
        let html = #"""
        <script id="__UNIVERSAL_DATA_FOR_REHYDRATION__">{"__DEFAULT_SCOPE__":{"webapp.video-detail":{"itemInfo":{"itemStruct":{"id":"7300000000000000000","desc":"Batwing top #thriftflip #sewing","author":{"uniqueId":"i_thriftflip","nickname":"I-ThriftFlip "},"authorStats":{"followerCount":586700},"stats":{"playCount":189200,"diggCount":26600,"commentCount":50,"shareCount":533,"collectCount":6332},"statsV2":{"playCount":"189234","diggCount":"26612"},"textExtra":[{"hashtagName":"thriftflip"},{"hashtagName":"sewing"},{"hashtagName":"ThriftFlip"}],"video":{"duration":60,"cover":"https://p16.tiktokcdn.com/c.jpg"}}}}}}</script>
        """#
        let readAt = Date(timeIntervalSince1970: 1_800_000_000)
        let p = try #require(TikTokPreviewService.parsePage(html, videoID: "7300000000000000000", readAt: readAt))
        let s = try #require(p.publicStats)
        #expect(s == TikTokPublicStats(views: 189_234, likes: 26_612, comments: 50, shares: 533, saves: 6_332, readAt: readAt))
        #expect(p.authorName == "I-ThriftFlip")
        #expect(p.authorHandle == "i_thriftflip")
        #expect(p.authorFollowers == 586_700)
        #expect(p.hashtags == ["thriftflip", "sewing"])
        #expect(p.matchingTopic(in: ["Styling", "Thrift flips"]) == "Thrift flips")
        #expect(p.matchingTopic(in: ["Closet"]) == nil)
        #expect(!s.looksRounded)
        #expect(TikTokPublicStats(views: 7_400_000, likes: 1_000_000, readAt: readAt).looksRounded)
        #expect(TikTokPublicStats(views: 189_200, likes: 26_600, comments: 50, readAt: readAt).looksRounded)
        #expect(!TikTokPublicStats(views: 9_800, likes: 700, readAt: readAt).looksRounded)
    }

    @Test func missingViewsMeansNoPublicCounts() throws {
        let html = #"""
        <script id="__UNIVERSAL_DATA_FOR_REHYDRATION__">{"a":{"id":"7300000000000000000","stats":{"diggCount":10},"video":{"cover":"https://p16.tiktokcdn.com/c.jpg"}}}</script>
        """#
        let p = try #require(TikTokPreviewService.parsePage(html, videoID: "7300000000000000000"))
        #expect(p.publicStats == nil)
        #expect(p.hashtags.isEmpty)
    }

    @Test func publicCountsOnlyFillBlankFieldsAndLeavePrivateOnesAlone() {
        let stats = TikTokPublicStats(views: 1_000, likes: 80, comments: nil, shares: 5, saves: 12, readAt: Date())
        var f = MetricFields()
        f.completion = "41"
        let filled = f.applyPublic(stats)
        #expect(filled)
        #expect([f.views, f.likes, f.comments, f.shares, f.saves] == ["1000", "80", "", "5", "12"])
        #expect(f.completion == "41")

        var typed = MetricFields()
        typed.views = "900"
        let filledTyped = typed.applyPublic(stats)
        #expect(!filledTyped)
        #expect(typed.views == "900" && typed.likes.isEmpty)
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
        #expect(engine.addReading(r.post.id, metrics: PostMetrics(views: 3_000), source: .manual, data: &d).added)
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

struct TranscriptTests {
    @Test func parsesTikTokCaptionsWithTimestamps() {
        let vtt = "WEBVTT\n\n\n00:00:00.100 --> 00:00:01.500\nThrift flip haul!\n\n00:00:01.501 --> 00:00:04.881 align:start\nLet me show you <c>what</c> I got\nand what I&#39;m gonna do.\n\n01:02.000 --> 01:03.250\nBye &amp; thanks\n"
        let lines = TikTokPreviewService.parseWebVTT(vtt)
        #expect(lines == [
            TranscriptLine(start: 0.1, end: 1.5, text: "Thrift flip haul!"),
            TranscriptLine(start: 1.501, end: 4.881, text: "Let me show you what I got and what I'm gonna do."),
            TranscriptLine(start: 62, end: 63.25, text: "Bye & thanks"),
        ])
        #expect(TikTokPreviewService.parseWebVTT("WEBVTT\n\nnot a cue").isEmpty)
    }

    @Test func openingIsTheFirstThreeSecondsOrTheFirstLine() throws {
        let t = PostTranscript(lines: [
            TranscriptLine(start: 0.1, end: 1.5, text: "Thrift flip haul!"),
            TranscriptLine(start: 1.5, end: 4.8, text: "Let me show you."),
            TranscriptLine(start: 4.9, end: 6, text: "Later line."),
        ], language: "eng-US", fetchedAt: t0)
        let o = try #require(t.opening())
        #expect(o.text == "Thrift flip haul! Let me show you.")
        #expect(o.start == 0.1 && o.end == 4.8)
        let late = PostTranscript(lines: [TranscriptLine(start: 5, end: 7, text: "Starts late.")], language: nil, fetchedAt: t0)
        #expect(late.opening()?.text == "Starts late.")
        #expect(PostTranscript(lines: [], language: nil, fetchedAt: t0).opening() == nil)
    }

    @Test func videoWithoutCaptionsIsRememberedAsChecked() async {
        let t = await TikTokPreviewService.transcript(from: [], now: t0)
        #expect(t == PostTranscript(lines: [], language: nil, fetchedAt: t0))
    }

    @Test func readsCaptionTracksFromThePage() throws {
        let html = #"""
        <script id="__UNIVERSAL_DATA_FOR_REHYDRATION__">{"a":{"id":"7300000000000000000","video":{"cover":"https://p16.tiktokcdn.com/c.jpg","subtitleInfos":[{"Url":"https://v16m-webapp.tiktokcdn-us.com/x/caption.vtt","LanguageCodeName":"eng-US","Source":"ASR","Format":"webvtt"},{"Url":"http://insecure.example/x.vtt","Source":"MT"}]}}}</script>
        """#
        let p = try #require(TikTokPreviewService.parsePage(html, videoID: "7300000000000000000"))
        #expect(p.captionTracks == [TikTokCaptionTrack(url: URL(string: "https://v16m-webapp.tiktokcdn-us.com/x/caption.vtt")!,
                                                       language: "eng-US", source: "ASR", format: "webvtt")])
    }

    @Test func transcriptIsSavedAndClearedWhenTheLinkChanges() throws {
        var d = PostloreData()
        let transcript = PostTranscript(lines: [TranscriptLine(start: 0, end: 1, text: "Hi")], language: "eng-US", fetchedAt: t0)
        let engine = PostloreEngine(clock: FixedClock(now: t0))
        let r = engine.addPost(PostInput(title: "Video", publishedAt: t0 - 2 * day, url: "https://www.tiktok.com/@me/video/7300000000000000000",
                                         durationSeconds: 20, metrics: PostMetrics(views: 1_000), transcript: transcript),
                               source: .manual, questTried: nil, to: &d)
        #expect(d.post(r.post.id)?.transcript == transcript)

        // Old saved posts without a transcript still decode.
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(d.post(r.post.id)!)) as! [String: Any]
        json.removeValue(forKey: "transcript")
        let decoded = try JSONDecoder().decode(Post.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.transcript == nil)

        var details = PostDetails(try #require(d.post(r.post.id)))
        details.title = "Renamed"
        engine.updateDetails(r.post.id, with: details, data: &d)
        #expect(d.post(r.post.id)?.transcript == transcript)
        details.url = "https://www.tiktok.com/@me/video/7300000000000000001"
        engine.updateDetails(r.post.id, with: details, data: &d)
        #expect(d.post(r.post.id)?.transcript == nil)
    }
}

struct PublicRefreshTests {
    private let hour: TimeInterval = 3600

    private func linkedPost(_ title: String, published: Date, readAt: Date, views: Int = 1_000, id: String) -> Post {
        Post(title: title, publishedAt: published, url: "https://www.tiktok.com/@me/video/\(id)", durationSeconds: 20,
             snapshots: [MetricSnapshot(recordedAt: readAt, metrics: PostMetrics(views: views, likes: 50), source: .manual)],
             source: .manual, createdAt: readAt, fingerprint: "tt:\(id)")
    }

    @Test func olderPostsAreCheckedLessOftenButNeverStop() {
        #expect(PublicRefresh.interval(forAge: 10 * hour) == 3 * hour)
        #expect(PublicRefresh.interval(forAge: 3 * day) == 6 * hour)
        #expect(PublicRefresh.interval(forAge: 10 * day) == day)
        #expect(PublicRefresh.interval(forAge: 45 * day) == 3 * day)
        #expect(PublicRefresh.interval(forAge: 400 * day) == 7 * day)
    }

    @Test func duePostsAreMostOverdueFirstAndLimited() {
        let fresh = linkedPost("Fresh", published: t0 - 20 * hour, readAt: t0 - 4 * hour, id: "7300000000000000001")   // 4h / 3h
        let checked = linkedPost("Just read", published: t0 - 3 * day, readAt: t0 - 1 * hour, id: "7300000000000000002") // 1h / 6h: not due
        let old = linkedPost("Old", published: t0 - 200 * day, readAt: t0 - 30 * day, id: "7300000000000000003")      // 30d / 7d
        var noLink = linkedPost("No link", published: t0 - 200 * day, readAt: t0 - 30 * day, id: "7300000000000000004")
        noLink.url = nil
        let due = PublicRefresh.due([fresh, checked, old, noLink], now: t0)
        #expect(due.map(\.title) == ["Old", "Fresh"])
        #expect(PublicRefresh.due([fresh, checked, old], now: t0, limit: 1).map(\.title) == ["Old"])
        var quiet = old
        quiet.publicCheckedAt = t0 - day   // checked yesterday with no change: not due for a week
        #expect(PublicRefresh.due([quiet], now: t0).isEmpty)
    }

    @Test func automaticChecksOnlyAddReadingsWhenCountsChange() throws {
        var d = PostloreData()
        let post = linkedPost("Video", published: t0 - 3 * day, readAt: t0 - 2 * day, id: "7300000000000000005")
        d.posts = [post]
        let engine = PostloreEngine(clock: FixedClock(now: t0))
        let fuel = d.totalFuel
        // Same counts as the full reading: just marks the check.
        #expect(!engine.recordPublicCounts(post.id, TikTokPublicStats(views: 1_000, likes: 50, readAt: t0 - day), data: &d))
        #expect(d.post(post.id)?.publicReadings == nil)
        #expect(d.post(post.id)?.publicCheckedAt == t0 - day)
        // New counts add a reading; full readings and recaps stay as they were.
        #expect(engine.recordPublicCounts(post.id, TikTokPublicStats(views: 1_800, likes: 70, readAt: t0), data: &d))
        #expect(d.post(post.id)?.publicReadings?.map(\.views) == [1_800])
        #expect(d.post(post.id)?.snapshots.count == 1)
        #expect(d.post(post.id)?.recapIsOutdated == false)
        #expect(!engine.recordPublicCounts(post.id, TikTokPublicStats(views: 1_800, likes: 70, readAt: t0 + hour), data: &d))
        #expect(d.post(post.id)?.publicReadings?.count == 1)
        #expect(d.totalFuel == fuel)

        // A different video clears the automatic history.
        var details = PostDetails(try #require(d.post(post.id)))
        details.url = "https://www.tiktok.com/@me/video/7300000000000000006"
        engine.updateDetails(post.id, with: details, data: &d)
        #expect(d.post(post.id)?.publicReadings == nil && d.post(post.id)?.publicCheckedAt == nil)
    }

    @Test func postsSavedBeforeAutomaticChecksStillLoad() throws {
        let post = linkedPost("Video", published: t0 - 3 * day, readAt: t0 - 2 * day, id: "7300000000000000007")
        var json = try JSONSerialization.jsonObject(with: JSONEncoder().encode(post)) as! [String: Any]
        json.removeValue(forKey: "publicReadings"); json.removeValue(forKey: "publicCheckedAt")
        let decoded = try JSONDecoder().decode(Post.self, from: JSONSerialization.data(withJSONObject: json))
        #expect(decoded.publicReadings == nil)
        #expect(decoded.lastNumbersCheck == t0 - 2 * day)
    }
}
