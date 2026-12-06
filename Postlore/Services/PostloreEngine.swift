import Foundation

/// Validated input for creating or editing a post.
struct PostInput: Equatable {
    var title: String
    var publishedAt: Date
    var url: String?
    var durationSeconds: Int
    var metrics: PostMetrics
    var videoID: String? = nil
    var format: ContentFormat? = nil
    var topic: String? = nil
    var coverFileName: String? = nil
    var coverSource: CoverSource? = nil
    var transcript: PostTranscript? = nil
    /// TikTok's public counts read while adding, kept as an automatic reading to check typed numbers against.
    var publicStats: TikTokPublicStats? = nil
}

/// Everything about a post except its numbers.
struct PostDetails: Equatable {
    var title: String
    var publishedAt: Date
    var url: String?
    var videoID: String?
    var durationSeconds: Int
    var format: ContentFormat?
    var topic: String?
    var coverFileName: String?
    var coverSource: CoverSource?

    init(_ post: Post) {
        title = post.title; publishedAt = post.publishedAt; url = post.url; videoID = post.resolvedVideoID
        durationSeconds = post.durationSeconds; format = post.format; topic = post.topic
        coverFileName = post.coverFileName; coverSource = post.coverSource
    }
}

/// All state transitions go through here, so the demo seed, the UI, and the tests share one rule set.
struct PostloreEngine {
    var config = PostloreConfig.standard
    var clock: AppClock

    struct AddResult {
        let post: Post
        let fuel: [FuelEvent]
    }

    struct ReadingResult {
        var added = false
        var fuel: [FuelEvent] = []
        /// Typed public counts that were far from TikTok's, so TikTok's were used.
        var replaced: [ReadingCheck.Mismatch] = []
    }

    // MARK: Posts

    @discardableResult
    func addPost(_ input: PostInput, source: DataSource, questTried: Bool?, to data: inout PostloreData) -> AddResult {
        let now = clock.now
        refreshRecaps(&data)

        let snapshot = MetricSnapshot(recordedAt: now, metrics: input.metrics, source: source)
        let post = Post(title: input.title, publishedAt: input.publishedAt, url: input.url, durationSeconds: input.durationSeconds,
                        snapshots: [snapshot], source: source, createdAt: now,
                        fingerprint: Post.fingerprint(title: input.title, publishedAt: input.publishedAt, url: input.url),
                        videoID: input.videoID ?? input.url.flatMap { TikTokLink.parse($0)?.videoID },
                        format: input.format, topic: input.topic, coverFileName: input.coverFileName, coverSource: input.coverSource,
                        transcript: input.transcript)
        let prior = data.posts.filter { $0.publishedAt < post.publishedAt }.max { $0.publishedAt < $1.publishedAt }
        var checked = post
        if let stats = input.publicStats { Self.addReference(stats, to: &checked) }
        ReadingCheck.reconcile(&checked, now: now)
        data.posts.append(checked)

        var fuel: [FuelEvent] = []
        let isNew = post.publishedAt >= now.addingTimeInterval(-FuelRules.newPostWindow) && post.publishedAt <= now.addingTimeInterval(3600)
        if isNew {
            let week = FuelLedger.weekKey(post.publishedAt, calendar: data.profile.schedule.calendar)
            if FuelLedger.scheduleAwards(in: week, data: data) < max(1, data.profile.schedule.postsPerWeek),
               let e = FuelLedger.award(.postRecorded, amount: FuelRules.postRecorded, key: "post:" + post.fingerprint, now: now,
                                        postID: post.id, periodKey: week, note: post.title, into: &data) {
                fuel.append(e)
            }
            if let prior, prior.recap?.outcome.loreState == .eclipse,
               let e = FuelLedger.award(.comeback, amount: FuelRules.comeback, key: "comeback:\(prior.id)", now: now,
                                        postID: post.id, note: "Back after “\(prior.title)”", into: &data) {
                fuel.append(e)
            }
        }

        if let tried = questTried, let quest = data.activeQuest, canAttempt(quest, with: post, data: data),
           let e = recordAttempt(questID: quest.id, postID: post.id, tried: tried, data: &data) {
            fuel.append(e)
        }
        // Adding an older post with Studio detail counts as its check-in for the milestone it's at.
        if let e = awardCheckIn(post.id, previous: nil, data: &data) { fuel.append(e) }

        refreshRecaps(&data)
        return AddResult(post: data.post(post.id) ?? post, fuel: fuel)
    }

    /// Edits details, and adds a new timestamped snapshot when the numbers changed.
    /// Never awards Fuel and keeps the original fingerprint.
    @discardableResult
    func updatePost(_ id: UUID, with input: PostInput, data: inout PostloreData, source: DataSource? = nil) -> Bool {
        guard let i = data.posts.firstIndex(where: { $0.id == id }) else { return false }
        var post = data.posts[i]
        post.title = input.title
        post.publishedAt = input.publishedAt
        post.url = input.url
        post.durationSeconds = input.durationSeconds
        var metricsChanged = false
        if post.latestMetrics != input.metrics {
            post.snapshots.append(MetricSnapshot(recordedAt: clock.now, metrics: input.metrics, source: source ?? post.source))
            metricsChanged = true
        }
        data.posts[i] = post
        refreshRecaps(&data)
        return metricsChanged
    }

    /// Edits details only. Numbers, snapshots, fingerprint, and Fuel are untouched.
    func updateDetails(_ id: UUID, with details: PostDetails, data: inout PostloreData) {
        guard let i = data.posts.firstIndex(where: { $0.id == id }) else { return }
        // A different video means the saved transcript no longer belongs to this post.
        if data.posts[i].url != details.url {
            data.posts[i].transcript = nil
            data.posts[i].publicReadings = nil
            data.posts[i].publicCheckedAt = nil
            data.posts[i].retention = nil
        }
        data.posts[i].title = details.title
        data.posts[i].publishedAt = details.publishedAt
        data.posts[i].url = details.url
        data.posts[i].videoID = details.videoID ?? details.url.flatMap { TikTokLink.parse($0)?.videoID }
        data.posts[i].durationSeconds = details.durationSeconds
        data.posts[i].format = details.format
        data.posts[i].topic = details.topic
        data.posts[i].coverFileName = details.coverFileName
        data.posts[i].coverSource = details.coverSource
        refreshRecaps(&data)
    }

    /// Records the post's newer lifetime totals as a new timestamped reading. Earlier readings stay,
    /// so growth can be analyzed. Never creates a post and never awards Fuel.
    /// Can earn a check-in (see `CheckIns`); typed public counts far from TikTok's are replaced by TikTok's.
    @discardableResult
    func addReading(_ id: UUID, metrics: PostMetrics, source: DataSource, publicStats: TikTokPublicStats? = nil,
                    data: inout PostloreData) -> ReadingResult {
        guard let i = data.posts.firstIndex(where: { $0.id == id }) else { return ReadingResult() }
        let last = data.posts[i].latestSnapshot
        guard (last?.typed ?? last?.metrics) != metrics else { return ReadingResult() }
        var post = data.posts[i]
        if let publicStats { Self.addReference(publicStats, to: &post) }
        let snapshot = MetricSnapshot(recordedAt: clock.now, metrics: metrics, source: source)
        post.snapshots.append(snapshot)
        ReadingCheck.reconcile(&post, now: clock.now)
        data.posts[i] = post
        var result = ReadingResult(added: true)
        let saved = post.snapshots.first { $0.id == snapshot.id }
        if let saved, let typed = saved.typed {
            result.replaced = ReadingCheck.mismatches(typed, at: saved.recordedAt, against: post.publicReadings ?? [])
        }
        if let e = awardCheckIn(id, previous: last?.metrics, data: &data) { result.fuel.append(e) }
        refreshRecaps(&data)
        return result
    }

    /// Check-in Fuel for the post's newest reading, when it qualifies. See `CheckIns` for the rules.
    private func awardCheckIn(_ id: UUID, previous: PostMetrics?, data: inout PostloreData) -> FuelEvent? {
        let now = clock.now
        guard let post = data.post(id), let latest = post.latestSnapshot, latest.source != .sample, latest.typed == nil,
              CheckIns.isSubstantive(latest.metrics, previous: previous),
              let ready = CheckIns.ready(post, now: now, data: data) else { return nil }
        return FuelLedger.award(.checkIn, amount: ready.amount, key: CheckIns.key(post, ready.milestone), now: now, postID: post.id,
                                periodKey: FuelLedger.weekKey(now, calendar: data.profile.schedule.calendar),
                                note: "\(ready.milestone.label) · \(post.title)", into: &data)
    }

    /// Saves public counts read while the creator was entering numbers, as a reference point.
    private static func addReference(_ stats: TikTokPublicStats, to post: inout Post) {
        let reading = PublicReading(recordedAt: stats.readAt, views: stats.views, likes: stats.likes, comments: stats.comments,
                                    shares: stats.shares, saves: stats.saves)
        var list = post.publicReadings ?? []
        guard !list.contains(where: { $0.recordedAt == reading.recordedAt }) else { return }
        list.append(reading)
        list.sort { $0.recordedAt < $1.recordedAt }
        post.publicReadings = list
        post.publicCheckedAt = max(post.publicCheckedAt ?? .distantPast, stats.readAt)
    }

    /// Fixes a mistyped reading in place. It keeps its original time and is marked as corrected;
    /// a recap built on it becomes "outdated" so the creator chooses when to refresh it.
    @discardableResult
    func correctReading(_ id: UUID, snapshotID: UUID, metrics: PostMetrics, data: inout PostloreData) -> Bool {
        guard let i = data.posts.firstIndex(where: { $0.id == id }),
              let j = data.posts[i].snapshots.firstIndex(where: { $0.id == snapshotID }),
              data.posts[i].snapshots[j].metrics != metrics else { return false }
        guard (data.posts[i].snapshots[j].typed ?? data.posts[i].snapshots[j].metrics) != metrics else { return false }
        data.posts[i].snapshots[j].metrics = metrics
        data.posts[i].snapshots[j].typed = nil
        data.posts[i].snapshots[j].correctedAt = clock.now
        ReadingCheck.reconcile(&data.posts[i], now: clock.now)
        return true
    }

    /// Removes the post. Earned Fuel stays (the ledger is append-only), and the fingerprint
    /// stays in the ledger, so re-adding the same video earns nothing new.
    /// Saves a transcript read from TikTok. Never touches numbers, recaps, or Fuel.
    func setTranscript(_ id: UUID, _ transcript: PostTranscript, data: inout PostloreData) {
        guard let i = data.posts.firstIndex(where: { $0.id == id }) else { return }
        data.posts[i].transcript = transcript
    }

    /// Records an automatic check of the public counts. Adds a reading only when the counts changed since the
    /// last known numbers. Never touches full readings, recaps, or Fuel. Returns whether a reading was added.
    @discardableResult
    func recordPublicCounts(_ id: UUID, _ stats: TikTokPublicStats, data: inout PostloreData) -> Bool {
        guard let i = data.posts.firstIndex(where: { $0.id == id }) else { return false }
        var post = data.posts[i]
        post.publicCheckedAt = stats.readAt
        let reading = PublicReading(recordedAt: stats.readAt, views: stats.views, likes: stats.likes, comments: stats.comments,
                                    shares: stats.shares, saves: stats.saves)
        // Compare with whichever is newer: the last automatic reading or the last full reading.
        let lastAuto = post.publicReadings?.last
        let lastFull = post.latestSnapshot
        let unchanged: Bool
        if let lastAuto, lastAuto.recordedAt >= (lastFull?.recordedAt ?? .distantPast) {
            unchanged = lastAuto.views == reading.views && lastAuto.likes == reading.likes && lastAuto.comments == reading.comments
                && lastAuto.shares == reading.shares && lastAuto.saves == reading.saves
        } else if let lastFull {
            unchanged = reading.sameCounts(as: lastFull.metrics)
        } else {
            unchanged = false
        }
        if !unchanged {
            post.publicReadings = (post.publicReadings ?? []) + [reading]
            // A new public count can show an entered number was far off (or, later, that it was fine).
            ReadingCheck.reconcile(&post, now: clock.now)
        }
        data.posts[i] = post
        return !unchanged
    }

    /// Saves (or clears) a retention curve. Never touches readings or recaps. The first real curve and the first
    /// skip rate on a post each earn Fuel once (within the weekly upkeep cap).
    @discardableResult
    func setRetention(_ id: UUID, _ curve: RetentionCurve?, data: inout PostloreData) -> [FuelEvent] {
        guard let i = data.posts.firstIndex(where: { $0.id == id }) else { return [] }
        data.posts[i].retention = curve
        return awardRetention(id, data: &data)
    }

    /// A curve counts with at least 3 points read or typed besides the 100% start.
    static let minimumCurvePoints = 4

    private func awardRetention(_ id: UUID, data: inout PostloreData) -> [FuelEvent] {
        let now = clock.now
        guard let post = data.post(id), post.source != .sample, let r = post.retention else { return [] }
        let week = FuelLedger.weekKey(now, calendar: data.profile.schedule.calendar)
        var events: [FuelEvent] = []
        if r.points.count >= Self.minimumCurvePoints, CheckIns.upkeepLeft(now: now, data: data) >= FuelRules.retentionCurve,
           let e = FuelLedger.award(.retentionAdded, amount: FuelRules.retentionCurve, key: CheckIns.retentionKey(post), now: now,
                                    postID: id, periodKey: week, note: "Retention · \(post.title)", into: &data) {
            events.append(e)
        }
        if r.skipRate != nil, CheckIns.upkeepLeft(now: now, data: data) >= FuelRules.skipRate,
           let e = FuelLedger.award(.retentionAdded, amount: FuelRules.skipRate, key: CheckIns.skipKey(post), now: now,
                                    postID: id, periodKey: week, note: "Skip rate · \(post.title)", into: &data) {
            events.append(e)
        }
        return events
    }

    /// Saves skip rate (0–100) on the post's retention record, creating one if needed. Keeps any curve.
    @discardableResult
    func setSkipRate(_ id: UUID, _ skipRate: Double, data: inout PostloreData) -> [FuelEvent] {
        guard let i = data.posts.firstIndex(where: { $0.id == id }) else { return [] }
        if var r = data.posts[i].retention {
            r.skipRate = min(100, max(0, skipRate))
            data.posts[i].retention = r
        } else {
            data.posts[i].retention = RetentionCurve(points: [], source: .manual, recordedAt: clock.now,
                                                     durationSeconds: Double(max(1, data.posts[i].durationSeconds)), skipRate: skipRate)
        }
        return awardRetention(id, data: &data)
    }

    func deletePost(_ id: UUID, data: inout PostloreData) {
        data.posts.removeAll { $0.id == id }
        data.quests.removeAll { $0.sourcePostID == id && $0.status == .suggested }
        data.attempts.removeAll { $0.postID == id }
    }

    // MARK: Recaps

    func refreshRecaps(_ data: inout PostloreData) {
        let now = clock.now
        for post in data.postsByDate where post.recap == nil && Analytics.isRecapEligible(post, now: now, config: config) {
            computeRecap(for: post.id, data: &data, isUpdate: false)
        }
    }

    /// Recomputes a recap with newer numbers. The change is explicit: revision and previous outcome are kept.
    func updateRecap(for id: UUID, data: inout PostloreData) {
        computeRecap(for: id, data: &data, isUpdate: true)
    }

    private func computeRecap(for id: UUID, data: inout PostloreData, isUpdate: Bool) {
        guard let i = data.posts.firstIndex(where: { $0.id == id }) else { return }
        let post = data.posts[i]
        guard let result = LoreClassifier.classify(post: post, history: data.posts, goal: data.profile.goal, config: config),
              let snapshot = post.snapshots.first(where: { $0.id == result.snapshotID }) else { return }
        let signals = PostSignals.compute(for: post, snapshot: snapshot, history: data.posts, config: config)
        let rec = QuestEngine.recommend(outcome: result.outcome, input: result.input, signals: signals, profile: data.profile)

        // Keep a quest the creator already acted on; replace an untouched suggestion.
        var questID: UUID?
        if let existing = data.quest(post.recap?.questID), existing.status != .suggested {
            questID = existing.id
        } else {
            data.quests.removeAll { $0.sourcePostID == id && $0.status == .suggested }
            let quest = Quest(templateID: rec.templateID, sourcePostID: id, createdAt: clock.now, motivation: rec.motivation,
                              evidence: rec.evidence, compareMetric: rec.compareMetric)
            data.quests.append(quest)
            questID = quest.id
        }

        let old = post.recap
        data.posts[i].recap = RecapRecord(
            computedAt: clock.now, snapshotID: result.snapshotID, input: result.input, outcome: result.outcome,
            thresholds: config.thresholds, questID: questID,
            revision: isUpdate ? (old?.revision ?? 0) + 1 : 1,
            previousOutcome: isUpdate ? old?.outcome : nil,
            goal: data.profile.goal)
    }

    // MARK: Quests

    /// Only one active quest. Accepting another replaces the current one.
    func acceptQuest(_ id: UUID, data: inout PostloreData) {
        guard let i = data.quests.firstIndex(where: { $0.id == id }),
              data.quests[i].status == .suggested || data.quests[i].status == .replaced else { return }
        for j in data.quests.indices where data.quests[j].status == .accepted {
            data.quests[j].status = .replaced
        }
        data.quests[i].status = .accepted
        data.quests[i].acceptedAt = clock.now
    }

    func canAttempt(_ quest: Quest, with post: Post, data: PostloreData) -> Bool {
        guard quest.status == .accepted, data.attempt(forPost: post.id) == nil else { return false }
        guard let source = data.post(quest.sourcePostID) else { return true }
        return post.publishedAt > source.publishedAt
    }

    /// Records whether the creator tried the quest on a later post. Trying earns Fuel once per quest,
    /// whatever the results. Opening a quest earns nothing.
    @discardableResult
    func recordAttempt(questID: UUID, postID: UUID, tried: Bool, data: inout PostloreData) -> FuelEvent? {
        guard let qi = data.quests.firstIndex(where: { $0.id == questID }), let post = data.post(postID),
              canAttempt(data.quests[qi], with: post, data: data) else { return nil }
        data.attempts.append(QuestAttempt(questID: questID, postID: postID, tried: tried, recordedAt: clock.now))
        guard tried else { return nil }
        data.quests[qi].status = .attempted
        return FuelLedger.award(.questAttempted, amount: FuelRules.questAttempted, key: "quest:\(questID)", now: clock.now,
                                postID: postID, questID: questID, note: QuestLibrary.template(data.quests[qi].templateID).title, into: &data)
    }
}
