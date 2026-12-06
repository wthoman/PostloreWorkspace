import SwiftUI
import PhotosUI
import Charts

/// Adds a post's retention curve: traced from a TikTok Studio screenshot, or a few points typed by hand.
struct RetentionImportView: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss
    let postID: UUID

    private enum Step: Equatable { case choose, reading, review, manual }

    @State private var step: Step = .choose
    @State private var pick: PhotosPickerItem?
    @State private var screenshot: UIImage?
    @State private var traced: RetentionTracer.Result?
    @State private var note: String?
    @State private var rows: [ManualRow] = []
    @State private var skipText = ""
    @State private var skipFromScreenshot = false
    @State private var errors: [String] = []

    private var post: Post? { model.data.post(postID) }
    private var duration: Double { Double(post?.durationSeconds ?? 0) }

    struct ManualRow: Identifiable, Equatable {
        let id = UUID()
        var time: String
        var percent: String
    }

    var body: some View {
        VStack(spacing: 0) {
            header
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if !errors.isEmpty {
                        VStack(alignment: .leading, spacing: 4) { ForEach(errors, id: \.self) { Text($0).font(.label(.footnote)) } }
                            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PL.pink.opacity(0.55)))
                    }
                    switch step {
                    case .choose: chooseStep
                    case .reading: readingStep
                    case .review: reviewStep
                    case .manual: manualStep
                    }
                }
                .foregroundStyle(PL.ink)
                .padding(.horizontal, Space.margin)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
            .scrollDismissesKeyboard(.interactively)
            footer
        }
        .background(PL.canvas.ignoresSafeArea())
        .onChange(of: pick) { _, item in if let item { Task { await read(item) } } }
        #if DEBUG
        .onAppear {
            // `-PLRetentionImage <path>` reads an image file as if it were picked; `-PLRetentionManual` opens the form.
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "-PLRetentionImage"), i + 1 < args.count, let data = FileManager.default.contents(atPath: args[i + 1]) {
                Task { await read(data: data) }
            } else if args.contains("-PLRetentionManual") { prepareManual(); step = .manual }
        }
        #endif
    }

    // MARK: Chrome

    private var header: some View {
        HStack {
            Button(step == .choose ? "Cancel" : "Back") {
                errors = []
                switch step {
                case .choose: dismiss()
                default: step = .choose
                }
            }
            .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
            Spacer()
            Text("Retention").font(.display(.headline))
            Spacer()
            Color.clear.frame(width: 76, height: 1)
        }
        .padding(.horizontal, Space.margin)
        .padding(.top, 18)
        .padding(.bottom, 10)
    }

    @ViewBuilder private var footer: some View {
        if step == .review || step == .manual {
            VStack(spacing: 6) {
                Button("Save retention") { step == .review ? saveTrace() : saveManual() }.buttonStyle(.plLime)
            }
            .padding(.horizontal, Space.margin)
            .padding(.top, 10)
            .padding(.bottom, 8)
            .background(Color.white.overlay(alignment: .top) { Rectangle().fill(PL.whiteLip).frame(height: 2) }.ignoresSafeArea(edges: .bottom))
        }
    }

    // MARK: Choose

    private var chooseStep: some View {
        VStack(alignment: .leading, spacing: 16) {
            VStack(alignment: .leading, spacing: 6) {
                Text("Where do viewers leave?").font(.display(.title2))
                Text("In TikTok, open the video's analytics and screenshot the retention graph. Postlore traces the line and shows you what it read before saving.")
                    .font(.copy(.subheadline)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
            }
            PhotosPicker(selection: $pick, matching: .screenshots) {
                Label("Choose a retention screenshot", systemImage: "chart.line.downtrend.xyaxis")
            }
            .buttonStyle(.plLime)
            Button("Enter points or skip rate by hand") { prepareManual(); step = .manual }
                .buttonStyle(ChunkyButtonStyle(tone: .white, compact: true))
            if let existing = post?.retention {
                Text("Saved: \(existing.source.label.lowercased()), \(Fmt.day(existing.recordedAt, tz: model.profile.schedule.timeZone)). Saving again replaces it.")
                    .font(.copy(.footnote)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
                Button("Remove retention") { model.setRetention(postID, nil); dismiss() }
                    .font(.label(.footnote)).foregroundStyle(PL.danger)
            }
            Text("Retention isn't public, so a link can't fetch it. It stays on this device.")
                .font(.copy(.footnote)).foregroundStyle(PL.inkSoft)
        }
    }

    private var readingStep: some View {
        HStack(spacing: 10) {
            ProgressView()
            Text("Reading the graph…").font(.label(.subheadline))
        }
        .padding(.vertical, 40)
        .frame(maxWidth: .infinity)
    }

    // MARK: Review

    @ViewBuilder private var reviewStep: some View {
        if let traced, let screenshot {
            VStack(alignment: .leading, spacing: 14) {
                Text("Does the line match?").font(.display(.title2))
                Text("Purple dots show what Postlore traced. If they don't sit on TikTok's line, enter the points by hand.")
                    .font(.copy(.subheadline)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
                let zoom = Self.zoomed(screenshot, overlay: traced.overlay)
                Image(uiImage: zoom.image)
                    .resizable().scaledToFit()
                    .overlay {
                        GeometryReader { geo in
                            Canvas { ctx, size in
                                // Dots at least 14pt apart on screen, so TikTok's own line stays visible between them.
                                var last: CGPoint?
                                for p in zoom.points {
                                    let q = CGPoint(x: p.x * size.width, y: p.y * size.height)
                                    if let l = last, hypot(q.x - l.x, q.y - l.y) < 14 { continue }
                                    last = q
                                    let r = CGRect(x: q.x - 3.5, y: q.y - 3.5, width: 7, height: 7)
                                    ctx.fill(Path(ellipseIn: r), with: .color(PL.violet))
                                    ctx.stroke(Path(ellipseIn: r), with: .color(.white), lineWidth: 1.5)
                                }
                            }
                            .frame(width: geo.size.width, height: geo.size.height)
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(PL.whiteLip, lineWidth: 2))
                    .accessibilityLabel("The graph from your screenshot with the traced line drawn over it")
                let curve = makeCurve(traced.points, source: .screenshot)
                RetentionKeyStats(curve: curve, post: nil, history: [])
                skipField
                if let note { Text(note).font(.copy(.footnote)).foregroundStyle(PL.inkSoft) }
                Button("Enter by hand instead") { prepareManual(); step = .manual }
                    .buttonStyle(ChunkyButtonStyle(tone: .white, compact: true))
            }
        }
    }

    // MARK: Manual

    private var manualStep: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Enter retention").font(.display(.title2))
            Text("Tap TikTok's retention graph at each time and type the % still watching. 0:00 is always 100%.")
                .font(.copy(.subheadline)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
            VStack(spacing: 10) {
                ForEach($rows) { $row in
                    HStack(spacing: 10) {
                        NumberField(label: "Time", unit: "m:ss", text: $row.time, placeholder: "0:03")
                        NumberField(label: "Still watching", unit: "%", text: $row.percent, placeholder: "60", keyboard: .decimalPad)
                        if rows.count > 1 {
                            Button { rows.removeAll { $0.id == row.id } } label: { Image(systemName: "minus.circle.fill").font(.title3) }
                                .foregroundStyle(PL.inkFaint).padding(.top, 22)
                                .accessibilityLabel("Remove this point")
                        }
                    }
                }
            }
            .padding(14)
            .chunk(.white, radius: 22)
            Button("Add a point") { rows.append(ManualRow(time: "", percent: "")) }
                .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
            skipField
            Text("Video length: \(Fmt.seconds(duration)). More points make a smoother curve."
                 + (post?.retention?.hasCurve == true && traced == nil ? " Leave the % blank to keep your saved curve and only update skip rate." : ""))
                .font(.copy(.footnote)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
    }

    private var skipField: some View {
        VStack(alignment: .leading, spacing: 6) {
            NumberField(label: "Skip rate (optional)", unit: "%", text: $skipText, placeholder: "—", keyboard: .decimalPad)
            Text(skipFromScreenshot ? "Read from your screenshot. Check it against TikTok Studio."
                 : "TikTok Studio shows it with the video's retention. Leave blank if you don't see it.")
                .font(.copy(.caption)).foregroundStyle(PL.inkSoft).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14)
        .chunk(.white, radius: 22)
    }

    /// Blank is fine; anything typed must be 0–100.
    private func parsedSkip() -> (value: Double?, problem: String?) {
        let t = skipText.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "%", with: "").replacingOccurrences(of: ",", with: ".")
        if t.isEmpty { return (nil, nil) }
        guard let v = Double(t), v >= 0, v <= 100 else { return (nil, "Skip rate should be 0 to 100%.") }
        return (v, nil)
    }

    // MARK: Actions

    private func read(_ item: PhotosPickerItem) async {
        defer { pick = nil }
        guard let data = try? await item.loadTransferable(type: Data.self) else {
            errors = ["That image couldn't be opened."]; step = .choose; return
        }
        await read(data: data)
    }

    private func read(data: Data) async {
        errors = []; note = nil
        step = .reading
        guard let raw = UIImage(data: data) else {
            errors = ["That image couldn't be opened."]; step = .choose; return
        }
        let upright = Self.upright(raw)
        screenshot = upright
        guard let cg = upright.cgImage, let png = upright.pngData(),
              let lines = try? await ScreenshotAnalyticsParser.lines(from: png) else {
            fallBack("Postlore couldn't read that screenshot."); return
        }
        let anchors = RetentionTracer.anchors(from: lines)
        if let skip = RetentionTracer.skipRate(from: lines) {
            skipText = String(format: "%g", (skip * 10).rounded() / 10)
            skipFromScreenshot = true
        }
        let fallbackDuration = duration > 0 ? duration : nil
        let result = await Task.detached(priority: .userInitiated) {
            RetentionTracer.trace(cg, yAnchors: anchors.y, xAnchors: anchors.x, fallbackDuration: fallbackDuration)
        }.value
        guard let result else {
            fallBack(anchors.y.count < 2 || anchors.x.count < 1
                     ? "Postlore couldn't find the graph's % and time labels, so enter the points by hand."
                     : "Postlore couldn't follow the line clearly, so enter the points by hand.")
            return
        }
        traced = result
        if duration > 0, abs(result.durationSeconds - duration) > max(2, duration * 0.15) {
            note = "The graph runs to \(Fmt.seconds(result.durationSeconds)), but this post is \(Fmt.seconds(duration)) long. Check it's the right video."
        } else if result.coverage < 0.85 {
            note = "Parts of the line were hard to see, so gaps were filled from the nearest points."
        }
        step = .review
    }

    private func fallBack(_ message: String) {
        traced = nil
        prepareManual()
        errors = [message]
        step = .manual
    }

    private func prepareManual() {
        if skipText.isEmpty, let s = post?.retention?.skipRate { skipText = String(format: "%g", (s * 10).rounded() / 10) }
        let d = max(duration, 1)
        // Prefill from a trace made just now. A saved curve isn't copied in, so blank rows keep it as it is.
        let source = traced.map { makeCurve($0.points, source: .screenshot) }
        let times = [min(3, d), d / 2, d].reduce(into: [Double]()) { if !$0.contains($1) { $0.append($1) } }
        rows = times.map { t in
            ManualRow(time: Self.stamp(t), percent: source?.percent(at: t).map { String(format: "%.0f", $0) } ?? "")
        }
    }

    private func makeCurve(_ points: [RetentionPoint], source: RetentionSource, skipRate: Double? = nil) -> RetentionCurve {
        RetentionCurve(points: points, source: source, recordedAt: model.now,
                       durationSeconds: duration > 0 ? duration : (points.last?.second ?? 1), skipRate: skipRate)
    }

    private func saveTrace() {
        guard let traced else { return }
        let skip = parsedSkip()
        if let problem = skip.problem { errors = [problem]; return }
        model.setRetention(postID, makeCurve(traced.points, source: .screenshot, skipRate: skip.value))
        dismiss()
    }

    private func saveManual() {
        var problems: [String] = []
        var points: [RetentionPoint] = []
        for (i, row) in rows.enumerated() {
            let t = row.time.trimmingCharacters(in: .whitespaces), p = row.percent.trimmingCharacters(in: .whitespaces)
            // A row without a % is unused (the times come prefilled).
            if p.isEmpty { continue }
            guard let sec = (try? MetricParser.seconds(t, field: "Time")) ?? nil else { problems.append("Point \(i + 1): add a time like 0:03."); continue }
            guard let pct = Double(p.replacingOccurrences(of: "%", with: "")), pct >= 0, pct <= 100 else {
                problems.append("Point \(i + 1): % still watching should be 0 to 100."); continue
            }
            if duration > 0, sec > duration + 0.5 { problems.append("Point \(i + 1) is after the video ends (\(Fmt.seconds(duration)))."); continue }
            points.append(RetentionPoint(second: sec, percent: pct))
        }
        let skip = parsedSkip()
        if let p = skip.problem { problems.append(p) }
        if points.isEmpty && skip.value == nil && problems.isEmpty { problems.append("Add at least one point, like 0:03 and 60%, or a skip rate.") }
        errors = problems
        guard problems.isEmpty else { return }
        // Only a skip rate typed: keep any curve already saved.
        if points.isEmpty, let existing = post?.retention, existing.hasCurve, let v = skip.value {
            var updated = existing; updated.skipRate = v
            model.setRetention(postID, updated)
        } else {
            model.setRetention(postID, makeCurve(points, source: .manual, skipRate: skip.value))
        }
        dismiss()
    }

    static func stamp(_ s: Double) -> String {
        let t = Int(s.rounded())
        return String(format: "%d:%02d", t / 60, t % 60)
    }

    /// The graph area of the screenshot (the traced line plus room for its axis labels), with the traced
    /// points moved into the cropped image's coordinates.
    static func zoomed(_ image: UIImage, overlay: [CGPoint]) -> (image: UIImage, points: [CGPoint]) {
        guard let cg = image.cgImage, let minX = overlay.map(\.x).min(), let maxX = overlay.map(\.x).max(),
              let minY = overlay.map(\.y).min(), let maxY = overlay.map(\.y).max() else { return (image, overlay) }
        let padX = max(0.08, (maxX - minX) * 0.12), padY = max(0.05, (maxY - minY) * 0.35)
        // Extra room on the left keeps the % labels in view.
        let crop = CGRect(x: max(0, minX - max(0.16, padX * 1.6)), y: max(0, minY - padY), width: 0, height: 0)
            .union(CGRect(x: min(1, maxX + padX * 0.6), y: min(1, maxY + padY), width: 0, height: 0))
        let px = CGRect(x: crop.minX * Double(cg.width), y: crop.minY * Double(cg.height),
                        width: crop.width * Double(cg.width), height: crop.height * Double(cg.height)).integral
        guard px.width > 10, px.height > 10, let cut = cg.cropping(to: px) else { return (image, overlay) }
        let points = overlay.map { CGPoint(x: ($0.x - crop.minX) / crop.width, y: ($0.y - crop.minY) / crop.height) }
        return (UIImage(cgImage: cut, scale: image.scale, orientation: .up), points)
    }

    /// Screenshots are usually upright already; anything else is redrawn so pixel rows match what's shown.
    static func upright(_ image: UIImage) -> UIImage {
        guard image.imageOrientation != .up else { return image }
        let format = UIGraphicsImageRendererFormat(); format.scale = image.scale
        return UIGraphicsImageRenderer(size: image.size, format: format).image { _ in image.draw(at: .zero) }
    }
}

// MARK: - Shared pieces

/// 3-second, halfway, and end retention, with the creator's usual when there are earlier curves.
struct RetentionKeyStats: View {
    let curve: RetentionCurve
    let post: Post?
    let history: [Post]
    /// Off on the post page, where the hook card already shows the 0:03 number.
    var showsOpening = true

    var body: some View {
        HStack(spacing: 0) {
            if showsOpening {
                cell("At \(RetentionImportView.stamp(min(3, curve.durationSeconds)))", curve.atThreeSeconds) { $0.atThreeSeconds }
                Divider().frame(height: 44)
            }
            cell("Halfway", curve.atHalf) { $0.atHalf }
            Divider().frame(height: 44)
            cell("End", curve.atEnd) { $0.atEnd }
        }
        .padding(.vertical, 10)
        .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(Color.white))
    }

    private func cell(_ title: String, _ value: Double?, _ pick: @escaping (RetentionCurve) -> Double?) -> some View {
        let usual = post.flatMap { RetentionCurve.usual(pick, for: $0, history: history) }
        return VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.label(.caption)).foregroundStyle(PL.inkSoft)
            Text(value.map { "\(Int($0.rounded()))%" } ?? "—").font(.number(.title3)).monospacedDigit()
            if let usual, let value {
                let diff = Int((value - usual.value).rounded())
                Text("\(diff >= 0 ? "+" : "−")\(abs(diff)) pts vs usual").font(.copy(.caption2))
                    .foregroundStyle(diff > 0 ? PL.up : (diff < 0 ? PL.down : PL.inkSoft))
            } else {
                Text("still watching").font(.copy(.caption2)).foregroundStyle(PL.inkSoft)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 12)
        .accessibilityElement(children: .combine)
    }
}
