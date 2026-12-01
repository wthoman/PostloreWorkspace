import Foundation

/// The hand-written quest library. Rules-based; no AI required.
struct QuestTemplate {
    let id: QuestTemplateID
    let title: String
    let action: String
    let compareAfter: String
    private let examples: [ContentFormat: String]

    init(id: QuestTemplateID, title: String, action: String, compareAfter: String, examples: [ContentFormat: String]) {
        self.id = id
        self.title = title
        self.action = action
        self.compareAfter = compareAfter
        self.examples = examples
    }

    func example(for format: ContentFormat, niche: ContentNiche, customNiche: String = "") -> String {
        let raw = examples[format] ?? examples[.mixed] ?? ""
        let topic = customNiche.trimmingCharacters(in: .whitespacesAndNewlines)
        let example = raw.replacingOccurrences(of: "{topic}", with: niche == .other && !topic.isEmpty ? topic : niche.exampleTopic)
        switch format {
        case .voiceover: return "For your voiceover and B-roll: " + example
        case .faceless: return "Use captions and visuals instead of speaking to camera: " + example
        default: return example
        }
    }
}

enum QuestLibrary {
    static func template(_ id: QuestTemplateID) -> QuestTemplate {
        switch id {
        case .payoffFirst:
            QuestTemplate(
                id: id, title: "Show the result first",
                action: "Open on the finished result, then explain how you got there.",
                compareAfter: "Completion rate and average watch time, next to this post.",
                examples: [
                    .talkingToCamera: "Start with the conclusion about {topic}, then tell the story of how you got there.",
                    .tutorial: "Flash the finished result in the first second, then rewind: “Here's how.”",
                    .storytelling: "Open on the ending moment, then cut to “three hours earlier.”",
                    .productDemo: "Show the product doing its best trick before you say its name.",
                    .mixed: "Lead with the most satisfying frame you have, then back up to the start.",
                ])
        case .problemOpening:
            QuestTemplate(
                id: id, title: "Open with one problem",
                action: "Replace your introduction with one clear problem your viewer has.",
                compareAfter: "Completion rate and average watch time, next to this post.",
                examples: [
                    .talkingToCamera: "Skip the hello. First line: the one thing people get wrong about {topic}.",
                    .tutorial: "Name the mistake before the fix: “Your edits look flat because of one setting.”",
                    .storytelling: "Open on the moment things went wrong, not the setup.",
                    .productDemo: "Show the annoying problem for two seconds before the product appears.",
                    .mixed: "Cut the intro. Your first sentence names a problem about {topic}.",
                ])
        case .shorterCut:
            QuestTemplate(
                id: id, title: "Test a shorter cut",
                action: "Make the same kind of video at about two-thirds the length.",
                compareAfter: "Average watch time as a share of length, next to this post.",
                examples: [
                    .talkingToCamera: "Write your point about {topic} in three sentences, then film only those.",
                    .tutorial: "Keep the steps, cut the explanation between them. Text on screen can carry it.",
                    .storytelling: "Start the story one beat later and end right on the reveal.",
                    .productDemo: "One feature, one demo, done. Save the rest for another post.",
                    .mixed: "Trim every pause and the last line that repeats your point.",
                ])
        case .singleNextStep:
            QuestTemplate(
                id: id, title: "One clear next step",
                action: "End with a single call to action instead of several.",
                compareAfter: "Link clicks or sales per 1K views, next to this post.",
                examples: [
                    .talkingToCamera: "Drop “follow, comment, and check the link.” Say only: “The link's in my bio.”",
                    .tutorial: "End with one step: “Grab the template from the link in bio.”",
                    .storytelling: "Close the story, then one line: where they can get the thing from the story.",
                    .productDemo: "Finish on the product with one instruction and nothing else on screen.",
                    .mixed: "Pick the one action you want most and cut every other ask.",
                ])
        case .reasonToFollow:
            QuestTemplate(
                id: id, title: "Give a reason to follow",
                action: "Tell viewers what's coming next so following has a payoff.",
                compareAfter: "Followers gained per 1K views, next to this post.",
                examples: [
                    .talkingToCamera: "End with what tomorrow's video about {topic} will answer.",
                    .tutorial: "Label it Part 1 and say exactly what Part 2 will teach.",
                    .storytelling: "Stop right before the last twist: “Part 2 is up next.”",
                    .productDemo: "Tease the next thing you'll test: “Next I'm trying the cheaper version.”",
                    .mixed: "Close with one line about the next post in this series.",
                ])
        case .saveWorthy:
            QuestTemplate(
                id: id, title: "Make it worth saving",
                action: "Put one keepable takeaway on screen, like a list, a recipe, or a template.",
                compareAfter: "Saves + shares per 1K views, next to this post.",
                examples: [
                    .talkingToCamera: "Put your three points about {topic} on screen as a checklist at the end.",
                    .tutorial: "Show every step as a numbered list in the final frame.",
                    .storytelling: "End with the one lesson from the story as on-screen text.",
                    .productDemo: "Finish with a side-by-side spec card people can screenshot.",
                    .mixed: "Add one frame people would want to come back to.",
                ])
        case .specificQuestion:
            QuestTemplate(
                id: id, title: "Ask one specific question",
                action: "Close with a question people can answer in a few words.",
                compareAfter: "Comments per 1K views, next to this post.",
                examples: [
                    .talkingToCamera: "Swap “thoughts?” for “Which would you pick, A or B?”",
                    .tutorial: "Ask: “Which step do you always skip?”",
                    .storytelling: "Ask: “What would you have done?”",
                    .productDemo: "Ask: “Would you use this for work or at home?”",
                    .mixed: "End with an either-or question about {topic}.",
                ])
        case .clearerFirstLine:
            QuestTemplate(
                id: id, title: "Sharpen your first line",
                action: "Rewrite your first line so it says exactly what the video delivers, in under 10 words.",
                compareAfter: "Views, next to this post. Add watch time if you have it, so we can say more.",
                examples: [
                    .talkingToCamera: "“3 things I'd change about {topic}.” Then go straight to the first one.",
                    .tutorial: "“How to do this in 60 seconds.” Then show it.",
                    .storytelling: "“This is how I got banned from a bakery.”",
                    .productDemo: "“This replaced three things on my desk.”",
                    .mixed: "Say the promise of the video first, before anything else.",
                ])
        case .runItBack:
            QuestTemplate(
                id: id, title: "Run it back, change one thing",
                action: "Make another post in the same format and change only one element.",
                compareAfter: "The same metric that stood out here, next to this post.",
                examples: [
                    .talkingToCamera: "Same setup and length, new angle on {topic}.",
                    .tutorial: "Same structure, a different technique.",
                    .storytelling: "Same story shape, a different story.",
                    .productDemo: "Same demo style, a different product.",
                    .mixed: "Keep the format. Change only the topic.",
                ])
        }
    }
}
