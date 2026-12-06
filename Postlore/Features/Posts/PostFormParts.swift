import SwiftUI
import PhotosUI
import UIKit

// MARK: - Metric fields

/// Text state for every metric a creator can enter. Blank means missing, never zero.
struct MetricFields: Equatable {
    var views = ""
    var likes = ""
    var comments = ""
    var shares = ""
    var saves = ""
    var avgWatch = ""
    var completion = ""
    var followers = ""
    var totalPlay = ""
    var clicks = ""
    var sales = ""
    var trafficSources: [String: Double]? = nil

    init() {}

    init(_ m: PostMetrics) {
        views = String(m.views)
        likes = m.likes.map(String.init) ?? ""
        comments = m.comments.map(String.init) ?? ""
        shares = m.shares.map(String.init) ?? ""
        saves = m.saves.map(String.init) ?? ""
        avgWatch = m.averageWatchSeconds.map { String(format: "%g", $0) } ?? ""
        completion = m.completionRate.map { String(format: "%g", ($0 * 1000).rounded() / 10) } ?? ""
        followers = m.followersGained.map(String.init) ?? ""
        totalPlay = m.totalPlaySeconds.map { String(format: "%g", $0) } ?? ""
        clicks = m.linkClicks.map(String.init) ?? ""
        sales = m.attributedSales.map(String.init) ?? ""
        trafficSources = m.trafficSourcePercentages
    }

    var hasLessCommon: Bool { ![avgWatch, completion, followers, totalPlay, clicks, sales].allSatisfy(\.isEmpty) }

    /// Parses into metrics, or returns the problems in field order.
    func parse() -> (PostMetrics?, [String]) {
        var problems: [String] = []
        func p<T>(_ f: () throws -> T?) -> T? {
            do { return try f() } catch { problems.append(error.localizedDescription); return nil }
        }
        let v = p { try MetricParser.count(views, field: "Views") }
        if views.trimmingCharacters(in: .whitespaces).isEmpty { problems.insert("Views is the one number Postlore needs.", at: 0) }
        var m = PostMetrics(
            views: v ?? 0,
            likes: p { try MetricParser.count(likes, field: "Likes") },
            comments: p { try MetricParser.count(comments, field: "Comments") },
            shares: p { try MetricParser.count(shares, field: "Shares") },
            saves: p { try MetricParser.count(saves, field: "Saves") },
            averageWatchSeconds: p { try MetricParser.seconds(avgWatch, field: "Average watch time") },
            completionRate: p { try MetricParser.percent(completion, field: "Watched full video") },
            followersGained: p { try MetricParser.count(followers, field: "Followers gained") },
            linkClicks: p { try MetricParser.count(clicks, field: "Link clicks") },
            attributedSales: p { try MetricParser.count(sales, field: "Attributed sales") })
        m.totalPlaySeconds = p { try MetricParser.longDuration(totalPlay, field: "Total play time") }
        m.trafficSourcePercentages = trafficSources
        if let v, let l = m.likes, v > 0, l > v * 5 { problems.append("Likes look much higher than views. Check both numbers.") }
        return (problems.isEmpty && v != nil ? m : nil, problems)
    }

    /// True when none of the counts TikTok shows publicly have been entered.
    var publicCountsBlank: Bool { [views, likes, comments, shares, saves].allSatisfy { $0.trimmingCharacters(in: .whitespaces).isEmpty } }

    /// Fills views, likes, comments, shares, and saves from the public page, only when all five are blank,
    /// so they're never mixed with numbers from another moment. Private numbers are left alone.
    /// Returns whether anything was filled.
    @discardableResult
    mutating func applyPublic(_ stats: TikTokPublicStats) -> Bool {
        guard publicCountsBlank else { return false }
        views = String(stats.views)
        likes = stats.likes.map(String.init) ?? ""
        comments = stats.comments.map(String.init) ?? ""
        shares = stats.shares.map(String.init) ?? ""
        saves = stats.saves.map(String.init) ?? ""
        return true
    }

    mutating func apply(_ draft: PostloreImportDraft) {
        // A new reading must not mix earlier counts with a new view count, so imported blanks stay blank.
        let d = draft.metrics
        views = d[.views] ?? ""
        likes = d[.likes] ?? ""
        comments = d[.comments] ?? ""
        shares = d[.shares] ?? ""
        saves = d[.saves] ?? ""
        avgWatch = d[.averageWatchTime] ?? ""
        completion = d[.completion] ?? ""
        followers = d[.followers] ?? ""
        totalPlay = d[.totalPlayTime] ?? ""
        clicks = ""
        sales = ""
        var traffic: [String: Double] = [:]
        for (metric, value) in d where metric.isTraffic { if let pct = Double(value) { traffic[metric.rawValue] = pct } }
        trafficSources = traffic.isEmpty ? nil : traffic
    }
}

/// Common numbers up front; less common ones in a labeled expandable section.
struct MetricFieldsForm: View {
    @Binding var fields: MetricFields
    /// Placeholder hints from the previous reading, so new totals are easy to enter.
    var previous: PostMetrics? = nil
    @State private var showMore = false

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text("Common numbers").font(.display(.headline))
                    Spacer()
                    Text("From TikTok Studio").font(.label(.caption)).foregroundStyle(PL.inkSoft)
                }
                NumberField(label: "Views", unit: "views", text: $fields.views, placeholder: hint(previous?.views) ?? "12,300",
                            required: true, term: .views)
                HStack(spacing: 10) {
                    NumberField(label: "Likes", unit: nil, text: $fields.likes, placeholder: hint(previous?.likes) ?? "—", term: .likes)
                    NumberField(label: "Comments", unit: nil, text: $fields.comments, placeholder: hint(previous?.comments) ?? "—", term: .comments)
                }
                HStack(spacing: 10) {
                    NumberField(label: "Shares", unit: nil, text: $fields.shares, placeholder: hint(previous?.shares) ?? "—", term: .shares)
                    NumberField(label: "Saves", unit: nil, text: $fields.saves, placeholder: hint(previous?.saves) ?? "—", term: .saves)
                }
                Text("Leave anything you don't have blank. Blank is saved as missing, never as zero. 12.3K and 1,204 both work.")
                    .font(.copy(.caption)).foregroundStyle(PL.inkSoft)
            }
            .padding(14)
            .chunk(.white, radius: 22)

            VStack(alignment: .leading, spacing: 12) {
                Button {
                    withAnimation(.snappy(duration: 0.3)) { showMore.toggle() }
                } label: {
                    HStack(spacing: 12) {
                        IconSquare(symbol: "chart.bar.doc.horizontal", tone: .lavender, size: 36)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Watch time, followers, sales").font(.label(.body))
                            Text("Less common numbers that unlock deeper insights").font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
                        }
                        Spacer()
                        Image(systemName: showMore ? "chevron.up" : "chevron.down").font(.footnote.weight(.heavy)).foregroundStyle(PL.violet)
                    }
                    .foregroundStyle(PL.ink)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(showMore ? "Expanded" : "Collapsed")
                if showMore {
                    HStack(spacing: 10) {
                        NumberField(label: "Avg. watch time", unit: "sec", text: $fields.avgWatch, placeholder: previous?.averageWatchSeconds.map { Fmt.seconds($0) } ?? "0:09",
                                    keyboard: .numbersAndPunctuation, term: .avgWatch)
                        NumberField(label: "Watched full video", unit: "%", text: $fields.completion,
                                    placeholder: previous?.completionRate.map { Fmt.percent($0, digits: 1).replacingOccurrences(of: "%", with: "") } ?? "18",
                                    keyboard: .decimalPad, term: .completion)
                    }
                    HStack(spacing: 10) {
                        NumberField(label: "Followers gained", unit: nil, text: $fields.followers, placeholder: hint(previous?.followersGained) ?? "—", term: .followersGained)
                        NumberField(label: "Total play time", unit: "sec", text: $fields.totalPlay, placeholder: "—",
                                    keyboard: .numbersAndPunctuation, term: .totalPlayTime)
                    }
                    HStack(spacing: 10) {
                        NumberField(label: "Link clicks", unit: nil, text: $fields.clicks, placeholder: hint(previous?.linkClicks) ?? "—", term: .clicksPerK)
                        NumberField(label: "Attributed sales", unit: nil, text: $fields.sales, placeholder: hint(previous?.attributedSales) ?? "—", term: .salesPerK)
                    }
                    Text("Clicks and sales come from your own shop or link tool. TikTok's public link doesn't share them.")
                        .font(.copy(.caption)).foregroundStyle(PL.inkSoft)
                }
            }
            .padding(14)
            .chunk(.white, radius: 22)
        }
        .onAppear { if fields.hasLessCommon { showMore = true } }
        .onChange(of: fields.hasLessCommon) { _, has in if has { showMore = true } }
    }

    private func hint(_ v: Int?) -> String? { v.map { "Last: \(Fmt.count($0))" } }
}

/// A labeled numeric field with a visible unit and a definition button.
struct NumberField: View {
    let label: String
    let unit: String?
    @Binding var text: String
    var placeholder: String = "—"
    var keyboard: UIKeyboardType = .numbersAndPunctuation
    var required = false
    var term: MetricTerm? = nil
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 2) {
                Text(label).font(.label(.subheadline)).foregroundStyle(PL.ink).lineLimit(1).minimumScaleFactor(0.8)
                if required { Text("Required").font(.copy(.caption2)).foregroundStyle(PL.violetLip).padding(.leading, 4) }
                if let term { MetricInfoButton(term: term).frame(width: 24, height: 24) }
            }
            HStack(spacing: 6) {
                TextField("", text: $text, prompt: Text(placeholder).foregroundStyle(PL.inkFaint))
                    .font(.copy(.body)).monospacedDigit()
                    .keyboardType(keyboard)
                    .focused($focused)
                    .accessibilityLabel(label + (unit.map { ", \($0)" } ?? ""))
                if let unit { Text(unit).font(.label(.caption)).foregroundStyle(PL.inkSoft).lineLimit(1).fixedSize() }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 46)
            .background(RoundedRectangle(cornerRadius: 14, style: .continuous).fill(PL.canvas.opacity(0.6)))
            .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(focused ? PL.violet : PL.whiteLip, lineWidth: focused ? 2.5 : 2))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Link checking

/// Validates a pasted TikTok link: parse, resolve short links safely, normalize, and detect an existing post.
@MainActor
@Observable
final class LinkChecker {
    enum State: Equatable {
        case idle, checking
        case valid(TikTokLink)
        case duplicate(UUID, TikTokLink)
        case invalid(String)
    }

    var text = ""
    var state: State = .idle

    var link: TikTokLink? {
        switch state {
        case .valid(let l), .duplicate(_, let l): l
        default: nil
        }
    }

    /// - Parameter excluding: the post being edited, which may keep its own link.
    func check(in model: AppModel, excluding: UUID? = nil) async {
        let raw = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { state = .invalid(TikTokLinkError.empty.localizedDescription); return }
        guard let parsed = TikTokLink.parse(raw) else {
            state = .invalid(TikTokLink.extractURL(from: raw) == nil && !raw.lowercased().contains("tiktok")
                             ? TikTokLinkError.notTikTok.localizedDescription : TikTokLinkError.notAPost.localizedDescription)
            return
        }
        state = .checking
        do {
            let resolved = try await TikTokLinkResolver.shared.resolve(parsed)
            if let canonical = resolved.canonicalURL { text = canonical }
            if let id = resolved.videoID, let existing = model.post(videoID: id), existing.id != excluding {
                state = .duplicate(existing.id, resolved)
            } else {
                state = .valid(resolved)
            }
        } catch {
            state = .invalid(error.localizedDescription)
        }
    }

    func reset() { state = .idle }
}

/// The link field with explicit Paste (no silent clipboard reads) and inline validation.
struct LinkField: View {
    @Bindable var checker: LinkChecker
    var label = "TikTok video link"
    var onSubmit: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).font(.label(.subheadline))
            HStack(spacing: 8) {
                TextField("", text: $checker.text, prompt: Text("tiktok.com/@you/video/…").foregroundStyle(PL.inkFaint))
                    .font(.copy(.body))
                    .keyboardType(.URL)
                    .textContentType(.URL)
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.go)
                    .onSubmit(onSubmit)
                    .onChange(of: checker.text) { _, _ in if checker.state != .checking { checker.reset() } }
                if checker.state == .checking { ProgressView().controlSize(.small) }
            }
            .padding(.horizontal, 14)
            .frame(minHeight: 50)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
            .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(borderColor, lineWidth: 2))
            HStack(spacing: 10) {
                // PasteButton reads the clipboard only when tapped, without a system prompt.
                PasteButton(payloadType: String.self) { strings in
                    guard let first = strings.first else { return }
                    Task { @MainActor in
                        checker.text = first
                        onSubmit()
                    }
                }
                .buttonBorderShape(.capsule)
                .tint(PL.violet)
                .labelStyle(.titleAndIcon)
                if !checker.text.isEmpty {
                    Button("Clear") { checker.text = ""; checker.reset() }
                        .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
                }
            }
            if case .invalid(let message) = checker.state {
                Label(message, systemImage: "exclamationmark.circle.fill").font(.copy(.footnote)).foregroundStyle(PL.dangerLip)
                    .fixedSize(horizontal: false, vertical: true)
            } else if case .valid(let l) = checker.state {
                Label("Video \(l.videoID ?? "") found\(l.username.map { " from @\($0)" } ?? "")", systemImage: "checkmark.circle.fill")
                    .font(.copy(.footnote)).foregroundStyle(PL.limeLip)
            }
        }
    }

    private var borderColor: Color {
        switch checker.state {
        case .invalid: PL.danger
        case .valid: PL.limeLip
        default: PL.whiteLip
        }
    }
}

// MARK: - Cover

/// Loads a cover from TikTok's public preview, or takes one the creator chooses.
@MainActor
@Observable
final class CoverLoader {
    enum State: Equatable {
        case idle, loading
        case ready
        /// TikTok answered, but shared no cover image for this video.
        case noCover
        case failed(String)
    }

    var state: State = .idle
    var image: UIImage?
    var source: CoverSource?
    var preview: TikTokPreview?
    /// The saved file for `image`, once stored.
    var fileName: String?

    func load(_ link: TikTokLink) async {
        guard let id = link.videoID, let canonical = link.canonicalURL else { return }
        state = .loading
        var failure: Error?
        do {
            preview = try await TikTokPreviewService.fetch(videoID: id, canonicalURL: canonical)
        } catch {
            failure = error
        }
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("-PLGrabOnly") { preview?.thumbnailURL = nil }
        #endif
        if (failure as? TikTokPreviewError) == .offline {
            state = image == nil ? .failed(TikTokPreviewError.offline.localizedDescription) : .ready
            return
        }
        if let thumb = preview?.thumbnailURL, let img = try? await TikTokPreviewService.downloadImage(thumb) {
            adoptFound(img, source: .tiktokPreview)
            return
        }
        // No cover in the page data: open the player and grab its poster or first frame.
        if let img = await TikTokFrameGrabber.grab(videoID: id) {
            adoptFound(img, source: .tiktokSnapshot)
            return
        }
        if image != nil { state = .ready }
        else if let failure { state = .failed(failure.localizedDescription) }
        else { state = .noCover }
    }

    private func adoptFound(_ img: UIImage, source src: CoverSource) {
        image = img
        source = src
        fileName = try? ImageStore.save(img)
        state = .ready
    }

    func setManual(_ img: UIImage) {
        image = img
        source = .uploaded
        fileName = try? ImageStore.save(img)
        state = .ready
    }

    func remove() {
        image = nil
        source = nil
        fileName = nil
        state = preview == nil ? .idle : .noCover
    }

    /// Start from what a post already has.
    func adopt(fileName name: String?, source src: CoverSource?) {
        guard let name, let img = ImageStore.image(named: name) else { return }
        image = img
        fileName = name
        source = src
        state = .ready
    }
}

/// Cover preview with loading, unavailable, and failure states, plus retry and manual upload.
struct CoverPicker: View {
    @Bindable var loader: CoverLoader
    let link: TikTokLink?
    var avatar = AvatarConfiguration()
    @State private var picked: PhotosPickerItem?

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            ZStack {
                if let image = loader.image {
                    Image(uiImage: image).resizable().scaledToFill()
                } else {
                    ZStack(alignment: .bottom) {
                        LoreSceneView(kind: .fresh, groundLevel: 0.84, animated: false)
                        AvatarView(config: avatar, mood: .curious, animated: false).frame(width: 74).offset(y: 10)
                    }
                    if loader.state == .loading {
                        Color.white.opacity(0.4)
                        ProgressView().tint(PL.ink)
                    }
                }
            }
            .frame(width: 96, height: 128)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(PL.ink.opacity(0.15), lineWidth: 2))
            .accessibilityLabel(loader.image == nil ? "Placeholder cover" : "Video cover")

            VStack(alignment: .leading, spacing: 8) {
                Text("Cover").font(.label(.subheadline))
                Text(message).font(.copy(.footnote)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
                FlowLayout(spacing: 8) {
                    let pickTitle = loader.image == nil ? "Choose image" : "Replace"
                    PhotosPicker(selection: $picked, matching: .images) {
                        Text(pickTitle).font(.label(.footnote))
                            .padding(.horizontal, 12).frame(minHeight: 34)
                            .background(Capsule().fill(PL.lime)).overlay(Capsule().strokeBorder(PL.limeLip, lineWidth: 2))
                    }
                    .foregroundStyle(PL.ink)
                    if let link, loader.state != .loading, loader.source != .tiktokPreview {
                        Button("Try again") { Task { await loader.load(link) } }
                            .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
                    }
                    if loader.image != nil {
                        Button("Remove") { loader.remove() }
                            .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
                    }
                }
            }
        }
        .onChange(of: picked) { _, item in
            guard let item else { return }
            Task {
                if let data = try? await item.loadTransferable(type: Data.self), let img = UIImage(data: data) {
                    loader.setManual(img)
                }
                picked = nil
            }
        }
    }

    private var message: String {
        switch loader.state {
        case .idle: link == nil ? "Add a link to look for the video's cover, or choose one from your photos." : "Looking for the cover…"
        case .loading: "Getting the cover from TikTok…"
        case .ready: loader.source?.label ?? "Cover ready."
        case .noCover: "TikTok didn't share a cover for this video, and its player didn't load. Try again, or choose a screenshot from your photos."
        case .failed(let m): m + " You can keep going with the placeholder."
        }
    }
}

// MARK: - Details fields

/// Format chips and an optional topic, used by add and edit.
struct FormatTopicFields: View {
    @Environment(AppModel.self) private var model
    @Binding var format: ContentFormat?
    @Binding var topic: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 2) {
                Text("Format").font(.label(.subheadline))
                Text("Optional").font(.copy(.caption2)).foregroundStyle(PL.inkSoft).padding(.leading, 4)
            }
            FlowLayout(spacing: 6) {
                ForEach(ContentFormat.allCases.filter { $0 != .mixed }) { f in
                    ChoiceChip(title: f.title, symbol: f.symbol, selected: format == f, tone: .sky) { format = format == f ? nil : f }
                }
            }
            Text("Labels let Insights compare your formats.").font(.copy(.caption)).foregroundStyle(PL.inkSoft)
            ChunkyField(label: "Topic (optional)", placeholder: model.profile.topicList.first ?? "Thrift flips, morning routine…", text: $topic)
            if !model.profile.topicList.isEmpty {
                FlowLayout(spacing: 6) {
                    ForEach(model.profile.topicList, id: \.self) { t in
                        ChoiceChip(title: t, selected: topic == t, tone: .pink) { topic = topic == t ? "" : t }
                    }
                }
            }
        }
    }
}

/// Step indicator for the add flow.
struct StepDots: View {
    let steps: [String]
    let current: Int

    var body: some View {
        HStack(spacing: 6) {
            ForEach(Array(steps.enumerated()), id: \.offset) { i, s in
                HStack(spacing: 5) {
                    Text("\(i + 1)").font(.system(.caption2, design: .rounded, weight: .black))
                        .frame(width: 18, height: 18)
                        .background(Circle().fill(i <= current ? PL.violet : PL.lavender))
                        .foregroundStyle(i <= current ? Color.white : PL.inkSoft)
                    Text(s).font(.label(.caption)).foregroundStyle(i == current ? PL.ink : PL.inkSoft)
                }
                if i < steps.count - 1 { Capsule().fill(i < current ? PL.violet : PL.lavender).frame(height: 3).frame(maxWidth: 28) }
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Step \(current + 1) of \(steps.count): \(steps[current])")
    }
}
