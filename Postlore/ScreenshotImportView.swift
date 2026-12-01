import SwiftUI
import PhotosUI
import UIKit

// MARK: Import Draft

struct PostloreImportDraft {

    enum Mode {
        case newPost
        case manual
        case updateExisting
    }

    var mode: Mode
    var title: String
    var metrics: [PostloreImportMetric: String]
}

// MARK: Screenshot Import View

struct ScreenshotImportView: View {

    @Environment(\.dismiss) private var dismiss

    var onConfirm: ((PostloreImportDraft) -> Void)? = nil
    var onUpdateExistingPost: (() -> Void)? = nil
    var onManualEntry: (() -> Void)? = nil
    var existingPostTitle: String? = nil
    var onBack: (() -> Void)? = nil

    @State private var mode: PostloreImportDraft.Mode = .newPost
    @State private var reviewing = false
    @State private var selectedItems: [PhotosPickerItem] = []
    @State private var screenshots: [UIImage] = []
    @State private var extractedText = ""

    @State private var metrics: [PostloreImportMetric: String] = [:]
    @State private var candidates: [PostloreImportMetric: [String]] = [:]
    @State private var resolved: Set<PostloreImportMetric> = []

    @State private var postTitle = ""
    @State private var isLoading = false
    @State private var errorMessage: String?
    @State private var completedReview = false
    @State private var showRawText = false
    @State private var originalImage: UIImage?
    @State private var showOriginalImage = false

    // MARK: Brand Colors

    private let lime = Color(
        red: 0.83,
        green: 1,
        blue: 0
    )

    private let lavender = Color(
        red: 0.81,
        green: 0.73,
        blue: 0.96
    )

    private let pink = Color(
        red: 0.97,
        green: 0.69,
        blue: 0.87
    )

    private let blue = Color(
        red: 0.75,
        green: 0.90,
        blue: 0.97
    )

    private let paper = Color(
        red: 0.98,
        green: 0.98,
        blue: 0.97
    )

    private let ink = Color(
        red: 0.07,
        green: 0.07,
        blue: 0.07
    )

    private let columns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    // MARK: Main View

    var body: some View {

        ScrollView {

            VStack(alignment: .leading, spacing: 20) {

                header

                if reviewing {
                    reviewContent
                } else {
                    menuContent
                }

                if let errorMessage {
                    Text(errorMessage)
                        .font(.footnote)
                        .foregroundStyle(.red)
                }
            }
            .padding(20)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity, alignment: .top)
        }
        .background(paper.ignoresSafeArea())
        .foregroundStyle(ink)
        .preferredColorScheme(.light)
        .onChange(of: selectedItems) { _, items in

            guard !items.isEmpty else {
                return
            }

            Task {
                await processScreenshots(items)
            }
        }
        .sheet(isPresented: $showOriginalImage) {

            VStack(spacing: 12) {

                HStack {

                    Text("Original screenshot")
                        .font(.headline)

                    Spacer()

                    Button("Done") {
                        showOriginalImage = false
                    }
                }
                .padding()

                if let originalImage {

                    ScrollView {

                        Image(uiImage: originalImage)
                            .resizable()
                            .scaledToFit()
                    }
                }
            }
        }
        .alert(
            "Receipts reviewed",
            isPresented: $completedReview
        ) {
            Button("OK", role: .cancel) { }
        } message: {

            Text(
                "Your numbers passed the review. This preview does not save posts yet. Connect the confirmation callback to your existing post editor to save them."
            )
        }
    }

    // MARK: Header

    private var header: some View {

        HStack {

            Image("PostloreLogo")
                .resizable()
                .scaledToFit()
                .frame(width: 155, height: 58)
                .accessibilityLabel("Postlore")

            Spacer()

            Button(reviewing ? "Back" : "Close") {

                if reviewing {
                    reset()
                } else {
                    if let onBack { onBack() } else { dismiss() }
                }
            }
            .font(.subheadline.weight(.semibold))
            .disabled(isLoading)
        }
    }

    // MARK: Upload Menu

    private var menuContent: some View {

        VStack(alignment: .leading, spacing: 14) {

            Text(existingPostTitle == nil ? "NEW LORE." : "UPDATE YOUR LORE.")
                .font(.system(size: 42, weight: .black))
                .italic()

            Text("Every post has a plot twist.")
                .font(.subheadline)
                .foregroundStyle(.secondary)

            if mode == .updateExisting {

                Text("UPDATE EXISTING POST")
                    .font(.headline)
                    .italic()

                Text(
                    "Import fresh analytics for the same video. In this test screen, post selection and saving are not connected yet."
                )
                .font(.footnote)
                .foregroundStyle(.secondary)
            }

            if let existingPostTitle {
                Text(existingPostTitle).font(.headline)
            }
            uploadButton

            Text(
                "Tip: Open a video in TikTok Studio, screenshot its analytics, and select up to six images of that same video."
            )
            .font(.caption)
            .foregroundStyle(.secondary)
            .fixedSize(
                horizontal: false,
                vertical: true
            )

            if isLoading {

                HStack(spacing: 10) {

                    ProgressView()

                    Text("Collecting the receipts...")
                        .font(.subheadline.weight(.semibold))
                }
                .padding(.vertical, 8)
            }

            if existingPostTitle == nil {
                // Manual Entry

                Button {

                    if let onManualEntry {
                        onManualEntry()
                    } else {
                        clearReview()
                        mode = .manual
                        reviewing = true
                    }

                } label: {

                    optionRow(
                        "Enter manually",
                        subtitle: "Add your own numbers.",
                        icon: "pencil",
                        color: lavender
                    )
                }
                .buttonStyle(.plain)
                .disabled(isLoading)

                // Update Existing Post

                Button {

                    if let onUpdateExistingPost {
                        onUpdateExistingPost()
                    } else {
                        clearReview()
                        mode = .updateExisting
                    }

                } label: {

                    optionRow(
                        "Update existing post",
                        subtitle: "Import newer analytics for a video.",
                        icon: "arrow.clockwise",
                        color: pink
                    )
                }
                .buttonStyle(.plain)
                .disabled(isLoading)

            }
            if mode == .updateExisting {

                Button("Switch back to new post") {
                    reset()
                }
                .font(.footnote.weight(.semibold))
                .disabled(isLoading)
            }
        }
    }

    // MARK: Upload Button

    private var uploadButton: some View {

        PhotosPicker(
            selection: $selectedItems,
            maxSelectionCount: 6,
            matching: .images
        ) {

            VStack(alignment: .leading, spacing: 12) {

                HStack {

                    Image(systemName: "arrow.up.doc")
                        .font(
                            .system(
                                size: 28,
                                weight: .semibold
                            )
                        )

                    Spacer()

                    Text("RECOMMENDED")
                        .font(.caption2.weight(.heavy))
                }

                Text("IMPORT SCREENSHOTS")
                    .font(.system(size: 25, weight: .black))
                    .italic()

                Text(
                    "Drop your TikTok Studio receipts. We'll read the numbers."
                )
                .font(.subheadline)

                HStack {

                    Text("Upload screenshots")
                        .fontWeight(.bold)

                    Spacer()

                    Image(systemName: "arrow.up.right")
                }
                .padding(13)
                .foregroundStyle(lime)
                .background(
                    ink,
                    in: RoundedRectangle(cornerRadius: 13)
                )
            }
            .foregroundStyle(ink)
            .padding(18)
            .background(
                lime,
                in: RoundedRectangle(cornerRadius: 22)
            )
        }
        .buttonStyle(.plain)
        .disabled(isLoading)
    }

    // MARK: Secondary Menu Buttons

    private func optionRow(
        _ title: String,
        subtitle: String,
        icon: String,
        color: Color
    ) -> some View {

        HStack(spacing: 12) {

            Image(systemName: icon)
                .font(.title2)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 4) {

                Text(title)
                    .font(.headline)

                Text(subtitle)
                    .font(.caption)
                    .opacity(0.75)
            }

            Spacer()

            Image(systemName: "chevron.right")
                .font(.footnote.weight(.bold))
        }
        .foregroundStyle(ink)
        .padding(16)
        .background(
            color,
            in: RoundedRectangle(cornerRadius: 16)
        )
    }

    // MARK: Analytics Review

    private var reviewContent: some View {

        VStack(alignment: .leading, spacing: 16) {

            Text(
                mode == .manual
                ? "MAKE IT OFFICIAL."
                : "RECEIPTS SECURED."
            )
            .font(.system(size: 34, weight: .black))
            .italic()

            Text(
                existingPostTitle == nil ? "Review every number before continuing. Blank means not available, not zero." : "Review every number. Blank metrics remain unavailable in the new reading. Your earlier readings are kept."
            )
            .font(.subheadline)
            .foregroundStyle(.secondary)

            if mode == .updateExisting {

                Text(
                    "Update mode: existing post selection must be connected before saving."
                )
                .font(.footnote.weight(.semibold))
            }

            // Original Screenshot Previews

            if !screenshots.isEmpty {

                ScrollView(
                    .horizontal,
                    showsIndicators: false
                ) {

                    HStack(spacing: 10) {

                        ForEach(
                            screenshots.indices,
                            id: \.self
                        ) { index in

                            Button {

                                originalImage = screenshots[index]
                                showOriginalImage = true

                            } label: {

                                Image(uiImage: screenshots[index])
                                    .resizable()
                                    .scaledToFit()
                                    .frame(height: 145)
                                    .clipShape(
                                        RoundedRectangle(
                                            cornerRadius: 12
                                        )
                                    )
                            }
                        }
                    }
                }

                Text(
                    "Only label-matched numbers are filled. Check them against the original. Icon-only counts may need manual entry."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }

            // Post Information

            VStack(alignment: .leading, spacing: 8) {

                Text("THE POST")
                    .font(.headline)
                    .italic()

                if let existingPostTitle {
                    Text(existingPostTitle).font(.headline)
                } else {
                    TextField("Post title", text: $postTitle)
                        .textFieldStyle(.roundedBorder)
                }

                Text("Confirm the publication date on the next screen.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            // Main Analytics

            Text("THE NUMBERS")
                .font(.headline)
                .italic()

            LazyVGrid(
                columns: columns,
                spacing: 10
            ) {

                ForEach(
                    PostloreImportMetric.allCases.filter {
                        !$0.isTraffic
                    }
                ) { metric in

                    metricCard(metric)
                }
            }

            // Traffic Sources

            DisclosureGroup("Traffic sources") {

                LazyVGrid(
                    columns: columns,
                    spacing: 10
                ) {

                    ForEach(
                        PostloreImportMetric.allCases.filter {
                            $0.isTraffic
                        }
                    ) { metric in

                        metricCard(metric)
                    }
                }
                .padding(.top, 10)
            }
            .font(.subheadline.weight(.semibold))
            .tint(ink)

            // Original OCR Text

            if !extractedText.isEmpty {

                DisclosureGroup(
                    "View original detected text",
                    isExpanded: $showRawText
                ) {

                    Text(extractedText)
                        .font(.caption.monospaced())
                        .textSelection(.enabled)
                        .frame(
                            maxWidth: .infinity,
                            alignment: .leading
                        )
                        .padding(12)
                }
                .font(.footnote)
                .tint(ink)
            }

            // Confirm Button

            Button(action: confirm) {

                HStack {

                    Spacer()

                    Text(onConfirm == nil ? "CONFIRM ANALYTICS" : "CONTINUE TO SAVE")
                        .font(.headline)
                        .italic()

                    Image(systemName: "arrow.right")

                    Spacer()
                }
                .foregroundStyle(lime)
                .padding(16)
                .background(
                    ink,
                    in: RoundedRectangle(cornerRadius: 16)
                )
            }
            .buttonStyle(.plain)

            if onConfirm == nil {

                Text(
                    "Test mode: confirmation validates the draft but does not save a post or award Fuel."
                )
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
    }

    // MARK: Editable Analytics Card

    private func metricCard(
        _ metric: PostloreImportMetric
    ) -> some View {

        let choices = candidates[metric] ?? []

        let needsReview =
            choices.count > 1
            && !resolved.contains(metric)

        let value = metrics[metric] ?? ""

        let colors = [
            lavender,
            pink,
            blue,
            lime.opacity(0.50)
        ]

        let index =
            PostloreImportMetric.allCases.firstIndex(
                of: metric
            ) ?? 0

        let color = colors[index % 4]

        return VStack(alignment: .leading, spacing: 6) {

            Text(metric.rawValue)
                .font(.caption.weight(.semibold))

            HStack(
                alignment: .firstTextBaseline,
                spacing: 4
            ) {

                TextField(
                    "—",
                    text: Binding(
                        get: {
                            metrics[metric] ?? ""
                        },
                        set: { newValue in

                            metrics[metric] = newValue
                            resolved.insert(metric)
                        }
                    )
                )
                .font(.system(size: 24, weight: .black))
                .italic()
                .keyboardType(
                    metric.isPercent || metric.isTime
                    ? .numbersAndPunctuation
                    : .default
                )

                if !metric.unit.isEmpty {

                    Text(metric.unit)
                        .font(.caption2)
                }
            }

            // Conflicting Screenshot Values

            if needsReview {

                Text("Conflicting readings")
                    .font(.caption2.weight(.bold))

                ForEach(choices, id: \.self) { choice in

                    Button(choice) {

                        metrics[metric] = choice
                        resolved.insert(metric)
                    }
                    .font(.caption.weight(.semibold))
                    .buttonStyle(.bordered)
                    .tint(ink)
                }

                Button("Leave blank") {

                    metrics[metric] = ""
                    resolved.insert(metric)
                }
                .font(.caption2)

            } else {

                Text(
                    value.isEmpty
                    ? "Not detected / optional"
                    : "Tap to edit"
                )
                .font(.caption2)
                .foregroundStyle(ink.opacity(0.65))
            }
        }
        .padding(12)
        .frame(
            maxWidth: .infinity,
            minHeight: 94,
            alignment: .topLeading
        )
        .background(
            color,
            in: RoundedRectangle(cornerRadius: 14)
        )
        .overlay(

            RoundedRectangle(cornerRadius: 14)
                .strokeBorder(
                    needsReview
                    ? Color.orange
                    : .clear,
                    lineWidth: 2
                )
        )
    }

    // MARK: Reset Review

    private func clearReview() {

        selectedItems = []
        screenshots = []
        extractedText = ""
        metrics = [:]
        candidates = [:]
        resolved = []
        postTitle = ""
        errorMessage = nil
        showRawText = false
    }

    private func reset() {

        clearReview()

        reviewing = false
        mode = .newPost
    }

    // MARK: Process Screenshots

    @MainActor
    private func processScreenshots(
        _ items: [PhotosPickerItem]
    ) async {

        guard !isLoading else {
            return
        }

        isLoading = true

        screenshots = []
        metrics = [:]
        candidates = [:]
        resolved = []
        extractedText = ""
        errorMessage = nil

        var errors = 0
        var allText: [String] = []

        defer {

            isLoading = false
            selectedItems = []
        }

        for item in items {

            do {

                guard let data = try await item.loadTransferable(
                    type: Data.self
                ) else {

                    errors += 1
                    continue
                }

                if let image = UIImage(data: data) {

                    screenshots.append(image)
                }

                let result =
                    try await ScreenshotAnalyticsParser.scan(
                        from: data
                    )

                allText.append(
                    result.text.joined(separator: "\n")
                )

                for (metric, readings) in result.candidates {

                    for reading in readings
                    where !(candidates[metric] ?? [])
                        .contains(reading) {

                        candidates[metric, default: []]
                            .append(reading)
                    }
                }

            } catch {

                errors += 1
            }
        }

        extractedText = allText.joined(
            separator: "\n\n"
        )

        // Automatically populate unambiguous readings.

        for (metric, readings) in candidates
        where readings.count == 1 {

            metrics[metric] = readings.first
        }

        reviewing = true

        if errors > 0 {

            errorMessage =
                "\(errors) screenshot(s) could not be fully read. Review the remaining values."

        } else if candidates.isEmpty {

            errorMessage =
                "No labelled metrics were matched. Enter the numbers manually or review the detected text."
        }
    }

    // MARK: Confirm Analytics

    private func confirm() {

        errorMessage = nil

        if candidates.contains(
            where: {
                $0.value.count > 1
                && !resolved.contains($0.key)
            }
        ) {

            errorMessage =
                "Resolve the conflicting readings or leave them blank before confirming."

            return
        }

        var normalized: [PostloreImportMetric: String] = [:]

        for metric in PostloreImportMetric.allCases {

            let text = (metrics[metric] ?? "")
                .trimmingCharacters(
                    in: .whitespacesAndNewlines
                )

            guard !text.isEmpty else {
                continue
            }

            guard let value = metric.normalized(text) else {

                errorMessage =
                    "Check the value for \(metric.rawValue)."

                return
            }

            normalized[metric] = value
        }

        guard !normalized.isEmpty else {

            errorMessage =
                "Add at least one metric before confirming."

            return
        }

        let draft = PostloreImportDraft(
            mode: existingPostTitle == nil ? mode : .updateExisting,
            title: postTitle,
            metrics: normalized
        )

        if let onConfirm {

            onConfirm(draft)

        } else {

            completedReview = true
        }
    }
}

// MARK: Preview

#Preview {

    NavigationStack {

        ScreenshotImportView()
    }
}
