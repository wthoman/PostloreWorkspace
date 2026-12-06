import SwiftUI

struct RootView: View {
    @Environment(AppModel.self) private var model

    var body: some View {
        Group {
            if model.settings.hasOnboarded && model.settings.creatorSetupVersion == 1 {
                MainTabs()
            } else {
                OnboardingView()
            }
        }
        .fontDesign(.rounded)
        .tint(PL.violet)
        // The palette is designed for the lilac canvas; a dark variant hasn't been art-directed yet.
        .preferredColorScheme(.light)
        .alert("Something needs attention", isPresented: Binding(get: { model.errorMessage != nil }, set: { if !$0 { model.errorMessage = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(model.errorMessage ?? "")
        }
    }
}

struct MainTabs: View {
    @Environment(AppModel.self) private var model
    @Environment(\.scenePhase) private var scenePhase

    var body: some View {
        @Bindable var model = model
        VStack(spacing: 0) {
            PagedTabs()
                .frame(maxHeight: .infinity)
                .overlay(alignment: .bottom) { FuelRewardCard() }
            TabBar()
        }
        .background(StarCanvas())
        .sheet(item: $model.sheet) { sheet in
            Group {
                switch sheet {
                case .addPost: AddPostFlowView()
                case .editPost(let id, let mode): PostEditorView(editing: id, mode: mode)
                case .settings: ProfileView(asSheet: true)
                case .avatar: AvatarEditorView()
                case .quest(let id): QuestDetailView(questID: id)
                case .retention(let id): RetentionImportView(postID: id)
                case .fuel: FuelDetailView()
                case .labelPosts: LabelPostsView()
                case .filters: FilterSheet(current: model.insightFilters)
                }
            }
            .fontDesign(.rounded)
            .presentationCornerRadius(32)
            .presentationBackground { StarCanvas() }
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { model.refresh(); model.runBackgroundUpdates() }
        }
        .onAppear {
            model.refresh()
            #if DEBUG
            // `-PLClearTempStudio` strips made-up Studio numbers from TEMP test posts (run with `-PLUpdateRecaps`).
            if ProcessInfo.processInfo.arguments.contains("-PLClearTempStudio") { model.debugClearStudioNumbersOnTempPosts() }
            // `-PLUpdateRecaps` recomputes every recap on launch from the current numbers, for testing on a device.
            if ProcessInfo.processInfo.arguments.contains("-PLUpdateRecaps") { model.updateRecaps(all: true) }
            #endif
            #if DEBUG
            if ProcessInfo.processInfo.arguments.contains("-PLTempCleanup") { model.debugCleanupTempPosts() }
            // `-PLRealTempPosts` rebuilds TEMP test posts from TikTok's pages, then recomputes recaps.
            if ProcessInfo.processInfo.arguments.contains("-PLRealTempPosts") {
                Task { await model.debugMakeTempPostsReal(); model.updateRecaps(all: true); model.runBackgroundUpdates() }
                return
            }
            #endif
            model.runBackgroundUpdates()
        }
    }
}

/// Main destinations side by side in a paging scroll view. Every page stays alive, so scroll position
/// and navigation state survive switching.
///
/// Two ways to move, handled differently:
/// - A swipe drives the paging scroll view interactively and moves one page at a time.
/// - A tab-bar tap (or any `model.select`) jumps straight to the destination with animations disabled,
///   so the pages in between are never shown.
///
/// Swiping turns off while a detail screen is pushed (so the back swipe works), while a sheet is up,
/// and while a finger is on a chart or slider.
struct PagedTabs: View {
    @Environment(AppModel.self) private var model
    /// The page the scroll view is showing. Kept in step with `model.tab` both ways.
    @State private var page: AppTab?

    var body: some View {
        @Bindable var model = model
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(AppTab.allCases) { tab in
                    page(tab)
                        .containerRelativeFrame(.horizontal)
                        .id(tab)
                        // Off-screen pages stay mounted but hidden from VoiceOver.
                        .accessibilityHidden(model.tab != tab)
                        .allowsHitTesting(model.tab == tab)
                }
            }
            .scrollTargetLayout()
        }
        .scrollTargetBehavior(.paging)
        .scrollPosition(id: $page)
        .onAppear {
            // Wait one layout pass so the pages exist before jumping to a non-first tab.
            DispatchQueue.main.async { page = model.tab }
        }
        .onChange(of: model.tab) { _, tab in
            guard page != tab else { return }
            // Programmatic change: jump, don't page through the destinations in between.
            var t = Transaction()
            t.disablesAnimations = true
            withTransaction(t) { page = tab }
        }
        .onChange(of: page) { _, p in
            if let p, p != model.tab { model.tab = p }
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .scrollDisabled(!model.isAtPageRoot || model.pagingLocked || model.sheet != nil)
        .environment(\.pagingLock) { locked in
            if model.pagingLocked != locked { model.pagingLocked = locked }
        }
        .sensoryFeedback(.selection, trigger: model.tab)
    }

    @ViewBuilder private func page(_ tab: AppTab) -> some View {
        @Bindable var model = model
        switch tab {
        case .home:
            NavigationStack(path: $model.homePath) { HomeView().postDestinations(path: model.homePath, root: AppTab.home.title) }
        case .insights:
            NavigationStack(path: $model.postsPath) { InsightsView().postDestinations(path: model.postsPath, root: AppTab.insights.title) }
        case .journey:
            NavigationStack(path: $model.journeyPath) { JourneyView().postDestinations(path: model.journeyPath, root: AppTab.journey.title) }
        case .you:
            ProfileView()
        }
    }
}

extension View {
    /// Post screens inside a tab. Each gets a back button naming the screen underneath it.
    func postDestinations(path: [PostRoute], root: String) -> some View {
        navigationDestination(for: PostRoute.self) { route in
            Group {
                switch route {
                case .post(let id): PostDetailView(postID: id)
                case .allPosts: AllPostsPage()
                }
            }
            .environment(\.backTitle, postParentTitle(of: route, in: path, root: root))
        }
    }
}

private func postParentTitle(of route: PostRoute, in path: [PostRoute], root: String) -> String {
    guard let i = path.lastIndex(of: route), i > 0 else { return root }
    switch path[i - 1] {
    case .allPosts: return "All posts"
    case .post: return "Post"
    }
}

// MARK: - Tab bar

/// Four destinations around a raised, exactly centered add button.
struct TabBar: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        HStack(spacing: 0) {
            item(.home) { HomeGlyph() }
            item(.insights) { InsightsGlyph() }
            Button { model.sheet = .addPost } label: {
                PlusGlyph().fill(PL.ink).frame(width: 20, height: 20)
                    .frame(width: 56, height: 48)
            }
            .buttonStyle(ChunkPress(tone: .lime, radius: 18, lip: 5))
            .frame(maxWidth: .infinity)
            .offset(y: -6)
            .accessibilityLabel("Add a post")
            item(.journey) { JourneyGlyph() }
            item(.you) { YouGlyph() }
        }
        .padding(.horizontal, 8)
        .padding(.top, 10)
        .background(alignment: .top) {
            Color.white
                .overlay(alignment: .top) { Rectangle().fill(PL.whiteLip).frame(height: 2) }
                .ignoresSafeArea()
        }
    }

    private func item<G: Shape>(_ tab: AppTab, glyph: () -> G) -> some View {
        let selected = model.tab == tab
        let g = glyph()
        return Button {
            // Direct switch; tapping the current tab returns it to its top level.
            model.select(tab)
        } label: {
            VStack(spacing: 3) {
                g.fill(selected ? PL.violet : PL.inkFaint)
                    .frame(width: 24, height: 24)
                    .scaleEffect(selected ? 1.1 : 1)
                Text(tab.title).font(.system(.caption2, design: .rounded, weight: .heavy))
                    .foregroundStyle(selected ? PL.violet : PL.inkFaint)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, minHeight: 52)
            .background {
                if selected {
                    RoundedRectangle(cornerRadius: 16, style: .continuous).fill(PL.lavender)
                        .padding(.horizontal, 6)
                }
            }
            .animation(reduceMotion ? nil : .spring(duration: 0.3, bounce: 0.35), value: selected)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(tab.title)
        .accessibilityAddTraits(selected ? [.isSelected, .isButton] : .isButton)
        .accessibilityHint("Swipe left or right on the page to move between destinations")
    }
}

// MARK: - Header

/// The top of every main page: the page's name on the left, its actions and Fuel on the right.
/// Same height and alignment everywhere so switching pages never shifts the layout.
struct PageHeader<Actions: View>: View {
    let title: String
    @ViewBuilder var actions: Actions

    var body: some View {
        HStack(alignment: .center, spacing: 8) {
            Text(title)
                .font(.display(.title))
                .foregroundStyle(PL.ink)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            actions
            FuelButton()
        }
        .frame(minHeight: 48)
        .padding(.top, 2)
    }
}

extension PageHeader where Actions == EmptyView {
    init(title: String) { self.init(title: title) { EmptyView() } }
}

struct FuelButton: View {
    @Environment(AppModel.self) private var model
    var large = false

    var body: some View {
        Button { model.sheet = .fuel } label: { FuelBadge(amount: model.data.totalFuel, large: large) }
            .buttonStyle(PressableStyle())
            .accessibilityLabel("\(model.data.totalFuel) Fuel")
            .accessibilityHint("Shows how Fuel works and your recent activity")
    }
}

// MARK: - Fuel reward

struct FuelRewardCard: View {
    @Environment(AppModel.self) private var model
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shown = 0

    var body: some View {
        let events = model.fuelReward
        let total = events.reduce(0) { $0 + $1.amount }
        ZStack {
            if !events.isEmpty {
                HStack(alignment: .center, spacing: 14) {
                    BoltMark().frame(width: 22, height: 30)
                        .frame(width: 52, height: 50)
                        .chunk(.white, radius: 16, lip: 3)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("+\(shown) Fuel")
                            .font(.number(.title2))
                            .monospacedDigit()
                            .contentTransition(.numericText(value: Double(shown)))
                        Text(events.map(\.reason.title).joined(separator: " · "))
                            .font(.label(.footnote))
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    Spacer(minLength: 0)
                }
                .foregroundStyle(PL.ink)
                .padding(14)
                .chunk(.sun, radius: 24, lip: 5)
                .padding(.horizontal, 14)
                .padding(.bottom, 10)
                .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .scale(scale: 0.9)))
                .onTapGesture {
                    withAnimation { model.fuelReward = [] }
                    model.sheet = .fuel
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel("Plus \(total) Fuel. \(events.map(\.reason.title).joined(separator: ", ")).")
                .accessibilityHint("Opens your Fuel activity")
                .accessibilityAddTraits(.isButton)
                .task(id: events.map(\.id)) {
                    shown = reduceMotion ? total : 0
                    if !reduceMotion {
                        try? await Task.sleep(for: .milliseconds(250))
                        withAnimation(.snappy(duration: 0.6)) { shown = total }
                    }
                    try? await Task.sleep(for: .seconds(3.4))
                    withAnimation(.easeInOut(duration: 0.3)) { model.fuelReward = [] }
                }
            }
        }
        .animation(reduceMotion ? .easeOut(duration: 0.2) : .spring(duration: 0.5, bounce: 0.35), value: events.isEmpty)
        .sensoryFeedback(.success, trigger: events.isEmpty) { _, new in !new }
    }
}
