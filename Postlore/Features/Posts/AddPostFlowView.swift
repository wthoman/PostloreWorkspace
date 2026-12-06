import SwiftUI

/// A. Identify the video → B. Review cover and details → C. Enter numbers → D. Save and see the analysis.
/// A TikTok link is required for new personal posts so updates land on the same post and never double-count.
struct AddPostFlowView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    private enum Step: Int { case video, details, numbers }

    @State private var step: Step = .video
    @State private var checker = LinkChecker()
    @State private var cover = CoverLoader()
    @State private var title = ""
    @State private var publishedAt = Date()
    @State private var dateFromLink = false
    @State private var duration = ""
    @State private var durationFromLink = false
    @State private var format: ContentFormat?
    @State private var topic = ""
    @State private var fields = MetricFields()
    /// When the public counts in `fields` were read from TikTok, until the creator imports over them.
    @State private var publicReadAt: Date?
    @State private var publicRounded = false
    @State private var imported = false
    /// Skip rate read by the screenshot import; saved on the post's retention record.
    @State private var importedSkipRate: Double?
    @State private var questTried: Bool?
    @State private var errors: [String] = []
    @State private var showImport = false
    @State private var skippedLink = false
    @State private var saved = false

    /// A link identifies the video. Only in-memory development previews skip it.
    private var linkRequired: Bool { !model.isDemo }

    private var askableQuest: Quest? {
        guard let q = model.data.activeQuest else { return nil }
        if let source = model.data.post(q.sourcePostID), publishedAt <= source.publishedAt { return nil }
        return q
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    StepDots(steps: ["Video", "Details", "Numbers"], current: step.rawValue)
                    if !errors.isEmpty {
                        VStack(alignment: .leading, spacing: 4) {
                            ForEach(errors, id: \.self) { Text($0).font(.label(.footnote)) }
                        }
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PL.pink.opacity(0.55)))
                        .accessibilityElement(children: .combine)
                    }
                    switch step {
                    case .video: videoStep
                    case .details: detailsStep
                    case .numbers: numbersStep
                    }
                }
                .foregroundStyle(PL.ink)
                .padding(.horizontal, Space.margin)
                .padding(.bottom, 32)
                .animation(.snappy(duration: 0.25), value: step)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            footer
        }
        .interactiveDismissDisabled(step != .video)
        .onAppear {
            publishedAt = model.now
            if model.profile.format != .mixed { format = model.profile.format }
            #if DEBUG
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-PLLink"), i + 1 < args.count {
                checker.text = args[i + 1]
                Task {
                    await continueFromVideo()
                    if args.contains("-PLToNumbers") { continueFromDetails() }
                }
            }
            #endif
        }
        .onDisappear {
            // A cover saved for a post that was never created is removed.
            if !saved, let f = cover.fileName { ImageStore.delete(f) }
        }
        .sheet(isPresented: $showImport) {
            ScreenshotImportView(onConfirm: { draft in
                fields.apply(draft)
                importedSkipRate = draft.metrics[.skipRate].flatMap { Double($0.replacingOccurrences(of: "%", with: "")) }
                publicReadAt = nil
                if title.isEmpty, !draft.title.trimmingCharacters(in: .whitespaces).isEmpty { title = draft.title }
                if let d = draft.metrics[.duration] { duration = d }
                imported = true
                showImport = false
            }, existingPostTitle: title.isEmpty ? "New post" : title)
        }
    }

    // MARK: Chrome

    private var header: some View {
        HStack {
            Button(step == .video ? "Cancel" : "Back") {
                errors = []
                switch step {
                case .video: dismiss()
                case .details: step = .video
                case .numbers: step = .details
                }
            }
            .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
            Spacer()
            Text("Add a post").font(.display(.headline))
            Spacer()
            Color.clear.frame(width: 76, height: 1)
        }
        .padding(.horizontal, Space.margin)
        .padding(.top, 18)
        .padding(.bottom, 10)
    }

    @ViewBuilder private var footer: some View {
        VStack(spacing: 6) {
            switch step {
            case .video:
                Button(checker.state == .checking ? "Checking link…" : "Continue") { Task { await continueFromVideo() } }
                    .buttonStyle(.plLime)
                    .disabled(checker.state == .checking)
                #if DEBUG
                if !linkRequired {
                    Button("Skip the link (preview only)") { skippedLink = true; checker.reset(); step = .details }
                        .font(.label(.footnote)).foregroundStyle(PL.violet).frame(minHeight: 36)
                }
                #endif
            case .details:
                Button("Continue to numbers") { continueFromDetails() }.buttonStyle(.plLime)
            case .numbers:
                Button("Save and see analysis") { save() }.buttonStyle(.plLime)
            }
        }
        .padding(.horizontal, Space.margin)
        .padding(.top, 10)
        .padding(.bottom, 8)
        .background(Color.white.overlay(alignment: .top) { Rectangle().fill(PL.whiteLip).frame(height: 2) }.ignoresSafeArea(edges: .bottom))
    }

    // MARK: A. Video

    private var videoStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Which video is it?").font(.display(.title2))
                Text("In TikTok, open your video, tap Share, then Copy link. The link identifies the video so later updates land on the same post, never a duplicate.")
                    .font(.copy(.subheadline)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            LinkField(checker: checker, label: linkRequired ? "TikTok video link (required)" : "TikTok video link") {
                Task { await continueFromVideo() }
            }
            if case .duplicate(let id, _) = checker.state, let existing = model.data.post(id) {
                VStack(alignment: .leading, spacing: 10) {
                    HStack(spacing: 12) {
                        PostCover(post: existing, width: 44, avatar: model.profile.avatar)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Already in your posts").font(.label(.subheadline))
                            Text(existing.title).font(.copy(.footnote)).lineLimit(2)
                        }
                    }
                    Text("Add its newer numbers instead. Your earlier readings stay, and no Fuel is counted twice.")
                        .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                    Button("Update this post") { model.sheet = .editPost(id, .reading) }.buttonStyle(ChunkyButtonStyle(tone: .violet, compact: true))
                }
                .padding(14)
                .chunk(.sun, radius: 20)
            }
            DataGroup {
                infoRow("lock.fill", "What the link fills in", "From the video's public page: cover, caption, length, post date, creator name, and its views, likes, comments, shares, and saves. It never signs in.")
                Hairline()
                infoRow("chart.bar.fill", "What you'll add", "Watch time, completion, followers gained, and sales aren't public. Type them or import a TikTok Studio screenshot in step 3.")
            }
            if model.data.posts.contains(where: \.needsLink) {
                Text("Older posts without a link are still in Insights › Posts. Open one and choose Update to add its link.")
                    .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
            }
        }
    }

    private func infoRow(_ symbol: String, _ title: String, _ body: String) -> some View {
        HStack(alignment: .top, spacing: 12) {
            Image(systemName: symbol).font(.footnote.weight(.bold)).foregroundStyle(PL.violet).frame(width: 20).padding(.top, 2)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.label(.footnote))
                Text(body).font(.copy(.footnote)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.vertical, 10)
    }

    private func continueFromVideo() async {
        errors = []
        if checker.text.trimmingCharacters(in: .whitespaces).isEmpty && !linkRequired {
            skippedLink = true; step = .details; return
        }
        await checker.check(in: model)
        guard case .valid(let link) = checker.state else { return }
        skippedLink = false
        if let est = link.estimatedPublishDate, !dateFromLink {
            publishedAt = min(est, model.now)
            dateFromLink = true
        }
        step = .details
        if cover.image == nil || cover.source?.isFromTikTok == true {
            await cover.load(link)
            if title.isEmpty, let t = cover.preview?.title { title = String(t.prefix(120)) }
            if duration.isEmpty, let d = cover.preview?.durationSeconds {
                duration = String(format: "%d:%02d", d / 60, d % 60)
                durationFromLink = true
            }
            if let posted = cover.preview?.postedAt, posted <= model.now { publishedAt = posted; dateFromLink = true }
            if topic.isEmpty, let match = cover.preview?.matchingTopic(in: model.profile.topicList) { topic = match }
            if let stats = cover.preview?.publicStats, fields.applyPublic(stats) { publicReadAt = stats.readAt; publicRounded = stats.looksRounded }
        }
    }

    // MARK: B. Details

    private var detailsStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            Text("Check the basics").font(.display(.title2))
            VStack(alignment: .leading, spacing: 14) {
                CoverPicker(loader: cover, link: skippedLink ? nil : checker.link, avatar: model.profile.avatar)
                if let author = authorLine {
                    Label(author, systemImage: "person.crop.circle").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                }
                if !skippedLink, let t = cover.preview?.transcript {
                    Label(t.lines.isEmpty ? "No spoken captions on this video" : "Transcript found · \(t.lines.count) line\(t.lines.count == 1 ? "" : "s")",
                          systemImage: "text.quote")
                        .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                }
                if let fill = profileFill {
                    Text("Your profile will use \(fill). Change it anytime in You › Profile.")
                        .font(.copy(.caption)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
                }
                if let handle = checker.link?.username, !model.personal.profile.accountHandle.isEmpty,
                   handle.lowercased() != model.personal.profile.accountHandle.lowercased() {
                    Label("This link is from @\(handle), not @\(model.personal.profile.accountHandle). That's fine if it's yours.", systemImage: "person.crop.circle.badge.questionmark")
                        .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                }
            }
            .padding(14)
            .chunk(.white, radius: 22)

            VStack(alignment: .leading, spacing: 14) {
                ChunkyField(label: "Title or short label", placeholder: "Thrift flip: $3 corset top", text: $title,
                            hint: cover.preview?.title == nil ? "TikTok's preview didn't include a caption, so add a label you'll recognize." : nil)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Published").font(.label(.subheadline))
                    DatePicker("Published", selection: $publishedAt, in: ...model.now.addingTimeInterval(3600))
                        .labelsHidden().tint(PL.violet)
                    if dateFromLink {
                        Text("Read from the TikTok video. Adjust it if it's off.").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                    }
                }
                VStack(alignment: .leading, spacing: 6) {
                    NumberField(label: "Video length", unit: "m:ss", text: $duration, placeholder: "0:34", required: true)
                    if durationFromLink {
                        Text("Read from the TikTok video.").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                    }
                }
            }
            .padding(14)
            .chunk(.white, radius: 22)

            FormatTopicFields(format: $format, topic: $topic)
                .padding(14)
                .chunk(.white, radius: 22)
        }
        .onChange(of: publishedAt) { _, _ in questTried = nil }
    }

    /// "I-ThriftFlip · @i_thriftflip · 586.7K followers", from whatever TikTok shared.
    private var authorLine: String? {
        guard !skippedLink, let p = cover.preview else { return nil }
        let handle = p.authorHandle ?? checker.link?.username
        let parts = [p.authorName, handle.map { "@" + $0 }, p.authorFollowers.map { "\(Fmt.count($0)) followers" }].compactMap { $0 }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// Name and handle to add to an empty profile on save. Only fills blanks; never replaces what the creator typed.
    private var profileFillValues: (name: String?, handle: String?) {
        guard !skippedLink, !model.isDemo, let p = cover.preview else { return (nil, nil) }
        let profile = model.personal.profile
        let name = profile.creatorName.trimmingCharacters(in: .whitespaces).isEmpty ? p.authorName : nil
        let handle = profile.accountHandle.trimmingCharacters(in: .whitespaces).isEmpty ? (p.authorHandle ?? checker.link?.username) : nil
        return (name, handle)
    }

    private var profileFill: String? {
        let v = profileFillValues
        switch (v.name, v.handle) {
        case let (n?, h?): return "\(n) (@\(h))"
        case let (n?, nil): return n
        case let (nil, h?): return "@" + h
        default: return nil
        }
    }

    private func continueFromDetails() {
        var problems: [String] = []
        if title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { problems.append("Add a title or short label.") }
        problems += durationProblems().1
        if publishedAt > model.now.addingTimeInterval(3600) { problems.append("The publish time is in the future.") }
        errors = problems
        if problems.isEmpty { step = .numbers }
    }

    private func durationProblems() -> (Double?, [String]) {
        if duration.trimmingCharacters(in: .whitespaces).isEmpty { return (nil, ["Add the video length, like 0:34."]) }
        do {
            let d = try MetricParser.seconds(duration, field: "Video length")
            if let d, d < 1 { return (nil, ["Video length should be at least 1 second."]) }
            return (d, [])
        } catch { return (nil, [error.localizedDescription]) }
    }

    // MARK: C. Numbers

    /// Adding an older post with Studio detail counts as its check-in for the milestone it's at.
    private var olderPostCheckIn: CheckIns.Ready? {
        guard !model.isDemo, let m = CheckInMilestone.current(age: model.now.timeIntervalSince(publishedAt)),
              CheckIns.upkeepLeft(now: model.now, data: model.data) >= FuelRules.checkIn else { return nil }
        return CheckIns.Ready(milestone: m, amount: FuelRules.checkIn)
    }

    private var numbersStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Add its numbers").font(.display(.title2))
                Text("Type what TikTok Studio shows now, or import screenshots and confirm what was read.")
                    .font(.copy(.subheadline)).foregroundStyle(PL.inkSoft)
            }
            Button { showImport = true } label: {
                Label(imported ? "Import again" : "Import TikTok Studio screenshots", systemImage: "photo.on.rectangle.angled")
            }
            .buttonStyle(ChunkyButtonStyle(tone: .white, compact: true))
            if imported {
                Text("Imported. Check each number before saving. Anything the screenshot didn't show stays blank.")
                    .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
            } else if let read = publicReadAt {
                Label("Views, likes, comments, shares, and saves were read from TikTok's public page (\(Fmt.dayTime(read, tz: model.profile.schedule.timeZone))). \(publicRounded ? "TikTok rounds big counts there, so check those against TikTok Studio. " : "")Add watch time, completion, and followers from TikTok Studio.", systemImage: "link")
                    .font(.copy(.footnote)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            let typed = fields.parse().0
            let mismatches = typed.flatMap { m in cover.preview?.publicStats.map { ReadingCheck.mismatches(m, at: model.now, against: [PublicReading($0)]) } } ?? []
            if let ready = olderPostCheckIn {
                CheckInBanner(ready: ready,
                              hint: typed == nil ? "Add TikTok Studio numbers like watch time and completion to earn it."
                                  : CheckIns.hint(for: typed, previous: nil, mismatched: !mismatches.isEmpty))
            }
            MetricFieldsForm(fields: $fields)
            PublicMismatchNote(mismatches: mismatches)
            if let quest = askableQuest {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Did you try your quest?").font(.display(.headline))
                    Text("“\(QuestLibrary.template(quest.templateID).title)”").font(.label(.subheadline))
                    HStack(spacing: 8) {
                        ChoiceChip(title: "Yes, I tried it", selected: questTried == true, tone: .lime) { questTried = true }
                        ChoiceChip(title: "Not this time", selected: questTried == false, tone: .white) { questTried = false }
                    }
                    Text("Trying earns Fuel whatever the results.").font(.copy(.footnote))
                }
                .padding(14)
                .chunk(.sun, radius: 22)
            }
        }
    }

    // MARK: D. Save

    private func save() {
        var problems: [String] = []
        let (dur, durErrors) = durationProblems()
        problems += durErrors
        let (metrics, metricErrors) = fields.parse()
        problems += metricErrors
        if askableQuest != nil && questTried == nil { problems.append("Let us know whether you tried your quest.") }
        let link = skippedLink ? nil : checker.link
        if linkRequired && link == nil { problems.append("Add the video's TikTok link in step 1.") }
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if link == nil {
            // Without a link, fall back to title-and-minute duplicate detection.
            let duplicate = model.data.posts.contains {
                $0.title.caseInsensitiveCompare(cleanTitle) == .orderedSame && abs($0.publishedAt.timeIntervalSince(publishedAt)) < 60
            }
            if duplicate { problems.append("A post with this title and time is already saved. Update it instead.") }
        } else if let id = link?.videoID, model.post(videoID: id) != nil {
            problems.append("This video is already in your posts. Update it instead.")
        }
        withAnimation { errors = problems }
        guard problems.isEmpty, let dur, let metrics else { return }
        let cleanTopic = topic.trimmingCharacters(in: .whitespacesAndNewlines)
        let input = PostInput(title: cleanTitle, publishedAt: publishedAt, url: link?.canonicalURL, durationSeconds: Int(dur.rounded()),
                              metrics: metrics, videoID: link?.videoID, format: format, topic: cleanTopic.isEmpty ? nil : cleanTopic,
                              coverFileName: cover.fileName, coverSource: cover.fileName == nil ? nil : cover.source,
                              transcript: link == nil ? nil : cover.preview?.transcript,
                              publicStats: link == nil ? nil : cover.preview?.publicStats)
        let fill = profileFillValues
        if let post = model.addPost(input, questTried: askableQuest == nil ? nil : questTried, importedScreenshot: imported) {
            saved = true
            if let skip = importedSkipRate { model.setSkipRate(post.id, skip) }
            if fill.name != nil || fill.handle != nil {
                model.updateProfile { p in
                    if let n = fill.name { p.displayName = n }
                    if let h = fill.handle { p.tiktokHandle = h }
                }
            }
            if !cleanTopic.isEmpty, !model.profile.topicList.contains(cleanTopic) {
                model.updateProfile { $0.topics = ($0.topics ?? []) + [cleanTopic] }
            }
            model.openPost(post.id, mode: model.mode)
        }
    }
}
