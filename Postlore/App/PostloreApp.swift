import SwiftUI

@main
struct PostloreApp: App {
    @State private var model: AppModel
    private let router = NotificationRouter()

    init() {
        #if DEBUG
        _model = State(initialValue: DebugScreens.model() ?? AppModel.live())
        #else
        _model = State(initialValue: AppModel.live())
        #endif
        router.attach()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(model)
                .onAppear {
                    router.setHandler { [model] id, mode in model.openPost(id, mode: mode) }
                }
        }
    }
}

#if DEBUG
/// Debug-only: `-PLScreen <name>` opens a screen with in-memory demo data for visual QA.
/// Never reads or writes the creator's saved data.
enum DebugScreens {
    @MainActor
    static func model() -> AppModel? {
        let args = ProcessInfo.processInfo.arguments
        guard let i = args.firstIndex(of: "-PLScreen"), i + 1 < args.count else { return nil }
        let name = args[i + 1]
        switch name {
        case "onboarding":
            return AppModel.preview(nil, onboarded: false)
        case "empty":
            return AppModel.preview(nil)
        case "newcreator":
            return AppModel.preview(.newCreator)
        case "pending":
            let m = AppModel.preview(.newCreator)
            if let id = m.data.postsByDate.last?.id { m.homePath = [.post(id)] }
            return m
        case "learning":
            let m = AppModel.preview(.newCreator)
            if let id = m.data.postsByDate.first?.id { m.homePath = [.post(id)] }
            return m
        case "posts":
            let m = AppModel.preview(.fullJourney); m.tab = .insights; m.postsPath = [.allPosts]; return m
        case "insights":
            let m = AppModel.preview(.fullJourney); m.tab = .insights; return m
        case "fuel":
            let m = AppModel.preview(.fullJourney); m.sheet = .fuel; return m
        case "label":
            let m = AppModel.preview(.fullJourney); m.sheet = .labelPosts; return m
        case "edit":
            let m = AppModel.preview(.fullJourney)
            if let post = m.data.postsByDate.last {
                // `-PLLink <url>` gives the in-memory post a TikTok link so public counts can be fetched.
                if let li = args.firstIndex(of: "-PLLink"), li + 1 < args.count, let link = TikTokLink.parse(args[li + 1]) {
                    var d = PostDetails(post); d.url = link.canonicalURL; d.videoID = link.videoID
                    m.updateDetails(post.id, details: d)
                }
                m.sheet = .editPost(post.id, .reading)
            }
            return m
        case "journey":
            let m = AppModel.preview(.fullJourney); m.tab = .journey; return m
        case "you":
            let m = AppModel.preview(.fullJourney); m.tab = .you; return m
        case "growth":
            let m = AppModel.preview(.fullJourney)
            if let p = m.data.posts.first(where: { $0.snapshots.count > 2 }) {
                m.homePath = [.post(p.id)]
                // `-PLAuto` adds two automatic checks after the last reading, in memory, to preview how they're drawn.
                if args.contains("-PLAuto"), let last = p.latestSnapshot {
                    let m0 = last.metrics
                    for (hours, factor) in [(14.0, 1.06), (30.0, 1.1)] {
                        let views = Int(Double(m0.views) * factor)
                        m.debugRecordPublicCounts(p.id, TikTokPublicStats(views: views, likes: m0.likes.map { Int(Double($0) * factor) },
                                                                           comments: m0.comments, shares: m0.shares, saves: m0.saves,
                                                                           readAt: last.recordedAt.addingTimeInterval(hours * 3600)))
                    }
                }
            }
            return m
        case "retention", "retentionsheet":
            // Post page with an in-memory curve (`retention`), or the add-retention sheet for that post (`retentionsheet`).
            let m = AppModel.preview(.fullJourney)
            if let p = m.data.posts.first(where: { $0.snapshots.count > 2 }) {
                m.homePath = [.post(p.id)]
                if name == "retention" {
                    // Earlier posts get typical curves + skip rates so the hook has a usual to beat.
                    let earlier = m.data.posts.filter { $0.publishedAt < p.publishedAt }.prefix(4)
                    for (i, e) in earlier.enumerated() {
                        let ed = Double(e.durationSeconds)
                        var c = RetentionCurve(points: [RetentionPoint(second: 3, percent: 58 + Double(i)), RetentionPoint(second: ed, percent: 20)],
                                               source: .manual, recordedAt: m.now, durationSeconds: ed)
                        c.skipRate = 38 + Double(i)
                        m.setRetention(e.id, c)
                    }
                    let d = max(24, Double(p.durationSeconds))
                    m.setTranscript(p.id, PostTranscript(lines: [
                        TranscriptLine(start: 0, end: 2.6, text: "I paid four dollars for this jacket and it's worth three hundred."),
                        TranscriptLine(start: 2.6, end: 6, text: "Here's how you can tell it's vintage Levi's."),
                        TranscriptLine(start: 6, end: 10, text: "First, check the tab on the back pocket."),
                        TranscriptLine(start: 10, end: 13, text: "Okay so anyway, let me tell you about my week."),
                        TranscriptLine(start: 13, end: 17, text: "Now look at the buttons, this is the big tell."),
                        TranscriptLine(start: 17, end: 21, text: "See the number stamped inside? That's the factory."),
                        TranscriptLine(start: 21, end: d, text: "Follow for part two where I flip it."),
                    ], language: "eng-US", fetchedAt: m.now))
                    var curve = RetentionCurve(points: [RetentionPoint(second: 1, percent: 90), RetentionPoint(second: 3, percent: 71),
                                                        RetentionPoint(second: 6, percent: 63), RetentionPoint(second: 10, percent: 57),
                                                        RetentionPoint(second: 13, percent: 43), RetentionPoint(second: 17, percent: 46),
                                                        RetentionPoint(second: 21, percent: 41), RetentionPoint(second: d, percent: 34)],
                                               source: .manual, recordedAt: m.now, durationSeconds: d)
                    curve.skipRate = 29
                    m.setRetention(p.id, curve)
                } else {
                    m.sheet = .retention(p.id)
                }
            }
            return m
        case "checkins", "checkinpost", "checkinedit", "checkinfuel":
            // Personal-mode copy of the demo journey with check-ins due. `checkinedit` takes `-PLDraftViews`.
            let m = AppModel.personalPreview()
            switch name {
            case "checkins": m.tab = .home
            case "checkinfuel": m.sheet = .fuel
            default:
                if let p = m.postsWaitingForUpdate().first(where: { $0.checkIn != nil })?.post {
                    m.homePath = [.post(p.id)]
                    if name == "checkinedit" {
                        m.debugRecordPublicCounts(p.id, TikTokPublicStats(views: 12_300, likes: 1_100, comments: nil, shares: nil, saves: nil,
                                                                          readAt: m.now.addingTimeInterval(-600)))
                        m.sheet = .editPost(p.id, .reading)
                    }
                }
            }
            return m
        case "filters":
            let m = AppModel.preview(.fullJourney); m.tab = .insights; m.sheet = .filters; return m
        case "profile", "goals", "content", "schedule", "notifications", "sources", "privacy", "glossary", "method", "activity":
            let m = AppModel.preview(.fullJourney); m.tab = .you
            let routes: [String: YouRoute] = ["profile": .profile, "goals": .goals, "content": .content, "schedule": .schedule,
                                              "notifications": .notifications, "sources": .sources, "privacy": .privacy, "glossary": .glossary, "method": .method,
                                              "activity": .activity]
            if let r = routes[name] { m.youPath = [r] }
            return m
        case "settings":
            let m = AppModel.preview(.fullJourney); m.sheet = .settings; return m
        case "add":
            let m = AppModel.preview(.fullJourney)
            if let q = m.data.postsByDate.last?.recap?.questID { m.acceptQuest(q) }
            m.sheet = .addPost
            return m
        case "quest":
            let m = AppModel.preview(.fullJourney)
            if let q = m.data.postsByDate.last?.recap?.questID { m.sheet = .quest(q) }
            return m
        case "liftoff":
            let m = AppModel.preview(.fullJourney)
            if let q = m.data.postsByDate.last?.recap?.questID {
                m.acceptQuest(q)
                let metrics = PostMetrics(views: 16_400, likes: 1_390, comments: 52, shares: 98, saves: 190, averageWatchSeconds: 15.2,
                                          completionRate: 0.39, followersGained: 64, linkClicks: nil, attributedSales: nil)
                m.addPost(PostInput(title: "Problem-first closet tip", publishedAt: m.now.addingTimeInterval(-600), url: nil, durationSeconds: 29, metrics: metrics), questTried: true)
            }
            return m
        default:
            let m = AppModel.preview(.fullJourney)
            if let state = LoreState(rawValue: name), let id = m.data.postsByDate.last(where: { $0.recap?.outcome.loreState == state })?.id {
                m.homePath = [.post(id)]
                // `-PLLink <url>` fetches that video's real transcript into this in-memory post.
                if let li = args.firstIndex(of: "-PLLink"), li + 1 < args.count, let link = TikTokLink.parse(args[li + 1]),
                   let vid = link.videoID, let canonical = link.canonicalURL {
                    Task { @MainActor in
                        if let t = (try? await TikTokPreviewService.fetch(videoID: vid, canonicalURL: canonical))?.transcript { m.setTranscript(id, t) }
                    }
                }
            }
            return m
        }
    }
}
#endif
