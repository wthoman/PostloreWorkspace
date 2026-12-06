import SwiftUI

/// Posting consistency and momentum. Effort only: how a post performed lives in Insights.
/// Reading order: this week against the target → the streak → recent weeks at a glance → the next action.
struct JourneyView: View {
    @Environment(AppModel.self) private var model
    @State private var showRules = false

    var body: some View {
        let weeks = JourneyService.weeks(model.data, now: model.now, count: 8)
        let streak = JourneyService.streak(model.data, now: model.now)
        let schedule = model.profile.schedule
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                PageHeader(title: "Journey") {
                    Button { openSchedule() } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "target").font(.system(size: 12, weight: .heavy))
                            Text(schedule.isPaused ? "Paused" : "\(schedule.postsPerWeek)/wk").font(.label(.subheadline)).monospacedDigit()
                        }
                        .foregroundStyle(PL.ink)
                        .padding(.horizontal, 12).frame(minHeight: 36)
                        .background(Capsule().fill(Color.white))
                        .overlay(Capsule().strokeBorder(PL.whiteLip, lineWidth: 1.5))
                    }
                    .buttonStyle(PressableStyle())
                    .accessibilityLabel(schedule.isPaused ? "Schedule paused" : "Target \(schedule.postsPerWeek) posts a week")
                    .accessibilityHint("Opens your posting schedule")
                }
                if let week = weeks.last {
                    thisWeek(week)
                }
                streakStrip(streak)
                RecentWeeks(weeks: weeks, timeZone: schedule.timeZone)
                nextAction(weeks.last)
            }
            .foregroundStyle(PL.ink)
            .padding(.horizontal, Space.margin)
            .padding(.bottom, 28)
        }
        .scrollIndicators(.hidden)
        .background(StarCanvas())
        .toolbar(.hidden, for: .navigationBar)
        .sheet(isPresented: $showRules) { StreakRulesSheet() }
    }

    private func openSchedule() {
        model.select(.you, popToRoot: true)
        model.youPath = [.schedule]
    }

    // MARK: This week

    private func thisWeek(_ week: WeekRecord) -> some View {
        let cal = model.profile.schedule.calendar
        let met = week.state == .met
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .center, spacing: 14) {
                ZStack {
                    Circle().fill(met ? PL.limeSoft : PL.lavenderSoft)
                    AvatarView(config: model.profile.avatar, mood: met ? .happy : .forOutcome(model.latestRecapPost?.recap?.outcome), animated: true)
                        .padding(8).offset(y: 6)
                }
                .frame(width: 84, height: 84)
                .clipShape(Circle())
                .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("This week").font(.label(.caption)).foregroundStyle(PL.inkSoft)
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text("\(week.posts)").font(.system(size: 40, weight: .black, design: .rounded)).monospacedDigit()
                        Text("of \(week.target) posts").font(.label(.headline)).foregroundStyle(PL.inkSoft)
                    }
                    Text(JourneyCopy.weekLine(week, paused: model.profile.schedule.isPaused))
                        .font(.label(.subheadline)).foregroundStyle(met ? PL.up : PL.ink)
                }
                Spacer(minLength: 0)
            }
            .accessibilityElement(children: .combine)
            WeekDots(week: week, today: JourneyService.mondayIndex(model.now, calendar: cal),
                     planned: model.profile.schedule.preferredDays)
            Text(weekRange(week.start, cal: cal)).font(.copy(.caption2)).foregroundStyle(PL.inkSoft)
        }
        .padding(16)
        .background(RoundedRectangle(cornerRadius: 24, style: .continuous).fill(Color.white))
        .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(PL.whiteLip, lineWidth: 1.5))
    }

    private func weekRange(_ start: Date, cal: Calendar) -> String {
        let f = DateFormatter()
        f.timeZone = cal.timeZone
        f.setLocalizedDateFormatFromTemplate("MMM d")
        let end = cal.date(byAdding: .day, value: 6, to: start) ?? start
        let next = cal.date(byAdding: .day, value: 7, to: start) ?? start
        let days = max(0, cal.dateComponents([.day], from: cal.startOfDay(for: model.now), to: next).day ?? 0)
        return "\(f.string(from: start)) – \(f.string(from: end)) · new week in \(days) day\(days == 1 ? "" : "s")"
    }

    // MARK: Streak

    private func streakStrip(_ s: StreakSummary) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle(title: "Streak") {
                Button { showRules = true } label: {
                    Image(systemName: "info.circle").font(.subheadline.weight(.semibold)).foregroundStyle(PL.inkSoft)
                        .frame(width: 32, height: 32).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("How streaks work")
            }
            HStack(alignment: .top, spacing: 0) {
                stat("\(s.current)", s.current == 1 ? "week meeting your target" : "weeks meeting your target", highlight: s.current > 0)
                Rectangle().fill(PL.hairline).frame(width: 1)
                stat("\(s.best)", "best streak")
                Rectangle().fill(PL.hairline).frame(width: 1)
                stat(s.recentEligible > 0 ? "\(s.recentMet)/\(s.recentEligible)" : "—", "recent weeks met")
            }
            .fixedSize(horizontal: false, vertical: true)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(PL.whiteLip, lineWidth: 1.5))
        }
    }

    private func stat(_ value: String, _ label: String, highlight: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 4) {
                if highlight { Image(systemName: "flame.fill").font(.subheadline).foregroundStyle(PL.violet) }
                Text(value).font(.number(.title2)).monospacedDigit()
            }
            Text(label).font(.copy(.caption)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .padding(12)
        .accessibilityElement(children: .combine)
    }

    // MARK: Next action

    @ViewBuilder private func nextAction(_ week: WeekRecord?) -> some View {
        let schedule = model.profile.schedule
        VStack(alignment: .leading, spacing: 8) {
            if schedule.isPaused {
                Button("Resume schedule") { model.updateProfile { $0.schedule.isPaused = false } }.buttonStyle(.plLime)
                Text("Paused weeks don't count for or against your streak.").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
            } else if let week, week.state == .met {
                Button("Add another post") { model.sheet = .addPost }.buttonStyle(ChunkyButtonStyle(tone: .white))
                Text("This week is in the bag. Extra posts count too.").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
            } else {
                Button(week.map { $0.remaining == 1 ? "Add your last post this week" : "Add a post" } ?? "Add a post") { model.sheet = .addPost }
                    .buttonStyle(.plLime)
            }
        }
    }
}

// MARK: - Copy

enum JourneyCopy {
    static func weekLine(_ week: WeekRecord, paused: Bool) -> String {
        if week.state == .met {
            let extra = week.posts - week.target
            return extra > 0 ? "Goal met, plus \(extra) extra" : "Goal met this week"
        }
        if paused { return "Schedule paused. Posts still count." }
        return week.remaining == 1 ? "One more to meet your goal" : "\(week.remaining) more to meet your goal"
    }
}

// MARK: - Week dots

/// Monday to Sunday. Filled days had a post; the number shows several on one day.
/// Planned days get a ring, today is labeled. Posting on a day is shown separately from meeting the target.
struct WeekDots: View {
    let week: WeekRecord
    let today: Int
    var planned: Set<Weekday> = []
    var compact = false

    var body: some View {
        let order = Weekday.displayOrder
        HStack(spacing: compact ? 4 : 0) {
            ForEach(0..<7, id: \.self) { i in
                let count = week.dayCounts[i]
                let future = week.isCurrent && i > today
                VStack(spacing: 4) {
                    if !compact {
                        Text(String(order[i].short.prefix(1)))
                            .font(.label(.caption2))
                            .foregroundStyle(week.isCurrent && i == today ? PL.violet : PL.inkSoft)
                    }
                    ZStack {
                        Circle().fill(count > 0 ? PL.violet : (future ? Color.clear : PL.lavenderSoft))
                        if count == 0 && planned.contains(order[i]) {
                            Circle().strokeBorder(PL.lavenderLip, style: StrokeStyle(lineWidth: 1.5, dash: [3, 3]))
                        } else if future {
                            Circle().strokeBorder(PL.lavenderSoft, lineWidth: 1.5)
                        }
                        if count > 1 {
                            Text("\(count)").font(.system(size: compact ? 10 : 13, weight: .black, design: .rounded)).foregroundStyle(.white)
                        } else if count == 1 {
                            Image(systemName: "checkmark").font(.system(size: compact ? 8 : 11, weight: .black)).foregroundStyle(.white)
                        }
                    }
                    .frame(width: compact ? 18 : 32, height: compact ? 18 : 32)
                    .overlay {
                        if week.isCurrent && i == today && !compact {
                            Circle().strokeBorder(PL.violet, lineWidth: 2).padding(-3)
                        }
                    }
                }
                .frame(maxWidth: compact ? nil : .infinity)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("\(order[i].short): \(count == 0 ? "no posts" : count == 1 ? "1 post" : "\(count) posts")\(planned.contains(order[i]) ? ", planned" : "")\(week.isCurrent && i == today ? ", today" : "")")
            }
        }
    }
}

// MARK: - Recent weeks

/// Eight weeks as columns of days, with each week's result underneath. Distinguishes posting days
/// (the squares) from meeting the target (the mark below).
struct RecentWeeks: View {
    let weeks: [WeekRecord]
    let timeZone: TimeZone

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            SectionTitle("Recent weeks")
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .top, spacing: 6) {
                    VStack(spacing: 4) {
                        ForEach(Array(Weekday.displayOrder.enumerated()), id: \.offset) { i, d in
                            Text(i % 2 == 0 ? String(d.short.prefix(1)) : " ").font(.label(.caption2)).foregroundStyle(PL.inkFaint)
                                .frame(height: 16)
                        }
                        Text(" ").font(.label(.caption2)).frame(height: 18)
                    }
                    ForEach(weeks) { w in
                        VStack(spacing: 4) {
                            ForEach(0..<7, id: \.self) { i in
                                RoundedRectangle(cornerRadius: 4, style: .continuous)
                                    .fill(fill(w.dayCounts[i], dim: w.state == .beforeStart))
                                    .frame(height: 16)
                            }
                            mark(w).frame(height: 18)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(label(w))
                    }
                }
                HStack {
                    Text(short(weeks.first?.start)).font(.copy(.caption2)).foregroundStyle(PL.inkSoft)
                    Spacer()
                    Text("This week").font(.copy(.caption2)).foregroundStyle(PL.inkSoft)
                }
                .padding(.leading, 20)
                Hairline()
                HStack(spacing: 12) {
                    legend("Met") { Image(systemName: "checkmark.circle.fill").foregroundStyle(PL.violet) }
                    legend("Missed") { Circle().fill(PL.inkFaint).frame(width: 6, height: 6) }
                    legend("Paused") { Image(systemName: "pause.circle").foregroundStyle(PL.inkSoft) }
                    legend("In progress") { Circle().strokeBorder(PL.violet, lineWidth: 1.5).frame(width: 10, height: 10) }
                }
                .font(.copy(.caption2)).foregroundStyle(PL.inkSoft)
                .accessibilityHidden(true)
            }
            .padding(14)
            .background(RoundedRectangle(cornerRadius: 20, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(PL.whiteLip, lineWidth: 1.5))
        }
    }

    private func fill(_ count: Int, dim: Bool) -> Color {
        if dim { return PL.lavenderSoft.opacity(0.5) }
        switch count {
        case 0: return PL.lavenderSoft
        case 1: return PL.violet.opacity(0.65)
        default: return PL.violet
        }
    }

    @ViewBuilder private func mark(_ w: WeekRecord) -> some View {
        switch w.state {
        case .met: Image(systemName: "checkmark.circle.fill").font(.system(size: 14)).foregroundStyle(PL.violet)
        case .missed: Circle().fill(PL.inkFaint).frame(width: 6, height: 6)
        case .paused: Image(systemName: "pause.circle").font(.system(size: 14)).foregroundStyle(PL.inkSoft)
        case .inProgress: Circle().strokeBorder(PL.violet, lineWidth: 1.5).frame(width: 12, height: 12)
        case .beforeStart: Color.clear.frame(width: 6, height: 6)
        }
    }

    private func legend<I: View>(_ text: String, @ViewBuilder icon: () -> I) -> some View {
        HStack(spacing: 4) { icon().font(.system(size: 11)); Text(text) }
    }

    private func short(_ d: Date?) -> String {
        guard let d else { return "" }
        let f = DateFormatter(); f.timeZone = timeZone; f.setLocalizedDateFormatFromTemplate("MMM d")
        return f.string(from: d)
    }

    private func label(_ w: WeekRecord) -> String {
        let state: String = switch w.state {
        case .met: "target met"
        case .missed: "target missed"
        case .paused: "paused"
        case .inProgress: "in progress"
        case .beforeStart: "before your first post"
        }
        return "Week of \(short(w.start)): \(w.posts) of \(w.target) posts on \(w.activeDays) day\(w.activeDays == 1 ? "" : "s"), \(state)"
    }
}

// MARK: - Rules

struct StreakRulesSheet: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let s = model.profile.schedule
        VStack(alignment: .leading, spacing: 0) {
            SheetHeader(title: "How streaks work") { dismiss() }
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    rule("calendar", "Weeks run Monday to Sunday in \(s.timeZone.localizedName(for: .generic, locale: .current) ?? s.timeZoneID).")
                    rule("target", "A week counts when you reach the target set for that week. Several posts on one day all count.")
                    rule("hourglass", "This week is never marked missed until it ends.")
                    rule("pause.circle", "Paused weeks are skipped. They don't add to or break a streak.")
                    rule("slider.horizontal.3", "Changing your target applies from this week on. Finished weeks keep their target.")
                    rule("bolt", "Effort only. How posts perform never affects your streak.")
                }
                .padding(.horizontal, Space.margin)
                .padding(.bottom, 24)
            }
        }
        .foregroundStyle(PL.ink)
        .presentationDetents([.medium, .large])
    }

    private func rule(_ symbol: String, _ text: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.subheadline.weight(.bold)).foregroundStyle(PL.violet).frame(width: 22)
            Text(text).font(.copy(.subheadline)).fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: Avatar Editor

struct AvatarEditorView: View {

    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    @State private var avatar = AvatarConfiguration()
    @State private var loaded = false
    @State private var showFuel = false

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

                    Button { showFuel = true } label: {
                        HStack {
                            Image(systemName: "bolt.fill")
                            Text("\(fuel) Fuel").font(.number(.headline))
                            Spacer()
                            Text("How to earn more").font(.label(.caption))
                            Image(systemName: "chevron.right").font(.caption2.weight(.heavy))
                        }
                        .foregroundStyle(PL.ink)
                        .padding(12)
                    }
                    .buttonStyle(ChunkPress(tone: .sun, radius: 16, lip: 2))
                    .sheet(isPresented: $showFuel) { FuelDetailView().presentationBackground { StarCanvas() } }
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
