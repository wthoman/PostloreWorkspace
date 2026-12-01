import SwiftUI

/// Quick manual entry. Basics first; less common metrics behind "More numbers".
/// Blank fields stay missing. A URL is stored for reference only and fetches nothing.
struct PostEditorView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let editing: UUID?
    var importedDraft: PostloreImportDraft? = nil

    @State private var imported = false
    @State private var confirmedPublishDate = false
    @State private var showScreenshotImport = false
    @State private var totalPlaySeconds: Double?
    @State private var trafficSourcePercentages: [String: Double]?

    @State private var title = ""
    @State private var publishedAt = Date()
    @State private var duration = ""
    @State private var views = ""
    @State private var likes = ""
    @State private var comments = ""
    @State private var shares = ""
    @State private var saves = ""
    @State private var avgWatch = ""
    @State private var completion = ""
    @State private var followers = ""
    @State private var clicks = ""
    @State private var sales = ""
    @State private var url = ""
    @State private var showMore = false
    @State private var showSales = false
    @State private var questTried: Bool?
    @State private var errors: [String] = []
    @State private var loaded = false
    @FocusState private var focused: Bool

    private var existing: Post? { editing.flatMap { model.data.post($0) } }

    /// The active quest can be attempted on a new post published after the quest's source post.
    private var askableQuest: Quest? {
        guard editing == nil, let q = model.data.activeQuest else { return nil }
        if let source = model.data.post(q.sourcePostID), publishedAt <= source.publishedAt { return nil }
        return q
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Button("Cancel") { dismiss() }.buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
                Spacer()
                Text(editing == nil ? "Log a post" : "Update post").font(.display(.headline))
                Spacer()
                Button("Save") { save() }.buttonStyle(ChunkyButtonStyle(tone: .lime, fullWidth: false, compact: true))
            }
            .padding(.horizontal, Space.margin)
            .padding(.top, 18)
            .padding(.bottom, 8)

            if let firstError = errors.first {
                Text(firstError)
                    .font(.copy(.footnote))
                    .foregroundStyle(PL.ink)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(10)
                    .background(PL.pink, in: RoundedRectangle(cornerRadius: 12))
                    .padding(.horizontal, Space.margin)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    HStack(spacing: 10) {
                        IconSquare(symbol: model.isDemo ? "sparkles" : "lock.fill", tone: model.isDemo ? .lavender : .lime, size: 36)
                        Text(model.isDemo ? "Demo mode: this post joins the sample journey only." : "Entered by you, kept on this device.")
                            .font(.label(.footnote)).foregroundStyle(PL.inkSoft)
                    }

                    if imported {
                        Panel(tone: .lavender) {
                            Text("Receipts imported.").font(.display(.title3))
                            Text("Check the title, publication date and numbers before saving. Missing metrics remain blank in the new reading. Earlier readings are kept in your history.")
                                .font(.copy(.footnote))
                        }
                    }

                    Button {
                        showScreenshotImport = true
                    } label: {
                        Label("Import TikTok Studio screenshots", systemImage: "arrow.up.doc")
                    }
                    .buttonStyle(.plLime)

                    if !errors.isEmpty {
                        Panel(tone: .pink) {
                            ForEach(errors, id: \.self) { e in Text(e).font(.label(.subheadline)) }
                        }
                        .transition(.scale(scale: 0.95).combined(with: .opacity))
                    }

                    Panel {
                        Text("The post").font(.display(.title3))
                        ChunkyField(label: "Title", placeholder: "Thrift flip: $3 corset top", text: $title)
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Published").font(.label(.subheadline))
                            DatePicker("Published", selection: $publishedAt, in: ...model.now.addingTimeInterval(3600))
                                .labelsHidden()
                                .tint(PL.violet)
                            if imported && editing == nil {
                                Toggle("I confirmed this publication date and time", isOn: $confirmedPublishDate)
                                    .font(.label(.footnote))
                            }
                        }
                        ChunkyField(label: "Video length", placeholder: "0:34", text: $duration, keyboard: .numbersAndPunctuation)
                    }

                    Panel(tone: .lime) {
                        Text("Views").font(.display(.title3))
                        ChunkyField(label: "From TikTok Studio", placeholder: "12.3K", text: $views, keyboard: .numbersAndPunctuation,
                                    hint: "12.3K or 1,204 both work. Leave anything you don't have blank.")
                    }

                    expander("More numbers", "Likes, saves, watch time, followers", "chart.bar.fill", .lavender, isOpen: $showMore) {
                        HStack(spacing: 10) {
                            ChunkyField(label: "Likes", placeholder: "–", text: $likes, keyboard: .numbersAndPunctuation)
                            ChunkyField(label: "Comments", placeholder: "–", text: $comments, keyboard: .numbersAndPunctuation)
                        }
                        HStack(spacing: 10) {
                            ChunkyField(label: "Shares", placeholder: "–", text: $shares, keyboard: .numbersAndPunctuation)
                            ChunkyField(label: "Saves", placeholder: "–", text: $saves, keyboard: .numbersAndPunctuation)
                        }
                        HStack(spacing: 10) {
                            ChunkyField(label: "Avg. watch", placeholder: "0:09", text: $avgWatch, keyboard: .numbersAndPunctuation)
                            ChunkyField(label: "Watched all", placeholder: "%", text: $completion, keyboard: .decimalPad)
                        }
                        ChunkyField(label: "Followers gained", placeholder: "–", text: $followers, keyboard: .numbersAndPunctuation)
                    }

                    if let totalPlaySeconds {
                        Panel {
                            Text("Total play time").font(.label(.body))
                            Text(Fmt.seconds(totalPlaySeconds)).font(.copy(.body))
                        }
                    }
                    if let trafficSourcePercentages, !trafficSourcePercentages.isEmpty {
                        Panel {
                            Text("Traffic sources").font(.label(.body))
                            ForEach(trafficSourcePercentages.keys.sorted(), id: \.self) { key in
                                HStack {
                                    Text(key)
                                    Spacer()
                                    Text(Fmt.percent((trafficSourcePercentages[key] ?? 0) / 100, digits: 1))
                                }
                                .font(.copy(.footnote))
                            }
                        }
                    }

                    expander("Clicks and sales", "Only if you have them", "cart.fill", .sky, isOpen: $showSales) {
                        HStack(spacing: 10) {
                            ChunkyField(label: "Link clicks", placeholder: "–", text: $clicks, keyboard: .numbersAndPunctuation)
                            ChunkyField(label: "Sales", placeholder: "–", text: $sales, keyboard: .numbersAndPunctuation)
                        }
                    }

                    Panel {
                        ChunkyField(label: "TikTok link (optional)", placeholder: "tiktok.com/@you/video/…", text: $url, keyboard: .URL,
                                    hint: "Saved for your reference. Postlore doesn't read anything from it.")
                            .textInputAutocapitalization(.never)
                            .autocorrectionDisabled()
                    }

                    if let quest = askableQuest {
                        Panel(tone: .sun) {
                            Text("Did you try your quest?").font(.display(.title3))
                            Text("“\(QuestLibrary.template(quest.templateID).title)”").font(.label(.subheadline))
                            HStack(spacing: 8) {
                                ChoiceChip(title: "Yes, I tried it", selected: questTried == true, tone: .lime) { questTried = true }
                                ChoiceChip(title: "Not this time", selected: questTried == false, tone: .white) { questTried = false }
                            }
                            Text("Trying earns Fuel whatever the results.").font(.copy(.footnote))
                        }
                    }

                    if editing != nil, existing?.latestSnapshot != nil {
                        Text("Changing the numbers saves a new snapshot with today's date, so the recap can say what changed.")
                            .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                    }
                }
                .foregroundStyle(PL.ink)
                .padding(.horizontal, Space.margin)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
        }
        .onAppear(perform: load)
        .onChange(of: publishedAt) { _, _ in
            confirmedPublishDate = false
            questTried = nil
        }
        .sheet(isPresented: $showScreenshotImport) {
            ScreenshotImportView(onConfirm: { draft in
                applyImport(draft)
                showScreenshotImport = false
            }, existingPostTitle: existing?.title ?? "Current post draft")
        }
    }

    private func expander<C: View>(_ title: String, _ subtitle: String, _ symbol: String, _ tone: Tone, isOpen: Binding<Bool>, @ViewBuilder content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            Button {
                withAnimation(.spring(duration: 0.35, bounce: 0.2)) { isOpen.wrappedValue.toggle() }
            } label: {
                HStack(spacing: 12) {
                    IconSquare(symbol: symbol, tone: tone, size: 40)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(title).font(.label(.body))
                        Text(subtitle).font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                    }
                    Spacer()
                    Text(isOpen.wrappedValue ? "Hide" : "Add").font(.label(.footnote)).foregroundStyle(PL.violet)
                }
                .foregroundStyle(PL.ink)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            if isOpen.wrappedValue { content().transition(.opacity.combined(with: .move(edge: .top))) }
        }
        .padding(14)
        .chunk(.white, radius: 24)
    }

    private func load() {
        guard !loaded else { return }
        loaded = true
        publishedAt = model.now
        defer { if let importedDraft { applyImport(importedDraft) } }
        guard let p = existing else { return }
        title = p.title
        publishedAt = p.publishedAt
        duration = String(p.durationSeconds)
        url = p.url ?? ""
        if let m = p.latestMetrics {
            views = "\(m.views)"
            likes = m.likes.map(String.init) ?? ""
            comments = m.comments.map(String.init) ?? ""
            shares = m.shares.map(String.init) ?? ""
            saves = m.saves.map(String.init) ?? ""
            avgWatch = m.averageWatchSeconds.map { String($0) } ?? ""
            totalPlaySeconds = m.totalPlaySeconds
            trafficSourcePercentages = m.trafficSourcePercentages
            completion = m.completionRate.map { String(format: "%g", ($0 * 1000).rounded() / 10) } ?? ""
            followers = m.followersGained.map(String.init) ?? ""
            clicks = m.linkClicks.map(String.init) ?? ""
            sales = m.attributedSales.map(String.init) ?? ""
            showMore = [likes, comments, shares, saves, avgWatch, completion, followers].contains { !$0.isEmpty }
            showSales = !clicks.isEmpty || !sales.isEmpty
        }
    }

    private func applyImport(_ draft: PostloreImportDraft) {
        imported = true
        errors = []
        if editing == nil {
            confirmedPublishDate = false
            if !draft.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                title = draft.title
            }
        }
        // A new reading must not combine earlier counts with a new denominator.
        // Stable metadata (title/date/URL/length) is preserved for an existing post.
        let m = draft.metrics
        views = m[.views] ?? ""
        likes = m[.likes] ?? ""
        comments = m[.comments] ?? ""
        shares = m[.shares] ?? ""
        saves = m[.saves] ?? ""
        avgWatch = m[.averageWatchTime] ?? ""
        completion = m[.completion] ?? ""
        followers = m[.followers] ?? ""
        clicks = ""
        sales = ""
        totalPlaySeconds = nil
        trafficSourcePercentages = nil
        if let value = m[.duration] { duration = value }
        if let value = m[.totalPlayTime], let seconds = Double(value) {
            totalPlaySeconds = seconds
        }
        for (metric, value) in m where metric.isTraffic {
            if let percent = Double(value) {
                if trafficSourcePercentages == nil { trafficSourcePercentages = [:] }
                trafficSourcePercentages?[metric.rawValue] = percent
            }
        }
        showMore = true
    }

    private func save() {
        var problems: [String] = []
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanTitle.isEmpty { problems.append("Add a title or short label.") }
        if imported && editing == nil && !confirmedPublishDate { problems.append("Confirm the publication date and time.") }

        func parse<T>(_ f: () throws -> T?) -> T? {
            do { return try f() } catch { problems.append(error.localizedDescription); return nil }
        }
        let dur = parse { try MetricParser.seconds(duration, field: "Video length") }
        if duration.trimmingCharacters(in: .whitespaces).isEmpty { problems.append("Add the video length, like 0:34.") }
        else if let d = dur, d < 1 { problems.append("Video length should be at least 1 second.") }
        let v = parse { try MetricParser.count(views, field: "Views") }
        if views.trimmingCharacters(in: .whitespaces).isEmpty { problems.append("Views is the one number Postlore needs.") }
        let avg = parse { try MetricParser.seconds(avgWatch, field: "Average watch time") }
        // Replays may produce average watch times longer than the video.

        var metrics = PostMetrics(
            views: v ?? 0,
            likes: parse { try MetricParser.count(likes, field: "Likes") },
            comments: parse { try MetricParser.count(comments, field: "Comments") },
            shares: parse { try MetricParser.count(shares, field: "Shares") },
            saves: parse { try MetricParser.count(saves, field: "Saves") },
            averageWatchSeconds: avg,
            completionRate: parse { try MetricParser.percent(completion, field: "Watched full video") },
            followersGained: parse { try MetricParser.count(followers, field: "Followers gained") },
            linkClicks: parse { try MetricParser.count(clicks, field: "Link clicks") },
            attributedSales: parse { try MetricParser.count(sales, field: "Attributed sales") })

        metrics.totalPlaySeconds = totalPlaySeconds
        metrics.trafficSourcePercentages = trafficSourcePercentages

        let cleanURL = url.trimmingCharacters(in: .whitespacesAndNewlines)
        if !cleanURL.isEmpty && !URLNormalizer.isValidWebURL(cleanURL) { problems.append("That link doesn't look like a web address.") }
        if publishedAt > model.now.addingTimeInterval(3600) { problems.append("The publish time is in the future.") }
        if askableQuest != nil && questTried == nil { problems.append("Let us know whether you tried your quest.") }

        if editing == nil {
            let fingerprint = Post.fingerprint(title: cleanTitle, publishedAt: publishedAt, url: cleanURL.isEmpty ? nil : cleanURL)
            let duplicate = model.data.posts.contains { post in
                post.fingerprint == fingerprint || Post.fingerprint(title: post.title, publishedAt: post.publishedAt, url: post.url) == fingerprint
                || (post.title.trimmingCharacters(in: .whitespacesAndNewlines).caseInsensitiveCompare(cleanTitle) == .orderedSame
                    && abs(post.publishedAt.timeIntervalSince(publishedAt)) < 60)
            }
            if duplicate { problems.append("This post is already in your history. Choose Update existing post instead.") }
        }
        withAnimation { errors = problems }
        guard problems.isEmpty, let dur else { return }
        let input = PostInput(title: cleanTitle, publishedAt: publishedAt, url: cleanURL.isEmpty ? nil : cleanURL,
                              durationSeconds: Int(dur.rounded()), metrics: metrics)
        if let editing {
            model.updatePost(editing, input: input, importedScreenshot: imported)
            model.openPost(editing, mode: model.mode)
        } else if let post = model.addPost(input, questTried: askableQuest == nil ? nil : questTried, importedScreenshot: imported) {
            model.openPost(post.id, mode: model.mode)
        }
    }

    private func hideKeyboard() {
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
    }
}

#Preview {
    PostEditorView(editing: nil).environment(AppModel.preview(.fullJourney))
}
