import SwiftUI
import Foundation

// MARK: - Creator profile

enum CreatorGoal: String, Codable, CaseIterable, Identifiable {
    case growFollowers, buildCredibility, driveSales
    var id: String { rawValue }

    var title: String {
        switch self {
        case .growFollowers: "Grow followers"
        case .buildCredibility: "Build credibility"
        case .driveSales: "Drive sales"
        }
    }

    var blurb: String {
        switch self {
        case .growFollowers: "We'll watch who sticks around and hits follow."
        case .buildCredibility: "We'll watch saves and shares, the posts people keep."
        case .driveSales: "We'll watch clicks and sales when you have them."
        }
    }

    var symbol: String {
        switch self {
        case .growFollowers: "person.2.fill"
        case .buildCredibility: "bookmark.fill"
        case .driveSales: "bag.fill"
        }
    }
}

enum ContentNiche: String, Codable, CaseIterable, Identifiable {
    case personalBrand, education, lifestyle, entertainment, business, other
    var id: String { rawValue }

    var title: String {
        switch self {
        case .personalBrand: "Personal brand"
        case .education: "Education"
        case .lifestyle: "Lifestyle"
        case .entertainment: "Entertainment"
        case .business: "Business"
        case .other: "Something else"
        }
    }

    var symbol: String {
        switch self {
        case .personalBrand: "person.crop.circle"
        case .education: "graduationcap"
        case .lifestyle: "sun.horizon"
        case .entertainment: "theatermasks"
        case .business: "briefcase"
        case .other: "sparkle"
        }
    }

    /// A topic used to make quest examples feel relevant. Never claimed to affect distribution.
    var exampleTopic: String {
        switch self {
        case .personalBrand: "your morning routine"
        case .education: "the one formula people get wrong"
        case .lifestyle: "a 10-minute apartment reset"
        case .entertainment: "the worst date story you have"
        case .business: "how you priced your first offer"
        case .other: "the thing you know best"
        }
    }
}

enum ContentFormat: String, Codable, CaseIterable, Identifiable {
    case talkingToCamera, tutorial, storytelling, productDemo, voiceover, faceless, mixed
    var id: String { rawValue }

    var title: String {
        switch self {
        case .talkingToCamera: "Talking to camera"
        case .tutorial: "Tutorials"
        case .storytelling: "Storytelling"
        case .productDemo: "Product demos"
        case .voiceover: "Voiceovers & B-roll"
        case .faceless: "Faceless / text on screen"
        case .mixed: "A mix"
        }
    }

    var symbol: String {
        switch self {
        case .talkingToCamera: "person.wave.2"
        case .tutorial: "list.number"
        case .storytelling: "book"
        case .productDemo: "shippingbox"
        case .voiceover: "mic.fill"
        case .faceless: "text.bubble"
        case .mixed: "square.grid.2x2"
        }
    }
}

enum Weekday: Int, Codable, CaseIterable, Identifiable, Comparable {
    case sunday = 1, monday, tuesday, wednesday, thursday, friday, saturday
    var id: Int { rawValue }
    static func < (lhs: Weekday, rhs: Weekday) -> Bool { lhs.rawValue < rhs.rawValue }

    var short: String {
        switch self {
        case .sunday: "Sun"
        case .monday: "Mon"
        case .tuesday: "Tue"
        case .wednesday: "Wed"
        case .thursday: "Thu"
        case .friday: "Fri"
        case .saturday: "Sat"
        }
    }

    /// Monday-first ordering for display.
    static var displayOrder: [Weekday] { [.monday, .tuesday, .wednesday, .thursday, .friday, .saturday, .sunday] }
}

struct PostingSchedule: Codable, Equatable {
    var postsPerWeek: Int = 3
    var preferredDays: Set<Weekday> = [.monday, .wednesday, .friday]
    var reminderHour: Int = 18
    var isPaused: Bool = false
    var timeZoneID: String = TimeZone.current.identifier

    var timeZone: TimeZone { TimeZone(identifier: timeZoneID) ?? .current }

    /// Monday-start week calendar in the creator's time zone.
    var calendar: Calendar {
        var cal = Calendar(identifier: .iso8601)
        cal.timeZone = timeZone
        return cal
    }
}

struct NotificationPreferences: Codable, Equatable {
    var recapReminders: Bool = false
    var scheduleReminders: Bool = false
}

enum AvatarColor: String, Codable, CaseIterable, Identifiable {
    case purple, grape, orchid, lilac, ice

    var id: String { rawValue }

    var title: String { rawValue.capitalized }

    var srgb: Color {
        switch self {
        case .purple:
            return Color(red: 0.55, green: 0.32, blue: 0.90)
        case .grape:
            return Color(red: 0.38, green: 0.18, blue: 0.65)
        case .orchid:
            return Color(red: 0.85, green: 0.40, blue: 0.85)
        case .lilac:
            return Color(red: 0.78, green: 0.65, blue: 0.95)
        case .ice:
            return Color(red: 0.65, green: 0.87, blue: 0.98)
        }
    }
}


enum AvatarAccessory: String, Codable, CaseIterable, Identifiable {
    case none, headphones, cap, starClip, helmet, antenna
    var id: String { rawValue }

    var title: String {
        switch self {
        case .none: "None"
        case .headphones: "Headphones"
        case .cap: "Crew cap"
        case .starClip: "Star clip"
        case .helmet: "Space helmet"
        case .antenna: "Comet antenna"
        }
    }

    /// Lifetime Fuel needed. Fuel never goes down, so unlocks are permanent.
    var unlockFuel: Int {
        switch self {
        case .none, .headphones, .cap, .starClip: 0
        case .helmet: 60
        case .antenna: 150
        }
    }
}

enum AvatarClothing: String, Codable, CaseIterable, Identifiable {
    case none, hoodie, graphicTee, varsityJacket, babyTee, zipUp, spaceSuit, pufferVest, tennisDress, oversizedSweater
    var id: String { rawValue }
    var title: String {
        switch self {
        case .none: "None"
        case .hoodie: "Hoodie"
        case .graphicTee: "Graphic tee"
        case .varsityJacket: "Varsity jacket"
        case .babyTee: "Baby tee"
        case .zipUp: "Zip-up jacket"
        case .spaceSuit: "Space suit"
        case .pufferVest: "Puffer vest"
        case .tennisDress: "Tennis dress"
        case .oversizedSweater: "Oversized sweater"
        }
    }
}

enum AvatarMouthStyle: String, Codable, CaseIterable, Identifiable {
    case softSmile, bigSmile, smirk, openHappy, surprised, pout, wavyWorried, laughing
    var id: String { rawValue }
    var title: String {
        switch self {
        case .softSmile: "Soft smile"
        case .bigSmile: "Big smile"
        case .smirk: "Smirk"
        case .openHappy: "Open happy"
        case .surprised: "Surprised"
        case .pout: "Pout"
        case .wavyWorried: "Wavy worried"
        case .laughing: "Laughing"
        }
    }
}

enum AvatarEyeStyle: String, Codable, CaseIterable, Identifiable {
    case sleepy, happy, sparkly, star, heart, sideEye, confident, closedSmiling, sad, angry
    var id: String { rawValue }
    var title: String {
        switch self {
        case .sleepy: "Sleepy eyes"
        case .happy: "Happy eyes"
        case .sparkly: "Sparkly eyes"
        case .star: "Star eyes"
        case .heart: "Heart eyes"
        case .sideEye: "Side-eye"
        case .confident: "Confident eyes"
        case .closedSmiling: "Closed smiling eyes"
        case .sad: "Sad eyes"
        case .angry: "Angry eyes"
        }
    }
}

struct AvatarConfiguration: Codable, Equatable {
    var color: AvatarColor = .purple
    var accessory: AvatarAccessory = .headphones
    // New layered customization
    var clothing: AvatarClothing = .none
    var mouthStyle: AvatarMouthStyle? = nil
    var eyeStyle: AvatarEyeStyle? = nil
}

struct CreatorProfile: Codable, Equatable {
    // Optional for compatibility with profiles saved before identity setup.
    var displayName: String? = nil
    var tiktokHandle: String? = nil

    var creatorName: String { displayName ?? "" }
    var accountHandle: String { tiktokHandle ?? "" }

    static func cleanHandle(_ value: String) -> String {
        String(value.trimmingCharacters(in: .whitespacesAndNewlines)
            .drop(while: { $0 == "@" }))
    }

    var goal: CreatorGoal = .growFollowers
    var niche: ContentNiche = .lifestyle
    var customNiche: String = ""
    var format: ContentFormat = .mixed
    var schedule = PostingSchedule()
    var avatar = AvatarConfiguration()
    var notifications = NotificationPreferences()

    // Added in the profile refresh. Optional so older saved profiles still decode.
    var bio: String? = nil
    var brandName: String? = nil
    var audience: String? = nil
    /// File name of an optional creator image in the app's image store.
    var imageFileName: String? = nil
    /// Creator-defined topic labels offered when tagging posts. Used for performance by topic.
    var topics: [String]? = nil

    var nicheLabel: String {
        niche == .other && !customNiche.trimmingCharacters(in: .whitespaces).isEmpty ? customNiche : niche.title
    }

    var topicList: [String] { topics ?? [] }

    /// Public profile link derived from the handle. Nothing is fetched from it.
    var profileURL: URL? {
        let h = accountHandle
        guard !h.isEmpty, h.allSatisfy({ $0.isLetter || $0.isNumber || $0 == "_" || $0 == "." }) else { return nil }
        return URL(string: "https://www.tiktok.com/@\(h)")
    }
}

// MARK: - Posts & metrics

/// Where numbers came from. `remote` is reserved for a future, properly authorized integration.
enum DataSource: String, Codable {
    case sample, manual, remote, screenshot, publicPage

    var label: String {
        switch self {
        case .sample: "Sample data"
        case .manual: "Entered by you"
        case .remote: "Synced"
        case .screenshot: "Confirmed screenshot import"
        case .publicPage: "Read from TikTok's public page"
        }
    }
}

/// Optional fields stay `nil` when the creator didn't provide them. Missing never means zero.
struct PostMetrics: Codable, Equatable {
    var views: Int
    var likes: Int?
    var comments: Int?
    var shares: Int?
    var saves: Int?
    var averageWatchSeconds: Double?
    /// 0...1
    var completionRate: Double?
    var followersGained: Int?
    var linkClicks: Int?
    var attributedSales: Int?
    var totalPlaySeconds: Double? = nil
    var trafficSourcePercentages: [String: Double]? = nil
}

struct MetricSnapshot: Codable, Identifiable, Equatable {
    var id = UUID()
    /// When the numbers were read. A correction keeps this time and sets `correctedAt`.
    var recordedAt: Date
    var metrics: PostMetrics
    var source: DataSource
    /// Set when the creator fixed a typo in this reading instead of adding a new one.
    var correctedAt: Date? = nil
    /// What was entered, kept only when some public counts were far from what TikTok showed publicly and
    /// TikTok's counts were used instead (see `ReadingCheck`). Nil means `metrics` is exactly what was entered.
    var typed: PostMetrics? = nil
    /// When `ReadingCheck` last changed `metrics` (to TikTok's counts or back), so a recap built earlier shows as outdated.
    var adjustedAt: Date? = nil
}

/// Views, likes, comments, shares, and saves as TikTok showed them publicly at `recordedAt`.
struct PublicReading: Codable, Equatable, Identifiable {
    var id = UUID()
    var recordedAt: Date
    var views: Int
    var likes: Int?
    var comments: Int?
    var shares: Int?
    var saves: Int?

    init(id: UUID = UUID(), recordedAt: Date, views: Int, likes: Int? = nil, comments: Int? = nil, shares: Int? = nil, saves: Int? = nil) {
        self.id = id; self.recordedAt = recordedAt; self.views = views
        self.likes = likes; self.comments = comments; self.shares = shares; self.saves = saves
    }

    func sameCounts(as m: PostMetrics) -> Bool {
        views == m.views && likes == m.likes && comments == m.comments && shares == m.shares && saves == m.saves
    }
}

/// One caption cue: what was said between `start` and `end`, in seconds from the start of the video.
struct TranscriptLine: Codable, Equatable {
    var start: Double
    var end: Double
    var text: String
}

/// A video's spoken words, read from TikTok's auto-generated captions on its public page.
struct PostTranscript: Codable, Equatable {
    var lines: [TranscriptLine]
    /// TikTok's language code, like "eng-US".
    var language: String?
    var fetchedAt: Date

    /// The first few seconds: every line that starts within `seconds`, or the first line if none do.
    func opening(within seconds: Double = 3) -> (text: String, start: Double, end: Double)? {
        let early = lines.filter { $0.start < seconds }
        let picked = early.isEmpty ? Array(lines.prefix(1)) : early
        guard let first = picked.first, let last = picked.last else { return nil }
        return (picked.map(\.text).joined(separator: " "), first.start, last.end)
    }
}

/// Where a post's cover image came from. Shown so sample or placeholder art is never mistaken for the real video.
enum CoverSource: String, Codable {
    case tiktokPreview, tiktokSnapshot, uploaded

    var label: String {
        switch self {
        case .tiktokPreview: "Cover from the TikTok video"
        case .tiktokSnapshot: "From TikTok's video player. Choose your own if you prefer."
        case .uploaded: "Cover you added"
        }
    }

    /// Found automatically from the link, so it can be refreshed.
    var isFromTikTok: Bool { self != .uploaded }
}

struct Post: Codable, Identifiable, Equatable {
    var id = UUID()
    var title: String
    var publishedAt: Date
    var url: String?
    var durationSeconds: Int
    var snapshots: [MetricSnapshot]
    var source: DataSource
    var createdAt: Date
    /// Used to stop the same video from earning Fuel twice (e.g. delete and re-add).
    var fingerprint: String
    var recap: RecapRecord?
    // Added in the post-flow refresh. Optional so older saved posts still decode.
    /// Normalized TikTok video ID parsed from the link.
    var videoID: String? = nil
    /// Creator's own label. Enables performance by format.
    var format: ContentFormat? = nil
    var topic: String? = nil
    var coverFileName: String? = nil
    var coverSource: CoverSource? = nil
    /// TikTok's auto-captions with timestamps. `nil` means not checked yet; empty `lines` means the video has no captions.
    var transcript: PostTranscript? = nil
    /// Public counts read automatically from TikTok, kept apart from `snapshots` so recaps and comparisons
    /// keep using full readings (which have watch time and followers).
    var publicReadings: [PublicReading]? = nil
    /// Last automatic check, even when the counts hadn't changed.
    var publicCheckedAt: Date? = nil
    /// The share of viewers still watching at each moment, from TikTok Studio. Private, so never fetched from a link.
    var retention: RetentionCurve? = nil

    /// When the numbers were last known: a full reading, an automatic check, or a check that found no change.
    var lastNumbersCheck: Date? {
        [latestSnapshot?.recordedAt, publicReadings?.last?.recordedAt, publicCheckedAt].compactMap { $0 }.max()
    }

    /// The stored link's video ID, including older posts saved before `videoID` existed.
    var resolvedVideoID: String? { videoID ?? url.flatMap { TikTokLink.parse($0)?.videoID } }
    var needsLink: Bool { source != .sample && (url ?? "").trimmingCharacters(in: .whitespaces).isEmpty }

    var latestSnapshot: MetricSnapshot? { snapshots.max { $0.recordedAt < $1.recordedAt } }
    var latestMetrics: PostMetrics? { latestSnapshot?.metrics }

    /// True when numbers were added after the stored recap was computed.
    var recapIsOutdated: Bool {
        guard let recap, let latest = latestSnapshot else { return false }
        if recap.snapshotID != latest.id { return true }
        if let fixed = latest.correctedAt, fixed > recap.computedAt { return true }
        if let adjusted = latest.adjustedAt, adjusted > recap.computedAt { return true }
        return false
    }

    static func fingerprint(title: String, publishedAt: Date, url: String?) -> String {
        if let url, let id = TikTokLink.parse(url)?.videoID { return "tt:" + id }
        if let url, let normalized = URLNormalizer.normalize(url) { return "url:" + normalized }
        let minute = Int(publishedAt.timeIntervalSince1970 / 60)
        let cleanTitle = title.lowercased().filter { $0.isLetter || $0.isNumber }
        return "t:\(cleanTitle)|\(minute)"
    }
}

enum URLNormalizer {
    static func normalize(_ raw: String) -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var comps = URLComponents(string: trimmed), let host = comps.host else { return nil }
        comps.query = nil
        comps.fragment = nil
        let path = comps.path.hasSuffix("/") ? String(comps.path.dropLast()) : comps.path
        return host.lowercased().replacingOccurrences(of: "www.", with: "") + path
    }

    static func isValidWebURL(_ raw: String) -> Bool {
        guard let comps = URLComponents(string: raw.trimmingCharacters(in: .whitespacesAndNewlines)),
              let scheme = comps.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = comps.host, host.contains(".") else { return false }
        return true
    }
}

// MARK: - Lore states & recaps

enum LoreState: String, Codable, CaseIterable, Identifiable {
    case eclipse, orbit, galaxy, supernova
    var id: String { rawValue }

    var title: String { rawValue.capitalized }

    var meaning: String {
        switch self {
        case .eclipse: "Below your usual range"
        case .orbit: "Within your usual range"
        case .galaxy: "Above your usual range"
        case .supernova: "Far above your usual range"
        }
    }

    var line: String {
        switch self {
        case .eclipse: "This post landed below your usual range. A quiet moment to regroup."
        case .orbit: "Right in your usual range. Steady, and that's useful."
        case .galaxy: "This one reached past your usual range."
        case .supernova: "Way past your usual range. Let's learn what lit it up."
        }
    }

    var symbol: String {
        switch self {
        case .eclipse: "moon.stars.fill"
        case .orbit: "circle.dashed"
        case .galaxy: "sparkles"
        case .supernova: "sun.max.fill"
        }
    }
}

enum MetricKind: String, Codable, CaseIterable {
    case followersPerView, savesSharesPerView, salesPerView, clicksPerView, views

    var title: String {
        switch self {
        case .followersPerView: "Followers gained per 1K views"
        case .savesSharesPerView: "Saves + shares per 1K views"
        case .salesPerView: "Sales per 1K views"
        case .clicksPerView: "Link clicks per 1K views"
        case .views: "Views"
        }
    }

    var shortTitle: String {
        switch self {
        case .followersPerView: "follows / 1K views"
        case .savesSharesPerView: "saves+shares / 1K views"
        case .salesPerView: "sales / 1K views"
        case .clicksPerView: "clicks / 1K views"
        case .views: "views"
        }
    }

    var isRate: Bool { self != .views }

    /// What "best" means for this metric.
    var bestMeaning: String {
        switch self {
        case .followersPerView: "the earlier post that turned the most viewers into followers"
        case .savesSharesPerView: "the earlier post people saved and shared most per view"
        case .salesPerView: "the earlier post with the most sales per view"
        case .clicksPerView: "the earlier post with the most link clicks per view"
        case .views: "your most-viewed earlier post"
        }
    }

    var proxyNote: String? {
        switch self {
        case .savesSharesPerView: "Saves and shares are a stand-in for credibility, not proof of it."
        case .clicksPerView: "Clicks are a step before a sale, not a sale."
        default: nil
        }
    }
}

enum InsufficientReason: String, Codable {
    case zeroBaseline
}

enum RecapOutcome: Codable, Equatable {
    case state(LoreState)
    case learningBaseline(have: Int, need: Int)
    case insufficientData(InsufficientReason)

    var loreState: LoreState? {
        if case .state(let s) = self { return s }
        return nil
    }

    var label: String {
        switch self {
        case .state(let s): s.title
        case .learningBaseline: "Learning"
        case .insufficientData: "Not enough data"
        }
    }
}

struct ClassificationInput: Codable, Equatable {
    var metric: MetricKind
    var currentValue: Double
    var baselineValue: Double?
    var baselinePostIDs: [UUID]
    var ratio: Double?
    /// Explains why a fallback metric was used, if one was.
    var fallbackNote: String?
    var comparableSnapshotCount: Int
    var snapshotAgeHours: Double

    var baselineCount: Int { baselinePostIDs.count }
}

struct RecapRecord: Codable, Equatable {
    var computedAt: Date
    var snapshotID: UUID
    var input: ClassificationInput
    var outcome: RecapOutcome
    var thresholds: LoreThresholds
    var questID: UUID?
    var revision: Int = 1
    var previousOutcome: RecapOutcome?
    /// The goal in effect when this recap was made, so changing goals later doesn't rewrite history.
    var goal: CreatorGoal? = nil
}

// MARK: - Quests

enum QuestTemplateID: String, Codable, CaseIterable {
    case payoffFirst, problemOpening, shorterCut, singleNextStep, reasonToFollow, saveWorthy, specificQuestion, clearerFirstLine, runItBack
}

enum QuestStatus: String, Codable {
    case suggested, accepted, attempted, replaced
}

enum EvidenceStrength: String, Codable {
    case supported, learning
}

/// The number Postlore will put side by side after the creator tries a quest.
enum CompareMetric: String, Codable {
    case completionRate, averageWatch, followersPerView, savesSharesPerView, clicksPerView, salesPerView, commentsPerView, views

    var title: String {
        switch self {
        case .completionRate: "Completion rate"
        case .averageWatch: "Average watch time"
        case .followersPerView: "Followers per 1K views"
        case .savesSharesPerView: "Saves + shares per 1K views"
        case .clicksPerView: "Clicks per 1K views"
        case .salesPerView: "Sales per 1K views"
        case .commentsPerView: "Comments per 1K views"
        case .views: "Views"
        }
    }
}

struct Quest: Codable, Identifiable, Equatable {
    var id = UUID()
    var templateID: QuestTemplateID
    var sourcePostID: UUID
    var createdAt: Date
    var motivation: String
    var evidence: EvidenceStrength
    var compareMetric: CompareMetric
    var status: QuestStatus = .suggested
    var acceptedAt: Date?
}

struct QuestAttempt: Codable, Identifiable, Equatable {
    var id = UUID()
    var questID: UUID
    var postID: UUID
    var tried: Bool
    var recordedAt: Date
}

// MARK: - Fuel

enum FuelReason: String, Codable {
    case postRecorded, questAttempted, comeback, checkIn, retentionAdded

    var title: String {
        switch self {
        case .postRecorded: "New post on your schedule"
        case .questAttempted: "Tried a quest"
        case .comeback: "Came back after an Eclipse"
        case .checkIn: "Post check-in"
        case .retentionAdded: "Added retention"
        }
    }

    var symbol: String {
        switch self {
        case .postRecorded: "square.and.arrow.up"
        case .questAttempted: "flag.checkered"
        case .comeback: "arrow.up.forward"
        case .checkIn: "arrow.triangle.2.circlepath"
        case .retentionAdded: "chart.line.downtrend.xyaxis"
        }
    }

    /// Fuel for keeping posts up to date, which shares one weekly cap.
    var isUpkeep: Bool { self == .checkIn || self == .retentionAdded }
}

struct FuelEvent: Codable, Identifiable, Equatable {
    var id = UUID()
    var reason: FuelReason
    var amount: Int
    /// Unique per rewardable action. A second event with the same key is never created.
    var dedupeKey: String
    var createdAt: Date
    var postID: UUID?
    var questID: UUID?
    /// e.g. the posting week, for the weekly schedule cap.
    var periodKey: String?
    var note: String
}

// MARK: - Store container

enum DataMode: String, Codable {
    case demo, personal
}

enum DemoScenario: String, Codable, CaseIterable, Identifiable {
    case fullJourney, newCreator
    var id: String { rawValue }
    var title: String {
        switch self {
        case .fullJourney: "Full journey"
        case .newCreator: "Brand-new creator"
        }
    }
}

struct PostloreData: Codable, Equatable {
    var schemaVersion = 1
    var profile = CreatorProfile()
    var posts: [Post] = []
    var quests: [Quest] = []
    var attempts: [QuestAttempt] = []
    var fuelEvents: [FuelEvent] = []
    /// Demo-only time travel so recaps can be shown without waiting a real day.
    var clockOffset: TimeInterval = 0
    var demoScenario: DemoScenario?
    /// The weekly target in effect from each week onward. Changing the target or pausing records a new entry
    /// for the current week, so finished weeks keep the target they were judged against.
    /// Optional so data saved before streaks existed still decodes.
    var targetHistory: [WeeklyTargetRecord]? = nil

    var activeQuest: Quest? { quests.first { $0.status == .accepted } }
    var totalFuel: Int { fuelEvents.reduce(0) { $0 + $1.amount } }

    func post(_ id: UUID) -> Post? { posts.first { $0.id == id } }
    func quest(_ id: UUID?) -> Quest? { guard let id else { return nil }; return quests.first { $0.id == id } }
    func attempt(forPost id: UUID) -> QuestAttempt? { attempts.first { $0.postID == id } }

    var postsByDate: [Post] { posts.sorted { $0.publishedAt < $1.publishedAt } }
}

/// One change to the posting target, effective from the start of `weekStart`'s week.
struct WeeklyTargetRecord: Codable, Equatable {
    var weekStart: Date
    var postsPerWeek: Int
    var isPaused: Bool
}

struct AppSettings: Codable, Equatable {
    var hasOnboarded = false
    var creatorSetupVersion: Int? = nil
    var mode: DataMode = .personal
    /// Last applied dashboard filters. Optional so older settings files still decode.
    var insightFilters: InsightFilters? = nil
}
