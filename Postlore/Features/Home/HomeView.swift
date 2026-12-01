import SwiftUI

/// Reading order: your lore → the post → how it performed → your next move → what we noticed.
struct HomeView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                AppHeader().padding(.bottom, 6)
                if !model.personal.profile.creatorName.isEmpty {
                    Text("Hey, \(model.personal.profile.creatorName).")
                        .font(.system(size: 24, weight: .black)).italic()
                        .foregroundStyle(PL.ink)
                        .padding(.bottom, 8)
                }
                LoreHero()
                creatorPlan.padding(.top, 12)
                if model.data.posts.isEmpty {
                    FirstRunActions().padding(.top, 18)
                } else if let post = model.latestRecapPost, let recap = model.recap(for: post.id) {
                    PostCard(recap: recap).padding(.top, 16)
                    PerformanceTiles(recap: recap).padding(.top, Space.section)
                    NextMove().padding(.top, Space.section)
                    NoticedList(recap: recap).padding(.top, Space.section)
                } else {
                    PendingNote().padding(.top, 16)
                    NextMove().padding(.top, Space.section)
                }
            }
            .padding(.horizontal, Space.margin)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .background(StarCanvas())
        .toolbar(.hidden, for: .navigationBar)
    }

    private var creatorPlan: some View {
        let schedule = model.profile.schedule
        let days = Weekday.displayOrder.filter { schedule.preferredDays.contains($0) }.map(\.short).joined(separator: " · ")
        return Button {
            model.tab = .you
        } label: {
            HStack(spacing: 12) {
                IconSquare(symbol: "calendar", tone: .lime, size: 38)
                VStack(alignment: .leading, spacing: 4) {
                    Text(schedule.isPaused ? "Your plan is paused" : "Your creator plan").font(.label(.subheadline))
                    Text("\(model.profile.goal.title) · \(schedule.postsPerWeek)/week").font(.copy(.footnote))
                    if !schedule.isPaused {
                        Text(days.isEmpty ? "Flexible posting days" : days).font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.caption.weight(.bold))
            }
            .foregroundStyle(PL.ink)
            .padding(12)
        }
        .buttonStyle(ChunkPress(tone: .white))
        .accessibilityHint("Edit your creator preferences in You")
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
            .frame(width: 166, height: 172)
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

                VStack(spacing: 12) {
                    stat("heart.fill", m?.likes)
                    stat("bubble.fill", m?.comments)
                    stat("bookmark.fill", m?.saves)
                }
                .padding(.vertical, 10)
                .frame(width: 54)
                .chunk(Tone(fill: .white.opacity(0.18), rim: .white.opacity(0.35), text: .white), radius: 18, lip: 0)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                .padding(12)
            }
            .frame(height: 214)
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

// MARK: - Performance tiles

struct PerformanceTiles: View {
    let recap: RecapPresentation

    var body: some View {
        let tiles = TileData.make(recap)
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Post performance", trailing: "vs. your usual")
            HStack(alignment: .top, spacing: 8) {
                ForEach(Array(tiles.enumerated()), id: \.offset) { i, t in
                    MetricTile(symbol: t.symbol, value: t.value, label: t.label, tone: [Tone.lavender, .lime, .pink][i % 3], delta: t.delta)
                }
            }
        }
    }
}

struct TileData {
    let symbol: String
    let value: String
    let label: String
    let delta: (text: String, up: Bool)?

    static func make(_ r: RecapPresentation) -> [TileData] {
        func tile(_ metric: CompareMetric, _ symbol: String, _ label: String) -> TileData {
            guard let c = r.signals[metric] else { return TileData(symbol: symbol, value: "–", label: "\(label), not entered", delta: nil) }
            let delta: (String, Bool)? = c.hasBaseline ? Fmt.change(c).map { ($0, (c.ratio ?? 1) >= 1 || (c.deltaPoints ?? 0) > 0) } : nil
            return TileData(symbol: symbol, value: Fmt.value(c.current, for: metric), label: label, delta: delta)
        }
        let goal = QuestEngine.compareMetric(for: r.input.metric)
        var out = [tile(.views, "play.fill", "Views")]
        if goal != .views {
            out.append(tile(goal, goal == .followersPerView ? "person.fill.badge.plus" : goal == .savesSharesPerView ? "bookmark.fill" : "cart.fill", shortLabel(goal)))
        } else {
            out.append(tile(.commentsPerView, "bubble.fill", "Comments per 1K"))
        }
        out.append(r.signals[.completionRate] != nil ? tile(.completionRate, "repeat", "Watched to the end") : tile(.averageWatch, "clock.fill", "Avg. watch"))
        return out
    }

    private static func shortLabel(_ m: CompareMetric) -> String {
        switch m {
        case .followersPerView: "Follows per 1K"
        case .savesSharesPerView: "Saves + shares per 1K"
        case .salesPerView: "Sales per 1K"
        case .clicksPerView: "Clicks per 1K"
        default: m.title
        }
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
                    Text(active != nil ? "Your quest" : "Your next move").font(.label(.subheadline))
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
                    Button("I posted. Log it") { model.sheet = .addPost }.buttonStyle(.plInk)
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

// MARK: - What we noticed

struct NoticedList: View {
    @Environment(AppModel.self) private var model
    let recap: RecapPresentation
    private let icons = ["eye.fill", "clock.fill", "sparkles"]

    var body: some View {
        if !recap.insights.isEmpty {
            VStack(alignment: .leading, spacing: 10) {
                SectionHeader(title: "What we noticed")
                ForEach(Array(recap.insights.prefix(3).enumerated()), id: \.offset) { i, text in
                    Button { model.homePath.append(recap.post.id) } label: {
                        HStack(alignment: .center, spacing: 14) {
                            IconSquare(symbol: icons[i % icons.count], tone: [Tone.lavender, .pink, .sky][i % 3])
                            Text(text).font(.copy(.subheadline)).multilineTextAlignment(.leading).lineLimit(3)
                            Spacer(minLength: 0)
                        }
                        .foregroundStyle(PL.ink)
                        .padding(12)
                    }
                    .buttonStyle(ChunkPress(tone: .white))
                }
            }
        }
    }
}

// MARK: - First run & pending

struct FirstRunActions: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Log a post you've published. Views is all you need, and Postlore only ever compares you with yourself.")
                .font(.copy(.body)).foregroundStyle(PL.ink.opacity(0.85))
            Button("Log your first post") { model.sheet = .addPost }.buttonStyle(.plLime)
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

