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
    case profile, goals, content, schedule, avatar, notifications, sources, privacy, help, method, glossary, activity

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
        case .activity: "Activity stats"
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
    case filters
    case retention(UUID)

    var id: String {
        switch self {
        case .addPost: "add"
        case .editPost(let id, let mode): "edit-\(id)-\(mode.rawValue)"
        case .settings: "settings"
        case .avatar: "avatar"
        case .quest(let id): "quest-\(id)"
        case .fuel: "fuel"
        case .labelPosts: "label-posts"
        case .filters: "filters"
        case .retention(let id): "retention-\(id)"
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
    private(set) var insightFilters = InsightFilters()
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
        insightFilters = settings.insightFilters ?? InsightFilters()
        errorMessage = loadError
        if store != nil, settings.mode == .demo {
            // Demo mode was removed from the app. Anyone who left it on returns to their own posts;
            // personal.json was never touched by demo mode, so nothing personal is lost.
            settings.mode = .personal
            do { try store?.save(settings, name: "settings.json") } catch { errorMessage = error.localizedDescription }
        }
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

    /// Switches main destination from the tab bar or a shortcut. The page changes directly, never by
    /// paging through the destinations in between. Choosing the current tab returns it to its top level.
    func select(_ newTab: AppTab, popToRoot: Bool = false) {
        if newTab == tab || popToRoot {
            switch newTab {
            case .home: homePath = []
            case .insights: postsPath = []
            case .journey: journeyPath = []
            case .you: youPath = []
            }
        }
        var t = Transaction()
        t.disablesAnimations = true
        withTransaction(t) { tab = newTab }
    }

    /// Saves dashboard filters so they're the same next time.
    func applyFilters(_ filters: InsightFilters) {
        insightFilters = filters
        settings.insightFilters = filters
        persistSettings()
    }

    func setInsightMetric(_ metric: DashMetric) {
        var f = insightFilters
        f.metric = metric
        applyFilters(f)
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

    func completeOnboarding(profile: CreatorProfile) {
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
        tab = .home
        sheet = nil
        // Existing posts, snapshots, quests and Fuel remain intact.
        if returning { refresh() }
    }

    func updateCreatorIdentity(name: String, handle: String) {
        personal.profile.displayName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        personal.profile.tiktokHandle = CreatorProfile.cleanHandle(handle)
        persistPersonal()
    }

    #if DEBUG
    /// Development only: switches to the in-memory sample data used by previews and tests.
    /// There is no user-facing way to reach demo mode.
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
    #endif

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
    @ObservationIgnored private var transcriptAttempts: Set<UUID> = []
    @ObservationIgnored private var fillingTranscripts = false

    @ObservationIgnored private var refreshAttempts: [UUID: Date] = [:]
    @ObservationIgnored private var refreshingCounts = false
    @ObservationIgnored private var backgroundWork: Task<Void, Never>?

    /// Covers, transcripts, then public counts, in a task the model owns. A view's `.task` would be cancelled
    /// whenever SwiftUI rebuilds that view, which silently failed every fetch after it.
    func runBackgroundUpdates() {
        guard backgroundWork == nil else { return }
        backgroundWork = Task { [weak self] in
            guard let self else { return }
            await self.fillMissingCovers()
            await self.fillMissingTranscripts()
            await self.refreshPublicCounts()
            self.backgroundWork = nil
        }
    }

    /// Re-reads public counts for linked posts that are due (see `PublicRefresh`). Runs when the app opens.
    /// Saves to each post's automatic readings; full readings, recaps, and Fuel are untouched.
    func refreshPublicCounts() async {
        guard !refreshingCounts, !isDemo, store != nil else { return }
        refreshingCounts = true
        defer { refreshingCounts = false }
        let started = Date()
        // A post that failed is left alone for an hour, so a broken link isn't retried on every open.
        let candidates = personal.posts.filter { p in refreshAttempts[p.id].map { started.timeIntervalSince($0) > 3600 } ?? true }
        #if DEBUG
        // `-PLRefreshNow` checks every linked post on this launch, ignoring the schedule, for testing on a device.
        let force = ProcessInfo.processInfo.arguments.contains("-PLRefreshNow")
        #else
        let force = false
        #endif
        let targets = force ? candidates.filter { $0.url != nil && $0.resolvedVideoID != nil } : PublicRefresh.due(candidates, now: started)
        for target in targets {
            if Task.isCancelled { break }
            refreshAttempts[target.id] = Date()
            guard let url = target.url, let link = TikTokLink.parse(url), let id = link.videoID, let canonical = link.canonicalURL,
                  let preview = try? await TikTokPreviewService.fetch(videoID: id, canonicalURL: canonical),
                  let stats = preview.publicStats else { continue }
            guard !isDemo, let post = personal.post(target.id), post.url == url else { continue }
            mutate { engine, d in engine.recordPublicCounts(post.id, stats, data: &d) }
            if post.transcript == nil, let t = preview.transcript { setTranscript(post.id, t) }
        }
    }

    #if DEBUG
    func debugRecordPublicCounts(_ id: UUID, _ stats: TikTokPublicStats) {
        mutate { engine, d in engine.recordPublicCounts(id, stats, data: &d) }
    }
    #endif

    func setSkipRate(_ id: UUID, _ skipRate: Double) {
        var fuel: [FuelEvent] = []
        mutate { engine, d in fuel = engine.setSkipRate(id, skipRate, data: &d) }
        showFuel(fuel)
    }

    func setRetention(_ id: UUID, _ curve: RetentionCurve?) {
        var fuel: [FuelEvent] = []
        mutate { engine, d in fuel = engine.setRetention(id, curve, data: &d) }
        showFuel(fuel)
    }

    /// Adds to the reward card already showing, so a reading and its skip rate saved together read as one reward.
    private func showFuel(_ events: [FuelEvent]) {
        guard !events.isEmpty else { return }
        fuelReward += events.filter { e in !fuelReward.contains { $0.id == e.id } }
    }

    /// What a check-in on this post would earn right now.
    func checkInReady(_ post: Post) -> CheckIns.Ready? { isDemo ? nil : CheckIns.ready(post, now: now, data: data) }

    /// Posts with Fuel waiting for an update, check-ins first, then missing retention. Newest first within each.
    func postsWaitingForUpdate() -> [(post: Post, checkIn: CheckIns.Ready?, retentionFuel: Int)] {
        guard !isDemo else { return [] }
        let left = CheckIns.upkeepLeft(now: now, data: data)
        guard left > 0 else { return [] }
        let byNewest = data.posts.sorted { $0.publishedAt > $1.publishedAt }
        let checkIns = byNewest.compactMap { p in CheckIns.ready(p, now: now, data: data).map { (post: p, checkIn: Optional($0), retentionFuel: 0) } }
        let retention = byNewest.filter { p in
            !checkIns.contains { $0.post.id == p.id } && now.timeIntervalSince(p.publishedAt) >= CheckInMilestone.day1.age
                && CheckIns.retentionFuelLeft(p, data: data) > 0
        }.map { (post: $0, checkIn: CheckIns.Ready?.none, retentionFuel: min(left, CheckIns.retentionFuelLeft($0, data: data))) }
        return checkIns + retention
    }

    func setTranscript(_ id: UUID, _ transcript: PostTranscript) {
        mutate { engine, d in engine.setTranscript(id, transcript, data: &d) }
    }

    /// Reads TikTok's captions in the background for linked posts that haven't been checked yet.
    /// Videos without captions are saved with no lines, so they aren't checked again.
    func fillMissingTranscripts() async {
        guard !fillingTranscripts, !isDemo else { return }
        fillingTranscripts = true
        defer { fillingTranscripts = false }
        let targets = personal.posts.filter { $0.transcript == nil && $0.url != nil && !transcriptAttempts.contains($0.id) }.prefix(8)
        for target in targets {
            transcriptAttempts.insert(target.id)
            guard let url = target.url, let link = TikTokLink.parse(url), let id = link.videoID, let canonical = link.canonicalURL,
                  let found = (try? await TikTokPreviewService.fetch(videoID: id, canonicalURL: canonical))?.transcript else { continue }
            // Skip if the mode changed, or the post's link changed or it was deleted meanwhile.
            guard !isDemo, let post = personal.post(target.id), post.url == url, post.transcript == nil else { continue }
            setTranscript(post.id, found)
        }
    }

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
            if let found = loader.preview?.transcript, !isDemo, let post = personal.post(target.id), post.url == target.url, post.transcript == nil {
                setTranscript(post.id, found)
            }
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
    func addReading(_ id: UUID, metrics: PostMetrics, importedScreenshot: Bool = false, publicStats: TikTokPublicStats? = nil) -> PostloreEngine.ReadingResult {
        var result = PostloreEngine.ReadingResult()
        mutate { engine, d in
            result = engine.addReading(id, metrics: metrics, source: isDemo ? .sample : (importedScreenshot ? .screenshot : .manual),
                                       publicStats: isDemo ? nil : publicStats, data: &d)
        }
        if let p = data.post(id) { scheduleRecapReminder(for: p) }
        showFuel(result.fuel)
        return result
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

    #if DEBUG
    /// Rebuilds every "TEMP" test post from its TikTok page alone: real publish date and length, and one reading
    /// that is exactly TikTok's public counts. Anything typed for those posts is dropped. Returns posts not reached.
    @discardableResult
    func debugMakeTempPostsReal() async -> [String] {
        var missed: [String] = []
        // Already rebuilt posts are skipped, so an interrupted run picks up where it stopped.
        for target in personal.posts where target.title.hasPrefix("TEMP") && target.snapshots.contains(where: { $0.source != .publicPage }) {
            guard let url = target.url, let link = TikTokLink.parse(url), let id = link.videoID, let canonical = link.canonicalURL,
                  let preview = try? await TikTokPreviewService.fetch(videoID: id, canonicalURL: canonical),
                  let stats = preview.publicStats, let posted = preview.postedAt else { missed.append(target.title); continue }
            mutate { _, d in
                guard let i = d.posts.firstIndex(where: { $0.id == target.id }) else { return }
                d.posts[i].publishedAt = posted
                if let dur = preview.durationSeconds, dur > 0 { d.posts[i].durationSeconds = dur }
                let counts = PostMetrics(views: stats.views, likes: stats.likes, comments: stats.comments, shares: stats.shares, saves: stats.saves)
                d.posts[i].snapshots = [MetricSnapshot(recordedAt: stats.readAt, metrics: counts, source: .publicPage)]
                d.posts[i].publicReadings = [PublicReading(stats)]
                d.posts[i].publicCheckedAt = stats.readAt
                d.posts[i].retention = nil
                if d.posts[i].transcript == nil, let t = preview.transcript { d.posts[i].transcript = t }
            }
        }
        return missed
    }

    /// Removes Fuel earned by "TEMP" test posts (including deleted ones) and clears the format and topic labels on
    /// them. Fuel that was never spent comes off the cosmetic balance too.
    func debugCleanupTempPosts() {
        let tempIDs = Set(personal.posts.filter { $0.title.hasPrefix("TEMP") }.map(\.id))
        let removed = personal.fuelEvents.filter { $0.note.contains("TEMP") || ($0.postID.map(tempIDs.contains) ?? false) }
        let amount = removed.reduce(0) { $0 + $1.amount }
        cosmeticUnlocks = CosmeticUnlockService(spendableFuel: max(0, cosmeticUnlocks.spendableFuel - amount),
                                                lifetimeFuel: max(0, cosmeticUnlocks.lifetimeFuel - amount))
        mutate { _, d in
            d.fuelEvents.removeAll { e in removed.contains { $0.id == e.id } }
            for i in d.posts.indices where tempIDs.contains(d.posts[i].id) {
                d.posts[i].format = nil
                d.posts[i].topic = nil
            }
        }
    }

    /// Clears TikTok Studio-only numbers (watch time, completion, follows, play time, clicks, sales, traffic) from
    /// posts whose title starts with "TEMP", for test posts on videos from someone else's account.
    func debugClearStudioNumbersOnTempPosts() {
        mutate { _, d in
            for i in d.posts.indices where d.posts[i].title.hasPrefix("TEMP") {
                for j in d.posts[i].snapshots.indices {
                    func strip(_ m: inout PostMetrics) {
                        m.averageWatchSeconds = nil; m.completionRate = nil; m.followersGained = nil; m.totalPlaySeconds = nil
                        m.linkClicks = nil; m.attributedSales = nil; m.trafficSourcePercentages = nil
                    }
                    strip(&d.posts[i].snapshots[j].metrics)
                    if d.posts[i].snapshots[j].typed != nil { strip(&d.posts[i].snapshots[j].typed!) }
                }
            }
        }
    }
    #endif

    /// Updates outdated recaps (or every recap with `all`), oldest post first so each one is judged against
    /// already-updated history.
    func updateRecaps(all: Bool = false) {
        mutate { engine, d in
            for p in d.postsByDate where p.recap != nil && (all || p.recapIsOutdated) { engine.updateRecap(for: p.id, data: &d) }
        }
    }

    func acceptQuest(_ id: UUID) {
        mutate { engine, d in engine.acceptQuest(id, data: &d) }
    }

    func updateProfile(_ change: (inout CreatorProfile) -> Void) {
        let now = self.now
        mutate { _, d in
            let old = d.profile.schedule
            change(&d.profile)
            JourneyService.recordScheduleChange(from: old, to: d.profile.schedule, now: now, data: &d)
        }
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
        guard settings.hasOnboarded, mode == .personal, !isDemo, data.post(id) != nil else { return }
        sheet = nil
        select(.insights)
        postsPath = [.post(id)]
    }

    // MARK: Previews

    /// The demo journey as if it were your own posts (personal mode, nothing saved), so check-ins can be shown.
    static func personalPreview() -> AppModel {
        let m = preview(.fullJourney)
        var d = m.demo
        for i in d.posts.indices {
            d.posts[i].source = .manual
            for j in d.posts[i].snapshots.indices { d.posts[i].snapshots[j].source = .manual }
        }
        m.personal = d
        m.settings.mode = .personal
        return m
    }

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

