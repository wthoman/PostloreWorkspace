import Testing
import Foundation
import UIKit
@testable import Postlore

private let t0 = Date(timeIntervalSince1970: 1_780_000_000)
private let day: TimeInterval = 86_400

/// The curve drawn into the test screenshots: a steep early drop, then a slow decline.
private func truth(_ t: Double) -> Double { 30 + 70 * exp(-t / 6) }

/// Draws a retention graph shaped like TikTok Studio's: % labels on the left, m:ss labels underneath,
/// a colored line with a faint fill below it.
private func renderGraph(dark: Bool, duration: Double = 30) -> UIImage {
    let size = CGSize(width: 390, height: 700)
    let format = UIGraphicsImageRendererFormat(); format.scale = 2
    let plot = CGRect(x: 70, y: 220, width: 290, height: 220)   // 100% at top, 0% at bottom
    let line = UIColor(red: 254 / 255, green: 44 / 255, blue: 85 / 255, alpha: 1)
    let text = dark ? UIColor.white : UIColor.black
    return UIGraphicsImageRenderer(size: size, format: format).image { ctx in
        (dark ? UIColor(white: 0.07, alpha: 1) : .white).setFill()
        ctx.fill(CGRect(origin: .zero, size: size))
        let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.systemFont(ofSize: 15, weight: .medium), .foregroundColor: text]
        func label(_ s: String, center: CGPoint) {
            let str = NSAttributedString(string: s, attributes: attrs)
            let b = str.size()
            str.draw(at: CGPoint(x: center.x - b.width / 2, y: center.y - b.height / 2))
        }
        label("Retention rate", center: CGPoint(x: 120, y: 160))
        for pct in [100.0, 50, 0] { label("\(Int(pct))%", center: CGPoint(x: 35, y: plot.maxY - plot.height * pct / 100)) }
        label("0:00", center: CGPoint(x: plot.minX, y: plot.maxY + 24))
        label(String(format: "0:%02d", Int(duration)), center: CGPoint(x: plot.maxX, y: plot.maxY + 24))
        func point(_ t: Double) -> CGPoint { CGPoint(x: plot.minX + plot.width * t / duration, y: plot.maxY - plot.height * truth(t) / 100) }
        let path = UIBezierPath()
        path.move(to: point(0))
        for i in 1...200 { path.addLine(to: point(duration * Double(i) / 200)) }
        let fill = path.copy() as! UIBezierPath
        fill.addLine(to: CGPoint(x: plot.maxX, y: plot.maxY)); fill.addLine(to: CGPoint(x: plot.minX, y: plot.maxY)); fill.close()
        line.withAlphaComponent(0.12).setFill(); fill.fill()
        line.setStroke(); path.lineWidth = 3; path.stroke()
    }
}

private func traceRendered(_ image: UIImage, duration: Double) async throws -> RetentionTracer.Result? {
    let png = try #require(image.pngData())
    let lines = try await ScreenshotAnalyticsParser.lines(from: png)
    let anchors = RetentionTracer.anchors(from: lines)
    return RetentionTracer.trace(try #require(image.cgImage), yAnchors: anchors.y, xAnchors: anchors.x, fallbackDuration: duration)
}

struct RetentionTracerTests {
    @Test(arguments: [false, true])
    func tracesARenderedGraphWithinAFewPoints(dark: Bool) async throws {
        let result = try #require(try await traceRendered(renderGraph(dark: dark), duration: 30))
        #expect(result.coverage > 0.9)
        let curve = RetentionCurve(points: result.points, source: .screenshot, recordedAt: t0, durationSeconds: 30)
        for t in [3.0, 10, 20, 29] {
            let read = try #require(curve.percent(at: t))
            #expect(abs(read - truth(t)) < 5, "at \(t)s read \(read), drawn \(truth(t))")
        }
    }

    @Test func imageWithoutAGraphIsNotGuessed() async throws {
        let blank = UIGraphicsImageRenderer(size: CGSize(width: 300, height: 500)).image { ctx in
            UIColor.white.setFill(); ctx.fill(CGRect(x: 0, y: 0, width: 300, height: 500))
            NSAttributedString(string: "Video views 12,300", attributes: [.font: UIFont.systemFont(ofSize: 18)]).draw(at: CGPoint(x: 20, y: 100))
        }
        #expect(try await traceRendered(blank, duration: 30) == nil)
    }

    @Test func readsAxisLabelsAndIgnoresStrayNumbers() {
        func line(_ t: String, _ x: Double, _ y: Double) -> PostloreOCRLine { PostloreOCRLine(text: t, x: x - 0.03, y: y - 0.01, width: 0.06, height: 0.02) }
        let lines = [line("100%", 0.08, 0.30), line("50%", 0.08, 0.45), line("0%", 0.08, 0.60),
                     line("0:00", 0.18, 0.65), line("0:30", 0.90, 0.65), line("12s", 0.5, 0.65),
                     line("41%", 0.70, 0.10), line("Watched full video", 0.3, 0.12)]
        let a = RetentionTracer.anchors(from: lines)
        #expect(a.y.map(\.value) == [100, 50, 0])
        #expect(a.x.map(\.value).sorted() == [0, 12, 30])
        #expect(RetentionTracer.timeLabel("1:05") == 65)
        #expect(RetentionTracer.percentLabel("120%") == nil)
    }
}

struct RetentionCurveTests {
    private let curve = RetentionCurve(points: [RetentionPoint(second: 3, percent: 60), RetentionPoint(second: 15, percent: 40),
                                                RetentionPoint(second: 30, percent: 20)],
                                       source: .manual, recordedAt: t0, durationSeconds: 30)

    @Test func startsAtFullAudienceAndInterpolates() {
        #expect(curve.points.first == RetentionPoint(second: 0, percent: 100))
        #expect(curve.atThreeSeconds == 60)
        #expect(curve.percent(at: 1.5) == 80)
        #expect(curve.atHalf == 40)
        #expect(curve.atEnd == 20)
        #expect(curve.percent(at: 31) == nil)
    }

    @Test func typedCurvesOnlyReportTypedPoints() {
        #expect(curve.measured(at: 3) == 60)
        #expect(curve.measured(at: 7) == nil)   // between typed points: no guessed number
        #expect(curve.nearestPoint(to: 7)?.second == 3)
        let traced = RetentionCurve(points: curve.points, source: .screenshot, recordedAt: t0, durationSeconds: 30)
        #expect(traced.measured(at: 1.5) == 80)   // a traced graph is read off TikTok's own line
    }

    @Test func biggestDropIsTheEarlySteepFall() throws {
        let drop = try #require(curve.biggestDrop())
        #expect(drop.start < 1 && drop.end <= 3.1)
        #expect(drop.points > 35)
    }

    @Test func pointsAreCleanedAndAnUnfinishedCurveHasNoEnd() {
        let c = RetentionCurve(points: [RetentionPoint(second: 5, percent: 140), RetentionPoint(second: 2, percent: -3)],
                               source: .manual, recordedAt: t0, durationSeconds: 30)
        #expect(c.points.map(\.percent) == [100, 0, 100])
        #expect(c.atEnd == nil)
    }

    @Test func usualNeedsThreeEarlierCurves() {
        func post(_ daysAgo: Double, _ at3: Double?) -> Post {
            var p = Post(title: "P", publishedAt: t0 - daysAgo * day, url: nil, durationSeconds: 30, snapshots: [], source: .manual,
                         createdAt: t0, fingerprint: UUID().uuidString)
            p.retention = at3.map { RetentionCurve(points: [RetentionPoint(second: 3, percent: $0), RetentionPoint(second: 30, percent: 10)],
                                                   source: .manual, recordedAt: t0, durationSeconds: 30) }
            return p
        }
        let me = post(0, 70)
        let two = [post(1, 50), post(2, 60), post(3, nil)]
        #expect(RetentionCurve.usual({ $0.atThreeSeconds }, for: me, history: two + [me]) == nil)
        let three = two + [post(4, 40), post(-1, 99)]   // the later post is ignored
        #expect(RetentionCurve.usual({ $0.atThreeSeconds }, for: me, history: three + [me])?.value == 50)
    }

    @Test func retentionIsSavedAndClearedWithADifferentVideo() throws {
        var d = PostloreData()
        let engine = PostloreEngine(clock: FixedClock(now: t0))
        let r = engine.addPost(PostInput(title: "Video", publishedAt: t0 - 2 * day, url: "https://www.tiktok.com/@me/video/7300000000000000000",
                                         durationSeconds: 30, metrics: PostMetrics(views: 1_000)), source: .manual, questTried: nil, to: &d)
        let fuel = d.totalFuel
        engine.setRetention(r.post.id, curve, data: &d)
        #expect(d.post(r.post.id)?.retention == curve)
        #expect(d.totalFuel == fuel + FuelRules.retentionCurve)   // the first real curve on a post earns Fuel once
        var details = PostDetails(try #require(d.post(r.post.id)))
        details.url = "https://www.tiktok.com/@me/video/7300000000000000001"
        engine.updateDetails(r.post.id, with: details, data: &d)
        #expect(d.post(r.post.id)?.retention == nil)
    }
}

struct RetentionAnalysisTests {
    private func post(_ daysAgo: Double, at3: Double?, skip: Double? = nil, duration: Double = 24) -> Post {
        var p = Post(title: "P", publishedAt: t0 - daysAgo * day, url: nil, durationSeconds: Int(duration), snapshots: [], source: .manual,
                     createdAt: t0, fingerprint: UUID().uuidString)
        if at3 != nil || skip != nil {
            var c = RetentionCurve(points: at3.map { [RetentionPoint(second: 3, percent: $0), RetentionPoint(second: duration, percent: 20)] } ?? [],
                                   source: .manual, recordedAt: t0, durationSeconds: duration)
            c.skipRate = skip
            p.retention = c
        }
        return p
    }

    private var history: [Post] { [post(1, at3: 60, skip: 40), post(2, at3: 58, skip: 42), post(3, at3: 62, skip: 38)] }

    private func lines(_ d: Double) -> PostTranscript {
        PostTranscript(lines: [
            TranscriptLine(start: 0, end: 2.6, text: "I paid four dollars for this."),
            TranscriptLine(start: 2.6, end: 6, text: "Here's how to tell."),
            TranscriptLine(start: 6, end: 10, text: "Check the tab."),
            TranscriptLine(start: 10, end: 13, text: "Anyway, my week."),
            TranscriptLine(start: 13, end: 17, text: "Look at the buttons."),
            TranscriptLine(start: 17, end: 21, text: "That's the factory."),
            TranscriptLine(start: 21, end: d, text: "Follow for part two."),
        ], language: "eng-US", fetchedAt: t0)
    }

    private func analyzed(at3: Double, skip: Double?) throws -> RetentionAnalysis {
        var me = post(0, at3: nil)
        me.transcript = lines(24)
        var c = RetentionCurve(points: [RetentionPoint(second: 3, percent: at3), RetentionPoint(second: 6, percent: at3 - 8),
                                        RetentionPoint(second: 10, percent: at3 - 14), RetentionPoint(second: 13, percent: at3 - 28),
                                        RetentionPoint(second: 17, percent: at3 - 25), RetentionPoint(second: 21, percent: at3 - 30),
                                        RetentionPoint(second: 24, percent: at3 - 37)],
                               source: .manual, recordedAt: t0, durationSeconds: 24)
        c.skipRate = skip
        me.retention = c
        return try #require(RetentionAnalysis.analyze(post: me, history: history + [me]))
    }

    @Test func hookIsJudgedAgainstTheUsualWithSkipRate() throws {
        let strong = try analyzed(at3: 71, skip: 29).hook
        #expect(strong.verdict == .strong)
        #expect(strong.usualKept == 60 && strong.usualSkipRate == 40)
        #expect(strong.text == "I paid four dollars for this. Here's how to tell.")
        #expect(try analyzed(at3: 50, skip: 50).hook.verdict == .weak)
        #expect(try analyzed(at3: 61, skip: 41).hook.verdict == .typical)
        // Better kept but much higher skip rate cancels out.
        #expect(try analyzed(at3: 70, skip: 55).hook.verdict == .typical)
    }

    @Test func noVerdictWithoutEnoughEarlierPosts() throws {
        var me = post(0, at3: 70, skip: 20)
        me.transcript = lines(24)
        let a = try #require(RetentionAnalysis.analyze(post: me, history: [post(1, at3: 50, skip: 40), me]))
        #expect(a.hook.verdict == nil)
        #expect(a.hook.usualKept == nil)
    }

    @Test func standoutsAreTiedToWhatWasSaid() throws {
        let a = try analyzed(at3: 71, skip: 29)
        let drop = try #require(a.moments.first { $0.kind == .drop })
        #expect(drop.start == 10 && drop.end == 13)
        #expect(drop.text == "Anyway, my week.")
        let rewatch = try #require(a.moments.first { $0.kind == .rewatch })
        #expect(rewatch.text == "Look at the buttons.")
        let line = try #require(lines(24).lines.first { $0.start == 10 })
        #expect(a.moment(for: line)?.kind == .drop)
        #expect(a.moment(for: lines(24).lines[2]) == nil)
    }

    @Test func steadyCurveHasNoStandouts() throws {
        var me = post(0, at3: nil, duration: 30)
        me.retention = RetentionCurve(points: stride(from: 3.0, through: 30, by: 3).map { RetentionPoint(second: $0, percent: 70 - ($0 - 3)) },
                                      source: .manual, recordedAt: t0, durationSeconds: 30)
        let a = try #require(RetentionAnalysis.analyze(post: me, history: [me]))
        #expect(a.moments.isEmpty)
        #expect(a.typicalLossPerSecond != nil)
    }

    @Test func worksWithoutATranscriptUsingEvenSlices() throws {
        var me = post(0, at3: nil, duration: 30)
        me.retention = RetentionCurve(points: [RetentionPoint(second: 3, percent: 70), RetentionPoint(second: 12, percent: 62),
                                               RetentionPoint(second: 15, percent: 40), RetentionPoint(second: 30, percent: 30)],
                                      source: .manual, recordedAt: t0, durationSeconds: 30)
        let a = try #require(RetentionAnalysis.analyze(post: me, history: [me]))
        #expect(a.hook.text == nil)
        let drop = try #require(a.moments.first { $0.kind == .drop })
        #expect(drop.text == nil)
        #expect(drop.start >= 11 && drop.end <= 16.5)
    }

    @Test func skipRateAloneStillJudgesTheHook() throws {
        let me = post(0, at3: nil, skip: 25)
        let a = try #require(RetentionAnalysis.analyze(post: me, history: history + [me]))
        #expect(a.hook.kept == nil)
        #expect(a.hook.verdict == .strong)
        #expect(a.moments.isEmpty)
    }
}

struct SkipRateTests {
    private func line(_ t: String, _ x: Double, _ y: Double) -> PostloreOCRLine { PostloreOCRLine(text: t, x: x, y: y, width: 0.2, height: 0.02) }

    @Test func readsSkipRateFromStudioText() {
        #expect(RetentionTracer.skipRate(from: [line("Skip rate 31.4%", 0.1, 0.2)]) == 31.4)
        #expect(RetentionTracer.skipRate(from: [line("Skip rate", 0.1, 0.2), line("27%", 0.1, 0.235), line("Retention 64%", 0.6, 0.6)]) == 27)
        #expect(RetentionTracer.skipRate(from: [line("Retention rate", 0.1, 0.2), line("64%", 0.1, 0.23)]) == nil)
    }

    @Test func screenshotImportReadsSkipRate() {
        let found = ScreenshotAnalyticsParser.extract(from: [line("Skip rate", 0.1, 0.4), line("31.4%", 0.6, 0.4),
                                                             line("Total play time", 0.1, 0.5), line("12h 3m", 0.6, 0.5)])
        #expect(found[.skipRate]?.first.flatMap(Double.init) == 31.4)
    }

    @Test func addingASkipRateKeepsTheCurveAndCanStandAlone() throws {
        var d = PostloreData()
        let engine = PostloreEngine(clock: FixedClock(now: t0))
        let r = engine.addPost(PostInput(title: "Video", publishedAt: t0 - 2 * day, url: nil, durationSeconds: 30,
                                         metrics: PostMetrics(views: 1_000)), source: .manual, questTried: nil, to: &d)
        engine.setSkipRate(r.post.id, 120, data: &d)
        let alone = try #require(d.post(r.post.id)?.retention)
        #expect(alone.skipRate == 100 && !alone.hasCurve)
        let curve = RetentionCurve(points: [RetentionPoint(second: 3, percent: 60), RetentionPoint(second: 30, percent: 20)],
                                   source: .screenshot, recordedAt: t0, durationSeconds: 30)
        engine.setRetention(r.post.id, curve, data: &d)
        engine.setSkipRate(r.post.id, 33, data: &d)
        let both = try #require(d.post(r.post.id)?.retention)
        #expect(both.points == curve.points && both.skipRate == 33)
    }
}
