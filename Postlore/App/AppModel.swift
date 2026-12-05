import SwiftUI
import Observation
import Foundation

enum AppTab: String, Hashable, CaseIterable, Identifiable {
    case home, insights, journey, you
    var id: String { rawValue }

    var title: String {
        switch self {
        case .home: "Home"
        case .insights: "Insights"
        case .journey: "Journey"
        case .you: "You"
        }
    }
}

/// Screens pushed inside the Home, Insights, and Journey tabs.
enum PostRoute: Hashable {
    case post(UUID)
    case allPosts
}

/// The three ways to change a saved post. Each opens as its own screen.
enum PostEditMode: String, Hashable {
    /// Newer lifetime totals, saved as a new dated reading.
    case reading
    /// Fixes a typo in a reading already saved.
    case correction
    /// Link, cover, title, date, length, format, topic.
    case details

    var title: String {
        switch self {
        case .reading: "Add newer numbers"
        case .correction: "Fix a reading"
        case .details: "Edit details"
        }
    }

    var symbol: String {
        switch self {
        case .reading: "chart.line.uptrend.xyaxis"
        case .correction: "pencil.and.scribble"
        case .details: "square.and.pencil"
        }
    }
}

/// Focused pages inside the You hub.
enum YouRoute: Hashable {
    case profile, goals, content, schedule, avatar, notifications, sources, privacy, help, method, glossary

    var title: String {
        switch self {
        case .profile: "Creator profile"
        case .goals: "Goals"
        case .content: "Content preferences"
        case .schedule: "Posting schedule"
        case .avatar: "Your co-pilot"
        case .notifications: "Notifications"
        case .sources: "Data sources"
        case .privacy: "Privacy"
        case .help, .glossary: "Metric definitions"
        case .method: "How Postlore reads your numbers"
        }
    }
}

enum AppSheet: Identifiable, Equatable {
    case addPost
    case editPost(UUID, PostEditMode)
    case settings
    case avatar
    case quest(UUID)
    case fuel
    case labelPosts

    var id: String {
        switch self {
        case .addPost: "add"
        case .editPost(let id, let mode): "edit-\(id)-\(mode.rawValue)"
        case .settings: "settings"
        case .avatar: "avatar"
        case .quest(let id): "quest-\(id)"
        case .fuel: "fuel"
        case .labelPosts: "label-posts"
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
    var homePath: [PostRoute] = []
    var postsPath: [PostRoute] = []
    var journeyPath: [PostRoute] = []
    var youPath: [YouRoute] = []
    var insightFilters = InsightFilters()
    /// True while a finger is on a chart or slider, so page swipes don't steal the gesture.
    var pagingLocked = false
    var sheet: AppSheet?
    var fuelReward: [FuelEvent] = []
    var errorMessage: String?

    var cosmeticInventory: CosmeticInventory = CosmeticInventory(ownedIds: [], equipped: EquippedLoadout())
    var cosmeticUnlocks: CosmeticUnlockService = CosmeticUnlockService(spendableFuel: 0, lifetimeFuel: 0)

    @ObservationIgnored private let store: JSONStore?
    @ObservationIgnored private let notifications: NotificationService?

    init(store: JSONStore?, notifications: NotificationService? = .shared, config: PostloreConfig = .standard) {
        self.store = store
        self.notifications = notifications
        self.config = config
        var loadError: String?
        func load<T: Decodable>(_ type: T.Type, _ name: String) -> T? {
            do {
                // A missing file is normal on a first launch, not an error.
                return try store?.load(type, name: name)
            } catch {
                loadError = error.localizedDescription
                return nil
            }
        }
        // Load persisted models with explicit typing to avoid ambiguity
        let loadedSettings: AppSettings? = load(AppSettings.self, "settings.json")
        settings = loadedSettings ?? AppSettings()

        let loadedPersonal: PostloreData? = load(PostloreData.self, "personal.json")
        personal = loadedPersonal ?? PostloreData()

        let loadedDemo: PostloreData? = load(PostloreData.self, "demo.json")
        demo = loadedDemo ?? PostloreData()

        if let inv = load(CosmeticInventory.self, "cosmetic_inventory.json") {
            cosmeticInventory = inv
        }

        // Disambiguate CosmeticUnlockService by fully qualifying the type if another symbol with the same name exists.
        // If your project defines another type named CosmeticUnlockService, ensure you refer to the correct one here.
        if let loadedUnlocks = load(CosmeticUnlockService.self, "cosmetic_unlocks.json") {
            cosmeticUnlocks = loadedUnlocks
        }

        // Older builds seeded fake Fuel and marked the entire catalog owned.
        // The journey ledger is now authoritative; rebuild legacy ownership
        // from free items only so demo or seeded balances cannot bypass gates.
        let premiumIDs = CosmeticCatalog.defaultCatalog()
            .filter { $0.cost > 0 || ($0.requiredFuel ?? 0) > 0 }
            .map(\.id)
        cosmeticInventory.ownedIds.subtract(premiumIDs)
        for item in CosmeticCatalog.starterItems() {
            cosmeticInventory.own(item.id)
        }
        cosmeticUnlocks = CosmeticUnlockService(spendableFuel: personal.totalFuel, lifetimeFuel: personal.totalFuel)
        personal.profile.avatar = AvatarWardrobe.validated(personal.profile.avatar, fuel: personal.totalFuel)
        demo.profile.avatar = AvatarWardrobe.validated(demo.profile.avatar, fuel: demo.totalFuel)
        errorMessage = loadError
        if store != nil {
            // Remove covers or photos left behind by an add flow that was closed before saving.
            var keep = Set((personal.posts + demo.posts).compactMap(\.coverFileName))
            if let img = personal.profile.imageFileName { keep.insert(img) }
            ImageStore.prune(keeping: keep)
        }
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

    func insights(_ filters: InsightFilters) -> InsightsReport {
        InsightsEngine.build(data: data, filters: filters, now: now, config: config)
    }

    /// The navigation path for the current page is empty, so horizontal swipes can change pages.
    var isAtPageRoot: Bool {
        switch tab {
        case .home: homePath.isEmpty
        case .insights: postsPath.isEmpty
        case .journey: journeyPath.isEmpty
        case .you: youPath.isEmpty
        }
    }

    /// Finds a post by its TikTok video ID, including older posts whose link was saved before IDs were stored.
    func post(videoID: String) -> Post? {
        data.posts.first { $0.resolvedVideoID == videoID }
    }

    // MARK: Mutation

    private func mutate(_ body: (PostloreEngine, inout PostloreData) -> Void) {
        var d = data
        body(engine, &d)
        d.profile.avatar = AvatarWardrobe.validated(d.profile.avatar, fuel: d.totalFuel)
        if isDemo { demo = d } else { personal = d }
        persistData()
    }

    private func persistData() {
        do {
            try store?.save(isDemo ? demo : personal, name: isDemo ? "demo.json" : "personal.json")
            try store?.save(cosmeticInventory, name: "cosmetic_inventory.json")
            try store?.save(cosmeticUnlocks, name: "cosmetic_unlocks.json")
        }
        catch { errorMessage = error.localizedDescription }
    }

    private func persistSettings() {
        do { try store?.save(settings, name: "settings.json") } catch { errorMessage = error.localizedDescription }
    }

    func refresh() {
        mutate { engine, d in engine.refreshRecaps(&d) }
    }

    func completeOnboarding(profile: CreatorProfile, startWithDemo: Bool) {
        let returning = settings.hasOnboarded
        var confirmed = profile
        confirmed.displayName = profile.creatorName.trimmingCharacters(in: .whitespacesAndNewlines)
        confirmed.tiktokHandle = CreatorProfile.cleanHandle(profile.accountHandle)
        confirmed.avatar = AvatarWardrobe.validated(confirmed.avatar, fuel: personal.totalFuel)
        personal.profile = confirmed
        settings.hasOnboarded = true
        settings.creatorSetupVersion = 1
        settings.mode = .personal
        persistPersonal()
        persistSettings()
        notifications?.syncScheduleReminders(schedule: confirmed.schedule, enabled: confirmed.notifications.scheduleReminders)
        if startWithDemo {
            setMode(.demo)
        } else {
            tab = .home
            sheet = nil
        }
        // Existing posts, snapshots, quests and Fuel remain intact.
        if returning { refresh() }
    }

    func updateCreatorIdentity(name: String, handle: String) {
        personal.profile.displayName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        personal.profile.tiktokHandle = CreatorProfile.cleanHandle(handle)
        persistPersonal()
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
    func addPost(_ input: PostInput, questTried: Bool?, importedScreenshot: Bool = false) -> Post? {
        var added: PostloreEngine.AddResult?
        mutate { engine, d in added = engine.addPost(input, source: isDemo ? .sample : (importedScreenshot ? .screenshot : .manual), questTried: questTried, to: &d) }
        guard let result = added else { return nil }
        if !result.fuel.isEmpty { fuelReward = result.fuel }
        scheduleRecapReminder(for: result.post)
        return result.post
    }

    func updatePost(_ id: UUID, input: PostInput, importedScreenshot: Bool = false) {
        mutate { engine, d in engine.updatePost(id, with: input, data: &d, source: isDemo ? .sample : (importedScreenshot ? .screenshot : .manual)) }
        if let p = data.post(id) { scheduleRecapReminder(for: p) }
    }

    /// Posts already tried this session, so a video TikTok won't serve isn't retried on every launch.
    @ObservationIgnored private var coverAttempts: Set<UUID> = []
    @ObservationIgnored private var fillingCovers = false

    /// Fetches covers in the background for your posts that have a TikTok link but no cover yet,
    /// for example ones added before covers could be found automatically.
    func fillMissingCovers() async {
        guard !fillingCovers, !isDemo else { return }
        fillingCovers = true
        defer { fillingCovers = false }
        let targets = personal.posts.filter { $0.coverFileName == nil && $0.url != nil && !coverAttempts.contains($0.id) }.prefix(8)
        for target in targets {
            coverAttempts.insert(target.id)
            guard let url = target.url, let link = TikTokLink.parse(url), link.kind == .post else { continue }
            let loader = CoverLoader()
            await loader.load(link)
            guard let name = loader.fileName else { continue }
            // Skip if the mode changed, or the post was edited or deleted meanwhile.
            guard !isDemo, let post = personal.post(target.id), post.coverFileName == nil else { ImageStore.delete(name); continue }
            var details = PostDetails(post)
            details.coverFileName = name
            details.coverSource = loader.source
            updateDetails(post.id, details: details)
        }
    }

    func updateDetails(_ id: UUID, details: PostDetails) {
        let oldCover = data.post(id)?.coverFileName
        mutate { engine, d in engine.updateDetails(id, with: details, data: &d) }
        if let oldCover, oldCover != details.coverFileName { ImageStore.delete(oldCover) }
    }

    /// Newer lifetime totals for the same video. Adds a reading; never a second post, never Fuel.
    @discardableResult
    func addReading(_ id: UUID, metrics: PostMetrics, importedScreenshot: Bool = false) -> Bool {
        var changed = false
        mutate { engine, d in changed = engine.addReading(id, metrics: metrics, source: isDemo ? .sample : (importedScreenshot ? .screenshot : .manual), data: &d) }
        if let p = data.post(id) { scheduleRecapReminder(for: p) }
        return changed
    }

    @discardableResult
    func correctReading(_ id: UUID, snapshotID: UUID, metrics: PostMetrics) -> Bool {
        var changed = false
        mutate { engine, d in changed = engine.correctReading(id, snapshotID: snapshotID, metrics: metrics, data: &d) }
        return changed
    }

    func setFormat(_ format: ContentFormat?, for id: UUID) {
        guard let p = data.post(id) else { return }
        var details = PostDetails(p)
        details.format = format
        mutate { engine, d in engine.updateDetails(id, with: details, data: &d) }
    }

    /// Creator identity lives on the personal profile, so it stays the same in demo mode.
    func updateIdentity(_ change: (inout CreatorProfile) -> Void) {
        let oldImage = personal.profile.imageFileName
        change(&personal.profile)
        personal.profile.displayName = personal.profile.creatorName.trimmingCharacters(in: .whitespacesAndNewlines)
        personal.profile.tiktokHandle = CreatorProfile.cleanHandle(personal.profile.accountHandle)
        if let oldImage, oldImage != personal.profile.imageFileName { ImageStore.delete(oldImage) }
        persistPersonal()
    }

    func deletePost(_ id: UUID) {
        let cover = data.post(id)?.coverFileName
        mutate { engine, d in engine.deletePost(id, data: &d) }
        ImageStore.delete(cover)
        notifications?.cancelRecapReminder(for: id)
        homePath.removeAll { $0 == .post(id) }
        postsPath.removeAll { $0 == .post(id) }
        journeyPath.removeAll { $0 == .post(id) }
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

    // MARK: Cosmetics
    func purchase(item: CosmeticItem) -> Bool {
        guard data.totalFuel >= (item.requiredFuel ?? 0) else { return false }
        var inv = cosmeticInventory
        var svc = cosmeticUnlocks
        if cosmeticInventory.ownedIds.contains(item.id) { return true }
        guard svc.canAfford(item) else { return false }
        if svc.purchase(item: item, inventory: &inv) {
            cosmeticInventory = inv
            cosmeticUnlocks = svc
            persistData()
            return true
        }
        return false
    }

    func equip(_ item: CosmeticItem) {
        guard data.totalFuel >= (item.requiredFuel ?? 0) else { return }
        var inv = cosmeticInventory
        let id = item.id
        // Avoid ambiguous overloads by directly checking membership in ownedIds (String identifiers)
        guard inv.ownedIds.contains(id as String) else { return }
        inv.equip(item)
        cosmeticInventory = inv
        persistData()
    }

    func unequip(category: CosmeticCategory, id: String? = nil) {
        var inv = cosmeticInventory
        inv.unequip(category: category, id: id)
        cosmeticInventory = inv
        persistData()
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
        demo.profile.avatar = AvatarWardrobe.validated(demo.profile.avatar, fuel: demo.totalFuel)
        homePath = []; postsPath = []; journeyPath = []
        do { try store?.save(demo, name: "demo.json") } catch { errorMessage = error.localizedDescription }
    }

    /// Removes the creator's posts, quests, and Fuel. Preferences stay so they don't redo setup.
    func deletePersonalData() {
        var kept = personal.profile
        kept.avatar = AvatarWardrobe.validated(kept.avatar, fuel: 0)
        for p in personal.posts { ImageStore.delete(p.coverFileName) }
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
        tab = .insights
        postsPath = [.post(id)]
    }

    // MARK: Previews

    static func preview(_ scenario: DemoScenario? = .fullJourney, onboarded: Bool = true) -> AppModel {
        let m = AppModel(store: nil, notifications: nil)
        m.settings.hasOnboarded = onboarded
        m.settings.creatorSetupVersion = onboarded ? 1 : nil
        if let scenario {
            m.demo = DemoDataProvider.makeData(scenario: scenario, basedOn: CreatorProfile(), now: Date())
            m.settings.mode = .demo
        }
        return m
    }
}

