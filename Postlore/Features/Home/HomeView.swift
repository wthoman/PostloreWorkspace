import SwiftUI

/// Reading order: who you are today → the numbers at a glance → the main takeaway → what to test next → the latest post.
/// The co-pilot sets the mood; the data carries the meaning.
struct HomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollViewReader { proxy in
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                AppHeader().padding(.bottom, 6)
                if !model.personal.profile.creatorName.isEmpty {
                    Text("Hey, \(model.personal.profile.creatorName).")
                        .font(.system(size: 24, weight: .black, design: .rounded))
                        .foregroundStyle(PL.ink)
                        .padding(.bottom, 4)
                }
                LoreHero()
                creatorPlan.padding(.top, 10)
                if model.data.posts.isEmpty {
                    FirstRunActions().padding(.top, 18)
                } else {
                    let report = model.insights(InsightFilters(range: .days30, basis: .previousPeriod, format: .all, metric: .views))
                    AtAGlance(report: report).padding(.top, Space.section)
                    if let top = report.insights.first {
                        VStack(alignment: .leading, spacing: 10) {
                            DashHeader(title: "Main takeaway")
                            InsightCard(insight: top)
                            Button {
                                withAnimation(.snappy) {
                                    model.insightsSegment = .overview
                                    model.tab = .insights
                                }
                            } label: { LinkLabel(title: "See all insights") }
                            .buttonStyle(.plain)
                        }
                        .padding(.top, Space.section)
                    }
                    NextMove().padding(.top, Space.section).id("move")
                    if let post = model.latestRecapPost, let recap = model.recap(for: post.id) {
                        LatestPost(recap: recap).padding(.top, Space.section)
                    }
                    if model.pendingPost != nil {
                        PendingNote().padding(.top, 14)
                    }
                }
            }
            .padding(.horizontal, Space.margin)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .debugScroll(proxy)
        }
        .background(StarCanvas())
        .toolbar(.hidden, for: .navigationBar)
    }

    private var creatorPlan: some View {
        let schedule = model.profile.schedule
        return Button {
            model.youPath = [.schedule]
            withAnimation(.snappy) { model.tab = .you }
        } label: {
            HStack(spacing: 12) {
                IconSquare(symbol: "calendar", tone: .lime, size: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(schedule.isPaused ? "Your plan is paused" : "\(model.profile.goal.title) · \(scheduleSummary(schedule))").font(.label(.subheadline))
                        .lineLimit(1).minimumScaleFactor(0.85)
                    Text("Your plan. Tap to adjust.").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.weight(.bold)).foregroundStyle(PL.inkFaint)
            }
            .foregroundStyle(PL.ink)
            .padding(10)
        }
        .buttonStyle(ChunkPress(tone: .white, radius: 18, lip: 3))
        .accessibilityHint("Opens your posting schedule")
    }
}

// MARK: - At a glance

/// Three aligned numbers with their comparison basis and sample size stated underneath.
struct AtAGlance: View {
    @Environment(AppModel.self) private var model
    let report: InsightsReport

    var body: some View {
        let goalMetric = DashMetric.forGoal(model.profile.goal)
        let views = report.table.first { $0.metric == .views }
        let goal = report.table.first { $0.metric == goalMetric }
        let week = model.weekProgress
        VStack(alignment: .leading, spacing: 10) {
            DashHeader(title: "Last 30 days", trailing: "vs the 30 days before")
            DataGroup {
                HStack(alignment: .top, spacing: 12) {
                    StatCell(label: "Median views", value: display(views), unit: "per post", change: change(views), term: .medianViews)
                    Rectangle().fill(PL.hairline).frame(width: 1).padding(.vertical, 4)
                    StatCell(label: goalMetric.chipTitle, value: display(goal), unit: goalMetric.unit, change: change(goal), term: goalMetric.term)
                    Rectangle().fill(PL.hairline).frame(width: 1).padding(.vertical, 4)
                    StatCell(label: "This week", value: .value("\(week.posted)/\(week.target)"), unit: "of your target")
                }
                .padding(.vertical, 12)
                Hairline()
                Text(basis(views)).font(.copy(.caption)).foregroundStyle(PL.inkSoft).padding(.vertical, 9)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func display(_ c: MetricChange?) -> ValueDisplay {
        guard let c else { return .missing }
        if let v = c.current.value { return .value(c.metric.format(v)) }
        if c.current.count == 0 && c.current.missing > 0 { return .missing }
        if report.readings.isEmpty && !report.pending.isEmpty { return .pending("Pending") }
        return .missing
    }

    private func change(_ c: MetricChange?) -> (text: String, up: Bool)? {
        guard let c, let t = c.changeText else { return nil }
        return (t, c.isUp)
    }

    private func basis(_ c: MetricChange?) -> String {
        var s = "Based on \(InsightsEngine.posts(report.readings.count)) in the last 30 days"
        if let c { s += " and \(InsightsEngine.posts(c.comparison.count)) before" }
        s += "."
        if let c, !c.isComparable { s += " Changes show once each side has 3 posts." }
        if !report.pending.isEmpty { s += " \(InsightsEngine.posts(report.pending.count)) under a day old \(report.pending.count == 1 ? "isn't" : "aren't") counted yet." }
        return s
    }
}

// MARK: - Latest post

struct LatestPost: View {
    @Environment(AppModel.self) private var model
    let recap: RecapPresentation

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            DashHeader(title: "Latest recap", trailing: Fmt.relative(recap.post.publishedAt, now: model.now))
            PostCard(recap: recap)
            PerformanceTiles(recap: recap)
            if let note = recap.notes.first {
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: "eye.fill").font(.footnote).foregroundStyle(PL.violet).padding(.top, 2)
                    Text(note.observation).font(.copy(.subheadline)).fixedSize(horizontal: false, vertical: true)
                }
                .foregroundStyle(PL.ink)
            }
        }
    }
}

// MARK: - Hero

struct LoreHero: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ScaledMetric(relativeTo: .largeTitle) private var wordSize: CGFloat = 46
    @State private var appeared = false
    @State private var showAvatarEditor = false

    var body: some View {
        let outcome = model.latestRecapPost?.recap?.outcome
        let liftoff: Bool = { if case .liftoff = model.journeyStatus { true } else { false } }()
        let (word, line) = text(outcome, liftoff: liftoff)
        let progress = model.weekProgress

        HStack(alignment: .center, spacing: 4) {
            ZStack {
                MascotBackdrop()
                AvatarView(config: model.profile.avatar, mood: liftoff ? .happy : .forOutcome(outcome))
                    .padding(.horizontal, 18)
                    .offset(y: appeared || reduceMotion ? 6 : 26)
                    .opacity(appeared || reduceMotion ? 1 : 0)
            }
            .frame(width: 138, height: 142)
            .contentShape(Rectangle())
            .onTapGesture { showAvatarEditor = true }
            .accessibilityAddTraits(.isButton)
            .accessibilityHint("Opens Edit Avatar")

            VStack(alignment: .leading, spacing: 8) {
                Text("Your lore").font(.label(.subheadline)).foregroundStyle(PL.violet)
                Text(word)
                    .font(.system(size: wordSize, weight: .black, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                    .foregroundStyle(PL.ink)
                SegmentedProgress(filled: progress.posted, total: progress.target)
                Text(line).font(.label(.footnote)).foregroundStyle(PL.inkSoft)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Your lore: \(word). \(line)")
        .onAppear {
            withAnimation(reduceMotion ? nil : .spring(duration: 0.6, bounce: 0.4).delay(0.05)) { appeared = true }
        }
        .fullScreenCover(isPresented: $showAvatarEditor) {
            NavigationStack {
                AvatarEditorView()
                    .toolbar {
                        ToolbarItem(placement: .topBarTrailing) {
                            Button("Done") { showAvatarEditor = false }
                        }
                    }
            }
        }
    }

    private func text(_ outcome: RecapOutcome?, liftoff: Bool) -> (String, String) {
        let p = model.weekProgress
        let week = "\(p.posted) of \(p.target) posts this week"
        if liftoff { return ("Liftoff", "You came back and tried your quest. \(week).") }
        switch outcome {
        case .state(.eclipse): return ("Eclipse", "A quiet one. \(week).")
        case .state(.orbit): return ("Orbit", "Right in your range. \(week).")
        case .state(.galaxy): return ("Galaxy", "Above your usual. \(week).")
        case .state(.supernova): return ("Supernova", "Way past your usual. \(week).")
        case .learningBaseline(let have, let need): return ("Learning", "\(have) of \(need) posts until Lore States unlock.")
        case .insufficientData: return ("Gathering", week)
        case nil: return model.data.posts.isEmpty ? ("Ready", "Your next chapter starts here.") : ("Waiting", "Your first recap is on its way.")
        }
    }
}

// MARK: - Post card

struct PostCard: View {
    @Environment(AppModel.self) private var model
    let recap: RecapPresentation

    var body: some View {
        let post = recap.post
        let m = post.latestMetrics
        let style = SceneStyle.forOutcome(recap.record.outcome)
        Button { model.homePath.append(post.id) } label: {
            ZStack(alignment: .bottomLeading) {
                LoreSceneView(kind: SceneKind(outcome: recap.record.outcome), groundLevel: 0.86, motifAnchor: CGPoint(x: 0.6, y: 0.26))
                LinearGradient(colors: [.clear, .black.opacity(0.3)], startPoint: .center, endPoint: .bottom)
                VStack(alignment: .leading, spacing: 8) {
                    OutcomePill(outcome: recap.record.outcome, onDark: true)
                    Text(post.title)
                        .font(.display(.title2))
                        .foregroundStyle(.white)
                        .multilineTextAlignment(.leading)
                        .lineLimit(2)
                    Text("\(Fmt.seconds(Double(post.durationSeconds))) · \(Fmt.relative(post.publishedAt, now: model.now))")
                        .font(.label(.caption))
                        .foregroundStyle(.white.opacity(0.9))
                }
                .padding(16)
                .padding(.trailing, 64)

                Group {
                    if ImageStore.image(named: post.coverFileName) != nil {
                        PostCover(post: post, width: 70, aspect: 4.0 / 3.0, avatar: model.profile.avatar)
                    } else {
                        VStack(spacing: 12) {
                            stat("heart.fill", m?.likes)
                            stat("bubble.fill", m?.comments)
                            stat("bookmark.fill", m?.saves)
                        }
                        .padding(.vertical, 10)
                        .frame(width: 54)
                        .chunk(Tone(fill: .white.opacity(0.18), rim: .white.opacity(0.35), text: .white), radius: 18, lip: 0)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                .padding(12)
            }
            .frame(height: 188)
            .clipShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(ChunkPress(tone: Tone(fill: style.skyTop, rim: style.ground, text: .white), radius: 26, lip: 6))
        .accessibilityElement(children: .combine)
        .accessibilityLabel("Latest post, \(post.title), \(recap.record.outcome.label)")
        .accessibilityHint("Opens the recap")
    }

    private func stat(_ symbol: String, _ value: Int?) -> some View {
        VStack(spacing: 1) {
            Image(systemName: symbol).font(.system(.subheadline, design: .rounded, weight: .heavy))
            Text(value.map { Fmt.count($0) } ?? "–").font(.system(.caption2, design: .rounded, weight: .heavy)).monospacedDigit()
        }
        .foregroundStyle(.white)
    }
}

// MARK: - Performance rows

/// The latest post against its own baseline: one aligned group instead of separate oversized tiles.
struct PerformanceTiles: View {
    let recap: RecapPresentation

    var body: some View {
        let rows = rowsFor(recap)
        DataGroup {
            ForEach(Array(rows.enumerated()), id: \.offset) { i, r in
                if i > 0 { Hairline() }
                HStack(spacing: 10) {
                    Image(systemName: r.symbol).font(.footnote.weight(.bold)).foregroundStyle(PL.violet).frame(width: 20)
                    TermText(text: r.label, term: r.term, font: .copy(.subheadline))
                    Spacer(minLength: 6)
                    VStack(alignment: .trailing, spacing: 1) {
                        Text(r.value).font(r.missing ? .label(.footnote) : .number(.subheadline)).monospacedDigit()
                            .foregroundStyle(r.missing ? PL.inkFaint : PL.ink)
                        if let usual = r.usual { Text("usual \(usual)").font(.copy(.caption2)).foregroundStyle(PL.inkSoft) }
                    }
                    if let d = r.delta { DeltaChip(text: d.text, up: d.up) } else { Color.clear.frame(width: 1) }
                }
                .padding(.vertical, 9)
                .accessibilityElement(children: .combine)
            }
            Hairline()
            Text("Usual = median of \(InsightsEngine.posts(recap.input.baselineCount)) before this one.").font(.copy(.caption2)).foregroundStyle(PL.inkSoft).padding(.vertical, 8)
        }
    }

    struct Row {
        let symbol: String
        let label: String
        let term: MetricTerm
        let value: String
        let usual: String?
        let delta: (text: String, up: Bool)?
        let missing: Bool
    }

    private func rowsFor(_ r: RecapPresentation) -> [Row] {
        func row(_ metric: CompareMetric, _ symbol: String, _ label: String) -> Row {
            guard let c = r.signals[metric] else {
                return Row(symbol: symbol, label: label, term: MetricTerm.forCompare(metric), value: "Not entered", usual: nil, delta: nil, missing: true)
            }
            let delta: (String, Bool)? = c.hasBaseline ? Fmt.change(c).map { ($0, (c.ratio ?? 1) >= 1 || (c.deltaPoints ?? 0) > 0) } : nil
            return Row(symbol: symbol, label: label, term: MetricTerm.forCompare(metric), value: Fmt.value(c.current, for: metric),
                       usual: c.hasBaseline ? c.baseline.map { Fmt.value($0, for: metric) } : nil, delta: delta, missing: false)
        }
        let goal = QuestEngine.compareMetric(for: r.input.metric)
        var out = [row(.views, "play.fill", "Views")]
        if goal != .views {
            out.append(row(goal, goal == .followersPerView ? "person.fill.badge.plus" : goal == .savesSharesPerView ? "bookmark.fill" : "cart.fill", goal.title))
        } else {
            out.append(row(.commentsPerView, "bubble.fill", "Comments per 1K views"))
        }
        out.append(r.signals[.completionRate] != nil ? row(.completionRate, "repeat", "Watched to the end") : row(.averageWatch, "clock.fill", "Average watch time"))
        return out
    }
}

// MARK: - Next move

struct NextMove: View {
    @Environment(AppModel.self) private var model
    @State private var acceptedTick = false

    var body: some View {
        let active = model.data.activeQuest
        let suggested = model.latestRecapPost.flatMap { model.data.quest($0.recap?.questID) }.flatMap { $0.status == .suggested ? $0 : nil }
        if let quest = active ?? suggested {
            let t = QuestLibrary.template(quest.templateID)
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    IconSquare(symbol: "flag.checkered", tone: .white, size: 40)
                    Text(active != nil ? "Your quest" : "What to test next").font(.label(.subheadline))
                    Spacer()
                    if quest.evidence == .learning {
                        Text("Experiment").font(.system(.caption, design: .rounded, weight: .heavy))
                            .padding(.horizontal, 9).padding(.vertical, 3)
                            .chunk(.white, radius: 10, lip: 2)
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    Text(t.title).font(.display(.title))
                    Text(t.action).font(.copy(.body))
                }
                if active != nil {
                    Button("I posted it. Add the post") { model.sheet = .addPost }.buttonStyle(.plInk)
                } else {
                    HStack(spacing: 10) {
                        Button("Accept quest") {
                            withAnimation(.snappy) { model.acceptQuest(quest.id) }
                            acceptedTick.toggle()
                        }
                        .buttonStyle(.plInk)
                        Button("Why?") { model.sheet = .quest(quest.id) }
                            .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false))
                    }
                }
            }
            .foregroundStyle(PL.ink)
            .padding(18)
            .chunk(.lime, radius: 26, lip: 6)
            .overlay(alignment: .topTrailing) {
                Sparkle().fill(PL.violet).frame(width: 22, height: 22).offset(x: -16, y: -10)
            }
            .sensoryFeedback(.success, trigger: acceptedTick)
        }
    }
}

// MARK: - First run & pending

struct FirstRunActions: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Paste a TikTok link to a video you've published and add its views. That's all Postlore needs to start, and it only ever compares you with yourself.")
                .font(.copy(.body)).foregroundStyle(PL.ink.opacity(0.85))
            Button("Add your first post") { model.sheet = .addPost }.buttonStyle(.plLime)
            if !model.isDemo {
                Button("Explore a sample journey") { model.setMode(.demo) }.buttonStyle(.plQuiet)
            }
        }
    }
}

struct PendingNote: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        if let pending = model.pendingPost {
            Button { model.homePath.append(pending.id) } label: {
                HStack(spacing: 14) {
                    IconSquare(symbol: "hourglass", tone: .sky)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(pending.title).font(.label(.body))
                        Text("Recap \(Fmt.relative(Analytics.recapAvailableAt(pending, config: model.config), now: model.now))")
                            .font(.copy(.subheadline)).foregroundStyle(PL.inkSoft)
                    }
                    Spacer()
                }
                .foregroundStyle(PL.ink)
                .padding(14)
            }
            .buttonStyle(ChunkPress(tone: .white))
        }
    }
}

#Preview("Full journey") {
    NavigationStack { HomeView() }.environment(AppModel.preview(.fullJourney))
}

#Preview("Empty") {
    NavigationStack { HomeView() }.environment(AppModel.preview(nil))
}

