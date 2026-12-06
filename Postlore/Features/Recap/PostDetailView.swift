import SwiftUI
import Charts

/// One post's analytics. The recap when it's ready, otherwise the same dashboard in its pending state.
struct PostDetailView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let postID: UUID
    @State private var confirmDelete = false

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                BackPill { dismiss() }
                Spacer()
                if model.data.post(postID) != nil {
                    Menu {
                        ForEach([PostEditMode.reading, .correction, .details], id: \.self) { mode in
                            Button { model.sheet = .editPost(postID, mode) } label: { Label(mode.title, systemImage: mode.symbol) }
                        }
                        Divider()
                        Button(role: .destructive) { confirmDelete = true } label: { Label("Delete post", systemImage: "trash") }
                    } label: {
                        HStack(spacing: 5) {
                            Text("Update")
                            Image(systemName: "chevron.down").font(.system(size: 12, weight: .heavy))
                        }
                        .font(.label(.subheadline)).foregroundStyle(PL.ink)
                        .padding(.horizontal, 14).frame(minHeight: 40)
                        .background(Capsule().fill(Color.white))
                        .overlay(Capsule().strokeBorder(PL.whiteLip, lineWidth: 1.5))
                    }
                    .accessibilityLabel("Update or delete this post")
                }
            }
            .padding(.horizontal, Space.margin)
            .padding(.vertical, 6)

            if let post = model.data.post(postID) {
                PostDashboard(post: post, recap: model.recap(for: postID))
            } else {
                Spacer()
            }
        }
        .background(StarCanvas())
        .toolbar(.hidden, for: .navigationBar)
        .chunkyConfirm($confirmDelete, title: "Delete this post?",
                       message: "Its numbers and recap will be removed. Fuel you've earned stays.",
                       confirm: "Delete post") {
            model.deletePost(postID)
            dismiss()
        }
    }
}

/// A scene framed as a chunk: clipped art, tonal rim, raised lip.
struct SceneFrame<Content: View>: View {
    let outcome: RecapOutcome?
    var radius: CGFloat = 30
    @ViewBuilder var content: Content

    var body: some View {
        let st = SceneStyle.forOutcome(outcome)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .clipShape(shape)
            .overlay(shape.strokeBorder(st.ground, lineWidth: 2))
            .background(shape.fill(st.ground).offset(y: 6))
            .padding(.bottom, 6)
    }
}

// MARK: - Dashboard

/// Reading order: which post → how it did against your usual → the chart → what's behind it →
/// one observation and the next experiment → details on demand.
struct PostDashboard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let post: Post
    let recap: RecapPresentation?

    @State private var chartMetric: CompareMetric?
    @State private var acceptedTick = false

    private var snapshot: MetricSnapshot? {
        if let recap { return post.snapshots.first { $0.id == recap.record.snapshotID } ?? post.latestSnapshot }
        return post.latestSnapshot
    }

    private var signals: PostSignals? {
        if let recap { return recap.signals }
        guard let snapshot else { return nil }
        return PostSignals.compute(for: post, snapshot: snapshot, history: model.data.posts, config: model.config)
    }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    VStack(alignment: .leading, spacing: 12) {
                        PostIdentity(post: post)
                        LoreBand(post: post, recap: recap)
                        if post.recapIsOutdated { outdatedRow }
                        if let ready = model.checkInReady(post) { checkInRow(ready) }
                        if let auto = ReadingCheck.usefulPublicReadings(post).last, auto.recordedAt > (post.latestSnapshot?.recordedAt ?? .distantPast) {
                            nowRow(auto)
                        }
                    }
                    if let signals {
                        headline(signals).id("usual")
                        PostPerformanceChart(post: post, snapshot: snapshot, signals: signals, metric: $chartMetric).id("chart")
                        if let snapshot { PostBreakdown(post: post, snapshot: snapshot, signals: signals).id("breakdown") }
                        RetentionSection(post: post).id("retention")
                    } else {
                        noNumbers
                    }
                    if let recap { nextStep(recap).id("move") }
                    if let t = post.transcript, !t.lines.isEmpty { TranscriptSection(transcript: t, post: post).id("transcript") }
                    details.id("details")
                }
                .foregroundStyle(PL.ink)
                .padding(.horizontal, Space.margin)
                .padding(.top, 4)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .debugScroll(proxy)
        }
        .sensoryFeedback(.success, trigger: acceptedTick)
    }

    /// The latest automatic check, when it's newer than the numbers the dashboard is built on.
    private func nowRow(_ auto: PublicReading) -> some View {
        let every = PublicRefresh.interval(forAge: model.now.timeIntervalSince(post.publishedAt))
        let cadence = every < 86_400 ? "every \(Int(every / 3600)) hours" : (every == 86_400 ? "daily" : "every \(Int(every / 86_400)) days")
        return HStack(spacing: 8) {
            Image(systemName: "arrow.triangle.2.circlepath").font(.footnote.weight(.bold)).foregroundStyle(PL.violet)
            VStack(alignment: .leading, spacing: 1) {
                Text("Now \(Fmt.count(auto.views)) views\(auto.likes.map { " · \(Fmt.count($0)) likes" } ?? "")").font(.label(.footnote))
                Text("Checked \(Fmt.relative(auto.recordedAt, now: model.now)) · public counts update \(cadence) at this age")
                    .font(.copy(.caption2)).foregroundStyle(PL.inkSoft)
            }
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
        .accessibilityElement(children: .combine)
    }

    // MARK: Headline metrics

    private func headline(_ signals: PostSignals) -> some View {
        let tiles = Self.headlineMetrics(signals: signals, goal: recap?.record.goal ?? model.profile.goal)
        let baselineCount = tiles.compactMap { signals[$0]?.baselineCount }.max() ?? 0
        let anyBaseline = tiles.contains { signals[$0]?.hasBaseline == true }
        let hours = snapshot.map { Int((Analytics.age(of: $0, in: post) / 3600).rounded()) } ?? 0
        return VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: anyBaseline ? "Vs your usual" : "So far", term: .typical) {
                Text(anyBaseline ? "Median of \(baselineCount) posts · at \(Self.ageLabel(hours))" : "At \(Self.ageLabel(hours)) · usual needs 3 earlier posts")
                    .font(.copy(.caption)).foregroundStyle(PL.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
            }
            KPIGrid {
                ForEach(tiles, id: \.self) { m in
                    if let c = signals[m] {
                        let change = c.hasBaseline ? Fmt.change(c).map { ($0, (c.ratio ?? 1) >= 1 || (c.deltaPoints ?? 0) > 0) } : nil
                        KPITile(label: m.shortLabel, value: .value(Fmt.value(c.current, for: m)),
                                change: change,
                                caption: c.hasBaseline ? c.baseline.map { "usual \(Fmt.value($0, for: m))" } : (anyBaseline ? "No usual yet" : nil),
                                selected: (chartMetric ?? tiles.first) == m) {
                            withAnimation(.snappy(duration: 0.25)) { chartMetric = m }
                        }
                    }
                }
            }
        }
    }

    static func tileMetrics(signals: PostSignals, goal: CreatorGoal) -> [CompareMetric] {
        let goalMetric: CompareMetric = switch goal {
        case .growFollowers: .followersPerView
        case .buildCredibility: .savesSharesPerView
        case .driveSales: signals[.salesPerView] != nil ? .salesPerView : .clicksPerView
        }
        let order: [CompareMetric] = [.views, goalMetric, .completionRate, .averageWatch, .savesSharesPerView, .followersPerView, .commentsPerView, .clicksPerView, .salesPerView]
        var seen = Set<CompareMetric>()
        return order.filter { signals[$0] != nil && seen.insert($0).inserted }
    }

    /// The four headline tiles: views, the goal measure, how people watched, and one more interaction rate.
    static func headlineMetrics(signals: PostSignals, goal: CreatorGoal) -> [CompareMetric] {
        let all = tileMetrics(signals: signals, goal: goal)
        var out = Array(all.prefix(2))
        if let watch = all.first(where: { $0 == .completionRate || $0 == .averageWatch }) { out.append(watch) }
        if let extra = all.first(where: { !out.contains($0) && $0 != .averageWatch && $0 != .completionRate }) { out.append(extra) }
        return out
    }

    static func ageLabel(_ hours: Int) -> String {
        hours < 48 ? "\(hours)h" : "day \(Int((Double(hours) / 24).rounded()))"
    }

    private var noNumbers: some View {
        Surface {
            Text("No numbers yet").font(.label(.body))
            Text("Add views from TikTok Studio to see how this post compares.").font(.copy(.footnote)).foregroundStyle(PL.inkSoft).padding(.top, 2)
            Button("Add numbers") { model.sheet = .editPost(post.id, .reading) }
                .buttonStyle(ChunkyButtonStyle(tone: .lime, fullWidth: false, compact: true)).padding(.top, 10)
        }
    }

    private var outdatedRow: some View {
        HStack(spacing: 10) {
            Image(systemName: "arrow.triangle.2.circlepath").foregroundStyle(PL.violet)
            Text("Newer numbers added").font(.label(.footnote))
            Spacer()
            Button("Update recap") { withAnimation { model.updateRecap(post.id) } }
                .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
        .accessibilityElement(children: .combine)
        .accessibilityHint("The recap stays as it was until you update it")
    }

    private func checkInRow(_ ready: CheckIns.Ready) -> some View {
        HStack(spacing: 10) {
            Text("+\(ready.amount)").font(.number(.footnote)).monospacedDigit()
                .frame(minWidth: 36, minHeight: 24).background(Capsule().fill(PL.sun))
            VStack(alignment: .leading, spacing: 1) {
                Text("\(ready.milestone.label) check-in ready").font(.label(.footnote))
                Text("Fresh TikTok Studio numbers sharpen this post's insights").font(.copy(.caption2)).foregroundStyle(PL.inkSoft)
            }
            Spacer(minLength: 6)
            Button("Check in") { model.sheet = .editPost(post.id, .reading) }
                .buttonStyle(ChunkyButtonStyle(tone: .lime, fullWidth: false, compact: true))
        }
        .padding(.horizontal, 12).padding(.vertical, 8)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens Add newer numbers")
    }

    // MARK: Insight and next experiment

    @ViewBuilder private func nextStep(_ recap: RecapPresentation) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Insight")
            Surface(padding: 0) {
                let line = Self.insightLine(recap)
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .top, spacing: 6) {
                        Text(line.text).font(.label(.subheadline)).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        if let term = line.term { MetricInfoButton(term: term) }
                    }
                    if let tip = recap.notes.lazy.compactMap(\.suggestion).first {
                        Text(tip).font(.copy(.footnote)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
                    }
                }
                .padding(14)
                if let c = recap.checkIn {
                    Hairline()
                    checkIn(c).padding(14)
                }
                if let quest = recap.quest {
                    Hairline()
                    experiment(quest).padding(14)
                }
            }
        }
    }

    /// One sentence that adds to the tiles instead of repeating them: the measure that moved most.
    static func insightLine(_ recap: RecapPresentation) -> (text: String, term: MetricTerm?) {
        // Only measures this page shows; clicks and sales only count for a sales goal.
        let goal = recap.record.goal ?? .growFollowers
        let shown = Set(tileMetrics(signals: recap.signals, goal: goal).filter { goal == .driveSales || ($0 != .clicksPerView && $0 != .salesPerView) })
        let movers: [(MetricComparison, Double)] = recap.signals.comparisons.values.filter { $0.hasBaseline && shown.contains($0.metric) }.compactMap { c in
            if let pts = c.deltaPoints { return (c, abs(pts) / 50) }   // 10 pts weighs like a 20% change
            guard let r = c.ratio else { return nil }
            return (c, abs(r - 1))
        }
        guard let top = movers.max(by: { $0.1 < $1.1 }) else {
            let note = recap.notes.first
            return (note?.observation ?? "Too little history to compare yet.", note?.term)
        }
        if top.1 < 0.1 { return ("Everything landed within 10% of your usual.", .typical) }
        let c = top.0
        let up = (c.ratio ?? 1) >= 1 || (c.deltaPoints ?? 0) > 0
        let size: String = {
            if let pts = c.deltaPoints { return "\(Int(abs(pts).rounded())) pts" }
            return Fmt.percent(abs((c.ratio ?? 1) - 1))
        }()
        return ("\(c.metric.title) moved most: \(size) \(up ? "above" : "below") your usual.", MetricTerm.forCompare(c.metric))
    }

    private func checkIn(_ c: RecapPresentation.CheckIn) -> some View {
        let title = QuestLibrary.template(c.quest.templateID).title
        return HStack(alignment: .center, spacing: 10) {
            Image(systemName: c.tried ? "checkmark.seal.fill" : "minus.circle").foregroundStyle(c.tried ? PL.violet : PL.inkFaint)
            VStack(alignment: .leading, spacing: 2) {
                Text(c.tried ? "Tried “\(title)”" : "Skipped “\(title)”").font(.label(.footnote)).lineLimit(1)
                if c.tried, let before = c.before, let after = c.after {
                    Text("\(c.metric.title): \(Fmt.value(after, for: c.metric)) vs \(Fmt.value(before, for: c.metric)) on the source post")
                        .font(.copy(.caption)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
                } else if c.tried {
                    Text("\(c.metric.title) isn't on both posts yet.").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                }
            }
            Spacer(minLength: 4)
            if c.tried, let before = c.before, let after = c.after, before > 0 {
                let r = after / before
                DeltaChip(text: Fmt.multiplier(r), up: r >= 1, neutral: abs(r - 1) < 0.1)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func experiment(_ quest: Quest) -> some View {
        let t = QuestLibrary.template(quest.templateID)
        let replacing = model.data.activeQuest.flatMap { $0.id == quest.id ? nil : QuestLibrary.template($0.templateID).title }
        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "flask.fill").font(.caption).foregroundStyle(PL.violet)
                Text("Next experiment").font(.label(.caption)).foregroundStyle(PL.violet)
                Spacer()
                switch quest.status {
                case .accepted: statusChip("Active")
                case .attempted: statusChip("Tried")
                default: EmptyView()
                }
            }
            Text(t.title).font(.display(.headline))
            Text(t.action).font(.copy(.footnote)).foregroundStyle(PL.ink.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
            if [.clearerFirstLine, .problemOpening, .payoffFirst].contains(quest.templateID), let opening = post.transcript?.opening() {
                Text("You opened with “\(opening.text)”")
                    .font(.copy(.footnote)).italic().foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Text("Measure: \(quest.compareMetric.title.lowercased())").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
            HStack(spacing: 8) {
                if quest.status == .suggested || quest.status == .replaced {
                    Button("Accept") {
                        withAnimation(.snappy) { model.acceptQuest(quest.id) }
                        acceptedTick.toggle()
                    }
                    .buttonStyle(ChunkyButtonStyle(tone: .lime, fullWidth: false, compact: true))
                }
                Button("See example") { model.sheet = .quest(quest.id) }
                    .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
            }
            .padding(.top, 2)
            if let replacing, quest.status == .suggested || quest.status == .replaced {
                Text("Replaces “\(replacing)”").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
            }
        }
    }

    private func statusChip(_ text: String) -> some View {
        Text(text).font(.system(.caption, design: .rounded, weight: .heavy)).foregroundStyle(PL.violet)
            .padding(.horizontal, 8).padding(.vertical, 2)
            .background(Capsule().fill(PL.lavenderSoft))
    }

    // MARK: Details

    private var details: some View {
        Surface(padding: 0) {
            DisclosureRow(title: "All numbers", trailing: snapshot.map { "Read at \(Self.ageLabel(Int((Analytics.age(of: $0, in: post) / 3600).rounded())))" }) {
                AllNumbersGrid(post: post, snapshot: snapshot)
            }
            .padding(.horizontal, 14)
            Hairline()
            DisclosureRow(title: "Readings", trailing: "\(post.snapshots.count)") {
                ReadingsList(post: post)
            }
            .padding(.horizontal, 14)
            if let recap {
                Hairline()
                DisclosureRow(title: "How this was judged") { method(recap) }
                    .padding(.horizontal, 14)
            }
        }
    }

    private func method(_ recap: RecapPresentation) -> some View {
        let t = recap.record.thresholds
        let input = recap.input
        return VStack(alignment: .leading, spacing: 8) {
            row("Measure", input.metric.title)
            row("This post", Fmt.value(input.currentValue, for: input.metric))
            row("Your usual", input.baselineValue.map { Fmt.value($0, for: input.metric) } ?? "—")
            row("Based on", "\(InsightsEngine.posts(input.baselineCount)) before this one")
            row("Scale", "Eclipse < \(Fmt.multiplier(t.orbitFloor)) · Galaxy ≥ \(Fmt.multiplier(t.galaxyFloor)) · Supernova ≥ \(Fmt.multiplier(t.supernovaFloor))")
            if let note = input.fallbackNote { Text(note).font(.copy(.caption)).foregroundStyle(PL.inkSoft) }
            if let proxy = input.metric.proxyNote { Text(proxy).font(.copy(.caption)).foregroundStyle(PL.inkSoft) }
            if input.comparableSnapshotCount < input.baselineCount {
                Text("\(input.baselineCount - input.comparableSnapshotCount) of those were read at a different age.").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
            }
            if let g = recap.record.goal, g != model.profile.goal {
                Text("Judged when your goal was “\(g.title)”.").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
            }
            Text("Saved \(Fmt.dayTime(recap.record.computedAt, tz: model.profile.schedule.timeZone)). It only changes when you update it.")
                .font(.copy(.caption)).foregroundStyle(PL.inkSoft)
        }
    }

    private func row(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label).font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
            Spacer(minLength: 10)
            Text(value).font(.label(.footnote)).multilineTextAlignment(.trailing).monospacedDigit()
        }
    }
}

// MARK: - Identity

struct PostIdentity: View {
    @Environment(AppModel.self) private var model
    let post: Post

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            PostCover(post: post, width: 58, avatar: model.profile.avatar)
            VStack(alignment: .leading, spacing: 4) {
                Text(post.title).font(.display(.headline)).lineLimit(2)
                Text(meta).font(.copy(.caption)).foregroundStyle(PL.inkSoft).lineLimit(1).minimumScaleFactor(0.85)
                HStack(spacing: 10) {
                    if let url = post.url.flatMap(URL.init(string:)) {
                        Link(destination: url) {
                            Label("TikTok", systemImage: "arrow.up.right").font(.label(.caption)).labelStyle(TightLabel())
                        }
                        .tint(PL.violet)
                    } else if post.needsLink {
                        Button { model.sheet = .editPost(post.id, .details) } label: {
                            Label("Add link", systemImage: "link.badge.plus").font(.label(.caption)).labelStyle(TightLabel())
                        }
                        .buttonStyle(.plain).foregroundStyle(PL.violet)
                    }
                    if post.source == .sample { Text("Sample").font(.label(.caption)).foregroundStyle(PL.inkSoft) }
                }
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .combine)
    }

    private var meta: String {
        [Fmt.day(post.publishedAt, tz: model.profile.schedule.timeZone), Fmt.seconds(Double(post.durationSeconds)), post.format?.title, post.topic?.nilIfBlank]
            .compactMap { $0 }.joined(separator: " · ")
    }
}

// MARK: - Lore band

/// The Lore State in one slim band, with the co-pilot reacting. Supports the numbers; doesn't push them down.
struct LoreBand: View {
    @Environment(AppModel.self) private var model
    let post: Post
    let recap: RecapPresentation?

    var body: some View {
        let outcome = recap?.record.outcome
        let style = SceneStyle.forOutcome(outcome)
        ZStack(alignment: .leading) {
            AvatarScene(avatar: model.profile.avatar, outcome: outcome, characterHeight: 0.98, groundLevel: 0.97,
                        horizontalPosition: 0.84, kindOverride: recap == nil ? .fresh : nil, motifAnchor: CGPoint(x: 0.62, y: 0.3))
            // Keeps the state word legible over clouds and planets.
            LinearGradient(colors: [style.skyTop.opacity(0.95), style.skyTop.opacity(0.6), .clear], startPoint: .leading, endPoint: .trailing)
                .frame(maxWidth: .infinity)
                .padding(.trailing, 90)
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Text(word).font(.system(.title2, design: .rounded, weight: .black))
                    MetricInfoButton(term: .loreState, tint: style.onSky.opacity(0.85))
                }
                Text(line).font(.label(.caption)).opacity(0.92).lineLimit(2).fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(style.onSky)
            .padding(.leading, 16)
            .padding(.trailing, 110)
        }
        .frame(height: 92)
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(word). \(line)")
    }

    private var word: String {
        guard let recap else { return "Recap \(Fmt.relative(Analytics.recapAvailableAt(post, config: model.config), now: model.now))" }
        switch recap.record.outcome {
        case .state(let s): return s.title
        case .learningBaseline: return "Learning"
        case .insufficientData: return "Uncharted"
        }
    }

    private var line: String {
        guard let recap else { return "Posts are compared at 24 hours" }
        let input = recap.input
        switch recap.record.outcome {
        case .state:
            let base = input.ratio.map { "\(Fmt.multiplier($0)) your usual \(input.metric.shortTitle)" } ?? input.metric.title
            if let prev = recap.record.previousOutcome { return base + " · was \(prev.label)" }
            return base
        case .learningBaseline(let have, let need):
            return "\(have) of \(need) earlier posts needed for a Lore State"
        case .insufficientData:
            return "Earlier posts had zero for this measure"
        }
    }
}

// MARK: - Chart

private enum ChartMode: Hashable { case posts, growth }
private enum GrowthView: Hashable { case total, gain }

/// Counts that build up over a post's life. Charted as cumulative totals or as gains between readings.
enum GrowthMetric: String, CaseIterable, Identifiable {
    case views, likes, comments, shares, saves, followers
    var id: String { rawValue }
    var title: String {
        switch self {
        case .views: "Views"
        case .likes: "Likes"
        case .comments: "Comments"
        case .shares: "Shares"
        case .saves: "Saves"
        case .followers: "Follows"
        }
    }
    /// The same count from an automatic public check. Follows aren't public.
    func publicValue(_ r: PublicReading) -> Int? {
        switch self {
        case .views: r.views
        case .likes: r.likes
        case .comments: r.comments
        case .shares: r.shares
        case .saves: r.saves
        case .followers: nil
        }
    }
    func value(_ m: PostMetrics) -> Int? {
        switch self {
        case .views: m.views
        case .likes: m.likes
        case .comments: m.comments
        case .shares: m.shares
        case .saves: m.saves
        case .followers: m.followersGained
        }
    }
}

struct PostPerformanceChart: View {
    @Environment(AppModel.self) private var model
    let post: Post
    let snapshot: MetricSnapshot?
    let signals: PostSignals
    @Binding var metric: CompareMetric?

    @State private var mode: ChartMode = .posts
    @State private var growthMetric: GrowthMetric = .views
    @State private var growthView: GrowthView = .total
    @State private var selectedKey: String?
    @State private var selectedAge: Double?

    var body: some View {
        let tiles = PostDashboard.tileMetrics(signals: signals, goal: post.recap?.goal ?? model.profile.goal)
        let current = metric ?? tiles.first ?? .views
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                SectionTitle("Performance")
                PillSegments(options: [(ChartMode.posts, "Vs your posts"), (.growth, "Over time")], selection: $mode)
                    .frame(width: 210)
            }
            Surface {
                switch mode {
                case .posts:
                    MetricChips(options: tiles.map { ($0, $0.shortLabel) }, selection: Binding(get: { current }, set: { metric = $0 }))
                        .padding(.bottom, 10)
                    comparison(current)
                case .growth:
                    growth
                }
            }
        }
        .onChange(of: mode) { selectedKey = nil; selectedAge = nil }
        #if DEBUG
        .onAppear {
            // Visual QA: `-PLChart growth` or `-PLChart gain` opens the over-time view.
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-PLChart"), i + 1 < args.count {
                mode = .growth
                if args[i + 1] == "gain" { growthView = .gain }
            }
        }
        #endif
        .onChange(of: metric) { selectedKey = nil }
    }

    // MARK: Vs your posts

    private struct Bar: Identifiable {
        let index: Int
        let post: Post
        let value: Double
        let isCurrent: Bool
        var id: Int { index }
        /// Categorical x value, so bars get even widths whatever the dates.
        var key: String { "\(index)" }
    }

    private func bars(_ m: CompareMetric) -> [Bar] {
        guard let snapshot else { return [] }
        let age = Analytics.age(of: snapshot, in: post)
        let minViews = model.config.minimumViewsForRates
        let samples = Analytics.baselineSamples(for: post, history: model.data.posts, age: age, config: model.config) {
            Analytics.value(m, in: $0, minViews: minViews)
        }
        var items: [(Post, Double, Bool)] = samples.compactMap { s in model.data.post(s.postID).map { ($0, s.value, false) } }
        if let v = Analytics.value(m, in: snapshot.metrics, minViews: minViews) { items.append((post, v, true)) }
        items.sort { $0.0.publishedAt < $1.0.publishedAt }
        return items.enumerated().map { Bar(index: $0.offset, post: $0.element.0, value: $0.element.1, isCurrent: $0.element.2) }
    }

    @ViewBuilder private func comparison(_ m: CompareMetric) -> some View {
        let data = bars(m)
        let c = signals[m]
        let usual = c?.hasBaseline == true ? c?.baseline : nil
        if data.count < 2 {
            Text("No earlier posts with \(m.shortLabel.lowercased()) yet. This one sets the starting point.")
                .font(.copy(.footnote)).foregroundStyle(PL.inkSoft).padding(.vertical, 6)
        } else {
            let focus = selectedKey.flatMap { k in data.first { $0.key == k } } ?? data.first { $0.isCurrent }
            comparisonCallout(focus, data: data, m: m, usual: usual)
                .frame(minHeight: 40, alignment: .topLeading)
                .padding(.bottom, 6)
            Chart {
                ForEach(data) { b in
                    BarMark(x: .value("Post", b.key), y: .value(m.shortLabel, b.value), width: .ratio(0.72))
                        .foregroundStyle(b.isCurrent ? PL.violet : (focus?.index == b.index ? PL.lavenderLip : PL.lavender))
                        .cornerRadius(4)
                }
                if let usual {
                    RuleMark(y: .value("Usual", usual))
                        .foregroundStyle(PL.ink.opacity(0.6))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, lineCap: .round, dash: [3, 4]))
                        .annotation(position: .top, alignment: .leading, spacing: 2) {
                            Text("Usual \(Fmt.value(usual, for: m))").font(.label(.caption2)).foregroundStyle(PL.inkSoft)
                        }
                }
            }
            .chartXSelection(value: $selectedKey)
            .chartXScale(domain: data.map(\.key))
            .chartXAxis(.hidden)
            .chartYAxis {
                AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { v in
                    AxisGridLine().foregroundStyle(PL.hairline)
                    AxisValueLabel { if let d = v.as(Double.self) { Text(Fmt.value(d, for: m)) } }
                        .font(.system(.caption2, design: .rounded, weight: .bold))
                }
            }
            .frame(height: 170)
            .locksPaging()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(accessibility(data, m: m, usual: usual))
            HStack {
                Text("Older").font(.copy(.caption2)).foregroundStyle(PL.inkFaint)
                Spacer()
                Text("This post").font(.label(.caption2)).foregroundStyle(PL.violet)
            }
            .padding(.top, 4)
            .accessibilityHidden(true)
        }
    }

    private func comparisonCallout(_ focus: Bar?, data: [Bar], m: CompareMetric, usual: Double?) -> some View {
        let sorted = data.sorted { $0.value > $1.value }
        let rank = focus.flatMap { f in sorted.firstIndex { $0.index == f.index } }.map { $0 + 1 }
        return HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 2) {
                Text(focus?.isCurrent == true ? "This post" : (focus?.post.title ?? "")).font(.label(.subheadline)).lineLimit(1)
                HStack(spacing: 6) {
                    if let focus { Text(Fmt.value(focus.value, for: m)).font(.number(.subheadline)).monospacedDigit() }
                    if let rank { Text("#\(rank) of \(data.count)").font(.copy(.caption)).foregroundStyle(PL.inkSoft) }
                    if let focus, let usual, usual > 0 {
                        let r = focus.value / usual
                        DeltaChip(text: Fmt.multiplier(r) + " usual", up: r >= 1, neutral: abs(r - 1) < 0.1)
                    }
                }
            }
            Spacer(minLength: 6)
            if let focus, !focus.isCurrent {
                Button { openPost(focus.post.id) } label: {
                    Text("Open").font(.label(.footnote)).foregroundStyle(PL.violet)
                        .padding(.horizontal, 12).frame(minHeight: 32)
                        .background(Capsule().fill(PL.lavenderSoft))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func openPost(_ id: UUID) {
        switch model.tab {
        case .home: model.homePath.append(.post(id))
        case .journey: model.journeyPath.append(.post(id))
        default: model.postsPath.append(.post(id))
        }
    }

    private func accessibility(_ data: [Bar], m: CompareMetric, usual: Double?) -> String {
        let me = data.first { $0.isCurrent }
        var s = "\(m.title) for this post and \(data.count - 1) earlier posts."
        if let me { s += " This post: \(Fmt.value(me.value, for: m))." }
        if let usual { s += " Usual: \(Fmt.value(usual, for: m))." }
        return s
    }

    // MARK: Over time

    private struct Reading: Identifiable {
        let id: UUID
        let recordedAt: Date
        let ageDays: Double
        let total: Int
        let gain: Int
        /// Read automatically from TikTok's public page rather than entered or imported.
        let automatic: Bool
        let label: String
    }

    /// Full readings and automatic public checks on one timeline. Follows only come from full readings.
    private func readings(_ g: GrowthMetric) -> [Reading] {
        var points: [(id: UUID, at: Date, value: Int, automatic: Bool, label: String)] = post.snapshots.compactMap { s in
            g.value(s.metrics).map { (s.id, s.recordedAt, $0, false, s.source.label + (s.correctedAt == nil ? "" : " · corrected")) }
        }
        // Exact readings win: automatic ones that only repeat or undercut them are left out.
        for r in ReadingCheck.usefulPublicReadings(post) {
            if let v = g.publicValue(r) { points.append((r.id, r.recordedAt, v, true, "Checked automatically")) }
        }
        points.sort { $0.at < $1.at }
        var out: [Reading] = []
        var previous: Int? = nil
        for p in points {
            // The first reading's gain is everything since posting.
            out.append(Reading(id: p.id, recordedAt: p.at, ageDays: max(0, p.at.timeIntervalSince(post.publishedAt)) / 86_400,
                               total: p.value, gain: p.value - (previous ?? 0), automatic: p.automatic, label: p.label))
            previous = p.value
        }
        return out
    }

    @ViewBuilder private var growth: some View {
        let available = GrowthMetric.allCases.filter { g in
            post.snapshots.contains { g.value($0.metrics) != nil } || (post.publicReadings ?? []).contains { g.publicValue($0) != nil }
        }
        let g = available.contains(growthMetric) ? growthMetric : .views
        let data = readings(g)
        VStack(alignment: .leading, spacing: 10) {
            MetricChips(options: available.map { ($0, $0.title) }, selection: $growthMetric)
            PillSegments(options: [(GrowthView.total, "Total"), (.gain, "Gain per reading")], selection: $growthView)
            if data.count < 2 {
                VStack(alignment: .leading, spacing: 8) {
                    if let only = data.first {
                        Text("\(Fmt.count(only.total)) \(g.title.lowercased()) at \(PostDashboard.ageLabel(Int((only.ageDays * 24).rounded())))")
                            .font(.label(.subheadline))
                    }
                    Text("One reading so far. Add newer numbers later to see how it grows.")
                        .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                    Button("Add newer numbers") { model.sheet = .editPost(post.id, .reading) }
                        .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
                }
                .padding(.vertical, 4)
            } else {
                let focus = selectedAge.flatMap { a in data.min { abs($0.ageDays - a) < abs($1.ageDays - a) } } ?? data.last
                growthCallout(focus, g: g)
                    .frame(minHeight: 40, alignment: .topLeading)
                Chart {
                    ForEach(data) { r in
                        switch growthView {
                        case .total:
                            LineMark(x: .value("Days after posting", r.ageDays), y: .value(g.title, r.total))
                                .foregroundStyle(PL.violet)
                                .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                                .interpolationMethod(.linear)
                            if r.automatic && focus?.id != r.id {
                                // Automatic checks: small dots, so your own readings stand out.
                                PointMark(x: .value("Days after posting", r.ageDays), y: .value(g.title, r.total))
                                    .foregroundStyle(PL.lavenderLip)
                                    .symbolSize(18)
                            } else {
                                PointMark(x: .value("Days after posting", r.ageDays), y: .value(g.title, r.total))
                                    .foregroundStyle(focus?.id == r.id ? PL.violet : Color.white)
                                    .symbolSize(focus?.id == r.id ? 90 : 50)
                                PointMark(x: .value("Days after posting", r.ageDays), y: .value(g.title, r.total))
                                    .symbol(Circle().strokeBorder(lineWidth: 2))
                                    .foregroundStyle(PL.violet)
                                    .symbolSize(focus?.id == r.id ? 90 : 50)
                            }
                        case .gain:
                            BarMark(x: .value("Days after posting", r.ageDays), y: .value("Gain", r.gain), width: .fixed(14))
                                .foregroundStyle(focus?.id == r.id ? PL.violet : PL.lavenderLip)
                                .cornerRadius(3)
                        }
                    }
                }
                .chartXSelection(value: $selectedAge)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { v in
                        AxisGridLine().foregroundStyle(PL.hairline)
                        AxisValueLabel { if let d = v.as(Double.self) { Text(d < 2 ? "\(Int((d * 24).rounded()))h" : "d\(Int(d.rounded()))") } }
                            .font(.system(.caption2, design: .rounded, weight: .bold))
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { v in
                        AxisGridLine().foregroundStyle(PL.hairline)
                        AxisValueLabel { if let d = v.as(Double.self) { Text(Fmt.count(d)) } }
                            .font(.system(.caption2, design: .rounded, weight: .bold))
                    }
                }
                .frame(height: 170)
                .locksPaging()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(g.title) across \(data.count) readings, from \(Fmt.count(data.first?.total ?? 0)) to \(Fmt.count(data.last?.total ?? 0)).")
                Text((growthView == .total ? "Lifetime totals at each reading. Points are actual readings, joined by straight lines."
                     : "Added since the reading before. The first bar is everything since posting.")
                     + (data.contains(where: \.automatic) ? " Small dots are automatic checks of TikTok's public counts, which round above 10K." : ""))
                    .font(.copy(.caption2)).foregroundStyle(PL.inkSoft)
            }
        }
    }

    private func growthCallout(_ r: Reading?, g: GrowthMetric) -> some View {
        HStack(alignment: .top) {
            if let r {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(growthView == .total ? Fmt.count(r.total) : "+\(Fmt.count(r.gain))").font(.number(.subheadline)).monospacedDigit()
                        Text(growthView == .total ? "\(g.title.lowercased()) total" : "\(g.title.lowercased()) added").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                    }
                    Text("\(Fmt.dayTime(r.recordedAt, tz: model.profile.schedule.timeZone)) · \(PostDashboard.ageLabel(Int((r.ageDays * 24).rounded()))) · \(r.label)")
                        .font(.copy(.caption2)).foregroundStyle(PL.inkSoft).lineLimit(1).minimumScaleFactor(0.8)
                }
            }
            Spacer()
        }
    }
}

// MARK: - Breakdown

/// What's behind the headline: interactions per 1K views against your usual, and how much of the video people watched.
struct PostBreakdown: View {
    @Environment(AppModel.self) private var model
    let post: Post
    let snapshot: MetricSnapshot
    let signals: PostSignals

    private struct Row: Identifiable {
        let title: String
        let value: Double
        let usual: Double?
        var id: String { title }
    }

    private var rows: [Row] {
        let minViews = model.config.minimumViewsForRates
        let age = Analytics.age(of: snapshot, in: post)
        let fields: [(String, (PostMetrics) -> Int?)] = [("Likes", \.likes), ("Comments", \.comments), ("Shares", \.shares), ("Saves", \.saves), ("Follows", \.followersGained)]
        return fields.compactMap { title, key in
            guard let v = Analytics.perThousand(key(snapshot.metrics), views: snapshot.metrics.views, minViews: minViews) else { return nil }
            let samples = Analytics.baselineSamples(for: post, history: model.data.posts, age: age, config: model.config) {
                Analytics.perThousand(key($0), views: $0.views, minViews: minViews)
            }
            return Row(title: title, value: v, usual: samples.count >= 3 ? Analytics.median(samples.map(\.value)) : nil)
        }
    }

    var body: some View {
        let r = rows
        let watch = signals.watchShare
        let traffic = snapshot.metrics.trafficSourcePercentages
        if !r.isEmpty || watch != nil || traffic != nil {
            VStack(alignment: .leading, spacing: 8) {
                SectionTitle("Breakdown", term: .engagementPerK)
                Surface(padding: 0) {
                    if !r.isEmpty {
                        VStack(alignment: .leading, spacing: 10) {
                            HStack {
                                Text("Per 1K views").font(.label(.caption)).foregroundStyle(PL.inkSoft)
                                Spacer()
                                HStack(spacing: 10) {
                                    legendKey(PL.violet, "This post")
                                    HStack(spacing: 4) { Capsule().fill(PL.ink.opacity(0.6)).frame(width: 2, height: 10); Text("Usual") }
                                }
                                .font(.copy(.caption2)).foregroundStyle(PL.inkSoft)
                            }
                            let maxV = r.flatMap { [$0.value, $0.usual ?? 0] }.max() ?? 1
                            ForEach(r) { row in
                                rateRow(row, maxV: maxV)
                            }
                        }
                        .padding(14)
                    }
                    if let watch {
                        if !r.isEmpty { Hairline() }
                        watchRow(watch).padding(14)
                    }
                    if let traffic, !traffic.isEmpty {
                        Hairline()
                        trafficRows(traffic).padding(14)
                    }
                }
            }
        }
    }

    private func legendKey(_ color: Color, _ text: String) -> some View {
        HStack(spacing: 4) { RoundedRectangle(cornerRadius: 2).fill(color).frame(width: 8, height: 8); Text(text) }
    }

    private func rateRow(_ row: Row, maxV: Double) -> some View {
        HStack(spacing: 10) {
            Text(row.title).font(.label(.footnote)).frame(width: 74, alignment: .leading)
            GeometryReader { geo in
                let w = geo.size.width
                ZStack(alignment: .leading) {
                    Capsule().fill(PL.lavenderSoft).frame(height: 8)
                    Capsule().fill(PL.violet).frame(width: max(4, w * CGFloat(row.value / max(maxV, 0.0001))), height: 8)
                    if let u = row.usual {
                        Capsule().fill(PL.ink.opacity(0.6)).frame(width: 2, height: 14)
                            .offset(x: min(w - 2, w * CGFloat(u / max(maxV, 0.0001))))
                    }
                }
                .frame(maxHeight: .infinity)
            }
            .frame(height: 16)
            Text(Fmt.rate(row.value)).font(.number(.footnote)).monospacedDigit().frame(width: 36, alignment: .trailing)
            Group {
                if let u = row.usual, u > 0 {
                    let ratio = row.value / u
                    DeltaChip(text: Fmt.multiplier(ratio), up: ratio >= 1, neutral: abs(ratio - 1) < 0.1)
                } else {
                    Text("—").font(.copy(.caption)).foregroundStyle(PL.inkFaint)
                }
            }
            .frame(width: 62, alignment: .trailing)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(row.title): \(Fmt.rate(row.value)) per 1K views\(row.usual.map { ", usual \(Fmt.rate($0))" } ?? "")")
    }

    private func watchRow(_ share: Double) -> some View {
        let avg = signals[.averageWatch]
        let completion = signals[.completionRate]
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                TermText(text: "Watched", term: .watchShare, font: .label(.caption))
                Spacer()
                if let c = completion {
                    Text("\(Fmt.percent(c.current)) to the end\(c.hasBaseline ? c.baseline.map { " · usual \(Fmt.percent($0))" } ?? "" : "")")
                        .font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                }
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(PL.lavenderSoft)
                    Capsule().fill(PL.violet).frame(width: max(6, geo.size.width * CGFloat(share)))
                }
            }
            .frame(height: 10)
            HStack {
                Text(avg.map { "\(Fmt.seconds($0.current)) average" } ?? "").font(.label(.footnote))
                Spacer()
                Text("of \(Fmt.seconds(Double(post.durationSeconds))) · \(Fmt.percent(share))").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func trafficRows(_ traffic: [String: Double]) -> some View {
        let sorted = traffic.sorted { $0.value > $1.value }
        return VStack(alignment: .leading, spacing: 8) {
            Text("Traffic sources").font(.label(.caption)).foregroundStyle(PL.inkSoft)
            ForEach(sorted, id: \.key) { key, value in
                HStack(spacing: 10) {
                    Text(key).font(.copy(.footnote)).lineLimit(1).frame(width: 110, alignment: .leading)
                    GeometryReader { geo in
                        Capsule().fill(PL.lavenderLip).frame(width: max(4, geo.size.width * CGFloat(min(1, value / 100))), height: 6)
                            .frame(maxHeight: .infinity)
                    }
                    .frame(height: 12)
                    Text(Fmt.percent(value / 100, digits: 1)).font(.label(.footnote)).monospacedDigit().frame(width: 48, alignment: .trailing)
                }
            }
        }
    }
}

// MARK: - Details

private struct AllNumbersGrid: View {
    @Environment(AppModel.self) private var model
    let post: Post
    let snapshot: MetricSnapshot?

    var body: some View {
        let m = snapshot?.metrics
        let items: [(String, String?)] = [
            ("Views", m.map { Fmt.count($0.views) }),
            ("Likes", m?.likes.map { Fmt.count($0) }),
            ("Comments", m?.comments.map { Fmt.count($0) }),
            ("Shares", m?.shares.map { Fmt.count($0) }),
            ("Saves", m?.saves.map { Fmt.count($0) }),
            ("Follows", m?.followersGained.map { Fmt.count($0) }),
            ("Avg watch", m?.averageWatchSeconds.map { Fmt.seconds($0) }),
            ("To the end", m?.completionRate.map { Fmt.percent($0, digits: 1) }),
            ("Link clicks", m?.linkClicks.map { Fmt.count($0) }),
            ("Sales", m?.attributedSales.map { Fmt.count($0) }),
            ("Play time", m?.totalPlaySeconds.map { Fmt.seconds($0) }),
            ("Length", Fmt.seconds(Double(post.durationSeconds))),
        ]
        VStack(alignment: .leading, spacing: 10) {
            LazyVGrid(columns: [GridItem(.flexible(), spacing: 16), GridItem(.flexible(), spacing: 16)], alignment: .leading, spacing: 8) {
                ForEach(items, id: \.0) { label, value in
                    HStack {
                        Text(label).font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                        Spacer(minLength: 4)
                        Text(value ?? "—").font(.label(.footnote)).monospacedDigit().foregroundStyle(value == nil ? PL.inkFaint : PL.ink)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            if let snapshot {
                Text("\(snapshot.source.label) · \(Fmt.dayTime(snapshot.recordedAt, tz: model.profile.schedule.timeZone))")
                    .font(.copy(.caption)).foregroundStyle(PL.inkSoft)
            }
            if let cover = post.coverSource { Text(cover.label).font(.copy(.caption)).foregroundStyle(PL.inkSoft) }
        }
    }
}

/// Every saved reading, newest first. Corrections are marked; nothing is overwritten silently.
/// Retention and hook in one place: how the opening did (kept + skip rate against the usual), the curve with
/// standout moments shaded, and those moments tied to what was said.
private struct RetentionSection: View {
    @Environment(AppModel.self) private var model
    let post: Post
    @State private var selected: Double?

    private var analysis: RetentionAnalysis? { RetentionAnalysis.analyze(post: post, history: model.data.posts) }
    private var fuelLeft: Int {
        model.isDemo ? 0 : min(CheckIns.retentionFuelLeft(post, data: model.data), CheckIns.upkeepLeft(now: model.now, data: model.data))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: "Retention & hook", term: nil) {
                if post.retention != nil {
                    Button("Edit") { model.sheet = .retention(post.id) }.font(.label(.footnote)).foregroundStyle(PL.violet)
                }
            }
            if let curve = post.retention, let analysis {
                hookCard(analysis.hook, curve: curve)
                if curve.hasCurve { curveCard(curve, analysis) } else { addCurvePrompt }
            } else {
                empty
            }
        }
    }

    private var empty: some View {
        Surface {
            VStack(alignment: .leading, spacing: 10) {
                Text("See how your hook did and where viewers leave. Add the retention graph and skip rate from TikTok Studio.\(fuelLeft > 0 ? " Earns \(fuelLeft) Fuel." : "")")
                    .font(.copy(.footnote)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
                Button("Add retention") { model.sheet = .retention(post.id) }
                    .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
            }
        }
    }

    private var addCurvePrompt: some View {
        Surface {
            HStack {
                Text("Add the retention graph to see where viewers leave.\(fuelLeft > 0 ? " +\(fuelLeft) Fuel." : "")").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                Spacer(minLength: 8)
                Button("Add graph") { model.sheet = .retention(post.id) }
                    .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
            }
        }
    }

    // MARK: Hook

    private func hookCard(_ hook: RetentionAnalysis.Hook, curve: RetentionCurve) -> some View {
        Surface {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 6) {
                    Text("Hook · first \(Int(hook.end.rounded()))s").font(.label(.caption)).foregroundStyle(PL.violet)
                    Spacer()
                    if let v = hook.verdict { verdictChip(v) }
                }
                if let text = hook.text {
                    Text("“\(text)”").font(.label(.subheadline)).fixedSize(horizontal: false, vertical: true)
                } else if post.transcript?.lines.isEmpty == true {
                    Text("No spoken words in the opening, so the visuals and on-screen text carry the hook.")
                        .font(.copy(.footnote)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                HStack(alignment: .top, spacing: 0) {
                    stat("Kept to \(Stamp.of(hook.end))", hook.kept, usual: hook.usualKept, higherIsBetter: true, missing: curve.hasCurve ? nil : "Add graph")
                    Divider().frame(height: 44)
                    stat("Skip rate", hook.skipRate, usual: hook.usualSkipRate, higherIsBetter: false, missing: "Add")
                }
                if hook.verdict == nil {
                    Text(hookCompareNote(hook)).font(.copy(.caption)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
    }

    private func hookCompareNote(_ hook: RetentionAnalysis.Hook) -> String {
        "Strong or weak is judged against your own posts: it needs 3 earlier posts with retention or skip rate."
    }

    private func verdictChip(_ v: RetentionAnalysis.Verdict) -> some View {
        let (fg, bg): (Color, Color) = switch v {
        case .strong: (PL.up, PL.upSoft)
        case .weak: (PL.down, PL.downSoft)
        case .typical: (PL.violet, PL.lavenderSoft)
        }
        return Text(v.label).font(.system(.caption, design: .rounded, weight: .heavy)).foregroundStyle(fg)
            .padding(.horizontal, 8).padding(.vertical, 2).background(Capsule().fill(bg))
    }

    private func stat(_ title: String, _ value: Double?, usual: Double?, higherIsBetter: Bool, missing: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.label(.caption)).foregroundStyle(PL.inkSoft)
            if let value {
                Text("\(Int(value.rounded()))%").font(.number(.title3)).monospacedDigit()
                if let usual {
                    let diff = Int((value - usual).rounded())
                    let good = higherIsBetter ? diff > 0 : diff < 0
                    Text("\(diff >= 0 ? "+" : "−")\(abs(diff)) pts · usual \(Int(usual.rounded()))%").font(.copy(.caption2))
                        .foregroundStyle(diff == 0 ? PL.inkSoft : (good ? PL.up : PL.down))
                } else {
                    Text("no usual yet").font(.copy(.caption2)).foregroundStyle(PL.inkSoft)
                }
            } else if let missing {
                Button(missing) { model.sheet = .retention(post.id) }.font(.label(.footnote)).foregroundStyle(PL.violet)
                    .frame(minHeight: 30)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 4)
        .accessibilityElement(children: .combine)
    }

    // MARK: Curve and standouts

    private func spoken(near t: Double) -> String? {
        post.transcript?.lines.first { $0.start <= t + 0.3 && $0.end >= t - 0.3 }?.text
    }

    private static func tint(_ k: RetentionAnalysis.Kind) -> Color {
        switch k {
        case .drop: PL.downSoft
        case .hold, .rewatch: PL.upSoft
        }
    }

    @ViewBuilder private func curveCard(_ curve: RetentionCurve, _ analysis: RetentionAnalysis) -> some View {
        Surface {
            VStack(alignment: .leading, spacing: 12) {
                // A typed curve snaps to the nearest entered point, so the callout only shows real numbers.
                let focus: (Double, Double)? = selected.flatMap { t in
                    curve.source == .manual ? curve.nearestPoint(to: t).map { ($0.second, $0.percent) } : curve.percent(at: t).map { (t, $0) }
                }
                Group {
                    if let focus {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(Int(focus.1.rounded()))% still watching at \(Stamp.of(focus.0))").font(.label(.subheadline))
                            if let said = spoken(near: focus.0) {
                                Text("“\(said)”").font(.copy(.caption)).foregroundStyle(PL.inkSoft).lineLimit(2)
                            }
                        }
                    } else {
                        Text("Touch the curve to see a moment").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                    }
                }
                .frame(minHeight: 36, alignment: .topLeading)
                Chart {
                    RectangleMark(xStart: .value("Hook start", 0), xEnd: .value("Hook end", analysis.hook.end))
                        .foregroundStyle(PL.lavenderSoft.opacity(0.8))
                    ForEach(analysis.moments) { m in
                        RectangleMark(xStart: .value("Start", m.start), xEnd: .value("End", m.end))
                            .foregroundStyle(Self.tint(m.kind).opacity(0.75))
                    }
                    ForEach(Array(curve.points.enumerated()), id: \.offset) { _, p in
                        AreaMark(x: .value("Seconds", p.second), y: .value("Still watching", p.percent))
                            .foregroundStyle(PL.lavender.opacity(0.45))
                            .interpolationMethod(.linear)
                        LineMark(x: .value("Seconds", p.second), y: .value("Still watching", p.percent))
                            .foregroundStyle(PL.violet)
                            .lineStyle(StrokeStyle(lineWidth: 2.5, lineCap: .round))
                            .interpolationMethod(.linear)
                    }
                    if let focus {
                        RuleMark(x: .value("Selected", focus.0)).foregroundStyle(PL.inkFaint)
                        PointMark(x: .value("Selected", focus.0), y: .value("Still watching", focus.1)).foregroundStyle(PL.violet).symbolSize(70)
                    }
                }
                .chartYScale(domain: 0...100)
                .chartXScale(domain: 0...max(curve.durationSeconds, curve.points.last?.second ?? 1))
                .chartXSelection(value: $selected)
                .chartXAxis {
                    AxisMarks(values: .automatic(desiredCount: 4)) { v in
                        AxisGridLine().foregroundStyle(PL.hairline)
                        AxisValueLabel { if let d = v.as(Double.self) { Text(Stamp.of(d)) } }
                            .font(.system(.caption2, design: .rounded, weight: .bold))
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading, values: [0, 50, 100]) { v in
                        AxisGridLine().foregroundStyle(PL.hairline)
                        AxisValueLabel { if let d = v.as(Double.self) { Text("\(Int(d))%") } }
                            .font(.system(.caption2, design: .rounded, weight: .bold))
                    }
                }
                .frame(height: 160)
                .locksPaging()
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Retention: \(curve.atThreeSeconds.map { "\(Int($0.rounded()))% at 3 seconds" } ?? ""), \(curve.atEnd.map { "\(Int($0.rounded()))% at the end" } ?? "end not recorded"). \(analysis.moments.count) standout moments.")
                legend

                RetentionKeyStats(curve: curve, post: post, history: model.data.posts, showsOpening: false)

                if analysis.moments.isEmpty {
                    Text(analysis.typicalLossPerSecond == nil ? "Add more points to the curve to find standout moments."
                         : "No moment stood out: viewers left at a steady pace after the hook.")
                        .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                } else {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Standouts").font(.label(.subheadline)).padding(.bottom, 4)
                        ForEach(Array(analysis.moments.enumerated()), id: \.element.id) { i, m in
                            if i > 0 { Hairline() }
                            momentRow(m)
                        }
                    }
                    .id("standouts")
                }
                Text("\(curve.source.label) · \(Fmt.day(curve.recordedAt, tz: model.profile.schedule.timeZone))")
                    .font(.copy(.caption2)).foregroundStyle(PL.inkSoft)
            }
        }
    }

    private var legend: some View {
        HStack(spacing: 12) {
            swatch(PL.lavenderSoft, "Hook")
            swatch(PL.downSoft, "Viewers left")
            swatch(PL.upSoft, "Held or rewatched")
        }
        .font(.copy(.caption2)).foregroundStyle(PL.inkSoft)
    }

    private func swatch(_ c: Color, _ t: String) -> some View {
        HStack(spacing: 4) { RoundedRectangle(cornerRadius: 2).fill(c).frame(width: 10, height: 10); Text(t) }
    }

    private func momentRow(_ m: RetentionAnalysis.Moment) -> some View {
        let (icon, color, title): (String, Color, String) = switch m.kind {
        case .drop: ("arrow.down.right", PL.down, "Viewers left")
        case .hold: ("checkmark", PL.up, "Held attention")
        case .rewatch: ("arrow.counterclockwise", PL.up, "Rewatched")
        }
        let pace = m.typicalLossPerSecond > 0.05 ? m.lossPerSecond / m.typicalLossPerSecond : nil
        let detail: String = switch m.kind {
        case .drop: "−\(Int((-m.change).rounded())) pts in \(Int((m.end - m.start).rounded()))s" + (pace.map { String(format: ", %.1f× this video's usual pace", $0) } ?? "")
        case .hold: "Only −\(String(format: "%.1f", -m.change)) pts in \(Int((m.end - m.start).rounded()))s, while the rest lost about \(String(format: "%.1f", m.typicalLossPerSecond)) a second"
        case .rewatch: "+\(Int(m.change.rounded())) pts: people replayed or scrubbed back here"
        }
        return HStack(alignment: .top, spacing: 10) {
            Image(systemName: icon).font(.footnote.weight(.heavy)).foregroundStyle(color).frame(width: 18).padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(title).font(.label(.footnote))
                    Text("\(Stamp.of(m.start))–\(Stamp.of(m.end))").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                }
                if let text = m.text {
                    Text("“\(text)”").font(.copy(.footnote)).fixedSize(horizontal: false, vertical: true)
                }
                Text(detail).font(.copy(.caption)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 8)
        .contentShape(Rectangle())
        .onTapGesture { selected = (m.start + m.end) / 2 }
        .accessibilityElement(children: .combine)
    }
}

/// "0:07" from seconds.
enum Stamp {
    static func of(_ s: Double) -> String { TranscriptSectionStamp.stamp(s) }
}

enum TranscriptSectionStamp {
    static func stamp(_ s: Double) -> String {
        let t = Int(max(0, s).rounded(.down))
        return String(format: "%d:%02d", t / 60, t % 60)
    }
}

/// The video's spoken words from TikTok's auto-captions: the opening line up front, everything else on request.
private struct TranscriptSection: View {
    @Environment(AppModel.self) private var model
    let transcript: PostTranscript
    let post: Post

    static func stamp(_ s: Double) -> String {
        let t = Int(s.rounded(.down))
        return String(format: "%d:%02d", t / 60, t % 60)
    }

    var body: some View {
        let opening = transcript.opening()
        let curve = post.retention?.hasCurve == true ? post.retention : nil
        let analysis = curve == nil ? nil : RetentionAnalysis.analyze(post: post, history: model.data.posts)
        let hookShown = post.retention != nil && opening != nil
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: hookShown ? "Transcript" : "Opening line") {
                if let opening, !hookShown { Text("\(Self.stamp(opening.start))–\(Self.stamp(opening.end))").font(.copy(.footnote)).foregroundStyle(PL.inkSoft) }
            }
            Surface(padding: 0) {
                if let opening, !hookShown {
                    Text("“\(opening.text)”")
                        .font(.label(.subheadline)).fixedSize(horizontal: false, vertical: true)
                        .padding(14)
                    Hairline()
                }
                DisclosureRow(title: "Full transcript", trailing: "\(transcript.lines.count) line\(transcript.lines.count == 1 ? "" : "s")") {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(Array(transcript.lines.enumerated()), id: \.offset) { _, line in
                            let isOpening = opening.map { line.start < 3 || line.start == $0.start } ?? false
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(Self.stamp(line.start))
                                    .font(.system(.caption, design: .monospaced).weight(.semibold))
                                    .foregroundStyle(isOpening ? PL.violet : PL.inkSoft)
                                    .frame(width: 38, alignment: .leading)
                                Text(line.text).font(.copy(.footnote))
                                    .foregroundStyle(isOpening ? PL.ink : PL.ink.opacity(0.85))
                                    .fixedSize(horizontal: false, vertical: true)
                                Spacer(minLength: 4)
                                if let m = analysis?.moment(for: line) {
                                    Image(systemName: m.kind == .drop ? "arrow.down.right" : (m.kind == .rewatch ? "arrow.counterclockwise" : "checkmark"))
                                        .font(.caption2.weight(.heavy)).foregroundStyle(m.kind == .drop ? PL.down : PL.up)
                                        .accessibilityLabel(m.kind == .drop ? "Viewers left here" : (m.kind == .rewatch ? "Rewatched" : "Held attention"))
                                }
                                if let pct = curve?.measured(at: line.start) {
                                    Text("\(Int(pct.rounded()))%").font(.system(.caption2, design: .rounded, weight: .bold)).monospacedDigit()
                                        .foregroundStyle(PL.inkSoft).frame(width: 34, alignment: .trailing)
                                        .accessibilityLabel("\(Int(pct.rounded())) percent still watching")
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                        if curve != nil {
                            Text(curve?.source == .manual ? "% is shown where you entered a point at the start of a line."
                             : "% is how many viewers were still watching when each line started.")
                                .font(.copy(.caption)).foregroundStyle(PL.inkSoft).padding(.top, 4)
                        }
                        Text("Auto-captions from TikTok, so some words may be misheard.")
                            .font(.copy(.caption)).foregroundStyle(PL.inkSoft).padding(.top, 4)
                    }
                }
                .padding(.horizontal, 14)
            }
        }
    }
}

private struct ReadingsList: View {
    @Environment(AppModel.self) private var model
    let post: Post

    private func replacedNote(_ typed: PostMetrics, _ s: MetricSnapshot) -> String {
        let changed = ReadingCheck.Field.allCases.filter { $0.value(typed) != $0.value(s.metrics) }
        let parts = changed.compactMap { f in f.value(typed).map { "\(Fmt.count($0)) \(f.label)" } }
        return "You entered \(parts.joined(separator: ", ")), far from TikTok's public count, so TikTok's is used. Fix a reading to change it."
    }

    var body: some View {
        let snaps = post.snapshots.sorted { $0.recordedAt < $1.recordedAt }
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(snaps.reversed().enumerated()), id: \.element.id) { i, s in
                if i > 0 { Hairline() }
                let prev = snaps.firstIndex(of: s).flatMap { $0 > 0 ? snaps[$0 - 1] : nil }
                HStack(alignment: .firstTextBaseline) {
                    VStack(alignment: .leading, spacing: 1) {
                        Text(Fmt.dayTime(s.recordedAt, tz: model.profile.schedule.timeZone)).font(.label(.footnote))
                        Text("\(PostDashboard.ageLabel(Int((Analytics.age(of: s, in: post) / 3600).rounded()))) · \(s.source.label)\(s.correctedAt == nil ? "" : " · corrected")")
                            .font(.copy(.caption2)).foregroundStyle(PL.inkSoft)
                        if let typed = s.typed {
                            Text(replacedNote(typed, s))
                                .font(.copy(.caption2)).foregroundStyle(PL.down).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 1) {
                        Text("\(Fmt.count(s.metrics.views)) views").font(.label(.footnote)).monospacedDigit()
                        if let prev {
                            let diff = s.metrics.views - prev.metrics.views
                            Text("\(diff >= 0 ? "+" : "−")\(Fmt.count(abs(diff)))").font(.copy(.caption2)).foregroundStyle(PL.inkSoft).monospacedDigit()
                        }
                    }
                }
                .padding(.vertical, 8)
                .accessibilityElement(children: .combine)
            }
            if let next = CheckIns.nextDate(post, now: model.now), model.checkInReady(post) == nil, !model.isDemo {
                Hairline()
                Label("Next check-in: \(next.milestone.label), \(Fmt.day(next.date, tz: model.profile.schedule.timeZone)). Earns \(FuelRules.checkIn) Fuel with TikTok Studio numbers.", systemImage: CheckInMilestone.day1 == next.milestone ? "clock" : "arrow.triangle.2.circlepath")
                    .font(.copy(.caption)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 8)
            }
            if let autos = post.publicReadings, let last = autos.last {
                Hairline()
                Text("Plus \(autos.count) automatic check\(autos.count == 1 ? "" : "s") of TikTok's public counts, shown in Over time. Latest: \(Fmt.count(last.views)) views, \(Fmt.dayTime(last.recordedAt, tz: model.profile.schedule.timeZone)).")
                    .font(.copy(.caption)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
                    .padding(.vertical, 8)
            }
            HStack(spacing: 8) {
                Button("Add newer numbers") { model.sheet = .editPost(post.id, .reading) }
                    .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
                if !snaps.isEmpty {
                    Button("Fix a reading") { model.sheet = .editPost(post.id, .correction) }
                        .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
                }
            }
            .padding(.top, 8)
        }
    }
}

extension CompareMetric {
    /// Short label for tiles and chips.
    var shortLabel: String {
        switch self {
        case .views: "Views"
        case .completionRate: "Completion"
        case .averageWatch: "Avg watch"
        case .followersPerView: "Follows / 1K"
        case .savesSharesPerView: "Saves + shares / 1K"
        case .commentsPerView: "Comments / 1K"
        case .clicksPerView: "Clicks / 1K"
        case .salesPerView: "Sales / 1K"
        }
    }
}

#Preview("Recap") {
    let m = AppModel.preview(.fullJourney)
    let id = m.data.postsByDate.last?.id ?? UUID()
    return NavigationStack { PostDetailView(postID: id) }.environment(m)
}
