import Foundation

/// Validated input for creating or editing a post.
struct PostInput: Equatable {
    var title: String
    var publishedAt: Date
    var url: String?
    var durationSeconds: Int
    var metrics: PostMetrics
}

/// All state transitions go through here, so the demo seed, the UI, and the tests share one rule set.
struct PostloreEngine {
    var config = PostloreConfig.standard
    var clock: AppClock

    struct AddResult {
        let post: Post
        let fuel: [FuelEvent]
    }

    // MARK: Posts

    @discardableResult
    func addPost(_ input: PostInput, source: DataSource, questTried: Bool?, to data: inout PostloreData) -> AddResult {
        let now = clock.now
        refreshRecaps(&data)

        let snapshot = MetricSnapshot(recordedAt: now, metrics: input.metrics, source: source)
        let post = Post(title: input.title, publishedAt: input.publishedAt, url: input.url, durationSeconds: input.durationSeconds,
                        snapshots: [snapshot], source: source, createdAt: now,
                        fingerprint: Post.fingerprint(title: input.title, publishedAt: input.publishedAt, url: input.url))
        let prior = data.posts.filter { $0.publishedAt < post.publishedAt }.max { $0.publishedAt < $1.publishedAt }
        data.posts.append(post)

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

    /// Removes the post. Earned Fuel stays (the ledger is append-only), and the fingerprint
    /// stays in the ledger, so re-adding the same video earns nothing new.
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
            previousOutcome: isUpdate ? old?.outcome : nil)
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
