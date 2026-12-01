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
