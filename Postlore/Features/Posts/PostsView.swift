import SwiftUI

/// Every post matching the current filters, newest first. Pending, missing, and linked states are visible on each row.
/// Every post, with the same date range and format filters as Insights.
struct AllPostsPage: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let report = model.insights(model.insightFilters)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                BackPill { dismiss() }
                HStack(alignment: .center) {
                    Text("All posts").font(.display(.title))
                    Spacer()
                    FilterButton(active: model.insightFilters.isFiltered) { model.sheet = .filters }
                }
                PostsList(report: report)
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
}

struct PostsList: View {
    @Environment(AppModel.self) private var model
    let report: InsightsReport
    @State private var pendingDelete: Post?

    /// Posts in the current date range and format, newest first.
    static func filtered(_ posts: [Post], filters f: InsightFilters, now: Date) -> [Post] {
        let start: Date? = f.range.days.map { now.addingTimeInterval(-Double($0) * 86_400) }
        return posts.sorted { $0.publishedAt > $1.publishedAt }
            .filter { p in f.matches(p) && (start.map { p.publishedAt >= $0 } ?? true) }
    }

    var body: some View {
        let all = model.data.posts
        let posts = Self.filtered(all, filters: report.filters, now: model.now)
        LazyVStack(alignment: .leading, spacing: 12) {
            if posts.count < all.count {
                HStack {
                    Text("Showing \(posts.count) of \(all.count) posts").font(.label(.footnote)).foregroundStyle(PL.inkSoft)
                    Spacer()
                    Button("Show all") {
                        var f = model.insightFilters.reset
                        f.range = .all
                        model.applyFilters(f)
                    }
                    .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
                }
            }
            if posts.isEmpty {
                Text("No posts match these filters.").font(.copy(.subheadline)).foregroundStyle(PL.inkSoft).padding(.vertical, 20)
            }
            ForEach(posts) { post in
                Button { model.postsPath.append(.post(post.id)) } label: { PostRow(post: post) }
                    .buttonStyle(ChunkPress(tone: .white, radius: 24))
                    .contextMenu {
                        ForEach([PostEditMode.reading, .correction, .details], id: \.self) { mode in
                            Button { model.sheet = .editPost(post.id, mode) } label: { Label(mode.title, systemImage: mode.symbol) }
                        }
                        Button(role: .destructive) { pendingDelete = post } label: { Label("Delete post", systemImage: "trash") }
                    }
            }
        }
        .chunkyConfirm(Binding(get: { pendingDelete != nil }, set: { if !$0 { pendingDelete = nil } }),
                       title: "Delete this post?", message: "Its numbers and recap will be removed. Fuel you've earned stays.",
                       confirm: "Delete post") {
            if let p = pendingDelete { model.deletePost(p.id) }
        }
    }
}

struct PostRow: View {
    @Environment(AppModel.self) private var model
    @Environment(\.dynamicTypeSize) private var typeSize
    let post: Post

    var body: some View {
        Group {
            if typeSize.isAccessibilitySize {
                VStack(alignment: .leading, spacing: 8) {
                    PostCover(post: post, width: 56, avatar: model.profile.avatar)
                    details
                    views
                }
            } else {
                HStack(alignment: .center, spacing: 14) {
                    PostCover(post: post, width: 56, avatar: model.profile.avatar)
                    details
                    Spacer(minLength: 8)
                    views
                }
            }
        }
        .padding(12)
        .foregroundStyle(PL.ink)
        .accessibilityElement(children: .combine)
        .accessibilityHint(post.recap == nil ? "Shows when the recap opens" : "Opens the recap")
    }

    private var details: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(post.title).font(.label(.body)).lineLimit(3).multilineTextAlignment(.leading)
            HStack(spacing: 6) {
                OutcomePill(outcome: post.recap?.outcome, pendingLabel: pendingLabel)
                if model.data.attempt(forPost: post.id)?.tried == true {
                    Text("Quest tried").font(.system(.caption, design: .rounded, weight: .heavy))
                        .padding(.horizontal, 9).padding(.vertical, 4)
                        .chunk(.lime, radius: 10, lip: 2)
                }
            }
            Text([post.recapIsOutdated ? "New numbers" : nil, post.format?.title,
                  Fmt.day(post.publishedAt, tz: model.profile.schedule.timeZone)].compactMap { $0 }.joined(separator: " · "))
                .font(.label(.footnote)).foregroundStyle(PL.inkSoft)
            if post.needsLink {
                Label("Add its TikTok link", systemImage: "link.badge.plus").font(.label(.caption)).foregroundStyle(PL.violet)
            }
        }
    }

    @ViewBuilder private var views: some View {
        if let m = post.latestMetrics {
            VStack(alignment: typeSize.isAccessibilitySize ? .leading : .trailing, spacing: 0) {
                Text(Fmt.count(m.views)).font(.number(.title3)).monospacedDigit()
                Text("views").font(.label(.caption)).foregroundStyle(PL.inkSoft)
            }
        }
    }

    private var pendingLabel: String {
        "Recap \(Fmt.relative(Analytics.recapAvailableAt(post, config: model.config), now: model.now))"
    }
}


