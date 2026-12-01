import SwiftUI

/// "You": your co-pilot, your setup, and your data. Every control here is Postlore's own.
struct ProfileView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var asSheet = false
    @State private var confirmDelete = false
    @State private var confirmReset: DemoScenario?
    @State private var showMethod = false
    @State private var showAvatarEditor = false
    @State private var editName = ""
    @State private var editHandle = ""
    @State private var showIdentityEditor = false

    var body: some View {
        NavigationStack {
            ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: Space.section) {
                    if asSheet {
                        HStack {
                            Text("Settings").font(.display(.largeTitle))
                            Spacer()
                            Button("Done") { dismiss() }.buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
                        }
                    } else {
                        HStack {
                            Text("You").font(.display(.largeTitle))
                            Spacer()
                            if model.isDemo { DemoBadge() }
                        }
                    }
                    hero
                    identitySection
                    dataSection
                    goalSection
                    nicheSection
                    formatSection
                    paceSection.id("pace")
                    if !model.isDemo { remindersSection }
                    learnSection
                    demoSection
                    dangerSection.id("danger")
                }
                .foregroundStyle(PL.ink)
                .padding(.horizontal, Space.margin)
                .padding(.top, 8)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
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
            .background(StarCanvas())
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showIdentityEditor) {
                NavigationStack {
                    ScrollView {
                        VStack(alignment: .leading, spacing: 18) {
                            Text("Your creator profile").font(.display(.largeTitle))
                            ChunkyField(label: "Name", placeholder: "Your name", text: $editName)
                            ChunkyField(label: "TikTok @", placeholder: "@yourhandle", text: $editHandle)
                            Text("Profile labels only. No TikTok account is connected.").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                            Button("Save changes") {
                                model.updateCreatorIdentity(name: editName, handle: editHandle)
                                showIdentityEditor = false
                            }.buttonStyle(.plLime)
                        }.padding(20)
                    }
                    .background(StarCanvas())
                    .toolbar { ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showIdentityEditor = false } } }
                }
            }
            .navigationDestination(isPresented: $showMethod) { MethodologyView() }
            .fullScreenCover(isPresented: $showAvatarEditor) {
                NavigationStack {
                    AvatarEditorView()
                        .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { showAvatarEditor = false } } }
                }
            }
        }
        .chunkyConfirm($confirmDelete, title: "Delete your posts and Fuel?",
                       message: "Everything you've entered leaves this device for good. Your setup stays. Demo data isn't touched.",
                       confirm: "Delete for good") { model.deletePersonalData() }
        .chunkyConfirm(Binding(get: { confirmReset != nil }, set: { if !$0 { confirmReset = nil } }),
                       title: "Restart the demo?",
                       message: "Sample posts, quests, and Fuel start fresh. Your own posts stay as they are.",
                       confirm: "Restart demo", tone: .violet) {
            if let s = confirmReset {
                model.resetDemo(s)
                if !model.isDemo { model.setMode(.demo) }
                if asSheet { dismiss() }
            }
        }
    }

    // MARK: Hero

    private var hero: some View {
        let tried = model.data.attempts.filter(\.tried).count
        return VStack(spacing: 16) {
            HStack(alignment: .center, spacing: 8) {
                ZStack {
                    MascotBackdrop(blob: PL.lime, swoosh: PL.pink)
                    AvatarView(config: model.profile.avatar, mood: .happy).padding(.horizontal, 16).offset(y: 8)
                }
                .frame(width: 150, height: 140)
                VStack(alignment: .leading, spacing: 4) {
                    Text("Your co-pilot").font(.display(.title2)).foregroundStyle(.white)
                    Text(model.profile.goal.title).font(.label(.subheadline)).foregroundStyle(.white.opacity(0.9))
                    Text(model.profile.nicheLabel).font(.label(.subheadline)).foregroundStyle(.white.opacity(0.7))
                }
                Spacer(minLength: 0)
            }
            HStack(spacing: 8) {
                stat("\(model.data.totalFuel)", "Fuel", .sun)
                stat("\(tried)", "Quests tried", .pink)
                stat("\(model.data.posts.count)", "Posts", .sky)
            }
            Button("Edit Avatar") { showAvatarEditor = true }
                .buttonStyle(.plLime)
        }
        .padding(16)
        .background {
            ZStack {
                PL.violet
                Canvas { ctx, size in
                    for (x, y, r) in [(0.9, 0.12, 9.0), (0.62, 0.08, 5.0), (0.95, 0.5, 6.0), (0.08, 0.92, 5.0)] {
                        ctx.fill(CharacterRenderer.sparkle(center: CGPoint(x: size.width * x, y: size.height * y), radius: r), with: .color(.white.opacity(0.5)))
                    }
                }
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 28, style: .continuous).strokeBorder(PL.violetLip, lineWidth: 2))
        .background(RoundedRectangle(cornerRadius: 28, style: .continuous).fill(PL.violetLip).offset(y: 6))
        .padding(.bottom, 6)
    }

    private func stat(_ value: String, _ label: String, _ tone: Tone) -> some View {
        VStack(spacing: 0) {
            Text(value).font(.number(.title3)).monospacedDigit()
            Text(label).font(.label(.caption)).lineLimit(1).minimumScaleFactor(0.8)
        }
        .foregroundStyle(PL.ink)
        .frame(maxWidth: .infinity, minHeight: 56)
        .chunk(tone, radius: 16, lip: 3)
        .accessibilityElement(children: .combine)
    }

    // MARK: Sections

    private var dataSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Whose posts")
            ChunkySegment(options: [(DataMode.personal, "My posts"), (DataMode.demo, "Demo journey")],
                          selection: Binding(get: { model.mode }, set: { model.setMode($0) }))
            Text(model.isDemo ? "Made-up sample numbers. Your own posts are kept separately and untouched."
                 : "Entered by you, kept on this device. Postlore isn't connected to TikTok.")
                .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
        }
    }

    private var identitySection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Creator profile")
            Panel {
                HStack(spacing: 12) {
                    IconSquare(symbol: "person.crop.circle", tone: .lavender, size: 44)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(model.personal.profile.creatorName.isEmpty ? "Your name" : model.personal.profile.creatorName).font(.label(.body))
                        Text(model.personal.profile.accountHandle.isEmpty ? "Add your TikTok handle" : "@" + model.personal.profile.accountHandle)
                            .font(.copy(.subheadline)).foregroundStyle(PL.inkSoft)
                    }
                    Spacer()
                    Button("Edit") {
                        editName = model.personal.profile.creatorName
                        editHandle = model.personal.profile.accountHandle
                        showIdentityEditor = true
                    }.buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
                }
            }
            if model.isDemo {
                Text("Your identity is saved to your personal profile. Goal and schedule changes below apply to the sample journey; switch to My posts to edit your real plan.")
                    .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
            }
        }
    }

    private var goalSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Your goal")
            ForEach(Array(CreatorGoal.allCases.enumerated()), id: \.element) { i, goal in
                ChoiceCard(title: goal.title, subtitle: goal.blurb, symbol: goal.symbol,
                           selected: model.profile.goal == goal, tone: Tone.cycle[i % Tone.cycle.count]) {
                    model.updateProfile { $0.goal = goal }
                }
            }
        }
    }

    private var nicheSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "What you make")
            FlowLayout(spacing: 8) {
                ForEach(ContentNiche.allCases) { n in
                    ChoiceChip(title: n.title, selected: model.profile.niche == n, tone: .pink) { model.updateProfile { $0.niche = n } }
                }
            }
            if model.profile.niche == .other {
                ChunkyField(label: "In a few words", placeholder: "Plant care, sneakers, chess…",
                            text: Binding(get: { model.profile.customNiche }, set: { v in model.updateProfile { $0.customNiche = v } }))
            }
        }
    }

    private var formatSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "How you film")
            FlowLayout(spacing: 8) {
                ForEach(ContentFormat.allCases) { f in
                    ChoiceChip(title: f.title, symbol: f.symbol, selected: model.profile.format == f, tone: .sky) { model.updateProfile { $0.format = f } }
                }
            }
        }
    }

    private var paceSection: some View {
        let s = model.profile.schedule
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Posting pace")
            Panel {
                ChunkyStepper(value: Binding(get: { s.postsPerWeek }, set: { v in model.updateProfile { $0.schedule.postsPerWeek = v } }),
                              range: 1...14, unit: { $0 == 1 ? "post a week" : "posts a week" })
                    .frame(maxWidth: .infinity)
                Rule()
                Text("Days that usually work").font(.label(.subheadline))
                FlowLayout(spacing: 6) {
                    ForEach(Weekday.displayOrder) { day in
                        let on = s.preferredDays.contains(day)
                        ChoiceChip(title: day.short, selected: on, tone: .lime) {
                            model.updateProfile { p in
                                if on { p.schedule.preferredDays.remove(day) } else { p.schedule.preferredDays.insert(day) }
                            }
                        }
                    }
                }
                Rule()
                Toggle(isOn: Binding(get: { s.isPaused }, set: { v in model.updateProfile { $0.schedule.isPaused = v } })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Take a break").font(.label(.body))
                        Text("Pauses your pace. Nothing you've earned goes away.").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                    }
                }
                .toggleStyle(ChunkyToggleStyle())
            }
        }
    }

    private var remindersSection: some View {
        let n = model.personal.profile.notifications
        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Nudges")
            Panel {
                Toggle(isOn: Binding(get: { n.recapReminders }, set: { on in Task { await model.setRecapReminders(on) } })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Recap is ready").font(.label(.body))
                        Text("24 hours after a post goes live, so you can add fresh numbers.").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                    }
                }
                .toggleStyle(ChunkyToggleStyle())
                Rule()
                Toggle(isOn: Binding(get: { n.scheduleReminders }, set: { on in Task { await model.setScheduleReminders(on) } })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Posting days").font(.label(.body))
                        Text("On the days you picked above.").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                    }
                }
                .toggleStyle(ChunkyToggleStyle())
                if n.scheduleReminders {
                    FlowLayout(spacing: 6) {
                        ForEach([(9, "Morning"), (12, "Noon"), (15, "Afternoon"), (18, "Evening"), (21, "Night")], id: \.0) { hour, title in
                            ChoiceChip(title: title, selected: model.profile.schedule.reminderHour == hour, tone: .sun) {
                                model.updateProfile { $0.schedule.reminderHour = hour }
                            }
                        }
                    }
                }
            }
        }
    }

    private var learnSection: some View {
        Button { showMethod = true } label: {
            HStack(spacing: 14) {
                IconSquare(symbol: "sparkles", tone: .sky, size: 46)
                VStack(alignment: .leading, spacing: 2) {
                    Text("How Postlore reads your numbers").font(.label(.body))
                    Text("States, baselines, quests, privacy").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                }
                Spacer(minLength: 0)
            }
            .foregroundStyle(PL.ink)
            .padding(14)
        }
        .buttonStyle(ChunkPress(tone: .white))
    }

    private var demoSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Demo")
            HStack(spacing: 10) {
                ForEach(DemoScenario.allCases) { s in
                    Button(s == .fullJourney ? "Full journey" : "New creator") { confirmReset = s }
                        .buttonStyle(ChunkyButtonStyle(tone: .white, compact: true))
                }
            }
            Text("Restart the sample from the start. “New creator” shows a recap that's still learning, plus one waiting to open.")
                .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
        }
    }

    private var dangerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Button("Delete my posts and Fuel") { confirmDelete = true }
                .buttonStyle(ChunkyButtonStyle(tone: .danger))
            Text("Removes everything you've entered from this device. Your setup choices stay.")
                .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
        }
    }
}

struct MethodologyView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                BackPill { dismiss() }
                Text("How Postlore reads your numbers").font(.display(.largeTitle))
                item("Where numbers come from", "sparkles", .lavender,
                     "You import and confirm screenshots or type numbers in from TikTok Studio, or you’re viewing the sample journey. Postlore isn't connected to TikTok and never asks for your password. A pasted link is saved for reference and fetches nothing.")
                item("Your usual", "chart.bar.fill", .lime,
                     "Each post is compared with the median of up to 10 of your earlier posts. Never other creators, and never the post itself. Snapshots recorded at a similar post age are preferred, and the recap says when they differ.")
                item("Lore States", "moon.stars.fill", .pink,
                     "Eclipse, Orbit, Galaxy, and Supernova come from one measure divided by your usual: under 0.70×, up to 1.25×, up to 2×, and beyond. These are Postlore's defaults, not industry standards. With fewer than 5 earlier posts you'll see “Learning” instead.")
                item("Which measure", "target", .sky,
                     "Followers per 1K views for growth. Saves and shares per 1K views for credibility, a stand-in rather than proof. Sales or clicks per 1K views for sales. If those aren't there, views, with a note.")
                item("Quests", "flag.checkered", .sun,
                     "Quests come from a small hand-written library and only use the numbers you entered. They're things to test, not proof of what caused a result. Nobody outside TikTok can see exactly why a post was shown to more or fewer people.")
                item("Privacy", "lock.fill", .lavender,
                     "Everything stays on this device. No account, nothing sent anywhere.")
            }
            .foregroundStyle(PL.ink)
            .padding(.horizontal, Space.margin)
            .padding(.top, 8)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background(StarCanvas())
        .toolbar(.hidden, for: .navigationBar)
    }

    private func item(_ title: String, _ symbol: String, _ tone: Tone, _ body: String) -> some View {
        Panel {
            HStack(spacing: 12) {
                IconSquare(symbol: symbol, tone: tone, size: 40)
                Text(title).font(.display(.title3))
            }
            Text(body).font(.copy(.body)).foregroundStyle(PL.ink.opacity(0.85))
        }
    }
}

#Preview {
    ProfileView().environment(AppModel.preview(.fullJourney))
}
