import SwiftUI

/// Every post matching the current filters, newest first. Pending, missing, and linked states are visible on each row.
struct PostsList: View {
    @Environment(AppModel.self) private var model
    let report: InsightsReport
    @State private var pendingDelete: Post?

    var body: some View {
        let f = report.filters
        let start: Date? = f.range.days.map { model.now.addingTimeInterval(-Double($0) * 86_400) }
        let all = model.data.posts.sorted { $0.publishedAt > $1.publishedAt }
        let posts = all.filter { p in f.format.matches(p) && (start.map { p.publishedAt >= $0 } ?? true) }
        LazyVStack(alignment: .leading, spacing: 12) {
            if posts.count < all.count {
                HStack {
                    Text("Showing \(posts.count) of \(all.count) posts").font(.label(.footnote)).foregroundStyle(PL.inkSoft)
                    Spacer()
                    Button("Show all") {
                        model.insightFilters.range = .all
                        model.insightFilters.format = .all
                    }
                    .buttonStyle(ChunkyButtonStyle(tone: .white, fullWidth: false, compact: true))
                }
            }
            if posts.isEmpty {
                Text("No posts match these filters.").font(.copy(.subheadline)).foregroundStyle(PL.inkSoft).padding(.vertical, 20)
            }
            ForEach(posts) { post in
                Button { model.postsPath.append(post.id) } label: { PostRow(post: post) }
                    .buttonStyle(ChunkPress(tone: .white, radius: 24))
                    .contextMenu {
                        Button { model.sheet = .editPost(post.id) } label: { Label("Update numbers", systemImage: "square.and.pencil") }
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


