import Foundation
import Testing
@testable import Postlore

@Suite struct ScreenshotImportPersistenceTests {
    @Test func screenshotUpdateKeepsHistoryAndDoesNotAwardFuelAgain() throws {
        let now = Date(timeIntervalSince1970: 1_780_000_000)
        var data = PostloreData()
        let firstEngine = PostloreEngine(clock: FixedClock(now: now))
        let published = now.addingTimeInterval(-26 * 3600)
        let first = PostMetrics(views: 20_000, likes: 1_230, comments: 127, shares: 200,
                                saves: nil, averageWatchSeconds: 12.4, completionRate: 0.29,
                                followersGained: 230, linkClicks: nil, attributedSales: nil,
                                totalPlaySeconds: 100_000, trafficSourcePercentages: ["For You": 90])
        var input = PostInput(title: "Thrift", publishedAt: published, url: nil,
                              durationSeconds: 23, metrics: first)
        let created = firstEngine.addPost(input, source: .screenshot, questTried: nil, to: &data)
        let fuel = data.totalFuel
        let nextEngine = PostloreEngine(clock: FixedClock(now: now.addingTimeInterval(3600)))
        input.metrics = PostMetrics(views: 24_300)
        #expect(nextEngine.updatePost(created.post.id, with: input, data: &data, source: .screenshot))
        let updated = try #require(data.post(created.post.id))
        #expect(data.posts.count == 1)
        #expect(data.totalFuel == fuel)
        #expect(updated.snapshots.count == 2)
        #expect(updated.snapshots.first?.metrics == first)
        #expect(updated.latestMetrics?.views == 24_300)
        #expect(updated.latestMetrics?.likes == nil)
        #expect(updated.latestSnapshot?.source == .screenshot)
        #expect(!nextEngine.updatePost(created.post.id, with: input, data: &data, source: .screenshot))
        #expect(data.post(created.post.id)?.snapshots.count == 2)
        let bytes = try JSONEncoder().encode(data)
        #expect(try JSONDecoder().decode(PostloreData.self, from: bytes) == data)
    }

    @Test func legacyMetricsDecodeWithoutNewFields() throws {
        let oldJSON = Data(#"{"views":1000,"likes":80}"#.utf8)
        let metrics = try JSONDecoder().decode(PostMetrics.self, from: oldJSON)
        #expect(metrics.views == 1000)
        #expect(metrics.likes == 80)
        #expect(metrics.totalPlaySeconds == nil)
        #expect(metrics.trafficSourcePercentages == nil)
    }
}
