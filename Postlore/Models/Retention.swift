import Foundation

/// One point on a retention graph: `percent` of viewers (0–100) were still watching `second` seconds in.
struct RetentionPoint: Codable, Equatable {
    var second: Double
    var percent: Double
}

enum RetentionSource: String, Codable {
    case screenshot, manual

    var label: String {
        switch self {
        case .screenshot: "Traced from your TikTok Studio screenshot"
        case .manual: "Entered by you"
        }
    }
}

/// A video's retention from TikTok Studio: the curve (sorted, starting at 0:00 with 100%) and skip rate.
/// Either can be missing; a record with only skip rate has just the 0:00 point.
struct RetentionCurve: Codable, Equatable {
    var points: [RetentionPoint]
    var source: RetentionSource
    var recordedAt: Date
    /// Video length the curve covers, in seconds.
    var durationSeconds: Double
    /// TikTok Studio's skip rate, 0–100: the share of viewers who swiped away almost immediately.
    var skipRate: Double? = nil

    /// True when there's more than the implied 100% at 0:00.
    var hasCurve: Bool { points.count > 1 }

    init(points: [RetentionPoint], source: RetentionSource, recordedAt: Date, durationSeconds: Double, skipRate: Double? = nil) {
        var cleaned = points
            .filter { $0.second.isFinite && $0.percent.isFinite && $0.second >= 0 }
            .map { RetentionPoint(second: min($0.second, durationSeconds), percent: min(100, max(0, $0.percent))) }
            .sorted { $0.second < $1.second }
        if cleaned.first.map({ $0.second > 0.05 }) ?? true { cleaned.insert(RetentionPoint(second: 0, percent: 100), at: 0) }
        self.points = cleaned
        self.source = source
        self.recordedAt = recordedAt
        self.durationSeconds = durationSeconds
        self.skipRate = skipRate.flatMap { $0.isFinite ? min(100, max(0, $0)) : nil }
    }

    /// Linear interpolation between the nearest points. Nil past the last point.
    func percent(at second: Double) -> Double? {
        guard hasCurve, let first = points.first, let last = points.last, second >= 0, second <= last.second + 0.01 else { return nil }
        if second <= first.second { return first.percent }
        for (a, b) in zip(points, points.dropFirst()) where second <= b.second {
            let span = b.second - a.second
            return span <= 0 ? b.percent : a.percent + (b.percent - a.percent) * (second - a.second) / span
        }
        return last.percent
    }

    /// What the graph actually shows at this moment, never an in-between guess. A traced screenshot is a dense
    /// reading of TikTok's own line, so any moment on it is read off the graph. A typed curve only knows its points.
    func measured(at second: Double) -> Double? {
        switch source {
        case .screenshot: percent(at: second)
        case .manual: points.first { abs($0.second - second) <= 0.5 }?.percent
        }
    }

    /// The real point closest to `second` (snaps a touch on a typed curve to what was entered).
    func nearestPoint(to second: Double) -> RetentionPoint? {
        points.min { abs($0.second - second) < abs($1.second - second) }
    }

    var atThreeSeconds: Double? { measured(at: min(3, durationSeconds)) }
    var atHalf: Double? { measured(at: durationSeconds / 2) }
    /// The last point, if the curve reaches (close to) the end of the video.
    var atEnd: Double? {
        guard let last = points.last, last.second >= durationSeconds * 0.9 else { return nil }
        return last.percent
    }

    /// The steepest fall over a window of about a tenth of the video (at least 1 second).
    func biggestDrop() -> (start: Double, end: Double, points: Double)? {
        let window = max(1, durationSeconds / 10)
        let step = max(0.25, durationSeconds / 120)
        var best: (Double, Double, Double)?
        var t = 0.0
        while t + window <= durationSeconds + 0.001 {
            if let a = percent(at: t), let b = percent(at: t + window), a - b > (best?.2 ?? 0.5) { best = (t, t + window, a - b) }
            t += step
        }
        return best
    }
}

extension RetentionCurve {
    /// Median of other posts' values at the same moment, from posts published earlier that have a curve.
    static func usual(_ value: (RetentionCurve) -> Double?, for post: Post, history: [Post], limit: Int = 10) -> (value: Double, count: Int)? {
        let values = history
            .filter { $0.id != post.id && $0.publishedAt < post.publishedAt && $0.retention != nil }
            .sorted { $0.publishedAt > $1.publishedAt }
            .prefix(limit)
            .compactMap { $0.retention.flatMap(value) }
        guard values.count >= 3 else { return nil }
        let sorted = values.sorted()
        let mid = sorted.count / 2
        return (sorted.count % 2 == 0 ? (sorted[mid - 1] + sorted[mid]) / 2 : sorted[mid], values.count)
    }
}
