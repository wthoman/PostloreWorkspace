import Foundation

/// Points in a post's life when fresh numbers are worth a check-in.
enum CheckInMilestone: String, CaseIterable, Codable {
    case day1, week1, month1, month3

    /// Post age at which the milestone opens. A milestone stays open until the next one does.
    var age: TimeInterval {
        switch self {
        case .day1: 20 * 3600
        case .week1: 6 * 86_400
        case .month1: 28 * 86_400
        case .month3: 85 * 86_400
        }
    }

    var label: String {
        switch self {
        case .day1: "Day 1"
        case .week1: "Week 1"
        case .month1: "Month 1"
        case .month3: "Month 3"
        }
    }

    /// The milestone open at this age, if any.
    static func current(age: TimeInterval) -> CheckInMilestone? { allCases.last { age >= $0.age } }
    static func next(age: TimeInterval) -> CheckInMilestone? { allCases.first { age < $0.age } }
}

/// Fuel for keeping posts up to date. Rewards are tied to milestones, not to how often numbers are saved, so
/// re-saving or nudging numbers never pays again. Every check-in needs TikTok Studio detail the public link
/// can't provide, numbers that match TikTok's public counts, and room in the weekly upkeep cap.
enum CheckIns {
    /// What a check-in on this post would earn right now, or nil when there is nothing to earn.
    struct Ready: Equatable {
        var milestone: CheckInMilestone
        var amount: Int
    }

    static func key(_ post: Post, _ m: CheckInMilestone) -> String { "checkin:\(post.fingerprint):\(m.rawValue)" }
    static func retentionKey(_ post: Post) -> String { "retention:\(post.fingerprint)" }
    static func skipKey(_ post: Post) -> String { "skip:\(post.fingerprint)" }

    /// Upkeep Fuel still available in the week containing `now`.
    static func upkeepLeft(now: Date, data: PostloreData) -> Int {
        let week = FuelLedger.weekKey(now, calendar: data.profile.schedule.calendar)
        let used = data.fuelEvents.filter { $0.reason.isUpkeep && $0.periodKey == week }.reduce(0) { $0 + $1.amount }
        return max(0, FuelRules.weeklyUpkeepCap - used)
    }

    /// The open milestone this post hasn't been checked in for yet. Ignores the weekly cap.
    static func openMilestone(_ post: Post, now: Date, data: PostloreData) -> CheckInMilestone? {
        guard post.source != .sample, let m = CheckInMilestone.current(age: now.timeIntervalSince(post.publishedAt)) else { return nil }
        guard !data.fuelEvents.contains(where: { $0.dedupeKey == key(post, m) }) else { return nil }
        let prefix = "checkin:\(post.fingerprint):"
        let recent = data.fuelEvents.contains { $0.dedupeKey.hasPrefix(prefix) && now.timeIntervalSince($0.createdAt) < FuelRules.checkInGap }
        return recent ? nil : m
    }

    static func ready(_ post: Post, now: Date, data: PostloreData) -> Ready? {
        guard let m = openMilestone(post, now: now, data: data), upkeepLeft(now: now, data: data) >= FuelRules.checkIn else { return nil }
        return Ready(milestone: m, amount: FuelRules.checkIn)
    }

    /// Whether this post could still earn retention Fuel, and how much.
    static func retentionFuelLeft(_ post: Post, data: PostloreData) -> Int {
        guard post.source != .sample else { return 0 }
        var total = 0
        if post.retention?.hasCurve != true, !data.fuelEvents.contains(where: { $0.dedupeKey == retentionKey(post) }) { total += FuelRules.retentionCurve }
        if post.retention?.skipRate == nil, !data.fuelEvents.contains(where: { $0.dedupeKey == skipKey(post) }) { total += FuelRules.skipRate }
        return total
    }

    // MARK: What counts

    /// Numbers only TikTok Studio shows. The public link already fills views, likes, comments, shares, and saves.
    static func studioFields(_ m: PostMetrics) -> Int {
        [m.averageWatchSeconds != nil, m.completionRate != nil, m.followersGained != nil, m.totalPlaySeconds != nil,
         !(m.trafficSourcePercentages ?? [:]).isEmpty].filter { $0 }.count
    }

    static let minimumStudioFields = 2

    /// A reading worth a check-in: at least two Studio numbers, and something actually moved since the last reading.
    static func isSubstantive(_ m: PostMetrics, previous: PostMetrics?) -> Bool {
        guard studioFields(m) >= minimumStudioFields else { return false }
        guard let previous else { return true }
        return m.views > previous.views
            || m.averageWatchSeconds != previous.averageWatchSeconds || m.completionRate != previous.completionRate
            || m.followersGained != previous.followersGained || m.totalPlaySeconds != previous.totalPlaySeconds
            || m.trafficSourcePercentages != previous.trafficSourcePercentages
    }

    /// Why a reading did or didn't earn a check-in, for the editor's hint.
    static func hint(for m: PostMetrics?, previous: PostMetrics?, mismatched: Bool) -> String? {
        guard let m else { return nil }
        if mismatched { return "Fuel needs numbers that match TikTok's public counts." }
        let studio = studioFields(m)
        if studio < minimumStudioFields {
            return "Add \(minimumStudioFields - studio == 1 ? "one more" : "two") of watch time, completion, new followers, or total play time to earn it."
        }
        if !isSubstantive(m, previous: previous) { return "Nothing moved since the last reading yet." }
        return nil
    }
}

/// Compares entered public counts with what TikTok showed publicly around the same time. Exact entered numbers
/// always win, unless one is far from anything TikTok showed, which usually means a typo or a different video.
/// Then TikTok's count is used for that number and what was entered is kept on the reading.
enum ReadingCheck {
    enum Field: String, CaseIterable {
        case views, likes, comments, shares, saves

        var label: String { rawValue }

        func value(_ m: PostMetrics) -> Int? {
            switch self {
            case .views: m.views
            case .likes: m.likes
            case .comments: m.comments
            case .shares: m.shares
            case .saves: m.saves
            }
        }

        func value(_ r: PublicReading) -> Int? {
            switch self {
            case .views: r.views
            case .likes: r.likes
            case .comments: r.comments
            case .shares: r.shares
            case .saves: r.saves
            }
        }

        func set(_ v: Int, in m: inout PostMetrics) {
            switch self {
            case .views: m.views = v
            case .likes: m.likes = v
            case .comments: m.comments = v
            case .shares: m.shares = v
            case .saves: m.saves = v
            }
        }
    }

    struct Mismatch: Equatable {
        var field: Field
        var entered: Int
        /// TikTok's public count around the time of the reading.
        var publicValue: Int
    }

    /// Readings this close in time are treated as the same moment.
    static let sameMoment: TimeInterval = 15 * 60
    /// Within this window a one-sided check applies too, which catches an extra or missing digit.
    static let nearby: TimeInterval = 24 * 3600
    /// Studio and the public page can differ a little, and likes can be taken back.
    static let slack = 0.15
    static let absoluteSlack = 20.0
    static let nearbyFactor = 3.0

    /// Half the rounding step TikTok's public page uses: 12.3K could be anything from 12,250 to 12,349.
    static func roundingTolerance(_ v: Int) -> Double {
        guard v >= 10_000 else { return 0 }
        var step = 1
        while step * 10 <= v / 10, v % (step * 10) == 0 { step *= 10 }
        return Double(step) / 2
    }

    static func mismatches(_ m: PostMetrics, at t: Date, against autos: [PublicReading]) -> [Mismatch] {
        Field.allCases.compactMap { f -> Mismatch? in
            guard let entered = f.value(m) else { return nil }
            let points = autos.compactMap { r in f.value(r).map { (at: r.recordedAt, v: $0) } }
            guard !points.isEmpty else { return nil }
            let v = Double(entered)
            // Counts only grow: at least what TikTok showed before, at most what it showed after.
            let before = points.filter { $0.at <= t.addingTimeInterval(sameMoment) }
            let after = points.filter { $0.at >= t.addingTimeInterval(-sameMoment) }
            if let floor = before.map({ (Double($0.v) - roundingTolerance($0.v)) * (1 - slack) - absoluteSlack }).max(), v < floor {
                return Mismatch(field: f, entered: entered, publicValue: estimate(points, at: t))
            }
            if let ceiling = after.map({ (Double($0.v) + roundingTolerance($0.v)) * (1 + slack) + absoluteSlack }).min(), v > ceiling {
                return Mismatch(field: f, entered: entered, publicValue: estimate(points, at: t))
            }
            // Only one side known: a reading from the same day can't be several times off.
            if after.isEmpty, let near = before.filter({ t.timeIntervalSince($0.at) < nearby }).max(by: { $0.at < $1.at }),
               v > (Double(near.v) + roundingTolerance(near.v)) * nearbyFactor + 100 {
                return Mismatch(field: f, entered: entered, publicValue: estimate(points, at: t))
            }
            if before.isEmpty, let near = after.filter({ $0.at.timeIntervalSince(t) < nearby }).min(by: { $0.at < $1.at }),
               v < (Double(near.v) - roundingTolerance(near.v)) / nearbyFactor - 100 {
                return Mismatch(field: f, entered: entered, publicValue: estimate(points, at: t))
            }
            return nil
        }
    }

    /// The real TikTok count read closest in time to `t`. Never an in-between guess.
    static func estimate(_ points: [(at: Date, v: Int)], at t: Date) -> Int {
        points.min { abs($0.at.timeIntervalSince(t)) < abs($1.at.timeIntervalSince(t)) }?.v ?? 0
    }

    /// Re-checks every entered reading against the post's automatic readings. Idempotent: it always starts from
    /// what was entered, so a reading goes back to its exact numbers if newer public data makes them plausible.
    static func reconcile(_ post: inout Post, now: Date) {
        let autos = post.publicReadings ?? []
        for i in post.snapshots.indices where post.snapshots[i].source != .sample && post.snapshots[i].source != .publicPage {
            let entered = post.snapshots[i].typed ?? post.snapshots[i].metrics
            let found = autos.isEmpty ? [] : mismatches(entered, at: post.snapshots[i].recordedAt, against: autos)
            var used = entered
            for m in found { m.field.set(m.publicValue, in: &used) }
            if post.snapshots[i].metrics != used { post.snapshots[i].adjustedAt = now }
            post.snapshots[i].metrics = used
            post.snapshots[i].typed = found.isEmpty ? nil : entered
        }
    }

    /// Automatic readings worth showing next to the entered ones. One that sits within rounding of an exact
    /// reading from the same time, or that doesn't clearly beat an exact count before it, adds nothing, so exact wins.
    static func usefulPublicReadings(_ post: Post) -> [PublicReading] {
        let exact = post.snapshots.filter { $0.typed == nil && $0.source != .sample }
        return (post.publicReadings ?? []).filter { r in
            let tol = roundingTolerance(r.views) + 1
            if exact.contains(where: { abs($0.recordedAt.timeIntervalSince(r.recordedAt)) < 6 * 3600 && abs(Double($0.metrics.views - r.views)) <= tol }) {
                return false
            }
            // Only worth showing if it proves growth beyond the exact count before it.
            if let floor = exact.filter({ $0.recordedAt <= r.recordedAt }).map(\.metrics.views).max(), Double(r.views) - tol <= Double(floor) {
                return false
            }
            return true
        }
    }
}
