import Foundation

/// Plain-language definitions for every metric and analysis term Postlore shows.
/// Thresholds and window sizes are read from `PostloreConfig` so the copy can't drift from the rules.
enum MetricTerm: String, CaseIterable, Identifiable {
    case views, medianViews, likes, comments, shares, saves, followersGained, avgWatch, completion, watchShare, totalPlayTime
    case engagementPerK, savesSharesPerK, followersPerK, commentsPerK, clicksPerK, salesPerK
    case typical, previousPeriod, sampleSize, weighted, consistency, outlier, observationAge, loreState, snapshot

    var id: String { rawValue }

    enum Group: String, CaseIterable {
        case raw = "Numbers from TikTok Studio"
        case rates = "Rates Postlore works out"
        case analysis = "How comparisons work"
    }

    var group: Group {
        switch self {
        case .views, .medianViews, .likes, .comments, .shares, .saves, .followersGained, .avgWatch, .completion, .totalPlayTime: .raw
        case .engagementPerK, .savesSharesPerK, .followersPerK, .commentsPerK, .clicksPerK, .salesPerK, .watchShare: .rates
        default: .analysis
        }
    }

    var title: String {
        switch self {
        case .views: "Views"
        case .medianViews: "Median views"
        case .likes: "Likes"
        case .comments: "Comments"
        case .shares: "Shares"
        case .saves: "Saves"
        case .followersGained: "Followers gained"
        case .avgWatch: "Average watch time"
        case .completion: "Watched to the end"
        case .watchShare: "Watch time vs length"
        case .totalPlayTime: "Total play time"
        case .engagementPerK: "Engagement per 1K views"
        case .savesSharesPerK: "Saves + shares per 1K views"
        case .followersPerK: "Follows per 1K views"
        case .commentsPerK: "Comments per 1K views"
        case .clicksPerK: "Link clicks per 1K views"
        case .salesPerK: "Sales per 1K views"
        case .typical: "Your typical"
        case .previousPeriod: "Previous period"
        case .sampleSize: "Sample size"
        case .weighted: "Weighted rate"
        case .consistency: "Consistency (middle half)"
        case .outlier: "Outliers"
        case .observationAge: "Comparable post age"
        case .loreState: "Lore States"
        case .snapshot: "Readings"
        }
    }

    var short: String {
        switch self {
        case .views: "How many times the video started playing."
        case .medianViews: "The middle value when your posts are lined up by views."
        case .likes: "Hearts tapped on the video."
        case .comments: "Comments left on the video."
        case .shares: "Times viewers sent or reposted it."
        case .saves: "Times viewers added it to their favorites."
        case .followersGained: "New followers TikTok credits to this video."
        case .avgWatch: "How long a typical play lasted."
        case .completion: "The share of viewers who watched the whole video."
        case .watchShare: "Average watch time as a share of the video's length."
        case .totalPlayTime: "All play time added together."
        case .engagementPerK: "Likes, comments, shares, and saves for every 1,000 views."
        case .savesSharesPerK: "Saves and shares for every 1,000 views."
        case .followersPerK: "New followers for every 1,000 views."
        case .commentsPerK: "Comments for every 1,000 views."
        case .clicksPerK: "Link clicks for every 1,000 views."
        case .salesPerK: "Attributed sales for every 1,000 views."
        case .typical: "What a normal post looks like for you, from your own recent posts."
        case .previousPeriod: "The same number of days just before the period you're viewing."
        case .sampleSize: "How many posts a number is based on."
        case .weighted: "A rate that combines all posts' counts before dividing."
        case .consistency: "The range your middle half of posts fall in."
        case .outlier: "A post far outside your usual range."
        case .observationAge: "Comparing posts at a similar age after publishing."
        case .loreState: "Postlore's names for how a post compares with your usual."
        case .snapshot: "Each time you record a post's numbers."
        }
    }

    func howCalculated(_ c: PostloreConfig) -> String {
        switch self {
        case .views, .likes, .comments, .shares, .saves, .followersGained, .avgWatch, .completion, .totalPlayTime:
            "Entered by you or read from a screenshot you confirmed. Postlore doesn't change it."
        case .medianViews:
            "Sort the posts by views and take the middle one (or the average of the middle two). One viral post can't drag it up the way an average would."
        case .watchShare:
            "Average watch time ÷ video length, capped at 100%. Needs both numbers. On the dashboard, the median post is shown."
        case .engagementPerK:
            "(Likes + comments + shares + saves) ÷ views × 1,000. Needs all four. Posts under \(c.minimumViewsForRates) views are left out because tiny counts swing wildly."
        case .savesSharesPerK:
            "(Saves + shares) ÷ views × 1,000. Posts under \(c.minimumViewsForRates) views are left out."
        case .followersPerK:
            "Followers gained ÷ views × 1,000. Posts under \(c.minimumViewsForRates) views are left out."
        case .commentsPerK:
            "Comments ÷ views × 1,000. Posts under \(c.minimumViewsForRates) views are left out."
        case .clicksPerK:
            "Link clicks ÷ views × 1,000, when you enter clicks."
        case .salesPerK:
            "Attributed sales ÷ views × 1,000, when you enter sales."
        case .typical:
            "The median of up to \(c.baselineWindow) of your posts published before the one being compared. A post is never part of its own typical."
        case .previousPeriod:
            "For “Last 30 days”, the previous period is the 30 days before that. Only posts published in each window count."
        case .sampleSize:
            "Postlore shows the post count beside every comparison and waits for at least 3 posts on each side before calling a change. Lore States wait for \(c.minimumBaselinePosts) earlier posts."
        case .weighted:
            "Across several posts, Postlore adds up every post's count and every post's views, then divides once. Averaging each post's rate would let a 300-view post count as much as a 300,000-view one."
        case .consistency:
            "Line your posts up from lowest to highest and drop the bottom and top quarters. The range left over is where half your posts land."
        case .outlier:
            "Postlore checks what share of all views your top post brought in, and how far the average sits above the median."
        case .observationAge:
            "Each post is measured with the reading closest to \(Int(c.recapDelay / 3600)) hours after publishing. Readings far from that age are flagged, because older posts have had more time to collect views."
        case .loreState:
            "Your goal's measure ÷ your typical. Under \(Fmt.multiplier(c.thresholds.orbitFloor)) is Eclipse, up to \(Fmt.multiplier(c.thresholds.galaxyFloor)) is Orbit, up to \(Fmt.multiplier(c.thresholds.supernovaFloor)) is Galaxy, beyond is Supernova."
        case .snapshot:
            "Adding newer numbers saves a new reading with its date. Correcting a typo edits that reading and marks it as corrected. Earlier readings are kept."
        }
    }

    var whatItTells: String {
        switch self {
        case .views, .medianViews: "How far a video traveled. It says little about whether people liked it."
        case .likes: "A quick, low-effort reaction. Easy to give, so it varies a lot."
        case .comments, .commentsPerK: "Whether the video started a conversation."
        case .shares: "Whether people thought it was worth passing on."
        case .saves: "Whether people wanted to come back to it, often a sign of useful content."
        case .followersGained, .followersPerK: "Whether viewers wanted more from you, not just this video."
        case .avgWatch, .watchShare: "Whether people stayed. Compare it with the video's length: 9 seconds is great on a 12-second video and low on a 60-second one."
        case .completion: "Whether the whole video held attention. Longer videos naturally have lower completion."
        case .totalPlayTime: "Overall attention. It grows with views, so compare rates rather than totals."
        case .engagementPerK: "How actively viewers responded, adjusted for reach."
        case .savesSharesPerK: "A stand-in for credibility and usefulness, not proof of either."
        case .clicksPerK: "Interest in your link. A click is a step before a sale, not a sale."
        case .salesPerK: "How often views turned into sales you could trace."
        case .typical, .previousPeriod: "Whether a result is unusual for you. Postlore never compares you with other creators."
        case .sampleSize: "How much weight a pattern can bear. Three posts is a hint; ten is more convincing."
        case .weighted: "A fair combined rate across posts with very different reach."
        case .consistency: "Whether your results are predictable or swing a lot."
        case .outlier: "Whether one post is driving your totals."
        case .observationAge: "Whether a comparison is fair on timing."
        case .loreState: "A quick read on one post. It's a product default, not an industry standard."
        case .snapshot: "How a post kept growing after the first day."
        }
    }

    var limits: String {
        switch self {
        case .views, .likes, .comments, .shares, .saves, .followersGained, .avgWatch, .completion, .totalPlayTime:
            "Postlore only knows what you enter. A blank stays blank; it's never treated as zero."
        case .typical, .loreState, .previousPeriod:
            "A difference from your typical shows what happened, not why. Nobody outside TikTok can see exactly why a video was shown to more or fewer people."
        case .sampleSize, .consistency, .outlier:
            "Small samples can mislead. Treat patterns from a handful of posts as ideas to test."
        default:
            "Rates describe what happened. They don't show that a content choice caused it."
        }
    }

    static func forCompare(_ m: CompareMetric) -> MetricTerm {
        switch m {
        case .completionRate: .completion
        case .averageWatch: .avgWatch
        case .followersPerView: .followersPerK
        case .savesSharesPerView: .savesSharesPerK
        case .clicksPerView: .clicksPerK
        case .salesPerView: .salesPerK
        case .commentsPerView: .commentsPerK
        case .views: .views
        }
    }

    static func forKind(_ k: MetricKind) -> MetricTerm {
        switch k {
        case .followersPerView: .followersPerK
        case .savesSharesPerView: .savesSharesPerK
        case .salesPerView: .salesPerK
        case .clicksPerView: .clicksPerK
        case .views: .views
        }
    }
}
