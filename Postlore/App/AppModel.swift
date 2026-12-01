import SwiftUI
import Observation

enum AppTab: Hashable {
    case home, posts, journey, you
}

enum AppSheet: Identifiable, Equatable {
    case addPost
    case editPost(UUID)
    case settings
    case avatar
    case quest(UUID)

    var id: String {
        switch self {
        case .addPost: "add"
        case .editPost(let id): "edit-\(id)"
        case .settings: "settings"
        case .avatar: "avatar"
        case .quest(let id): "quest-\(id)"
        }
    }
}

/// Lightweight app state. Business rules live in `PostloreEngine` and the services.
@MainActor
@Observable
final class AppModel {
    private(set) var settings: AppSettings
    private(set) var personal: PostloreData
    private(set) var demo: PostloreData
    let config: PostloreConfig

    var tab: AppTab = .home
    var homePath: [UUID] = []
    var postsPath: [UUID] = []
    var journeyPath: [UUID] = []
    var sheet: AppSheet?
    var fuelReward: [FuelEvent] = []
    var errorMessage: String?

    @ObservationIgnored private let store: JSONStore?
    @ObservationIgnored private let notifications: NotificationService?

    init(store: JSONStore?, notifications: NotificationService? = .shared, config: PostloreConfig = .standard) {
        self.store = store
        self.notifications = notifications
        self.config = config
        var loadError: String?
        func load<T: Decodable>(_ t: T.Type, _ name: String) -> T? {
            do { return try store?.load(t, name: name) } catch { loadError = error.localizedDescription; return nil }
        }
        settings = load(AppSettings.self, "settings.json") ?? AppSettings()
        personal = load(PostloreData.self, "personal.json") ?? PostloreData()
        demo = load(PostloreData.self, "demo.json") ?? PostloreData()
        errorMessage = loadError
    }

    static func live() -> AppModel {
        do {
            return AppModel(store: try JSONStore.appSupport())
        } catch {
            let m = AppModel(store: nil)
            m.errorMessage = "Postlore can't save on this device right now, so changes will be lost when you close the app. (\(error.localizedDescription))"
            return m
        }
    }

    // MARK: Derived

    var mode: DataMode { settings.mode }
    var isDemo: Bool { mode == .demo }
    var data: PostloreData { isDemo ? demo : personal }
    var profile: CreatorProfile { data.profile }
    var clock: AppClock { SystemClock(offset: isDemo ? demo.clockOffset : 0) }
    var now: Date { clock.now }
    var engine: PostloreEngine { PostloreEngine(config: config, clock: clock) }
    var journeyStatus: JourneyStatus { JourneyService.status(data, now: now) }
    var weekProgress: WeekProgress { JourneyService.weekProgress(data, now: now) }

    /// The newest post that has a recap.
    var latestRecapPost: Post? {
        data.posts.filter { $0.recap != nil }.max { $0.publishedAt < $1.publishedAt }
    }

    /// The newest post still waiting for its recap.
    var pendingPost: Post? {
        data.posts.filter { $0.recap == nil }.max { $0.publishedAt < $1.publishedAt }
    }

    func recap(for id: UUID) -> RecapPresentation? { RecapBuilder.build(postID: id, data: data, config: config) }

    // MARK: Mutation

    private func mutate(_ body: (PostloreEngine, inout PostloreData) -> Void) {
        var d = data
        body(engine, &d)
        if isDemo { demo = d } else { personal = d }
        persistData()
    }

    private func persistData() {
        do { try store?.save(isDemo ? demo : personal, name: isDemo ? "demo.json" : "personal.json") }
        catch { errorMessage = error.localizedDescription }
    }

    private func persistSettings() {
        do { try store?.save(settings, name: "settings.json") } catch { errorMessage = error.localizedDescription }
    }

    func refresh() {
        mutate { engine, d in engine.refreshRecaps(&d) }
    }

    func completeOnboarding(profile: CreatorProfile, startWithDemo: Bool) {
        personal.profile = profile
        settings.hasOnboarded = true
        settings.mode = .personal
        do { try store?.save(personal, name: "personal.json") } catch { errorMessage = error.localizedDescription }
        if startWithDemo {
            setMode(.demo)
        } else {
            persistSettings()
            sheet = .addPost
        }
    }

    func setMode(_ newMode: DataMode) {
        if newMode == .demo && demo.demoScenario == nil {
            demo = DemoDataProvider.makeData(scenario: .fullJourney, basedOn: personal.profile, now: Date())
            do { try store?.save(demo, name: "demo.json") } catch { errorMessage = error.localizedDescription }
        }
        settings.mode = newMode
        homePath = []; postsPath = []; journeyPath = []
        persistSettings()
        refresh()
    }

    @discardableResult
    func addPost(_ input: PostInput, questTried: Bool?) -> Post? {
        var added: PostloreEngine.AddResult?
        mutate { engine, d in added = engine.addPost(input, source: isDemo ? .sample : .manual, questTried: questTried, to: &d) }
        guard let result = added else { return nil }
        if !result.fuel.isEmpty { fuelReward = result.fuel }
        scheduleRecapReminder(for: result.post)
        return result.post
    }

    func updatePost(_ id: UUID, input: PostInput) {
        mutate { engine, d in engine.updatePost(id, with: input, data: &d) }
        if let p = data.post(id) { scheduleRecapReminder(for: p) }
    }

    func deletePost(_ id: UUID) {
        mutate { engine, d in engine.deletePost(id, data: &d) }
        notifications?.cancelRecapReminder(for: id)
        homePath.removeAll { $0 == id }
        postsPath.removeAll { $0 == id }
        journeyPath.removeAll { $0 == id }
    }

    func updateRecap(_ id: UUID) {
        mutate { engine, d in engine.updateRecap(for: id, data: &d) }
    }

    func acceptQuest(_ id: UUID) {
        mutate { engine, d in engine.acceptQuest(id, data: &d) }
    }

    func updateProfile(_ change: (inout CreatorProfile) -> Void) {
        mutate { _, d in change(&d.profile) }
        if !isDemo { notifications?.syncScheduleReminders(schedule: personal.profile.schedule, enabled: personal.profile.notifications.scheduleReminders) }
    }

    // MARK: Demo tools

    /// Moves demo time forward a day so pending recaps open without waiting.
    func skipAheadOneDay() {
        guard isDemo else { return }
        demo.clockOffset += 24 * 3600
        refresh()
    }

    func resetDemo(_ scenario: DemoScenario) {
        demo = DemoDataProvider.makeData(scenario: scenario, basedOn: personal.profile, now: Date())
        homePath = []; postsPath = []; journeyPath = []
        do { try store?.save(demo, name: "demo.json") } catch { errorMessage = error.localizedDescription }
    }

    /// Removes the creator's posts, quests, and Fuel. Preferences stay so they don't redo setup.
    func deletePersonalData() {
        let kept = personal.profile
        personal = PostloreData(profile: kept)
        notifications?.cancelAllRecapReminders()
        do { try store?.save(personal, name: "personal.json") } catch { errorMessage = error.localizedDescription }
        if !isDemo { homePath = []; postsPath = []; journeyPath = [] }
    }

    // MARK: Notifications

    private func scheduleRecapReminder(for post: Post) {
        guard !isDemo, personal.profile.notifications.recapReminders, post.recap == nil else { return }
        notifications?.scheduleRecapReminder(for: post, mode: .personal, recapAt: Analytics.recapAvailableAt(post, config: config), now: now)
    }

    func setRecapReminders(_ on: Bool) async {
        if on, await notifications?.requestPermission() != true {
            errorMessage = "Notifications are off for Postlore. You can turn them on in the Settings app."
            return
        }
        personal.profile.notifications.recapReminders = on
        persistPersonal()
        if on {
            for p in personal.posts where p.recap == nil { scheduleRecapReminder(for: p) }
        } else {
            notifications?.cancelAllRecapReminders()
        }
    }

    func setScheduleReminders(_ on: Bool) async {
        if on, await notifications?.requestPermission() != true {
            errorMessage = "Notifications are off for Postlore. You can turn them on in the Settings app."
            return
        }
        personal.profile.notifications.scheduleReminders = on
        persistPersonal()
        notifications?.syncScheduleReminders(schedule: personal.profile.schedule, enabled: on)
    }

    private func persistPersonal() {
        do { try store?.save(personal, name: "personal.json") } catch { errorMessage = error.localizedDescription }
    }

    /// Deep link from a notification tap.
    func openPost(_ id: UUID, mode: DataMode) {
        guard settings.hasOnboarded else { return }
        if mode != settings.mode { setMode(mode) }
        guard data.post(id) != nil else { return }
        sheet = nil
        tab = .posts
        postsPath = [id]
    }

    // MARK: Previews

    static func preview(_ scenario: DemoScenario? = .fullJourney, onboarded: Bool = true) -> AppModel {
        let m = AppModel(store: nil, notifications: nil)
        m.settings.hasOnboarded = onboarded
        if let scenario {
            m.demo = DemoDataProvider.makeData(scenario: scenario, basedOn: CreatorProfile(), now: Date())
            m.settings.mode = .demo
        }
        return m
    }
}
