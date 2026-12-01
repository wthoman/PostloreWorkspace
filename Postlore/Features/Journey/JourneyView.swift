import SwiftUI
import Charts

struct JourneyView: View {
    @Environment(AppModel.self) private var model
    @State private var showAllFuel = false
    @State private var showRules = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: Space.section) {
                AppHeader()
                opening
                fuelSection
                paceSection
                questsSection
                comebackSection
                historySection
            }
            .foregroundStyle(PL.ink)
            .padding(.horizontal, Space.margin)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .background(StarCanvas())
        .toolbar(.hidden, for: .navigationBar)
    }

    // MARK: Opening

    private var opening: some View {
        let status = model.journeyStatus
        let week = model.weekProgress

        return VStack(alignment: .leading, spacing: 14) {
            SceneFrame(outcome: model.latestRecapPost?.recap?.outcome) {
                AvatarScene(
                    avatar: model.profile.avatar,
                    outcome: model.latestRecapPost?.recap?.outcome,
                    characterHeight: 0.62
                )
                .frame(height: 210)
                .overlay(alignment: .topLeading) {
                    VStack(alignment: .leading, spacing: 0) {
                        Text("Journey")
                            .font(.system(size: 40, weight: .black, design: .rounded))

                        Text(status.title)
                            .font(.label(.headline))
                    }
                    .foregroundStyle(
                        SceneStyle.forOutcome(
                            model.latestRecapPost?.recap?.outcome
                        ).onSky
                    )
                    .padding(18)
                }
            }

            Text(status.line)
                .font(.copy(.body))
                .foregroundStyle(PL.ink.opacity(0.85))

            LazyVGrid(
                columns: [
                    GridItem(.flexible(), spacing: 10),
                    GridItem(.flexible(), spacing: 10)
                ],
                spacing: 10
            ) {
                MetricTile(
                    symbol: "bolt.fill",
                    value: "\(model.data.totalFuel)",
                    label: "Fuel earned",
                    tone: .sun
                )

                MetricTile(
                    symbol: "calendar",
                    value: "\(week.posted) of \(week.target)",
                    label: "Posts this week",
                    tone: .lavender
                )

                MetricTile(
                    symbol: "flag.checkered",
                    value: "\(model.data.attempts.filter(\.tried).count)",
                    label: "Quests tried",
                    tone: .lime
                )

                MetricTile(
                    symbol: "sparkles",
                    value: "\(JourneyService.comebacks(model.data, now: model.now).count)",
                    label: "Comebacks",
                    tone: .pink
                )
            }
        }
    }

    // MARK: Fuel

    private var fuelSection: some View {
        let events = model.data.fuelEvents.sorted {
            $0.createdAt > $1.createdAt
        }

        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "How you earned Fuel")

            Text("Earned by showing up, never by views. It never drains.")
                .font(.copy(.subheadline))
                .foregroundStyle(PL.inkSoft)

            if events.isEmpty {
                Text("Log a new post to earn your first Fuel.")
                    .font(.copy(.body))
            } else {
                Panel(padding: 6) {
                    VStack(spacing: 0) {
                        ForEach(
                            Swift.Array(
                                (showAllFuel
                                 ? events
                                 : Swift.Array(events.prefix(4))).enumerated()
                            ),
                            id: \.element.id
                        ) { i, e in

                            if i > 0 {
                                Rule()
                                    .padding(.horizontal, 10)
                            }

                            HStack(spacing: 12) {
                                IconSquare(
                                    symbol: e.reason.symbol,
                                    tone: [Tone.lime, .sky, .pink][i % 3],
                                    size: 38
                                )

                                VStack(alignment: .leading, spacing: 1) {
                                    Text(e.reason.title)
                                        .font(.label(.subheadline))

                                    Text(e.note)
                                        .font(.copy(.footnote))
                                        .foregroundStyle(PL.inkSoft)
                                        .lineLimit(1)
                                }

                                Spacer()

                                Text("+\(e.amount)")
                                    .font(.number(.headline))
                                    .monospacedDigit()
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 4)
                                    .chunk(.sun, radius: 12, lip: 2)
                            }
                            .padding(10)
                            .accessibilityElement(children: .combine)
                        }
                    }
                }

                HStack(spacing: 10) {
                    if events.count > 4 {
                        Button(
                            showAllFuel
                            ? "Show less"
                            : "Show all \(events.count)"
                        ) {
                            withAnimation(.snappy) {
                                showAllFuel.toggle()
                            }
                        }
                        .buttonStyle(
                            ChunkyButtonStyle(
                                tone: .white,
                                fullWidth: false,
                                compact: true
                            )
                        )
                    }

                    Button(showRules ? "Hide the rules" : "How Fuel works") {
                        withAnimation(.snappy) {
                            showRules.toggle()
                        }
                    }
                    .buttonStyle(
                        ChunkyButtonStyle(
                            tone: .white,
                            fullWidth: false,
                            compact: true
                        )
                    )
                }

                if showRules {
                    Panel(tone: .sun) {
                        Text("+\(FuelRules.postRecorded) for a new post on your schedule, up to your weekly goal.")

                        Text("+\(FuelRules.questAttempted) for trying a quest, whatever the results.")

                        Text("+\(FuelRules.comeback) for posting again after an Eclipse.")

                        Text("Editing or re-adding a post never pays twice. Older posts build your baseline without earning Fuel.")
                    }
                    .font(.copy(.subheadline))
                    .transition(
                        .opacity.combined(with: .move(edge: .top))
                    )
                }
            }
        }
    }

    // MARK: Pace

    private var paceSection: some View {
        let weeks = JourneyService.weeklyCounts(
            model.data,
            now: model.now
        )

        let target = model.profile.schedule.postsPerWeek

        let met = weeks.filter {
            $0.count >= target
        }.count

        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(
                title: "Your pace",
                trailing: "Goal \(target) a week"
            )

            Panel {
                Chart {
                    ForEach(weeks) { w in
                        BarMark(
                            x: .value(
                                "Week",
                                w.weekStart,
                                unit: .weekOfYear
                            ),
                            y: .value("Posts", w.count),
                            width: .ratio(0.6)
                        )
                        .foregroundStyle(
                            w.count >= target
                            ? PL.lime
                            : PL.lavender
                        )
                        .cornerRadius(7)
                    }

                    RuleMark(y: .value("Goal", target))
                        .foregroundStyle(PL.violet)
                        .lineStyle(
                            StrokeStyle(
                                lineWidth: 2.5,
                                lineCap: .round,
                                dash: [2, 6]
                            )
                        )
                }
                .chartXAxis {
                    AxisMarks(
                        values: .stride(by: .weekOfYear, count: 2)
                    ) { _ in
                        AxisValueLabel(
                            format: .dateTime.month(.abbreviated).day()
                        )
                        .font(
                            .system(
                                .caption2,
                                design: .rounded,
                                weight: .bold
                            )
                        )
                    }
                }
                .chartYAxis {
                    AxisMarks(position: .leading) { _ in
                        AxisValueLabel()
                            .font(
                                .system(
                                    .caption2,
                                    design: .rounded,
                                    weight: .bold
                                )
                            )
                    }
                }
                .frame(height: 140)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(
                    "Posts per week for the last \(weeks.count) weeks. You met your goal of \(target) in \(met) of them."
                )

                Text("You hit your goal in \(met) of the last \(weeks.count) weeks. Your pace, your call.")
                    .font(.copy(.subheadline))
                    .foregroundStyle(PL.inkSoft)
            }
        }
    }

    // MARK: Quests

    private var questsSection: some View {
        let tried = model.data.attempts
            .filter(\.tried)
            .sorted {
                $0.recordedAt > $1.recordedAt
            }

        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(
                title: "Quests you've tried",
                trailing: tried.isEmpty ? nil : "\(tried.count)"
            )

            if tried.isEmpty {
                Text(
                    model.data.activeQuest == nil
                    ? "Accept a quest from a recap, then try it on your next post."
                    : "Your active quest is waiting for your next post."
                )
                .font(.copy(.body))
                .foregroundStyle(PL.inkSoft)
            }

            ForEach(tried) { a in
                if let q = model.data.quest(a.questID),
                   let post = model.data.post(a.postID) {

                    Button {
                        model.journeyPath.append(post.id)
                    } label: {
                        HStack(spacing: 12) {
                            IconSquare(
                                symbol: "flag.checkered",
                                tone: .white,
                                size: 40
                            )

                            VStack(alignment: .leading, spacing: 2) {
                                Text(QuestLibrary.template(q.templateID).title)
                                    .font(.label(.body))

                                Text("Tried on “\(post.title)”")
                                    .font(.copy(.footnote))
                                    .opacity(0.75)
                            }

                            Spacer()
                        }
                        .foregroundStyle(PL.ink)
                        .padding(12)
                    }
                    .buttonStyle(ChunkPress(tone: .lime))
                }
            }
        }
    }

    // MARK: Comebacks

    private var comebackSection: some View {
        let comebacks = JourneyService.comebacks(
            model.data,
            now: model.now
        )

        return VStack(alignment: .leading, spacing: 10) {
            SectionHeader(title: "Comebacks")

            if comebacks.isEmpty {
                Text("When a post lands in Eclipse and you post again anyway, it's celebrated here.")
                    .font(.copy(.body))
                    .foregroundStyle(PL.inkSoft)
            }

            ForEach(comebacks) { c in
                HStack(alignment: .center, spacing: 12) {
                    PostThumb(
                        post: c.eclipsePost,
                        size: 40,
                        avatar: model.profile.avatar
                    )

                    VStack(alignment: .leading, spacing: 2) {
                        Text(
                            c.triedQuest
                            ? "Liftoff. You came back and tried the quest."
                            : "You came back after an Eclipse."
                        )
                        .font(.label(.body))

                        Text("“\(c.eclipsePost.title)” to “\(c.returnPost.title)”")
                            .font(.copy(.footnote))
                            .foregroundStyle(PL.inkSoft)
                    }

                    Spacer(minLength: 0)
                }
                .padding(12)
                .chunk(c.triedQuest ? .pink : .white, radius: 22)
                .accessibilityElement(children: .combine)
            }
        }
    }

    // MARK: History

    private var historySection: some View {
        let posts = model.data.postsByDate

        return VStack(alignment: .leading, spacing: 12) {
            SectionHeader(title: "Lore history")

            if posts.isEmpty {
                Text("Each recap adds a Lore State here.")
                    .font(.copy(.body))
                    .foregroundStyle(PL.inkSoft)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(posts) { p in
                            Button {
                                model.journeyPath.append(p.id)
                            } label: {
                                VStack(spacing: 6) {
                                    PostThumb(
                                        post: p,
                                        size: 50,
                                        avatar: model.profile.avatar
                                    )

                                    Text(p.recap?.outcome.label ?? "Soon")
                                        .font(.label(.caption2))
                                        .lineLimit(1)
                                }
                                .frame(width: 60)
                            }
                            .buttonStyle(PressableStyle())
                            .foregroundStyle(PL.ink)
                            .accessibilityLabel(
                                "\(p.title), \(p.recap?.outcome.label ?? "recap pending")"
                            )
                        }
                    }
                    .padding(.vertical, 4)
                }

                Text("Results move around. That's normal. Fuel is the part you control.")
                    .font(.copy(.subheadline))
                    .foregroundStyle(PL.inkSoft)
            }
        }
    }
}

// MARK: Avatar Editor

struct AvatarEditorView: View {

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var avatar = AvatarConfiguration()
    @State private var loaded = false

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    private var fuel: Int { model.data.totalFuel }

    private func catalogItem(_ id: String) -> CosmeticItem? {
        AvatarWardrobe.item(id)
    }

    private func canUse(_ item: CosmeticItem) -> Bool {
        AvatarWardrobe.canUse(item.id, fuel: fuel)
    }

    // MARK: Editor Body

    var body: some View {
        VStack(spacing: 0) {

            // Header

            HStack {
                Button("Cancel") {
                    dismiss()
                }
                .buttonStyle(
                    ChunkyButtonStyle(
                        tone: .white,
                        fullWidth: false,
                        compact: true
                    )
                )

                Spacer()

                Text("Your co-pilot")
                    .font(.display(.headline))

                Spacer()

                Button("Save") {
                    let selection = AvatarWardrobe.validated(avatar, fuel: fuel)
                    model.updateProfile { $0.avatar = selection }

                    dismiss()
                }
                .buttonStyle(
                    ChunkyButtonStyle(
                        tone: .lime,
                        fullWidth: false,
                        compact: true
                    )
                )
            }
            .padding(.horizontal, Space.margin)
            .padding(.top, 18)
            .padding(.bottom, 8)

            ScrollView {
                VStack(alignment: .leading, spacing: 12) {

                    // MARK: Mascot Preview

                    SceneFrame(outcome: nil) {
                        AvatarScene(
                            avatar: avatar,
                            outcome: nil,
                            characterHeight: 0.62
                        )
                        .frame(height: 210)
                    }
                    .padding(.bottom, 8)

                    HStack {
                        Image(systemName: "bolt.fill")
                        Text("\(fuel) Fuel").font(.number(.headline))
                        Spacer()
                        Text("Earn Fuel to unlock gear").font(.copy(.caption))
                    }
                    .padding(12)
                    .chunk(.sun, radius: 16, lip: 2)
                    .padding(.bottom, 6)

                    // MARK: Color Section

                    Text("Color")
                        .font(.label(.body))

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 48), spacing: 8)], spacing: 10) {
                        ForEach(
                            AvatarColor.allCases,
                            id: \.self
                        ) { (color: AvatarColor) in

                            let isSelected = avatar.color == color

                            Button {
                                avatar.color = color
                            } label: {
                                Circle()
                                    .fill(color.srgb)
                                    .frame(width: 48, height: 48)
                                    .overlay(
                                        Circle()
                                            .strokeBorder(
                                                isSelected
                                                ? PL.lime
                                                : .clear,
                                                lineWidth: 3
                                            )
                                    )
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Color \(color.title)")
                        }
                    }
                    .padding(.bottom, 12)

                    // MARK: Gear Section

                    Text("Gear")
                        .font(.label(.body))

                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(
                            AvatarAccessory.allCases,
                            id: \.self
                        ) { (acc: AvatarAccessory) in

                            let isSelected = avatar.accessory == acc

                            let isUnlocked =
                                acc.unlockFuel <= fuel

                            let preview = {
                                var config = avatar
                                config.accessory = acc
                                return config
                            }()

                            Button {
                                if isUnlocked {
                                    avatar.accessory = acc
                                }
                            } label: {
                                VStack(spacing: 6) {
                                    AvatarView(config: preview)
                                        .frame(width: 60, height: 60)
                                        .saturation(isUnlocked ? 1 : 0)
                                        .opacity(isUnlocked ? 1 : 0.45)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10)
                                                .stroke(
                                                    isSelected
                                                    ? PL.lime
                                                    : .clear,
                                                    lineWidth: 3
                                                )
                                        )

                                    Text(acc.title)
                                        .font(.label(.footnote))
                                        .lineLimit(2)
                                        .minimumScaleFactor(0.8)
                                        .multilineTextAlignment(.center)
                                        .foregroundColor(
                                            isUnlocked
                                            ? .primary
                                            : .secondary
                                        )

                                    if !isUnlocked && acc.unlockFuel > 0 {
                                        HStack(spacing: 3) {
                                            Image(systemName: "lock.fill")

                                            Text("\(acc.unlockFuel) Fuel")
                                        }
                                        .font(.copy(.footnote))
                                        .foregroundStyle(PL.inkSoft)
                                    }
                                }
                                .padding(.vertical, 10)
                                .padding(.horizontal, 4)
                                .frame(maxWidth: .infinity, minHeight: 126)
                                .chunk(isSelected && isUnlocked ? .lime : .white, radius: 18, lip: 3)
                            }
                            .buttonStyle(.plain)
                            .disabled(!isUnlocked)
                            .accessibilityLabel(
                                "\(acc.title) \(isUnlocked ? "" : "locked, requires \(acc.unlockFuel) Fuel")"
                            )
                        }
                    }
                    .padding(.bottom, 12)

                    // MARK: Clothes Section

                    Text("Clothes")
                        .font(.label(.body))

                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(
                            AvatarClothing.allCases,
                            id: \.self
                        ) { (clothing: AvatarClothing) in

                            let isSelected = avatar.clothing == clothing

                            let cosmeticID = AvatarWardrobe.clothingIDFor(clothing)

                            let item = catalogItem(cosmeticID)

                            let requirement = item?.requiredFuel ?? 0

                            let isUnlocked = item.map {
                                canUse($0)
                            } ?? false

                            let preview = {
                                var config = avatar
                                config.clothing = clothing
                                return config
                            }()

                            Button {
                                if isUnlocked {
                                    avatar.clothing = clothing
                                }
                            } label: {
                                VStack(spacing: 6) {
                                    AvatarView(config: preview)
                                        .frame(width: 60, height: 60)
                                        .saturation(isUnlocked ? 1 : 0)
                                        .opacity(isUnlocked ? 1 : 0.45)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10)
                                                .stroke(
                                                    isSelected
                                                    ? PL.lime
                                                    : .clear,
                                                    lineWidth: 3
                                                )
                                        )

                                    Text(clothing.title)
                                        .font(.label(.footnote))
                                        .lineLimit(2)
                                        .minimumScaleFactor(0.8)
                                        .multilineTextAlignment(.center)
                                        .foregroundColor(
                                            isUnlocked
                                            ? .primary
                                            : .secondary
                                        )

                                    if !isUnlocked {
                                        HStack(spacing: 3) {
                                            Image(systemName: "lock.fill")

                                            Text(
                                                item == nil
                                                ? "Unavailable"
                                                : "\(requirement) Fuel"
                                            )
                                        }
                                        .font(.copy(.footnote))
                                        .foregroundStyle(PL.inkSoft)
                                    }
                                }
                                .padding(.vertical, 10)
                                .padding(.horizontal, 4)
                                .frame(maxWidth: .infinity, minHeight: 126)
                                .chunk(isSelected && isUnlocked ? .lime : .white, radius: 18, lip: 3)
                            }
                            .buttonStyle(.plain)
                            .disabled(!isUnlocked)
                            .accessibilityLabel(isUnlocked ? clothing.title : "\(clothing.title), locked, requires \(requirement) Fuel")
                        }
                    }
                    .padding(.bottom, 12)

                    // MARK: Mouth Section

                    Text("Mouth")
                        .font(.label(.body))

                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(
                            AvatarMouthStyle.allCases,
                            id: \.self
                        ) { (mouth: AvatarMouthStyle) in

                            let isSelected = avatar.mouthStyle == mouth

                            let cosmeticID = AvatarWardrobe.mouthIDFor(mouth)

                            let item = catalogItem(cosmeticID)

                            let requirement = item?.requiredFuel ?? 0

                            let isUnlocked = item.map {
                                canUse($0)
                            } ?? false

                            let preview = {
                                var config = avatar
                                config.mouthStyle = mouth
                                return config
                            }()

                            Button {
                                if isUnlocked {
                                    avatar.mouthStyle = mouth
                                }
                            } label: {
                                VStack(spacing: 6) {
                                    AvatarView(config: preview)
                                        .frame(width: 60, height: 60)
                                        .saturation(isUnlocked ? 1 : 0)
                                        .opacity(isUnlocked ? 1 : 0.45)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10)
                                                .stroke(
                                                    isSelected
                                                    ? PL.lime
                                                    : .clear,
                                                    lineWidth: 3
                                                )
                                        )

                                    Text(mouth.title)
                                        .font(.label(.footnote))
                                        .lineLimit(2)
                                        .minimumScaleFactor(0.8)
                                        .multilineTextAlignment(.center)
                                        .foregroundColor(
                                            isUnlocked
                                            ? .primary
                                            : .secondary
                                        )

                                    if !isUnlocked {
                                        HStack(spacing: 3) {
                                            Image(systemName: "lock.fill")

                                            Text(
                                                item == nil
                                                ? "Unavailable"
                                                : "\(requirement) Fuel"
                                            )
                                        }
                                        .font(.copy(.footnote))
                                        .foregroundStyle(PL.inkSoft)
                                    }
                                }
                                .padding(.vertical, 10)
                                .padding(.horizontal, 4)
                                .frame(maxWidth: .infinity, minHeight: 126)
                                .chunk(isSelected && isUnlocked ? .lime : .white, radius: 18, lip: 3)
                            }
                            .buttonStyle(.plain)
                            .disabled(!isUnlocked)
                            .accessibilityLabel(isUnlocked ? mouth.title : "\(mouth.title), locked, requires \(requirement) Fuel")
                        }
                    }
                    .padding(.bottom, 12)

                    // MARK: Eyes Section

                    Text("Eyes")
                        .font(.label(.body))

                    LazyVGrid(columns: columns, spacing: 12) {
                        ForEach(
                            AvatarEyeStyle.allCases,
                            id: \.self
                        ) { (eyes: AvatarEyeStyle) in

                            let isSelected = avatar.eyeStyle == eyes

                            let cosmeticID = AvatarWardrobe.eyesIDFor(eyes)

                            let item = catalogItem(cosmeticID)

                            let requirement = item?.requiredFuel ?? 0

                            let isUnlocked = item.map {
                                canUse($0)
                            } ?? false

                            let preview = {
                                var config = avatar
                                config.eyeStyle = eyes
                                return config
                            }()

                            Button {
                                if isUnlocked {
                                    avatar.eyeStyle = eyes
                                }
                            } label: {
                                VStack(spacing: 6) {
                                    AvatarView(config: preview)
                                        .frame(width: 60, height: 60)
                                        .saturation(isUnlocked ? 1 : 0)
                                        .opacity(isUnlocked ? 1 : 0.45)
                                        .overlay(
                                            RoundedRectangle(cornerRadius: 10)
                                                .stroke(
                                                    isSelected
                                                    ? PL.lime
                                                    : .clear,
                                                    lineWidth: 3
                                                )
                                        )

                                    Text(eyes.title)
                                        .font(.label(.footnote))
                                        .lineLimit(2)
                                        .minimumScaleFactor(0.8)
                                        .multilineTextAlignment(.center)
                                        .foregroundColor(
                                            isUnlocked
                                            ? .primary
                                            : .secondary
                                        )

                                    if !isUnlocked {
                                        HStack(spacing: 3) {
                                            Image(systemName: "lock.fill")

                                            Text(
                                                item == nil
                                                ? "Unavailable"
                                                : "\(requirement) Fuel"
                                            )
                                        }
                                        .font(.copy(.footnote))
                                        .foregroundStyle(PL.inkSoft)
                                    }
                                }
                                .padding(.vertical, 10)
                                .padding(.horizontal, 4)
                                .frame(maxWidth: .infinity, minHeight: 126)
                                .chunk(isSelected && isUnlocked ? .lime : .white, radius: 18, lip: 3)
                            }
                            .buttonStyle(.plain)
                            .disabled(!isUnlocked)
                            .accessibilityLabel(isUnlocked ? eyes.title : "\(eyes.title), locked, requires \(requirement) Fuel")
                        }
                    }
                    .padding(.bottom, 24)

                    // MARK: Fuel Balance

                    Text("You have \(model.data.totalFuel) Fuel. Unlocks are yours to keep.")
                        .font(.label(.footnote))
                        .foregroundStyle(PL.inkSoft)
                }
                .padding(.horizontal, Space.margin)
            }
            .scrollIndicators(.hidden)
        }
        .foregroundStyle(PL.ink)
        .onAppear {
            guard !loaded else {
                return
            }

            loaded = true
            avatar = AvatarWardrobe.validated(model.profile.avatar, fuel: fuel)
        }
    }
}

// MARK: Preview

#Preview {
    NavigationStack {
        JourneyView()
    }
    .environment(AppModel.preview(.fullJourney))
}
