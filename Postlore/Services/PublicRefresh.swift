import Foundation

/// How often each post's public counts are re-read from TikTok. Every linked post keeps updating;
/// older posts change slowly, so they're checked less often.
enum PublicRefresh {
    /// Most posts checked per app open, so a long history is worked through over a few opens.
    static let perRun = 12

    static func interval(forAge age: TimeInterval) -> TimeInterval {
        let hour: TimeInterval = 3600, day: TimeInterval = 86_400
        switch age {
        case ..<(2 * day): return 3 * hour
        case ..<(7 * day): return 6 * hour
        case ..<(30 * day): return day
        case ..<(90 * day): return 3 * day
        default: return 7 * day
        }
    }

    /// Linked posts whose last check is older than their interval, most overdue first.
    static func due(_ posts: [Post], now: Date, limit: Int = perRun) -> [Post] {
        let scored: [(Post, Double)] = posts.compactMap { p in
            guard p.url != nil, p.resolvedVideoID != nil, p.publishedAt <= now else { return nil }
            let interval = interval(forAge: now.timeIntervalSince(p.publishedAt))
            guard let last = p.lastNumbersCheck else { return (p, .infinity) }
            let overdue = now.timeIntervalSince(last) / interval
            return overdue >= 1 ? (p, overdue) : nil
        }
        return scored.sorted { $0.1 > $1.1 }.prefix(limit).map(\.0)
    }
}
