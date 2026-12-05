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
            if let id = m.data.postsByDate.last?.id { m.sheet = .editPost(id, .reading) }
            return m
        case "journey":
            let m = AppModel.preview(.fullJourney); m.tab = .journey; return m
        case "you":
            let m = AppModel.preview(.fullJourney); m.tab = .you; return m
        case "profile", "goals", "content", "schedule", "notifications", "sources", "privacy", "glossary", "method":
            let m = AppModel.preview(.fullJourney); m.tab = .you
            let routes: [String: YouRoute] = ["profile": .profile, "goals": .goals, "content": .content, "schedule": .schedule,
                                              "notifications": .notifications, "sources": .sources, "privacy": .privacy, "glossary": .glossary, "method": .method]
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
            }
            return m
        }
    }
}
#endif
