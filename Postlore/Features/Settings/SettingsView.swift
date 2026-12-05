import SwiftUI
import PhotosUI

/// "You": a structured personal hub. Each row opens one focused page.
struct ProfileView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    var asSheet = false
    @State private var sheetPath: [YouRoute] = []

    var body: some View {
        @Bindable var model = model
        NavigationStack(path: asSheet ? $sheetPath : $model.youPath) {
            YouHub(asSheet: asSheet, close: { dismiss() }, open: { route in
                if asSheet { sheetPath.append(route) } else { model.youPath.append(route) }
            })
            .navigationDestination(for: YouRoute.self) { route in
                page(route).environment(\.backTitle, parentTitle(of: route))
            }
        }
    }

    private func parentTitle(of route: YouRoute) -> String {
        let path = asSheet ? sheetPath : model.youPath
        guard let i = path.lastIndex(of: route), i > 0 else { return "You" }
        return path[i - 1].title
    }

    @ViewBuilder private func page(_ route: YouRoute) -> some View {
                switch route {
                case .profile: CreatorProfilePage()
                case .goals: GoalsPage()
                case .content: ContentPreferencesPage()
                case .schedule: SchedulePage()
                case .avatar: AvatarEditorView()
                case .notifications: NotificationsPage()
                case .sources: DataSourcesPage()
                case .privacy: PrivacyPage()
                case .help, .glossary: GlossaryPage()
                case .method: MethodologyView()
                }
    }
}

private struct YouHub: View {
    @Environment(AppModel.self) private var model
    let asSheet: Bool
    let close: () -> Void
    let open: (YouRoute) -> Void

    var body: some View {
        let p = model.personal.profile
        let plan = model.profile
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if asSheet {
                    HStack {
                        Text("You").font(.display(.largeTitle))
                        Spacer()
                        Button("Done", action: close).buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
                    }
                } else {
                    AppHeader()
                    Text("You").font(.display(.largeTitle))
                }

                profileCard(p)

                HubGroup(title: "Your plan") {
                    HubRow(symbol: plan.goal.symbol, tone: .lime, title: YouRoute.goals.title,
                           summary: "\(plan.goal.title) · measured by \(DashMetric.forGoal(plan.goal).chipTitle.lowercased())") { open(.goals) }
                    HubRow(symbol: "square.grid.2x2.fill", tone: .sky, title: YouRoute.content.title,
                           summary: "\(plan.nicheLabel) · \(plan.format.title)\(plan.topicList.isEmpty ? "" : " · \(plan.topicList.count) topics")") { open(.content) }
                    HubRow(symbol: "calendar", tone: .sun, title: YouRoute.schedule.title, summary: scheduleSummary(plan.schedule), showsDivider: false) { open(.schedule) }
                }

                HubGroup(title: "App") {
                    HubRow(symbol: "paintpalette.fill", tone: .pink, title: YouRoute.avatar.title, summary: unlockSummary) { open(.avatar) }
                    HubRow(symbol: "bell.fill", tone: .lavender, title: YouRoute.notifications.title, summary: notificationSummary, showsDivider: false) { open(.notifications) }
                }

                HubGroup(title: "Your data") {
                    HubRow(symbol: "externaldrive.fill", tone: .sky, title: YouRoute.sources.title,
                           summary: model.isDemo ? "Showing the demo journey" : "Showing \(InsightsEngine.posts(model.personal.posts.count)) of yours") { open(.sources) }
                    HubRow(symbol: "lock.fill", tone: .lime, title: YouRoute.privacy.title, summary: "Stored on this device · delete anytime", showsDivider: false) { open(.privacy) }
                }

                HubGroup(title: "Help") {
                    HubRow(symbol: "book.closed.fill", tone: .sun, title: YouRoute.glossary.title, summary: "What each number means and how it's worked out") { open(.glossary) }
                    HubRow(symbol: "sparkles", tone: .pink, title: YouRoute.method.title, summary: "Baselines, Lore States, quests", showsDivider: false) { open(.method) }
                }
            }
            .foregroundStyle(PL.ink)
            .padding(.horizontal, Space.margin)
            .padding(.top, asSheet ? 18 : 0)
            .padding(.bottom, 32)
        }
        .scrollIndicators(.hidden)
        .background(StarCanvas())
        .toolbar(.hidden, for: .navigationBar)
    }

    private func profileCard(_ p: CreatorProfile) -> some View {
        Button { open(.profile) } label: {
            HStack(spacing: 14) {
                CreatorImage(profile: p, avatar: model.profile.avatar, size: 64)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Creator profile").font(.label(.caption)).foregroundStyle(PL.violet).textCase(nil)
                    Text(p.creatorName.isEmpty ? "Set up your profile" : p.creatorName).font(.display(.title3))
                    Text(p.accountHandle.isEmpty ? "Name, handle, photo, and bio" : "@" + p.accountHandle).font(.copy(.subheadline)).foregroundStyle(PL.inkSoft)
                    if let bio = p.bio?.nilIfBlank {
                        Text(bio).font(.copy(.footnote)).foregroundStyle(PL.inkSoft).lineLimit(2).multilineTextAlignment(.leading)
                    }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.heavy)).foregroundStyle(PL.inkFaint)
            }
            .foregroundStyle(PL.ink)
            .padding(14)
        }
        .buttonStyle(ChunkPress(tone: .white, radius: 24))
        .accessibilityHint("Opens your creator profile")
    }

    private var unlockSummary: String {
        let all = AvatarWardrobe.unlockables()
        let fuel = model.data.totalFuel
        let next = all.first { $0.fuel > fuel }
        return "\(all.filter { $0.fuel <= fuel }.count) of \(all.count) unlocked" + (next.map { " · next at \($0.fuel) Fuel" } ?? "")
    }

    private var notificationSummary: String {
        if model.isDemo { return "Only for your own posts" }
        let n = model.personal.profile.notifications
        switch (n.recapReminders, n.scheduleReminders) {
        case (true, true): return "Recaps and posting days"
        case (true, false): return "Recaps only"
        case (false, true): return "Posting days only"
        case (false, false): return "Off"
        }
    }
}

func scheduleSummary(_ s: PostingSchedule) -> String {
    if s.isPaused { return "Paused" }
    let days = Weekday.displayOrder.filter { s.preferredDays.contains($0) }.map(\.short).joined(separator: " ")
    return "\(s.postsPerWeek) a week" + (days.isEmpty ? " · any day" : " · \(days)")
}

extension String {
    var nilIfBlank: String? { trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : self }
}

/// The creator's own photo when set, otherwise their co-pilot.
struct CreatorImage: View {
    let profile: CreatorProfile
    var avatar: AvatarConfiguration
    var size: CGFloat = 56

    var body: some View {
        Group {
            if let img = ImageStore.image(named: profile.imageFileName) {
                Image(uiImage: img).resizable().scaledToFill()
            } else {
                ZStack {
                    PL.lavender
                    AvatarView(config: avatar, mood: .happy, animated: false).padding(size * 0.08).offset(y: size * 0.1)
                }
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(PL.whiteLip, lineWidth: 2))
        .accessibilityHidden(true)
    }
}

// MARK: - Creator profile

struct CreatorProfilePage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    @State private var draft = CreatorProfile()
    @State private var loaded = false
    @State private var picked: PhotosPickerItem?
    @State private var newImage: String?
    @State private var saved = false

    var body: some View {
        DetailPage(title: YouRoute.profile.title, subtitle: "Only your name appears on Home. Nothing here connects to TikTok.") {
            HStack(spacing: 16) {
                CreatorImage(profile: draft, avatar: model.profile.avatar, size: 84)
                VStack(alignment: .leading, spacing: 8) {
                    Text("Creator image").font(.label(.subheadline))
                    Text("Optional. Shown on your profile card.").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                    HStack(spacing: 8) {
                        let pickTitle = draft.imageFileName == nil ? "Choose photo" : "Replace"
                        PhotosPicker(selection: $picked, matching: .images) {
                            Text(pickTitle).font(.label(.footnote))
                                .padding(.horizontal, 12).frame(minHeight: 34)
                                .background(Capsule().fill(PL.lime)).overlay(Capsule().strokeBorder(PL.limeLip, lineWidth: 2))
                        }
                        .foregroundStyle(PL.ink)
                        if draft.imageFileName != nil {
                            Button("Remove") { draft.imageFileName = nil }
                                .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
                        }
                    }
                }
            }

            section("Identity") {
                ChunkyField(label: "Display name", placeholder: "Your name", text: binding(\.displayName), hint: "Used in your Home greeting.")
                VStack(alignment: .leading, spacing: 6) {
                    ChunkyField(label: "TikTok handle", placeholder: "@yourhandle", text: binding(\.tiktokHandle),
                                hint: "Lets Postlore notice when a pasted link is from a different account.")
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                    if let url = CreatorProfile(tiktokHandle: CreatorProfile.cleanHandle(draft.accountHandle)).profileURL {
                        Link(destination: url) {
                            Label(url.absoluteString.replacingOccurrences(of: "https://", with: ""), systemImage: "arrow.up.right.square")
                                .font(.label(.footnote))
                        }
                        .tint(PL.violet)
                    } else if !draft.accountHandle.isEmpty {
                        Text("Handles use letters, numbers, underscores, and periods.").font(.copy(.caption)).foregroundStyle(PL.dangerLip)
                    }
                }
            }

            section("About your content") {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Short bio").font(.label(.subheadline))
                    TextField("", text: binding(\.bio), prompt: Text("Thrift flips and styling on a budget").foregroundStyle(PL.inkFaint), axis: .vertical)
                        .lineLimit(2...4)
                        .font(.copy(.body))
                        .padding(12)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
                        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(PL.whiteLip, lineWidth: 2))
                        .onChange(of: draft.bio ?? "") { _, v in if v.count > 160 { draft.bio = String(v.prefix(160)) } }
                    Text("\((draft.bio ?? "").count)/160 · A reminder of your positioning, shown on your profile card.")
                        .font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                }
                ChunkyField(label: "Brand or channel name", placeholder: "Optional", text: binding(\.brandName))
                ChunkyField(label: "Who you make videos for", placeholder: "Budget shoppers in their 20s", text: binding(\.audience),
                            hint: "Shown with quest examples so ideas stay pointed at your audience.")
            }

            section("Related") {
                DataGroup(padding: 0) {
                    HubRow(symbol: "square.grid.2x2.fill", tone: .sky, title: "Niche and formats", summary: model.profile.nicheLabel) { model.youPath.append(.content) }
                    HubRow(symbol: "calendar", tone: .sun, title: "Schedule and time zone", summary: model.profile.schedule.timeZone.identifier, showsDivider: false) { model.youPath.append(.schedule) }
                }
            }

            Button(saved ? "Saved" : "Save profile") {
                model.updateIdentity { p in
                    p.displayName = draft.displayName
                    p.tiktokHandle = draft.tiktokHandle
                    p.bio = draft.bio?.nilIfBlank
                    p.brandName = draft.brandName?.nilIfBlank
                    p.audience = draft.audience?.nilIfBlank
                    p.imageFileName = draft.imageFileName
                }
                newImage = nil
                saved = true
                dismiss()
            }
            .buttonStyle(.plLime)
        }
        .onAppear {
            guard !loaded else { return }
            loaded = true
            draft = model.personal.profile
        }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data),
                   let name = try? ImageStore.save(img, maxDimension: 600) {
                    if let previous = newImage { ImageStore.delete(previous) }
                    newImage = name
                    draft.imageFileName = name
                }
                picked = nil
            }
        }
        .onDisappear { if let n = newImage, !saved { ImageStore.delete(n) } }
    }

    private func binding(_ key: WritableKeyPath<CreatorProfile, String?>) -> Binding<String> {
        Binding(get: { draft[keyPath: key] ?? "" }, set: { draft[keyPath: key] = $0 })
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(title).font(.display(.title3))
            content()
        }
    }
}

// MARK: - Goals

struct GoalsPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        DetailPage(title: YouRoute.goals.title, subtitle: "Your goal picks the number each recap focuses on.") {
            VStack(spacing: 10) {
                ForEach(Array(CreatorGoal.allCases.enumerated()), id: \.element) { i, goal in
                    ChoiceCard(title: goal.title, subtitle: goal.blurb, symbol: goal.symbol,
                               selected: model.profile.goal == goal, tone: Tone.cycle[i % Tone.cycle.count]) {
                        model.updateProfile { $0.goal = goal }
                    }
                }
            }
            DataGroup {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text("Measured by").font(.label(.subheadline))
                        Spacer()
                        TermText(text: measureTitle, term: measureTerm, font: .label(.subheadline))
                    }
                    Text(measureNote).font(.copy(.footnote)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                .padding(.vertical, 12)
                Hairline()
                Text("New recaps use your current goal. Past recaps keep the goal they were made with, so your history doesn't change meaning.")
                    .font(.copy(.footnote)).foregroundStyle(PL.inkSoft).padding(.vertical, 12)
            }
        }
    }

    private var measureTitle: String {
        switch model.profile.goal {
        case .growFollowers: "Follows per 1K views"
        case .buildCredibility: "Saves + shares per 1K views"
        case .driveSales: "Sales or clicks per 1K views"
        }
    }

    private var measureTerm: MetricTerm {
        switch model.profile.goal {
        case .growFollowers: .followersPerK
        case .buildCredibility: .savesSharesPerK
        case .driveSales: .salesPerK
        }
    }

    private var measureNote: String {
        switch model.profile.goal {
        case .growFollowers: "Needs followers gained on your posts. Without it, recaps compare views and say so."
        case .buildCredibility: "Needs saves and shares. A stand-in for credibility, not proof of it."
        case .driveSales: "Needs attributed sales, or link clicks as a fallback, from your own shop or link tool."
        }
    }
}

// MARK: - Content preferences

struct ContentPreferencesPage: View {
    @Environment(AppModel.self) private var model
    @State private var newTopic = ""

    var body: some View {
        DetailPage(title: YouRoute.content.title, subtitle: "Used for quest examples and post labels.") {
            VStack(alignment: .leading, spacing: 10) {
                Text("Niche").font(.display(.title3))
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
            VStack(alignment: .leading, spacing: 10) {
                Text("Main format").font(.display(.title3))
                Text("Pre-selected when you add a post, and used to tailor quest examples.").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                FlowLayout(spacing: 8) {
                    ForEach(ContentFormat.allCases) { f in
                        ChoiceChip(title: f.title, symbol: f.symbol, selected: model.profile.format == f, tone: .sky) { model.updateProfile { $0.format = f } }
                    }
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("Topics").font(.display(.title3))
                Text("Your own labels, offered when you add a post. Insights compares topics once each has 2 posts.")
                    .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                if !model.profile.topicList.isEmpty {
                    FlowLayout(spacing: 6) {
                        ForEach(model.profile.topicList, id: \.self) { t in
                            Button { model.updateProfile { $0.topics?.removeAll { $0 == t } } } label: {
                                HStack(spacing: 6) {
                                    Text(t).font(.label(.subheadline))
                                    Image(systemName: "xmark").font(.caption2.weight(.heavy))
                                }
                                .foregroundStyle(PL.ink).padding(.horizontal, 12).frame(minHeight: 36)
                            }
                            .buttonStyle(ChunkPress(tone: .pink, radius: 13, lip: 3))
                            .accessibilityLabel("Remove topic \(t)")
                        }
                    }
                }
                HStack(spacing: 8) {
                    ChunkyField(label: "Add a topic", placeholder: "Thrift flips", text: $newTopic)
                    Button("Add") { addTopic() }
                        .buttonStyle(ChunkyButtonStyle(tone: .lime, fullWidth: false, compact: true))
                        .padding(.top, 24)
                        .disabled(newTopic.nilIfBlank == nil)
                }
            }
        }
    }

    private func addTopic() {
        guard let t = newTopic.nilIfBlank?.trimmingCharacters(in: .whitespacesAndNewlines), !model.profile.topicList.contains(t) else { return }
        model.updateProfile { $0.topics = ($0.topics ?? []) + [t] }
        newTopic = ""
    }
}

// MARK: - Schedule

struct SchedulePage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let s = model.profile.schedule
        DetailPage(title: YouRoute.schedule.title, subtitle: "Sets your weekly target. It never stops you posting.") {
            DataGroup {
                ChunkyStepper(value: Binding(get: { s.postsPerWeek }, set: { v in model.updateProfile { $0.schedule.postsPerWeek = v } }),
                              range: 1...14, unit: { $0 == 1 ? "post a week" : "posts a week" })
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 14)
                Hairline()
                VStack(alignment: .leading, spacing: 8) {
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
                    Text("Shown on Home and used for optional reminders.").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                }
                .padding(.vertical, 14)
                Hairline()
                Toggle(isOn: Binding(get: { s.isPaused }, set: { v in model.updateProfile { $0.schedule.isPaused = v } })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Take a break").font(.label(.body))
                        Text("Pauses your pace. Nothing you've earned goes away.").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                    }
                }
                .toggleStyle(ChunkyToggleStyle())
                .padding(.vertical, 14)
            }
            VStack(alignment: .leading, spacing: 8) {
                Text("Time zone").font(.display(.title3))
                DataGroup {
                    HStack {
                        VStack(alignment: .leading, spacing: 2) {
                            Text(s.timeZone.localizedName(for: .generic, locale: .current) ?? s.timeZoneID).font(.label(.subheadline))
                            Text("Weeks run Monday to Sunday here, for your target and Fuel.").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 12)
                    if s.timeZoneID != TimeZone.current.identifier {
                        Hairline()
                        Button("Use this device's time zone (\(TimeZone.current.identifier))") {
                            model.updateProfile { $0.schedule.timeZoneID = TimeZone.current.identifier }
                        }
                        .font(.label(.footnote)).foregroundStyle(PL.violet).padding(.vertical, 12)
                    }
                }
            }
            Text("Posting Fuel counts up to \(max(1, s.postsPerWeek)) new post\(s.postsPerWeek == 1 ? "" : "s") a week.").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
        }
    }
}

// MARK: - Notifications

struct NotificationsPage: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let n = model.personal.profile.notifications
        DetailPage(title: YouRoute.notifications.title) {
            if model.isDemo {
                Text("Reminders only cover your own posts. Switch to My posts in Data sources to change them.")
                    .font(.copy(.subheadline)).foregroundStyle(PL.inkSoft)
            }
            DataGroup {
                Toggle(isOn: Binding(get: { n.recapReminders }, set: { on in Task { await model.setRecapReminders(on) } })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Recap is ready").font(.label(.body))
                        Text("\(Int(model.config.recapDelay / 3600)) hours after a post goes live, so you can add fresh numbers.").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                    }
                }
                .toggleStyle(ChunkyToggleStyle())
                .padding(.vertical, 14)
                Hairline()
                Toggle(isOn: Binding(get: { n.scheduleReminders }, set: { on in Task { await model.setScheduleReminders(on) } })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Posting days").font(.label(.body))
                        Text("On the days in your posting schedule.").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                    }
                }
                .toggleStyle(ChunkyToggleStyle())
                .padding(.vertical, 14)
                if n.scheduleReminders {
                    Hairline()
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Reminder time").font(.label(.subheadline))
                        FlowLayout(spacing: 6) {
                            ForEach([(9, "Morning"), (12, "Noon"), (15, "Afternoon"), (18, "Evening"), (21, "Night")], id: \.0) { hour, title in
                                ChoiceChip(title: title, selected: model.personal.profile.schedule.reminderHour == hour, tone: .sun) {
                                    model.updateProfile { $0.schedule.reminderHour = hour }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 14)
                }
            }
            .disabled(model.isDemo)
            .opacity(model.isDemo ? 0.5 : 1)
        }
    }
}

// MARK: - Data and connected sources

struct DataSourcesPage: View {
    @Environment(AppModel.self) private var model
    @State private var confirmReset: DemoScenario?

    var body: some View {
        let posts = model.data.posts
        DetailPage(title: YouRoute.sources.title) {
            VStack(alignment: .leading, spacing: 10) {
                Text("Showing").font(.display(.title3))
                DataGroup {
                    modeRow(.personal, "My posts", "\(InsightsEngine.posts(model.personal.posts.count)), kept on this device.")
                    Hairline()
                    modeRow(.demo, "Demo journey", "Made-up sample numbers. Your own posts stay untouched.")
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("Sources").font(.display(.title3))
                DataGroup {
                    source("keyboard", "Typed by you", count(posts, .manual), "Numbers you enter from TikTok Studio.")
                    Hairline()
                    source("text.viewfinder", "Screenshot import", count(posts, .screenshot), "Read on this device from TikTok Studio screenshots, then confirmed by you.")
                    Hairline()
                    source("link", "TikTok links", "\(posts.filter { $0.coverSource?.isFromTikTok == true }.count) covers",
                           "When you add a TikTok link, Postlore reads the video's public page for its cover, caption, length, and post date. It can't see private analytics.")
                    if model.isDemo {
                        Hairline()
                        source("sparkles", "Sample data", count(posts, .sample), "The demo journey. Always labeled as sample.")
                    }
                    Hairline()
                    source("xmark.circle", "TikTok account", "Not connected",
                           "Postlore doesn't sign in to TikTok. Automatic analytics would need TikTok's approval and your permission, which isn't set up.")
                }
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("Demo journey").font(.display(.title3))
                HStack(spacing: 10) {
                    ForEach(DemoScenario.allCases) { s in
                        Button(s == .fullJourney ? "Restart full demo" : "New-creator demo") { confirmReset = s }
                            .buttonStyle(ChunkyButtonStyle(tone: .white, compact: true))
                    }
                }
                Text("Starts the sample over. “New-creator” shows a recap that's still learning and one waiting to open.").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
            }
        }
        .chunkyConfirm(Binding(get: { confirmReset != nil }, set: { if !$0 { confirmReset = nil } }),
                       title: "Restart the demo?", message: "Sample posts, quests, and Fuel start fresh. Your own posts stay as they are.",
                       confirm: "Restart demo", tone: .violet) {
            if let s = confirmReset {
                model.resetDemo(s)
                if !model.isDemo { model.setMode(.demo) }
            }
        }
    }

    private func modeRow(_ mode: DataMode, _ title: String, _ detail: String) -> some View {
        Button { model.setMode(mode) } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).font(.label(.subheadline))
                    Text(detail).font(.copy(.footnote)).foregroundStyle(PL.inkSoft).multilineTextAlignment(.leading)
                }
                Spacer(minLength: 8)
                StarCheck(on: model.mode == mode)
            }
            .foregroundStyle(PL.ink)
            .padding(.vertical, 10)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(model.mode == mode ? [.isSelected] : [])
    }

    private func count(_ posts: [Post], _ s: DataSource) -> String {
        let n = posts.filter { $0.snapshots.contains { $0.source == s } }.count
        return n == 1 ? "1 post" : "\(n) posts"
    }

    private func source(_ symbol: String, _ title: String, _ value: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.subheadline.weight(.bold)).foregroundStyle(PL.violet).frame(width: 22).padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                HStack {
                    Text(title).font(.label(.subheadline))
                    Spacer()
                    Text(value).font(.label(.footnote)).foregroundStyle(PL.inkSoft)
                }
                Text(detail).font(.copy(.footnote)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Privacy

struct PrivacyPage: View {
    @Environment(AppModel.self) private var model
    @State private var confirmDelete = false

    var body: some View {
        DetailPage(title: YouRoute.privacy.title, subtitle: "No account, no server. Here's what Postlore stores and sends.") {
            DataGroup {
                item("iphone", "Stored on this device", "Posts, readings, quests, Fuel, your profile, and cover images. Saved in the app's private storage with file protection.")
                Hairline()
                item("network", "Sent over the internet", "Only when you add a TikTok link: the link is checked with TikTok (short links are followed to the video) and TikTok's public preview is asked for the cover. Nothing about you is attached.")
                Hairline()
                item("doc.on.clipboard", "Clipboard", "Read only when you tap Paste.")
                Hairline()
                item("photo", "Photos", "Only the images you pick, for covers, your creator image, or screenshot import.")
            }
            VStack(alignment: .leading, spacing: 10) {
                Text("Delete your data").font(.display(.title3))
                Button("Delete my posts and Fuel") { confirmDelete = true }
                    .buttonStyle(ChunkyButtonStyle(tone: .danger))
                Text("Removes your posts, readings, covers, quests, and Fuel from this device. Your profile and preferences stay, so you don't redo setup. Demo data isn't touched.")
                    .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
            }
        }
        .chunkyConfirm($confirmDelete, title: "Delete your posts and Fuel?",
                       message: "Everything you've entered leaves this device for good. Your setup stays. Demo data isn't touched.",
                       confirm: "Delete for good") { model.deletePersonalData() }
    }

    private func item(_ symbol: String, _ title: String, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.subheadline.weight(.bold)).foregroundStyle(PL.violet).frame(width: 22).padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.label(.subheadline))
                Text(body).font(.copy(.footnote)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 11)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Help

struct GlossaryPage: View {
    @Environment(AppModel.self) private var model
    @State private var shown: MetricTerm?

    var body: some View {
        DetailPage(title: YouRoute.glossary.title, subtitle: "Tap a term to see how it's calculated.") {
            ForEach(MetricTerm.Group.allCases, id: \.self) { group in
                HubGroup(title: group.rawValue) {
                    let terms = MetricTerm.allCases.filter { $0.group == group }
                    ForEach(Array(terms.enumerated()), id: \.element) { i, t in
                        HubRow(symbol: "textformat.size", tone: .lavender, title: t.title, summary: t.short, showsDivider: i < terms.count - 1) { shown = t }
                    }
                }
            }
        }
        .sheet(item: $shown) { MetricInfoSheet(term: $0, config: model.config) }
    }
}

struct MethodologyView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        let c = model.config
        DetailPage(title: YouRoute.method.title) {
            item("Where numbers come from", "sparkles", .lavender,
                 "You type numbers from TikTok Studio, import and confirm screenshots, or you're viewing the sample journey. A TikTok link identifies the video and lets Postlore look for its public cover; it never unlocks private analytics.")
            item("Your usual", "chart.bar.fill", .lime,
                 "Each post is compared with the median of up to \(c.baselineWindow) of your earlier posts. Never other creators, and never the post itself. Readings at a similar post age are preferred, and Postlore says when they differ.")
            item("Lore States", "moon.stars.fill", .pink,
                 "One measure divided by your usual: under \(Fmt.multiplier(c.thresholds.orbitFloor)) is Eclipse, up to \(Fmt.multiplier(c.thresholds.galaxyFloor)) Orbit, up to \(Fmt.multiplier(c.thresholds.supernovaFloor)) Galaxy, beyond is Supernova. Postlore's defaults, not industry standards. With fewer than \(c.minimumBaselinePosts) earlier posts you'll see “Learning”.")
            item("Combining posts", "sum", .sky,
                 "Views use the median post, so one viral video can't inflate your typical. Rates per 1K views add up all posts' counts and views before dividing, so small posts don't count as much as big ones. Every comparison shows how many posts it's based on.")
            item("Quests", "flag.checkered", .sun,
                 "Quests come from a small hand-written library and only use the numbers you entered. They're things to test, not proof of what caused a result.")
        }
    }

    private func item(_ title: String, _ symbol: String, _ tone: Tone, _ body: String) -> some View {
        Panel {
            HStack(spacing: 12) {
                IconSquare(symbol: symbol, tone: tone, size: 40)
                Text(title).font(.display(.title3))
            }
            Text(body).font(.copy(.body)).foregroundStyle(PL.ink.opacity(0.85)).fixedSize(horizontal: false, vertical: true)
        }
    }
}

#Preview {
    ProfileView().environment(AppModel.preview(.fullJourney))
}
