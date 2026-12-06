import SwiftUI

/// Changing a saved post. Each action opens as its own screen, so history stays honest:
/// - Add newer numbers: newer lifetime totals, saved with today's date. Earlier readings are kept.
/// - Fix a reading: corrects a typo in place and marks it as corrected.
/// - Edit details: link, cover, title, date, length, format, topic. Numbers untouched.
/// None of these creates a post. A newer reading with TikTok Studio detail can earn a check-in (see `CheckIns`).
struct PostEditorView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let editing: UUID?
    @State private var mode: PostEditMode

    init(editing: UUID?, mode: PostEditMode = .reading) {
        self.editing = editing
        _mode = State(initialValue: mode)
    }

    @State private var fields = MetricFields()
    @State private var correctionID: UUID?
    @State private var checker = LinkChecker()
    @State private var cover = CoverLoader()
    @State private var title = ""
    @State private var publishedAt = Date()
    @State private var duration = ""
    @State private var format: ContentFormat?
    @State private var topic = ""
    @State private var imported = false
    @State private var importedSkipRate: Double?
    @State private var showImport = false
    @State private var errors: [String] = []
    @State private var notice: String?
    @State private var loaded = false
    @State private var initialCover: String?
    private enum PublicFetch: Equatable { case idle, loading, filled(Date), unavailable }
    @State private var publicFetch: PublicFetch = .idle
    @State private var publicRounded = false
    @State private var fetchedTranscript: PostTranscript?
    @State private var fetchedStats: TikTokPublicStats?

    private var post: Post? { editing.flatMap { model.data.post($0) } }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Cancel") { dismiss() }.buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
                Spacer()
                Text(mode.title).font(.display(.headline))
                Spacer()
                Button("Save") { Task { await save() } }.buttonStyle(ChunkyButtonStyle(tone: .lime, fullWidth: false, compact: true))
                    .disabled(checker.state == .checking)
            }
            .padding(.horizontal, Space.margin)
            .padding(.top, 18)
            .padding(.bottom, 8)

            if let post {
                ScrollView {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack(spacing: 12) {
                            PostCover(post: post, width: 44, avatar: model.profile.avatar)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(post.title).font(.label(.body)).lineLimit(2)
                                Text("\(post.snapshots.count) reading\(post.snapshots.count == 1 ? "" : "s") · \(post.source.label)")
                                    .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                            }
                        }
                        if post.needsLink && mode != .details {
                            Button { mode = .details } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: "link.badge.plus").foregroundStyle(PL.violet)
                                    Text("This post has no TikTok link yet. Add it so future updates match the right video. Your numbers stay as they are.")
                                        .font(.copy(.footnote)).multilineTextAlignment(.leading)
                                    Spacer(minLength: 0)
                                    Text("Add").font(.label(.footnote)).foregroundStyle(PL.violet)
                                }
                                .foregroundStyle(PL.ink)
                                .padding(12)
                            }
                            .buttonStyle(ChunkPress(tone: .sun, radius: 18, lip: 3))
                        }
                        if !errors.isEmpty {
                            VStack(alignment: .leading, spacing: 4) { ForEach(errors, id: \.self) { Text($0).font(.label(.footnote)) } }
                                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PL.pink.opacity(0.55)))
                        }
                        if let notice {
                            Text(notice).font(.label(.footnote)).padding(12).frame(maxWidth: .infinity, alignment: .leading)
                                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PL.limeSoft))
                        }
                        switch mode {
                        case .reading: readingMode(post)
                        case .correction: correctionMode(post)
                        case .details: detailsMode(post)
                        }
                    }
                    .foregroundStyle(PL.ink)
                    .padding(.horizontal, Space.margin)
                    .padding(.bottom, 32)
                }
                .scrollIndicators(.hidden)
                .scrollDismissesKeyboard(.interactively)
            } else {
                Spacer()
                EmptyStateView(title: "This post was removed", message: "It isn't in your history anymore.")
                Spacer()
            }
        }
        .onAppear(perform: load)
        .onChange(of: mode) { _, new in
            errors = []; notice = nil
            if new == .reading { fields = MetricFields(); Task { await fetchPublicCounts() } }
            if new == .correction, let p = post { pickCorrection(correctionID ?? p.latestSnapshot?.id, in: p) }
        }
        .onDisappear {
            if let f = cover.fileName, f != initialCover, post?.coverFileName != f { ImageStore.delete(f) }
        }
        .sheet(isPresented: $showImport) {
            ScreenshotImportView(onConfirm: { draft in
                fields.apply(draft)
                importedSkipRate = draft.metrics[.skipRate].flatMap { Double($0.replacingOccurrences(of: "%", with: "")) }
                imported = true
                publicFetch = .idle
                showImport = false
            }, existingPostTitle: post?.title ?? "This post")
        }
    }

    // MARK: Modes

    private func readingMode(_ post: Post) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Enter the totals TikTok shows now. They're saved as a new reading for \(Fmt.day(model.now, tz: model.profile.schedule.timeZone)); earlier readings stay.")
                .font(.copy(.subheadline)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
            if let last = post.latestSnapshot {
                Text("Last reading: \(Fmt.dayTime(last.recordedAt, tz: model.profile.schedule.timeZone)), \(Fmt.count(last.metrics.views)) views")
                    .font(.label(.footnote))
            }
            Button { showImport = true } label: { Label("Import TikTok Studio screenshots", systemImage: "photo.on.rectangle.angled") }
                .buttonStyle(ChunkyButtonStyle(tone: .white, compact: true))
            let typed = fields.parse().0
            let mismatches = typed.map { ReadingCheck.mismatches($0, at: model.now, against: references(post)) } ?? []
            CheckInBanner(ready: model.checkInReady(post), next: CheckIns.nextDate(post, now: model.now),
                          hint: typed == nil ? "Add TikTok Studio numbers like watch time and completion to earn it."
                              : CheckIns.hint(for: typed, previous: post.latestMetrics, mismatched: !mismatches.isEmpty),
                          timeZone: model.profile.schedule.timeZone)
            publicFetchNote
            MetricFieldsForm(fields: $fields, previous: post.latestMetrics)
            PublicMismatchNote(mismatches: mismatches)
        }
    }

    /// TikTok's public counts to check typed numbers against: saved automatic readings plus the one just read.
    private func references(_ post: Post) -> [PublicReading] {
        (post.publicReadings ?? []) + (fetchedStats.map { [PublicReading($0)] } ?? [])
    }

    @ViewBuilder private var publicFetchNote: some View {
        switch publicFetch {
        case .idle: EmptyView()
        case .loading:
            Label("Getting the latest public counts from TikTok…", systemImage: "arrow.down.circle")
                .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
        case .filled(let at):
            Label("Views, likes, comments, shares, and saves were read from TikTok's public page (\(Fmt.dayTime(at, tz: model.profile.schedule.timeZone))). \(publicRounded ? "TikTok rounds big counts there, so check those against TikTok Studio. " : "")Add watch time, completion, and followers from TikTok Studio.", systemImage: "link")
                .font(.copy(.footnote)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
        case .unavailable:
            Label("TikTok's public page didn't share counts right now, so type them in.", systemImage: "exclamationmark.circle")
                .font(.copy(.footnote)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
    }

    /// Fills the public counts for a linked post. Leaves anything already typed or imported alone.
    private func fetchPublicCounts() async {
        // Always read them when there's a link: they're the reference typed numbers are checked against.
        guard mode == .reading, let p = post, let url = p.url,
              let link = TikTokLink.parse(url), let id = link.videoID, let canonical = link.canonicalURL else { return }
        let fill = !imported && fields.publicCountsBlank
        if fill { publicFetch = .loading }
        let preview = try? await TikTokPreviewService.fetch(videoID: id, canonicalURL: canonical)
        fetchedTranscript = preview?.transcript
        fetchedStats = preview?.publicStats
        guard fill, mode == .reading, !imported else { publicFetch = .idle; return }
        if let stats = preview?.publicStats, fields.applyPublic(stats) { publicFetch = .filled(stats.readAt); publicRounded = stats.looksRounded }
        else { publicFetch = fields.publicCountsBlank ? .unavailable : .idle }
    }

    private func correctionMode(_ post: Post) -> some View {
        let readings = post.snapshots.sorted { $0.recordedAt > $1.recordedAt }
        return VStack(alignment: .leading, spacing: 14) {
            Text("Fix a typo in a reading you already saved. It keeps its original date and is marked as corrected. To record growth, use Add newer numbers instead.")
                .font(.copy(.subheadline)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
            if readings.count > 1 {
                DataGroup {
                    ForEach(Array(readings.enumerated()), id: \.element.id) { i, s in
                        if i > 0 { Hairline() }
                        Button { pickCorrection(s.id, in: post) } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(Fmt.dayTime(s.recordedAt, tz: model.profile.schedule.timeZone)).font(.label(.subheadline))
                                    Text("\(Fmt.count(s.metrics.views)) views\(s.correctedAt == nil ? "" : " · corrected")").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                                }
                                Spacer()
                                StarCheck(on: correctionID == s.id)
                            }
                            .padding(.vertical, 8).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
            }
            MetricFieldsForm(fields: $fields)
        }
    }

    private func detailsMode(_ post: Post) -> some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 10) {
                LinkField(checker: checker, label: post.source == .sample ? "TikTok video link (optional for samples)" : "TikTok video link") {
                    Task { await checkLink() }
                }
                if post.needsLink {
                    Text("New posts need a link. This older post keeps working without one, but adding it lets Postlore match updates and look for the cover.")
                        .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                }
                if case .duplicate(let id, _) = checker.state, let other = model.data.post(id) {
                    Text("That link already belongs to “\(other.title)”. Each video can only be one post.")
                        .font(.copy(.footnote)).foregroundStyle(PL.dangerLip)
                }
            }
            .padding(14).chunk(.white, radius: 22)

            CoverPicker(loader: cover, link: checker.link ?? post.url.flatMap(TikTokLink.parse), avatar: model.profile.avatar)
                .padding(14).chunk(.white, radius: 22)

            VStack(alignment: .leading, spacing: 14) {
                ChunkyField(label: "Title or short label", placeholder: "Thrift flip: $3 corset top", text: $title)
                VStack(alignment: .leading, spacing: 6) {
                    Text("Published").font(.label(.subheadline))
                    DatePicker("Published", selection: $publishedAt, in: ...model.now.addingTimeInterval(3600)).labelsHidden().tint(PL.violet)
                }
                NumberField(label: "Video length", unit: "m:ss", text: $duration, placeholder: "0:34", required: true)
            }
            .padding(14).chunk(.white, radius: 22)

            FormatTopicFields(format: $format, topic: $topic).padding(14).chunk(.white, radius: 22)
            Text("Details don't change any numbers or past readings.").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
        }
    }

    // MARK: Load

    private func load() {
        guard !loaded, let p = post else { return }
        loaded = true
        title = p.title
        publishedAt = p.publishedAt
        duration = Fmt.seconds(Double(p.durationSeconds))
        format = p.format
        topic = p.topic ?? ""
        checker.text = p.url ?? ""
        if let url = p.url, let parsed = TikTokLink.parse(url), parsed.kind == .post { checker.state = .valid(parsed) }
        initialCover = p.coverFileName
        cover.adopt(fileName: p.coverFileName, source: p.coverSource)
        if mode == .correction { pickCorrection(p.latestSnapshot?.id, in: p) }
        #if DEBUG
        // `-PLDraftViews <n>` types views for QA screenshots of the check-in and mismatch notes.
        let args = ProcessInfo.processInfo.arguments
        if mode == .reading, let i = args.firstIndex(of: "-PLDraftViews"), i + 1 < args.count {
            fields.views = args[i + 1]
            fields.avgWatch = "9.4"
        }
        #endif
        if mode == .reading { Task { await fetchPublicCounts() } }
        // Editing details of a linked post with no cover yet: look for it straight away.
        if mode == .details, cover.image == nil, case .valid(let link) = checker.state { Task { await cover.load(link) } }
    }

    private func pickCorrection(_ id: UUID?, in post: Post) {
        guard let id, let snap = post.snapshots.first(where: { $0.id == id }) else { return }
        correctionID = id
        fields = MetricFields(snap.metrics)
    }

    private func checkLink() async {
        guard let p = post else { return }
        await checker.check(in: model, excluding: p.id)
        if case .valid(let link) = checker.state, cover.image == nil {
            await cover.load(link)
        }
    }

    // MARK: Save

    private func save() async {
        guard let p = post else { return }
        errors = []; notice = nil
        switch mode {
        case .reading:
            let (metrics, problems) = fields.parse()
            errors = problems
            guard let metrics else { return }
            if let t = fetchedTranscript, p.transcript?.lines != t.lines { model.setTranscript(p.id, t) }
            if let skip = importedSkipRate { model.setSkipRate(p.id, skip) }
            if model.addReading(p.id, metrics: metrics, importedScreenshot: imported, publicStats: fetchedStats).added { dismiss() }
            else { notice = "These match the last reading, so nothing new was saved." }
        case .correction:
            let (metrics, problems) = fields.parse()
            errors = problems
            guard let metrics, let sid = correctionID ?? p.latestSnapshot?.id else { return }
            if model.correctReading(p.id, snapshotID: sid, metrics: metrics) { dismiss() }
            else { notice = "Nothing changed in that reading." }
        case .details:
            var problems: [String] = []
            let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
            if cleanTitle.isEmpty { problems.append("Add a title or short label.") }
            var dur: Double?
            do { dur = try MetricParser.seconds(duration, field: "Video length") } catch { problems.append(error.localizedDescription) }
            if (dur ?? 0) < 1 { problems.append("Add the video length, like 0:34.") }
            let raw = checker.text.trimmingCharacters(in: .whitespacesAndNewlines)
            var link: TikTokLink?
            if !raw.isEmpty {
                if checker.link == nil { await checker.check(in: model, excluding: p.id) }
                switch checker.state {
                case .valid(let l): link = l
                case .duplicate: problems.append("That link belongs to another post.")
                case .invalid(let m): problems.append(m)
                default: break
                }
            }
            errors = problems
            guard problems.isEmpty, let dur else { return }
            var details = PostDetails(p)
            details.title = cleanTitle
            details.publishedAt = publishedAt
            details.url = link?.canonicalURL ?? (raw.isEmpty ? nil : p.url)
            details.videoID = link?.videoID ?? (raw.isEmpty ? nil : p.resolvedVideoID)
            details.durationSeconds = Int(dur.rounded())
            details.format = format
            let cleanTopic = topic.trimmingCharacters(in: .whitespacesAndNewlines)
            details.topic = cleanTopic.isEmpty ? nil : cleanTopic
            details.coverFileName = cover.fileName
            details.coverSource = cover.fileName == nil ? nil : cover.source
            model.updateDetails(p.id, details: details)
            if !cleanTopic.isEmpty, !model.profile.topicList.contains(cleanTopic) {
                model.updateProfile { $0.topics = ($0.topics ?? []) + [cleanTopic] }
            }
            dismiss()
        }
    }
}
