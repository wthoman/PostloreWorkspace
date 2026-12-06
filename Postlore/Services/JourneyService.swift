import Foundation

enum DockReason: Equatable {
    case paused, noPosts, behindSchedule
}

/// Posting behavior, independent of performance.
/// Precedence: Liftoff, then Docked (paused), then Cruising or Docked from the schedule.
enum JourneyStatus: Equatable {
    case docked(DockReason)
    case cruising
    case liftoff(postID: UUID)

    var title: String {
        switch self {
        case .docked: "Docked"
        case .cruising: "Cruising"
        case .liftoff: "Liftoff"
        }
    }

    var line: String {
        switch self {
        case .docked(.paused): "Paused on purpose. Ready when you are."
        case .docked: "Ready when you are."
        case .cruising: "You're keeping your own pace."
        case .liftoff: "You came back and tried something new."
        }
    }

    var symbol: String {
        switch self {
        case .docked: "parkingsign.circle"
        case .cruising: "airplane"
        case .liftoff: "arrow.up.right.circle.fill"
        }
    }
}

struct WeekProgress: Equatable {
    let posted: Int
    let target: Int
    var met: Bool { posted >= target }
}

struct WeekCount: Identifiable, Equatable {
    let weekStart: Date
    let count: Int
    var id: Date { weekStart }
}

struct Comeback: Identifiable, Equatable {
    let eclipsePost: Post
    let returnPost: Post
    let triedQuest: Bool
    var id: UUID { returnPost.id }
}

enum JourneyService {

    static func publishedPosts(_ data: PostloreData, now: Date) -> [Post] {
        data.posts.filter { $0.publishedAt <= now }.sorted { $0.publishedAt < $1.publishedAt }
    }

    static func status(_ data: PostloreData, now: Date) -> JourneyStatus {
        if let p = liftoffPost(data, now: now) { return .liftoff(postID: p.id) }
        let schedule = data.profile.schedule
        if schedule.isPaused { return .docked(.paused) }
        let posts = publishedPosts(data, now: now)
        if posts.isEmpty { return .docked(.noPosts) }
        let cal = schedule.calendar
        let thisWeek = count(in: now, posts: posts, calendar: cal)
        let lastWeekDate = cal.date(byAdding: .weekOfYear, value: -1, to: now) ?? now
        let lastWeek = count(in: lastWeekDate, posts: posts, calendar: cal)
        let target = max(1, schedule.postsPerWeek)
        return (thisWeek >= target || lastWeek >= target) ? .cruising : .docked(.behindSchedule)
    }

    /// The latest post is a Liftoff when the post right before it was an Eclipse, the creator tried
    /// that Eclipse's quest on it, and the Liftoff window hasn't passed. A newer post ends it.
    static func liftoffPost(_ data: PostloreData, now: Date) -> Post? {
        let posts = publishedPosts(data, now: now)
        guard posts.count >= 2, let latest = posts.last else { return nil }
        let prev = posts[posts.count - 2]
        guard now < latest.publishedAt.addingTimeInterval(JourneyRules.liftoffDuration) else { return nil }
        return triedEclipseQuest(returnPost: latest, eclipsePost: prev, data: data) ? latest : nil
    }

    static func triedEclipseQuest(returnPost: Post, eclipsePost: Post, data: PostloreData) -> Bool {
        guard eclipsePost.recap?.outcome.loreState == .eclipse,
              let attempt = data.attempt(forPost: returnPost.id), attempt.tried,
              let quest = data.quest(attempt.questID) else { return false }
        return quest.sourcePostID == eclipsePost.id
    }

    static func comebacks(_ data: PostloreData, now: Date) -> [Comeback] {
        let posts = publishedPosts(data, now: now)
        guard posts.count >= 2 else { return [] }
        var out: [Comeback] = []
        for i in 1..<posts.count where posts[i - 1].recap?.outcome.loreState == .eclipse {
            out.append(Comeback(eclipsePost: posts[i - 1], returnPost: posts[i],
                                triedQuest: triedEclipseQuest(returnPost: posts[i], eclipsePost: posts[i - 1], data: data)))
        }
        return out.reversed()
    }

    static func weekProgress(_ data: PostloreData, now: Date) -> WeekProgress {
        let s = data.profile.schedule
        return WeekProgress(posted: count(in: now, posts: publishedPosts(data, now: now), calendar: s.calendar), target: max(1, s.postsPerWeek))
    }

    static func weeklyCounts(_ data: PostloreData, now: Date, weeks: Int = 8) -> [WeekCount] {
        let cal = data.profile.schedule.calendar
        let posts = publishedPosts(data, now: now)
        return (0..<weeks).reversed().compactMap { back in
            guard let d = cal.date(byAdding: .weekOfYear, value: -back, to: now),
                  let start = cal.dateInterval(of: .weekOfYear, for: d)?.start else { return nil }
            return WeekCount(weekStart: start, count: count(in: d, posts: posts, calendar: cal))
        }
    }

    private static func count(in date: Date, posts: [Post], calendar: Calendar) -> Int {
        guard let interval = calendar.dateInterval(of: .weekOfYear, for: date) else { return 0 }
        return posts.filter { interval.contains($0.publishedAt) }.count
    }
}

// MARK: - Weekly momentum

/// How a calendar week went against the target in effect for it.
enum WeekState: Equatable {
    /// Reached the target.
    case met
    /// A finished week below its target.
    case missed
    /// The current week, not at the target yet. Never counted as missed.
    case inProgress
    /// The schedule was paused and the target wasn't reached. Neither extends nor breaks a streak.
    case paused
    /// Before the creator's first post. Not part of their history.
    case beforeStart
}

/// One Monday-to-Sunday week in the creator's time zone.
struct WeekRecord: Identifiable, Equatable {
    let start: Date
    let posts: Int
    let target: Int
    let paused: Bool
    let isCurrent: Bool
    let beforeStart: Bool
    /// Posts published on each day, Monday first. Several posts on one day stay on that day.
    let dayCounts: [Int]
    var id: Date { start }

    var state: WeekState {
        if posts >= target && posts > 0 { return .met }
        if beforeStart { return .beforeStart }
        if paused { return .paused }
        return isCurrent ? .inProgress : .missed
    }

    var activeDays: Int { dayCounts.filter { $0 > 0 }.count }
    var remaining: Int { max(0, target - posts) }
}

struct StreakSummary: Equatable {
    /// Consecutive weeks meeting the target, ending with the current week if it's already met,
    /// otherwise with the last finished week. Paused weeks are skipped.
    let current: Int
    let best: Int
    /// Finished (or already met) weeks that met their target among the recent window.
    let recentMet: Int
    /// Weeks in the recent window that count: excludes paused, before-start, and an unfinished current week.
    let recentEligible: Int
}

extension JourneyService {

    /// The target and paused flag for a week. The current week always uses the live schedule; finished weeks
    /// use the last recorded change effective at their start, so a new target never rewrites history.
    static func target(forWeekStarting start: Date, isCurrent: Bool, data: PostloreData) -> (target: Int, paused: Bool) {
        let s = data.profile.schedule
        if isCurrent { return (max(1, s.postsPerWeek), s.isPaused) }
        let history = (data.targetHistory ?? []).sorted { $0.weekStart < $1.weekStart }
        if let r = history.last(where: { $0.weekStart <= start }) { return (max(1, r.postsPerWeek), r.isPaused) }
        return (max(1, s.postsPerWeek), s.isPaused)
    }

    /// Records a schedule change so earlier weeks keep the target they had. Call with the schedule
    /// before and after the change; does nothing when neither the target nor the paused state changed.
    static func recordScheduleChange(from old: PostingSchedule, to new: PostingSchedule, now: Date, data: inout PostloreData) {
        guard old.postsPerWeek != new.postsPerWeek || old.isPaused != new.isPaused else { return }
        let cal = new.calendar
        guard let week = cal.dateInterval(of: .weekOfYear, for: now)?.start else { return }
        var history = data.targetHistory ?? []
        if history.isEmpty {
            // Everything before this change was judged against the old schedule.
            history.append(WeeklyTargetRecord(weekStart: .distantPast, postsPerWeek: old.postsPerWeek, isPaused: old.isPaused))
        }
        history.removeAll { $0.weekStart == week }
        history.append(WeeklyTargetRecord(weekStart: week, postsPerWeek: new.postsPerWeek, isPaused: new.isPaused))
        data.targetHistory = history
    }

    /// The last `count` weeks, oldest first, ending with the current week.
    static func weeks(_ data: PostloreData, now: Date, count: Int = 8) -> [WeekRecord] {
        let cal = data.profile.schedule.calendar
        let posts = publishedPosts(data, now: now)
        let firstWeek = posts.first.flatMap { cal.dateInterval(of: .weekOfYear, for: $0.publishedAt)?.start }
        guard let currentStart = cal.dateInterval(of: .weekOfYear, for: now)?.start else { return [] }
        return (0..<max(1, count)).reversed().compactMap { back -> WeekRecord? in
            guard let start = cal.date(byAdding: .weekOfYear, value: -back, to: currentStart),
                  let interval = cal.dateInterval(of: .weekOfYear, for: start) else { return nil }
            var days = Array(repeating: 0, count: 7)
            var n = 0
            for p in posts where interval.contains(p.publishedAt) {
                n += 1
                days[mondayIndex(p.publishedAt, calendar: cal)] += 1
            }
            let isCurrent = back == 0
            let t = target(forWeekStarting: interval.start, isCurrent: isCurrent, data: data)
            return WeekRecord(start: interval.start, posts: n, target: t.target, paused: t.paused, isCurrent: isCurrent,
                              beforeStart: firstWeek.map { interval.start < $0 } ?? true, dayCounts: days)
        }
    }

    static func currentWeek(_ data: PostloreData, now: Date) -> WeekRecord? { weeks(data, now: now, count: 1).last }

    static func streak(_ data: PostloreData, now: Date, recentWindow: Int = 8) -> StreakSummary {
        let cal = data.profile.schedule.calendar
        let posts = publishedPosts(data, now: now)
        guard let first = posts.first,
              let firstStart = cal.dateInterval(of: .weekOfYear, for: first.publishedAt)?.start,
              let currentStart = cal.dateInterval(of: .weekOfYear, for: now)?.start else {
            return StreakSummary(current: 0, best: 0, recentMet: 0, recentEligible: 0)
        }
        let span = (cal.dateComponents([.weekOfYear], from: firstStart, to: currentStart).weekOfYear ?? 0) + 1
        let all = weeks(data, now: now, count: max(1, span))

        var best = 0, run = 0
        for w in all {
            switch w.state {
            case .met: run += 1; best = max(best, run)
            case .missed: run = 0
            case .paused, .inProgress, .beforeStart: continue
            }
        }
        var current = 0
        for w in all.reversed() {
            if w.state == .met { current += 1; continue }
            if w.state == .missed || w.state == .beforeStart { break }
            // paused or unfinished current week: skip without breaking
        }
        let recent = all.suffix(recentWindow).filter { $0.state == .met || $0.state == .missed }
        return StreakSummary(current: current, best: best, recentMet: recent.filter { $0.state == .met }.count, recentEligible: recent.count)
    }

    /// Monday = 0 … Sunday = 6, in the given calendar's time zone.
    static func mondayIndex(_ date: Date, calendar: Calendar) -> Int {
        (calendar.component(.weekday, from: date) + 5) % 7
    }
}
