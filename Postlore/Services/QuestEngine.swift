import Foundation

/// Picks exactly one quest for a recap from the evidence that actually exists.
/// Rules are checked in order; the first match wins.
enum QuestEngine {

    struct Recommendation: Equatable {
        let templateID: QuestTemplateID
        let motivation: String
        let evidence: EvidenceStrength
        let compareMetric: CompareMetric
    }

    static func recommend(outcome: RecapOutcome, input: ClassificationInput, signals: PostSignals, profile: CreatorProfile) -> Recommendation {
        let classified = outcome.loreState != nil
        let evidence: EvidenceStrength = classified ? .supported : .learning

        // 1. Above the usual range: repeat what worked with one controlled change.
        if let state = outcome.loreState, state == .galaxy || state == .supernova {
            return Recommendation(
                templateID: .runItBack,
                motivation: "This post reached \(Fmt.multiplier(input.ratio ?? 1)) your usual \(input.metric.shortTitle). Repeating the format with one change helps show what made it work.",
                evidence: .supported,
                compareMetric: compareMetric(for: input.metric))
        }

        // 2. People left earlier than usual (only when watch data exists).
        if signals.isLow(.completionRate) || signals.isLow(.averageWatch) {
            let metric: CompareMetric = signals.isLow(.completionRate) ? .completionRate : .averageWatch
            let template: QuestTemplateID = (profile.format == .tutorial || profile.format == .productDemo) ? .payoffFirst : .problemOpening
            return Recommendation(templateID: template, motivation: describe(metric, signals) + " A clearer opening is one thing to test.",
                                  evidence: evidence, compareMetric: metric)
        }

        // 3. Viewers watched a small share of a long video.
        if let share = signals.watchShare, share < 0.35, signals.durationSeconds > 25 {
            return Recommendation(
                templateID: .shorterCut,
                motivation: "On average people watched \(Fmt.percent(share)) of this \(signals.durationSeconds)-second video. A shorter version is one way to test whether length matters here.",
                evidence: .learning,
                compareMetric: .averageWatch)
        }

        // 4–6. Goal-specific signals.
        switch profile.goal {
        case .driveSales:
            for metric in [CompareMetric.salesPerView, .clicksPerView] where signals.isLow(metric) {
                return Recommendation(templateID: .singleNextStep, motivation: describe(metric, signals) + " One clear ask can make the next step easier to take.",
                                      evidence: evidence, compareMetric: metric)
            }
        case .growFollowers:
            if signals.isLow(.followersPerView) {
                return Recommendation(templateID: .reasonToFollow, motivation: describe(.followersPerView, signals) + " Viewers may need a reason to come back.",
                                      evidence: evidence, compareMetric: .followersPerView)
            }
        case .buildCredibility:
            if signals.isLow(.savesSharesPerView) {
                return Recommendation(templateID: .saveWorthy, motivation: describe(.savesSharesPerView, signals) + " Something keepable gives people a reason to save.",
                                      evidence: evidence, compareMetric: .savesSharesPerView)
            }
        }

        // 7. Conversation dipped.
        if signals.isLow(.commentsPerView, threshold: 0.7) {
            return Recommendation(templateID: .specificQuestion, motivation: describe(.commentsPerView, signals) + " An easy-to-answer question is a small test.",
                                  evidence: evidence, compareMetric: .commentsPerView)
        }

        // 8. Little evidence: frame it as a learning experiment.
        let why: String
        if signals.onlyViews {
            why = "Only views were entered, so Postlore can't tell how people watched. A sharper first line is a low-risk experiment while we learn your patterns."
        } else if !classified {
            why = "Postlore is still learning your usual range. Try this as an experiment and we'll compare it next time."
        } else {
            why = "Nothing stood out strongly on this post. Changing one thing on purpose is how you learn what moves your numbers."
        }
        return Recommendation(templateID: .clearerFirstLine, motivation: why, evidence: .learning,
                              compareMetric: signals[.completionRate] != nil ? .completionRate : .views)
    }

    static func compareMetric(for kind: MetricKind) -> CompareMetric {
        switch kind {
        case .followersPerView: .followersPerView
        case .savesSharesPerView: .savesSharesPerView
        case .salesPerView: .salesPerView
        case .clicksPerView: .clicksPerView
        case .views: .views
        }
    }

    private static func describe(_ metric: CompareMetric, _ signals: PostSignals) -> String {
        guard let c = signals[metric], let base = c.baseline else { return "" }
        let change = Fmt.change(c).map { " (\($0))" } ?? ""
        return "\(metric.title) was \(Fmt.value(c.current, for: metric)) vs your usual \(Fmt.value(base, for: metric))\(change) across \(c.baselineCount) earlier posts."
    }
}
