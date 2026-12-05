import SwiftUI
import Charts

/// Opens a post's recap, or its pending state if the recap isn't ready yet.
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
                    } label: {
                        HStack(spacing: 5) {
                            Text("Update")
                            Image(systemName: "chevron.down").font(.system(size: 12, weight: .heavy))
                        }
                        .font(.label(.subheadline)).foregroundStyle(PL.ink)
                        .padding(.horizontal, 14).frame(minHeight: 40)
                        .background(Capsule().fill(Color.white))
                        .overlay(Capsule().strokeBorder(PL.whiteLip, lineWidth: 2))
                    }
                    .accessibilityLabel("Update this post")
                    Button("Delete") { confirmDelete = true }
                        .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
                }
            }
            .padding(.horizontal, Space.margin)
            .padding(.vertical, 6)

            if let post = model.data.post(postID) {
                if let recap = model.recap(for: postID) {
                    RecapView(recap: recap)
                } else {
                    PendingRecapView(post: post)
                }
            } else {
                Spacer()
                EmptyStateView(title: "This post was removed", message: "It isn't in your history anymore.")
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

// MARK: - Pending

struct PendingRecapView: View {
    @Environment(AppModel.self) private var model
    let post: Post

    var body: some View {
        let at = Analytics.recapAvailableAt(post, config: model.config)
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SceneFrame(outcome: nil) {
                    AvatarScene(avatar: model.profile.avatar, outcome: nil, characterHeight: 0.58).frame(height: 280)
                }
                Text(post.title).font(.label(.subheadline)).foregroundStyle(PL.violet)
                Text("Your recap opens \(Fmt.relative(at, now: model.now)).").font(.display(.title))
                Text("Postlore waits 24 hours so every post is compared at a similar age. It's our timing, not a sign your numbers are final.")
                    .font(.copy(.body)).foregroundStyle(PL.ink.opacity(0.85))
                if let m = post.latestMetrics, let snap = post.latestSnapshot {
                    HStack(spacing: 12) {
                        MetricTile(symbol: "play.fill", value: Fmt.count(m.views), label: "Views so far", tone: .sky)
                        MetricTile(symbol: "clock.fill", value: Fmt.relative(snap.recordedAt, now: model.now), label: "Last recorded", tone: .lavender)
                    }
                    earlyRead(post, snap)
                }
                if post.needsLink {
                    Button { model.sheet = .editPost(post.id, .details) } label: {
                        Label("Add this post's TikTok link", systemImage: "link.badge.plus").font(.label(.subheadline)).foregroundStyle(PL.violet)
                            .frame(minHeight: 40)
                    }
                    .buttonStyle(.plain)
                }
                SnapshotHistoryView(post: post)
                Button("Add newer numbers") { model.sheet = .editPost(post.id, .reading) }.buttonStyle(model.isDemo ? .plQuiet : .plLime)
                if model.isDemo {
                    Button("Skip ahead a day") { withAnimation { model.skipAheadOneDay() } }.buttonStyle(.plLime)
                    Text("Demo only. Moves the sample clock forward so you can read the recap now.")
                        .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                }
            }
            .foregroundStyle(PL.ink)
            .padding(.horizontal, Space.margin)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
    }
}

extension PendingRecapView {
    /// An early, clearly labeled comparison with earlier posts at a similar age. Not a Lore State.
    @ViewBuilder func earlyRead(_ post: Post, _ snap: MetricSnapshot) -> some View {
        let signals = PostSignals.compute(for: post, snapshot: snap, history: model.data.posts, config: model.config)
        if let c = signals[.views], c.hasBaseline, let base = c.baseline {
            let hours = Int((Analytics.age(of: snap, in: post) / 3600).rounded())
            DataGroup {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Early read").font(.label(.subheadline))
                        Spacer()
                        if let ch = Fmt.change(c) { DeltaChip(text: ch, up: (c.ratio ?? 1) >= 1) }
                    }
                    Text("\(Fmt.count(c.current)) views at about \(hours) hours, vs a median of \(Fmt.count(base)) for your last \(InsightsEngine.posts(c.baselineCount)) at a similar point.")
                        .font(.copy(.subheadline)).fixedSize(horizontal: false, vertical: true)
                    if c.comparableCount < c.baselineCount {
                        Text("\(InsightsEngine.posts(c.baselineCount - c.comparableCount)) were read at a different age, so this is rough.").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                    }
                    Text("Posts keep growing. The full recap waits so every post is compared fairly.").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                }
                .padding(.vertical, 12)
            }
        }
    }
}

// MARK: - Recap

struct RecapView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let recap: RecapPresentation
    @State private var entrance: CGFloat = 0
    @State private var textIn = false
    @State private var acceptedTick = false
    @State private var open: Set<String> = []

    private var outcome: RecapOutcome { recap.record.outcome }
    private var input: ClassificationInput { recap.input }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Space.section) {
                    opening
                    if recap.post.recapIsOutdated { outdatedNote }
                    usualSection.id("usual")
                    bestSection.id("best")
                    suggestSection.id("suggest")
                    nextMoveSection.id("move")
                    if let checkIn = recap.checkIn { checkInSection(checkIn).id("checkin") }
                    detailsSection.id("details")
                    SnapshotHistoryView(post: recap.post)
                }
                .foregroundStyle(PL.ink)
                .padding(.horizontal, Space.margin)
                .padding(.top, 4)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .safeAreaInset(edge: .bottom, spacing: 0) { acceptBar }
            .onAppear {
                #if DEBUG
                let args = ProcessInfo.processInfo.arguments
                if let i = args.firstIndex(of: "-PLScroll"), i + 1 < args.count {
                    let target = args[i + 1]
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) { proxy.scrollTo(target, anchor: .top) }
                }
                #endif
            }
        }
        .onAppear(perform: reveal)
        .sensoryFeedback(.impact(weight: .medium), trigger: textIn)
        .sensoryFeedback(.success, trigger: acceptedTick)
    }

    private func reveal() {
        guard entrance == 0 else { return }
        if reduceMotion {
            entrance = 1; textIn = true
        } else {
            withAnimation(.spring(duration: 0.6, bounce: 0.3).delay(0.1)) { entrance = 1 }
            withAnimation(.spring(duration: 0.5, bounce: 0.4).delay(0.35)) { textIn = true }
        }
    }

    // MARK: Opening

    private var opening: some View {
        VStack(alignment: .leading, spacing: 16) {
            SceneFrame(outcome: outcome) {
                AvatarScene(avatar: model.profile.avatar, outcome: outcome, characterHeight: 0.56, groundLevel: 0.86, entrance: entrance,
                            motifAnchor: CGPoint(x: 0.84, y: 0.5))
                    .frame(height: 360)
                    .overlay(alignment: .topLeading) {
                        VStack(alignment: .leading, spacing: 0) {
                            Text(outcome.loreState == nil ? "Your post is" : "Your post entered").font(.label(.subheadline))
                            Text(stateWord)
                                .font(.system(size: 56, weight: .black, design: .rounded))
                                .lineLimit(1)
                                .minimumScaleFactor(0.5)
                        }
                        .foregroundStyle(SceneStyle.forOutcome(outcome).onSky)
                        .padding(20)
                        .opacity(textIn ? 1 : 0)
                        .scaleEffect(textIn ? 1 : 0.85, anchor: .topLeading)
                    }
            }
            .accessibilityElement()
            .accessibilityLabel("Your post entered \(stateWord). Your co-pilot is \(AvatarMood.forOutcome(outcome).description).")

            VStack(alignment: .leading, spacing: 8) {
                if ImageStore.image(named: recap.post.coverFileName) != nil {
                    HStack(spacing: 12) {
                        PostCover(post: recap.post, width: 54, avatar: model.profile.avatar)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(recap.post.coverSource?.label ?? "").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                            if let url = recap.post.url.flatMap(URL.init(string:)) {
                                Link("Open on TikTok", destination: url).font(.label(.footnote)).tint(PL.violet)
                            }
                        }
                    }
                }
                HStack(spacing: 8) {
                    Text(recap.post.title).lineLimit(1)
                    Text("·")
                    Text(Fmt.day(recap.post.publishedAt, tz: model.profile.schedule.timeZone))
                    if recap.post.source == .sample { Text("· Sample") }
                }
                .font(.label(.subheadline))
                .foregroundStyle(PL.violet)
                Text(headline).font(.display(.title)).fixedSize(horizontal: false, vertical: true)
                Text(line).font(.copy(.body)).foregroundStyle(PL.ink.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
                if let prev = recap.record.previousOutcome {
                    Text("Updated with newer numbers. It was \(prev.label) before.").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                }
            }
        }
    }

    private var stateWord: String {
        switch outcome {
        case .state(let s): s.title
        case .learningBaseline: "Learning"
        case .insufficientData: "Uncharted"
        }
    }

    private var headline: String {
        switch outcome {
        case .state(.eclipse): "A quiet one, and that's okay."
        case .state(.orbit): "Steady, right in your range."
        case .state(.galaxy): "This one reached past your usual."
        case .state(.supernova): "Way past your usual. Let's learn why."
        case .learningBaseline: "Postlore is still learning your usual."
        case .insufficientData: "There's nothing fair to compare yet."
        }
    }

    private var line: String {
        switch outcome {
        case .state(.eclipse): "This post landed below your usual range. Here's what the numbers say and one thing to try next."
        case .state(.orbit): "Right inside your usual range. Steady is useful: it means your format works."
        case .state(.galaxy): "Above your usual range. Worth knowing what made the difference."
        case .state(.supernova): "Far above your usual range. Let's pin down what lit it up."
        case .learningBaseline(let have, let need):
            "Lore States start after \(need) posts. You have \(have) earlier post\(have == 1 ? "" : "s"). Here's what this one shows so far."
        case .insufficientData:
            "Your earlier posts had zero for this number, so a comparison would be misleading."
        }
    }

    private var outdatedNote: some View {
        Panel(tone: .sun) {
            Text("You've added newer numbers.").font(.label(.body))
            Text("This recap stays as it was until you update it, so your history doesn't shift on its own.").font(.copy(.subheadline))
            Button("Update recap") { withAnimation { model.updateRecap(recap.post.id) } }
                .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
        }
    }

    // MARK: Compared with your usual

    private var usualSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 2) {
                SectionHeader(title: "Compared with your usual")
                MetricInfoButton(term: .typical)
            }
            Panel {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(input.ratio.map(Fmt.multiplier) ?? Fmt.value(input.currentValue, for: input.metric))
                        .font(.system(size: 54, weight: .black, design: .rounded))
                        .monospacedDigit()
                        .lineLimit(1)
                        .fixedSize()
                    Text(input.ratio == nil ? input.metric.shortTitle : "your usual \(input.metric.shortTitle)")
                        .font(.label(.subheadline)).foregroundStyle(PL.inkSoft)
                        .fixedSize(horizontal: false, vertical: true)
                }
                switch outcome {
                case .state:
                    Text("\(Fmt.value(input.currentValue, for: input.metric)) on this post, against a usual \(Fmt.value(input.baselineValue ?? 0, for: input.metric)).")
                        .font(.copy(.body))
                case .learningBaseline(let have, let need):
                    SegmentedProgress(filled: have, total: need)
                    Text(have == 0 ? "Your first post sets the starting point."
                         : "Your \(have) earlier post\(have == 1 ? "" : "s") averaged \(Fmt.value(input.baselineValue ?? 0, for: input.metric)). Too few to call it a pattern.")
                        .font(.copy(.body))
                case .insufficientData:
                    EmptyView()
                }
                Text(baselineNote).font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                if let note = input.fallbackNote { Text(note).font(.copy(.footnote)).foregroundStyle(PL.inkSoft) }
                if let proxy = input.metric.proxyNote { Text(proxy).font(.copy(.footnote)).foregroundStyle(PL.inkSoft) }
                if let g = recap.record.goal, g != model.profile.goal {
                    Text("Made when your goal was “\(g.title)”. It keeps that measure so your history doesn't shift.")
                        .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                }
                HStack(spacing: 4) {
                    TermText(text: "What is \(input.metric.title.lowercased())?", term: MetricTerm.forKind(input.metric), font: .label(.footnote))
                }
            }
            .accessibilityElement(children: .combine)

            ForEach(Array(recap.secondary.enumerated()), id: \.offset) { i, c in
                ComparisonRow(comparison: c, tone: [Tone.lime, .pink, .sky][i % 3])
            }
        }
    }

    private var baselineNote: String {
        let n = input.baselineCount
        guard n > 0 else { return "No earlier posts with this number yet." }
        var s = "Your usual is the median of your last \(n) post\(n == 1 ? "" : "s"), not counting this one."
        if input.comparableSnapshotCount < n {
            s += " \(n - input.comparableSnapshotCount) were recorded at a different age, so read it as rough."
        }
        return s
    }

    // MARK: Compared with your best

    private var bestSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Compared with your best")
            Panel {
                if let best = recap.best {
                    let maxV = max(best.value, best.current, 0.0001)
                    BarLine(label: "This post", value: best.current, max: maxV, text: Fmt.value(best.current, for: best.metric), tone: .violet)
                    BarLine(label: best.post.title, value: best.value, max: maxV, text: Fmt.value(best.value, for: best.metric), tone: .sun)
                    Text(best.isNewBest ? "Your new best on this measure."
                         : "\(Fmt.percent(best.value > 0 ? best.current / best.value : 0)) of your best. Best posts show what's possible, not what's expected.")
                        .font(.copy(.body))
                    Text("Best means \(best.metric.bestMeaning).").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                } else {
                    Text("No earlier post to compare with yet. This one sets the bar.").font(.copy(.body))
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: What the numbers suggest

    private var suggestSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "What the numbers show")
            ForEach(Array(recap.notes.enumerated()), id: \.offset) { i, note in
                HStack(alignment: .top, spacing: 14) {
                    Text("\(i + 1)")
                        .font(.number(.headline))
                        .frame(width: 34, height: 32)
                        .chunk([Tone.lavender, .pink, .sky][i % 3], radius: 17, lip: 3)
                        .accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(alignment: .top, spacing: 2) {
                            Text(note.observation).font(.copy(.body)).fixedSize(horizontal: false, vertical: true)
                            if let term = note.term { MetricInfoButton(term: term) }
                        }
                        if let s = note.suggestion {
                            Text("Try: " + s).font(.copy(.subheadline)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
                .accessibilityElement(children: .combine)
            }
            Text("Observations come from your own numbers. Nobody outside TikTok can see exactly why a post was shown to more or fewer people.")
                .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
        }
    }

    // MARK: Your next move

    @ViewBuilder private var nextMoveSection: some View {
        if let quest = recap.quest {
            let t = QuestLibrary.template(quest.templateID)
            VStack(alignment: .leading, spacing: 12) {
                SectionHeader(title: "Your next move", trailing: quest.evidence == .learning ? "An experiment" : nil)
                Button { model.sheet = .quest(quest.id) } label: {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            IconSquare(symbol: "flag.checkered", tone: .white, size: 40)
                            Spacer()
                            switch quest.status {
                            case .accepted: Text("Active").font(.system(.caption, design: .rounded, weight: .heavy)).padding(.horizontal, 9).padding(.vertical, 3).chunk(.white, radius: 10, lip: 2)
                            case .attempted: Text("Tried").font(.system(.caption, design: .rounded, weight: .heavy)).padding(.horizontal, 9).padding(.vertical, 3).chunk(.white, radius: 10, lip: 2)
                            default: EmptyView()
                            }
                        }
                        Text(t.title).font(.display(.title2)).multilineTextAlignment(.leading)
                        Text(t.action).font(.copy(.body)).multilineTextAlignment(.leading)
                        Text(quest.motivation).font(.copy(.subheadline)).opacity(0.75).multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                        Text("Tap for an example").font(.label(.footnote)).foregroundStyle(PL.violetLip)
                    }
                    .foregroundStyle(PL.ink)
                    .padding(18)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .buttonStyle(ChunkPress(tone: .lime, radius: 26, lip: 6))
                .accessibilityElement(children: .combine)
            }
        }
    }

    @ViewBuilder private var acceptBar: some View {
        if let quest = recap.quest, quest.status == .suggested || quest.status == .replaced {
            let replacing = model.data.activeQuest.map { QuestLibrary.template($0.templateID).title }
            VStack(spacing: 6) {
                Button("Accept quest") {
                    withAnimation(.snappy) { model.acceptQuest(quest.id) }
                    acceptedTick.toggle()
                }
                .buttonStyle(.plLime)
                if let replacing {
                    Text("Replaces “\(replacing)”").font(.label(.footnote)).foregroundStyle(PL.inkSoft)
                }
            }
            .padding(.horizontal, Space.margin)
            .padding(.top, 10)
            .padding(.bottom, 6)
            .background(Color.white.overlay(alignment: .top) { Rectangle().fill(PL.whiteLip).frame(height: 2) }.ignoresSafeArea(edges: .bottom))
            .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }

    // MARK: Quest check-in

    private func checkInSection(_ c: RecapPresentation.CheckIn) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Quest check-in")
            Panel(tone: c.tried ? .lime : .white) {
                Text(c.tried ? "You tried “\(QuestLibrary.template(c.quest.templateID).title)” here. That effort counts, whatever the numbers say."
                     : "You skipped “\(QuestLibrary.template(c.quest.templateID).title)” this time. It's still there when you're ready.")
                    .font(.copy(.body))
                if c.tried, let before = c.before, let after = c.after {
                    let maxV = max(before, after, 0.0001)
                    BarLine(label: "This post", value: after, max: maxV, text: Fmt.value(after, for: c.metric), tone: .violet)
                    BarLine(label: c.sourcePost.title, value: before, max: maxV, text: Fmt.value(before, for: c.metric), tone: .white)
                    Text("\(c.metric.title). One post can't prove the quest caused the change, but it's worth noticing.").font(.copy(.footnote))
                } else if c.tried {
                    Text("\(c.metric.title) wasn't entered on both posts, so there's nothing to compare yet.").font(.copy(.footnote))
                }
            }
        }
        .accessibilityElement(children: .combine)
    }

    // MARK: Details

    private var detailsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "The details")
            expandable("numbers", "All numbers", "list.bullet") { allNumbers }
            if recap.chart.count > 1 { expandable("chart", "Against your recent posts", "chart.bar.fill") { chart } }
            expandable("method", "How Postlore decided", "sparkles") { method }
        }
    }

    private func expandable<C: View>(_ key: String, _ title: String, _ symbol: String, @ViewBuilder content: () -> C) -> some View {
        let isOpen = open.contains(key)
        return VStack(alignment: .leading, spacing: 12) {
            Button {
                withAnimation(.spring(duration: 0.35, bounce: 0.2)) { if isOpen { open.remove(key) } else { open.insert(key) } }
            } label: {
                HStack(spacing: 12) {
                    IconSquare(symbol: symbol, tone: .lavender, size: 38)
                    Text(title).font(.label(.body))
                    Spacer()
                    Text(isOpen ? "Hide" : "Show").font(.label(.footnote)).foregroundStyle(PL.violet)
                }
                .foregroundStyle(PL.ink)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(isOpen ? "Expanded" : "Collapsed")
            if isOpen { content().transition(.opacity.combined(with: .move(edge: .top))) }
        }
        .padding(14)
        .chunk(.white, radius: 22)
    }

    private var allNumbers: some View {
        let snap = recap.post.snapshots.first { $0.id == recap.record.snapshotID } ?? recap.post.latestSnapshot
        let m = snap?.metrics
        let rows: [(String, String?)] = [
            ("Views", m.map { Fmt.count($0.views) }),
            ("Likes", m?.likes.map { Fmt.count($0) }),
            ("Comments", m?.comments.map { Fmt.count($0) }),
            ("Shares", m?.shares.map { Fmt.count($0) }),
            ("Saves", m?.saves.map { Fmt.count($0) }),
            ("Average watch time", m?.averageWatchSeconds.map { Fmt.seconds($0) }),
            ("Watched to the end", m?.completionRate.map { Fmt.percent($0, digits: 1) }),
            ("Followers gained", m?.followersGained.map { Fmt.count($0) }),
            ("Link clicks", m?.linkClicks.map { Fmt.count($0) }),
            ("Attributed sales", m?.attributedSales.map { Fmt.count($0) }),
            ("Video length", Fmt.seconds(Double(recap.post.durationSeconds))),
        ]
        return VStack(alignment: .leading, spacing: 10) {
            ForEach(rows, id: \.0) { row in
                HStack {
                    Text(row.0).font(.copy(.subheadline))
                    Spacer()
                    Text(row.1 ?? "Not entered").font(row.1 == nil ? .copy(.subheadline) : .label(.subheadline))
                        .foregroundStyle(row.1 == nil ? PL.inkFaint : PL.ink).monospacedDigit()
                }
                .accessibilityElement(children: .combine)
            }
            if let snap {
                Text("Recorded \(Fmt.dayTime(snap.recordedAt, tz: model.profile.schedule.timeZone)), about \(Int(input.snapshotAgeHours.rounded())) hours after posting. \(snap.source.label).")
                    .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
            }
        }
    }

    private var chart: some View {
        let points = recap.chart
        let summary: String = {
            guard let base = input.baselineValue else { return "Chart of \(input.metric.title)." }
            return "Bar chart of \(input.metric.title) across \(points.count) posts. This post \(Fmt.value(input.currentValue, for: input.metric)), usual \(Fmt.value(base, for: input.metric))."
        }()
        return Chart {
            ForEach(points) { p in
                BarMark(x: .value("Post", p.date, unit: .day), y: .value(input.metric.shortTitle, p.value), width: .ratio(0.62))
                    .foregroundStyle(p.isCurrent ? PL.violet : PL.lavender)
                    .cornerRadius(6)
            }
            if let base = input.baselineValue {
                RuleMark(y: .value("Usual", base))
                    .foregroundStyle(PL.ink.opacity(0.5))
                    .lineStyle(StrokeStyle(lineWidth: 2, lineCap: .round, dash: [2, 5]))
                    .annotation(position: .top, alignment: .leading) { Text("Your usual").font(.label(.caption2)).foregroundStyle(PL.inkSoft) }
            }
        }
        .chartXAxis(.hidden)
        .chartYAxis { AxisMarks(position: .leading) { _ in AxisValueLabel().font(.system(.caption2, design: .rounded, weight: .bold)) } }
        .frame(height: 170)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(summary)
    }

    private var method: some View {
        let t = recap.record.thresholds
        return VStack(alignment: .leading, spacing: 10) {
            Text("Measure: \(input.metric.title.lowercased()), chosen from your goal to \(model.profile.goal.title.lowercased()).")
            Text("Your usual is the median of up to 10 earlier posts. A post is never part of its own baseline, and Lore States start once 5 earlier posts exist.")
            Text("Under \(Fmt.multiplier(t.orbitFloor)) your usual is Eclipse, up to \(Fmt.multiplier(t.galaxyFloor)) is Orbit, up to \(Fmt.multiplier(t.supernovaFloor)) is Galaxy, and beyond that is Supernova. These are Postlore's defaults, not industry standards.")
            Text("Saved \(Fmt.dayTime(recap.record.computedAt, tz: model.profile.schedule.timeZone)) with its inputs, so it won't change unless you update it.")
        }
        .font(.copy(.subheadline))
        .foregroundStyle(PL.inkSoft)
    }
}

// MARK: - Pieces

struct ComparisonRow: View {
    let comparison: MetricComparison
    var tone: Tone = .lavender

    var body: some View {
        let up = (comparison.ratio ?? 1) >= 1 || (comparison.deltaPoints ?? 0) > 0
        HStack(alignment: .center, spacing: 12) {
            IconSquare(symbol: symbol, tone: .white, size: 42)
            VStack(alignment: .leading, spacing: 1) {
                Text(Fmt.value(comparison.current, for: comparison.metric)).font(.number(.title2)).monospacedDigit()
                Text(comparison.metric.title).font(.label(.footnote))
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 5) {
                if let change = Fmt.change(comparison) { DeltaChip(text: change, up: up) }
                Text("Usual \(comparison.baseline.map { Fmt.value($0, for: comparison.metric) } ?? "–")")
                    .font(.label(.caption)).opacity(0.75)
            }
        }
        .foregroundStyle(tone.text)
        .padding(12)
        .chunk(tone, radius: 22)
        .accessibilityElement(children: .combine)
    }

    private var symbol: String {
        switch comparison.metric {
        case .views: "play.fill"
        case .completionRate: "repeat"
        case .averageWatch: "clock.fill"
        case .followersPerView: "person.fill.badge.plus"
        case .savesSharesPerView: "bookmark.fill"
        case .commentsPerView: "bubble.fill"
        case .clicksPerView: "hand.tap.fill"
        case .salesPerView: "cart.fill"
        }
    }
}

/// Chunky horizontal bar: lavender track, colored fill with its own rim.
struct BarLine: View {
    let label: String
    let value: Double
    let max: Double
    let text: String
    var tone: Tone = .violet

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label).font(.label(.subheadline)).lineLimit(1)
                Spacer()
                Text(text).font(.number(.subheadline)).monospacedDigit()
            }
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(PL.lavender)
                    Capsule().fill(tone.fill)
                        .overlay(Capsule().strokeBorder(tone.rim, lineWidth: 2))
                        .frame(width: Swift.max(14, geo.size.width * CGFloat(Swift.min(1, value / max))))
                }
            }
            .frame(height: 14)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(label): \(text)")
    }
}

#Preview("Eclipse recap") {
    let m = AppModel.preview(.fullJourney)
    let id = m.data.postsByDate.last?.id ?? UUID()
    return NavigationStack { PostDetailView(postID: id) }.environment(m)
}


// MARK: - Readings over time

/// Every reading of this post, with growth between them. Corrections are marked; nothing is overwritten silently.
private struct SnapshotHistoryView: View {
    @Environment(AppModel.self) private var model
    let post: Post

    private var snapshots: [MetricSnapshot] { post.snapshots.sorted { $0.recordedAt < $1.recordedAt } }

    var body: some View {
        let snaps = snapshots
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 2) {
                SectionHeader(title: "Readings over time", trailing: "\(snaps.count) reading\(snaps.count == 1 ? "" : "s")")
                MetricInfoButton(term: .snapshot)
            }
            DataGroup {
                if snaps.count > 1 {
                    Chart(snaps) { s in
                        LineMark(x: .value("Days after posting", Analytics.age(of: s, in: post) / 86_400), y: .value("Views", s.metrics.views))
                            .foregroundStyle(PL.violet)
                            .interpolationMethod(.monotone)
                        PointMark(x: .value("Days after posting", Analytics.age(of: s, in: post) / 86_400), y: .value("Views", s.metrics.views))
                            .foregroundStyle(PL.violet)
                    }
                    .chartXAxisLabel("Days after posting", alignment: .center)
                    .chartYAxis {
                        AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { v in
                            AxisGridLine().foregroundStyle(PL.hairline)
                            AxisValueLabel { if let d = v.as(Double.self) { Text(Fmt.count(d)) } }
                        }
                    }
                    .frame(height: 130)
                    .padding(.vertical, 12)
                    .locksPaging()
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel("Views grew from \(Fmt.count(snaps.first?.metrics.views ?? 0)) to \(Fmt.count(snaps.last?.metrics.views ?? 0)) across \(snaps.count) readings.")
                    Hairline()
                }
                ForEach(Array(snaps.reversed().enumerated()), id: \.element.id) { i, s in
                    if i > 0 { Hairline() }
                    let prev = snaps.firstIndex(of: s).flatMap { $0 > 0 ? snaps[$0 - 1] : nil }
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(Fmt.dayTime(s.recordedAt, tz: model.profile.schedule.timeZone)).font(.label(.footnote))
                            Text("\(ageText(s)) · \(s.source.label)\(s.correctedAt == nil ? "" : " · corrected")")
                                .font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                        }
                        Spacer()
                        VStack(alignment: .trailing, spacing: 2) {
                            Text("\(Fmt.count(s.metrics.views)) views").font(.label(.subheadline)).monospacedDigit()
                            if let prev {
                                let diff = s.metrics.views - prev.metrics.views
                                Text("\(diff >= 0 ? "+" : "−")\(Fmt.count(abs(diff))) since last").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                            }
                        }
                    }
                    .padding(.vertical, 9)
                    .accessibilityElement(children: .combine)
                }
                if let latest = post.latestMetrics, latest.totalPlaySeconds != nil || latest.trafficSourcePercentages != nil {
                    Hairline()
                    VStack(alignment: .leading, spacing: 4) {
                        if let seconds = latest.totalPlaySeconds { Text("Total play time: \(Fmt.seconds(seconds))").font(.copy(.footnote)) }
                        if let traffic = latest.trafficSourcePercentages {
                            ForEach(traffic.keys.sorted(), id: \.self) { key in
                                HStack { Text(key); Spacer(); Text(Fmt.percent((traffic[key] ?? 0) / 100, digits: 1)) }.font(.copy(.footnote))
                            }
                        }
                    }
                    .padding(.vertical, 9)
                }
            }
            HStack(spacing: 10) {
                Button("Add newer numbers") { model.sheet = .editPost(post.id, .reading) }
                    .buttonStyle(ChunkyButtonStyle(tone: .white, compact: true))
                if !snaps.isEmpty {
                    Button("Fix a reading") { model.sheet = .editPost(post.id, .correction) }
                        .buttonStyle(ChunkyButtonStyle(tone: .white, compact: true))
                }
            }
            Text(snaps.count > 1 ? "Each reading keeps its date, so you can see how the post kept growing."
                 : "Add newer numbers in a few days to see how this post keeps growing.")
                .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
        }
    }

    private func ageText(_ s: MetricSnapshot) -> String {
        let h = Analytics.age(of: s, in: post) / 3600
        return h < 48 ? "\(Int(h.rounded()))h after posting" : "day \(Int((h / 24).rounded())) after posting"
    }
}
