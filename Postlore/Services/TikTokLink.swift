import Foundation
import UIKit
import WebKit

/// Parses, validates, and normalizes TikTok post links. Pure and synchronous; short links are
/// resolved separately by `TikTokLinkResolver` because that needs the network.
struct TikTokLink: Equatable {
    enum Kind: Equatable {
        /// A full link that already names the post.
        case post
        /// vm.tiktok.com, vt.tiktok.com, or tiktok.com/t/… links that redirect to a post.
        case short
    }

    let kind: Kind
    /// Numeric post ID, present for `.post` links.
    let videoID: String?
    let username: String?
    let original: URL

    /// The canonical form saved with a post. Shortened links are saved only after they resolve.
    var canonicalURL: String? {
        guard let videoID else { return nil }
        if let username, !username.isEmpty { return "https://www.tiktok.com/@\(username)/video/\(videoID)" }
        return "https://www.tiktok.com/video/\(videoID)"
    }

    /// TikTok post IDs carry their creation time in the upper 32 bits (seconds since 1970).
    /// It's an estimate the creator confirms, never a silent fact.
    var estimatedPublishDate: Date? {
        guard let videoID, let n = UInt64(videoID) else { return nil }
        let seconds = TimeInterval(n >> 32)
        // Sanity window: TikTok launched internationally in 2017; nothing from the future.
        guard seconds > 1_480_000_000, seconds < Date().timeIntervalSince1970 + 86_400 else { return nil }
        return Date(timeIntervalSince1970: seconds)
    }

    static func isTikTokHost(_ host: String) -> Bool {
        let h = host.lowercased()
        return h == "tiktok.com" || h.hasSuffix(".tiktok.com")
    }

    /// Finds the first link in pasted text (share sheets often add a sentence around it).
    static func extractURL(from raw: String) -> URL? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.link.rawValue) {
            let range = NSRange(trimmed.startIndex..., in: trimmed)
            for match in detector.matches(in: trimmed, range: range) {
                if let url = match.url, let host = url.host, isTikTokHost(host) { return url }
            }
        }
        // Bare "tiktok.com/@me/video/123" without a scheme.
        if !trimmed.contains(" "), let url = URL(string: trimmed.hasPrefix("http") ? trimmed : "https://" + trimmed),
           let host = url.host, isTikTokHost(host) {
            return url
        }
        return nil
    }

    static func parse(_ raw: String) -> TikTokLink? {
        guard let url = extractURL(from: raw) else { return nil }
        return parse(url: url)
    }

    static func parse(url: URL) -> TikTokLink? {
        guard let scheme = url.scheme?.lowercased(), scheme == "https" || scheme == "http",
              let host = url.host?.lowercased(), isTikTokHost(host) else { return nil }
        let parts = url.pathComponents.filter { $0 != "/" }

        if host.hasPrefix("vm.") || host.hasPrefix("vt.") {
            return parts.first.map { _ in TikTokLink(kind: .short, videoID: nil, username: nil, original: url) }
        }
        if parts.first == "t", parts.count >= 2 {
            return TikTokLink(kind: .short, videoID: nil, username: nil, original: url)
        }

        func isID(_ s: String) -> Bool { s.count >= 8 && s.count <= 25 && s.allSatisfy(\.isNumber) }

        // /@user/video/123 and /@user/photo/123
        if let i = parts.firstIndex(where: { $0 == "video" || $0 == "photo" }), i + 1 < parts.count, isID(parts[i + 1]) {
            let user = parts.first(where: { $0.hasPrefix("@") }).map { String($0.dropFirst()) }
            return TikTokLink(kind: .post, videoID: parts[i + 1], username: user, original: url)
        }
        // m.tiktok.com/v/123.html
        if parts.first == "v", parts.count >= 2 {
            let id = parts[1].replacingOccurrences(of: ".html", with: "")
            if isID(id) { return TikTokLink(kind: .post, videoID: id, username: nil, original: url) }
        }
        // /embed/v2/123, /embed/123, /player/v1/123
        if parts.first == "embed" || parts.first == "player", let last = parts.last, isID(last) {
            return TikTokLink(kind: .post, videoID: last, username: nil, original: url)
        }
        return nil
    }
}

/// Plain-language problems with a link, each with what to do next.
enum TikTokLinkError: LocalizedError, Equatable {
    case empty
    case notTikTok
    case notAPost
    case shortLinkDidNotResolve
    case offline
    case timedOut

    var errorDescription: String? {
        switch self {
        case .empty: "Paste the link to your TikTok video."
        case .notTikTok: "That isn't a TikTok link. In TikTok, tap Share, then Copy link."
        case .notAPost: "That TikTok link doesn't point to a single video. Open the video itself, tap Share, then Copy link."
        case .shortLinkDidNotResolve: "TikTok didn't lead that short link to a video. It may be private, deleted, or mistyped. Try copying the link again."
        case .offline: "You're offline, so the short link can't be checked. Paste the full link (tiktok.com/@you/video/…) or try again when you're connected."
        case .timedOut: "TikTok took too long to answer. Try again in a moment."
        }
    }
}

/// Follows a TikTok short link to its post URL one hop at a time. Every hop must stay on https tiktok.com,
/// it stops as soon as a post ID appears (TikTok's page is never loaded), and nothing is stored.
final class TikTokLinkResolver: NSObject, URLSessionTaskDelegate {
    static let shared = TikTokLinkResolver()

    func resolve(_ link: TikTokLink) async throws -> TikTokLink {
        if link.kind == .post { return link }
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 10
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        let session = URLSession(configuration: config, delegate: self, delegateQueue: nil)
        defer { session.finishTasksAndInvalidate() }

        var current = link.original
        for _ in 0..<5 {
            var request = URLRequest(url: current)
            request.httpMethod = "HEAD"
            let response: URLResponse
            do {
                (_, response) = try await session.data(for: request)
            } catch let e as URLError {
                switch e.code {
                case .notConnectedToInternet, .networkConnectionLost, .dataNotAllowed: throw TikTokLinkError.offline
                case .timedOut: throw TikTokLinkError.timedOut
                default: throw TikTokLinkError.shortLinkDidNotResolve
                }
            }
            guard let http = response as? HTTPURLResponse, (300..<400).contains(http.statusCode),
                  let location = http.value(forHTTPHeaderField: "Location"),
                  let next = URL(string: location, relativeTo: current)?.absoluteURL,
                  next.scheme?.lowercased() == "https", let host = next.host, TikTokLink.isTikTokHost(host) else {
                throw TikTokLinkError.shortLinkDidNotResolve
            }
            if let parsed = TikTokLink.parse(url: next), parsed.kind == .post { return parsed }
            current = next
        }
        throw TikTokLinkError.shortLinkDidNotResolve
    }

    /// Redirects are followed manually so each hop can be checked.
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest, completionHandler: @escaping (URLRequest?) -> Void) {
        completionHandler(nil)
    }
}

// MARK: - Public preview

/// What TikTok's public oEmbed endpoint shares about a post. Every field is optional because
/// TikTok decides what to include; as of December 2026 it often returns only the post ID.
struct TikTokPreview: Equatable {
    var videoID: String
    var title: String?
    var authorName: String?
    var authorHandle: String?
    var thumbnailURL: URL?
    /// From the public video page, when TikTok includes it.
    var durationSeconds: Int?
    var postedAt: Date?
    /// Public counts from the video page. Lifetime totals at the moment they were read.
    var publicStats: TikTokPublicStats? = nil
    var authorFollowers: Int? = nil
    /// Hashtags in the caption, without the #.
    var hashtags: [String] = []
    /// Caption files listed on the public page. Their links are signed and expire, so they're read right away.
    var captionTracks: [TikTokCaptionTrack] = []
    /// Set when the public page was read: the parsed captions, or no lines when the video has none.
    var transcript: PostTranscript? = nil
}

struct TikTokCaptionTrack: Equatable {
    var url: URL
    /// Like "eng-US".
    var language: String?
    /// "ASR" for captions made from the video's own speech; translations use other sources.
    var source: String?
    var format: String?
}

extension TikTokPreview {
    /// The creator's topic that one of this video's hashtags names, ignoring case, spaces, and a trailing "s".
    func matchingTopic(in topics: [String]) -> String? {
        func key(_ s: String) -> String {
            let k = s.lowercased().filter { $0.isLetter || $0.isNumber }
            return k.count > 3 && k.hasSuffix("s") ? String(k.dropLast()) : k
        }
        let tags = Set(hashtags.map(key))
        return topics.first { tags.contains(key($0)) }
    }
}

/// The counts anyone can see on a TikTok video. Watch time, completion, followers gained,
/// traffic sources, and sales are never public.
struct TikTokPublicStats: Equatable {
    var views: Int
    var likes: Int?
    var comments: Int?
    var shares: Int?
    var saves: Int?
    var readAt: Date

    /// TikTok's page often rounds counts over 10K the way it displays them (189.2K arrives as 189200,
    /// 7.4M as 7400000). True when any count looks rounded that way.
    var looksRounded: Bool {
        [views, likes, comments, shares, saves].compactMap { $0 }.contains { $0 >= 10_000 && $0 % 100 == 0 }
    }
}

enum TikTokPreviewError: LocalizedError, Equatable {
    case unavailable
    case offline
    case server

    var errorDescription: String? {
        switch self {
        case .unavailable: "TikTok couldn't find a public video at that link. It may be private, deleted, or not posted yet."
        case .offline: "You're offline, so the cover can't load right now."
        case .server: "TikTok didn't answer properly. Try again in a moment."
        }
    }
}

/// Public previews only: a link never unlocks watch time, retention, followers gained, or sales.
///
/// The cover is looked for in three places, in order:
/// 1. TikTok's documented oEmbed endpoint (developers.tiktok.com/doc/embed-videos). It currently returns
///    the title and author but no thumbnail.
/// 2. The public video page, which carries the cover, caption, length, post time, public counts
///    (views, likes, comments, shares, saves), creator name, and hashtags in its page data.
///    This is the same page anyone sees without signing in. It isn't a documented API, so it can change.
/// 3. TikTok's embed player, rendered off screen. Postlore reads the player's poster image, or takes a
///    snapshot of the first frame when no poster is exposed.
/// No step signs in, sends cookies, or touches private analytics.
enum TikTokPreviewService {
    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 18_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Mobile/15E148 Safari/604.1"

    private static func session(timeout: TimeInterval) -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = timeout
        config.httpCookieStorage = nil
        config.httpShouldSetCookies = false
        config.urlCache = nil
        return URLSession(configuration: config)
    }

    /// Title and author from oEmbed, then cover, length, and post time from the public page.
    static func fetch(videoID: String, canonicalURL: String) async throws -> TikTokPreview {
        var preview = TikTokPreview(videoID: videoID)
        var oembedError: TikTokPreviewError?
        do {
            preview = try await oembed(videoID: videoID, canonicalURL: canonicalURL)
        } catch let e as TikTokPreviewError {
            oembedError = e
        }
        if oembedError == .offline { throw TikTokPreviewError.offline }
        if let page = try? await pageData(videoID: videoID, username: TikTokLink.parse(canonicalURL)?.username) {
            preview.thumbnailURL = preview.thumbnailURL ?? page.thumbnailURL
            preview.title = preview.title ?? page.title
            preview.authorHandle = preview.authorHandle ?? page.authorHandle
            preview.authorName = preview.authorName ?? page.authorName
            preview.durationSeconds = page.durationSeconds
            preview.postedAt = page.postedAt
            preview.publicStats = page.publicStats
            preview.authorFollowers = page.authorFollowers
            preview.hashtags = page.hashtags
            preview.captionTracks = page.captionTracks
            preview.transcript = await transcript(from: page.captionTracks)
            return preview
        }
        if let oembedError { throw oembedError }
        return preview
    }

    static func oembed(videoID: String, canonicalURL: String) async throws -> TikTokPreview {
        var comps = URLComponents(string: "https://www.tiktok.com/oembed")!
        comps.queryItems = [URLQueryItem(name: "url", value: canonicalURL)]
        let session = session(timeout: 12)
        defer { session.finishTasksAndInvalidate() }
        let data: Data, response: URLResponse
        do {
            (data, response) = try await session.data(from: comps.url!)
        } catch let e as URLError where [.notConnectedToInternet, .networkConnectionLost, .dataNotAllowed].contains(e.code) {
            throw TikTokPreviewError.offline
        } catch {
            throw TikTokPreviewError.server
        }
        let status = (response as? HTTPURLResponse)?.statusCode ?? 0
        if status == 404 || status == 401 || status == 400 { throw TikTokPreviewError.unavailable }
        guard status == 200, let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw TikTokPreviewError.server
        }
        if let code = json["code"] as? Int, code >= 400 { throw TikTokPreviewError.unavailable }
        func str(_ k: String) -> String? { (json[k] as? String).flatMap { $0.isEmpty ? nil : $0 } }
        var thumb: URL?
        if let raw = str("thumbnail_url"), let u = URL(string: raw), u.scheme == "https" { thumb = u }
        return TikTokPreview(videoID: str("embed_product_id") ?? videoID, title: str("title"),
                             authorName: str("author_name"), authorHandle: str("author_unique_id"), thumbnailURL: thumb)
    }

    /// Reads the public video page's embedded data.
    static func pageData(videoID: String, username: String?) async throws -> TikTokPreview {
        let handle = username.map { $0.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "" } ?? ""
        guard let url = URL(string: "https://www.tiktok.com/@\(handle)/video/\(videoID)") else { throw TikTokPreviewError.server }
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("text/html", forHTTPHeaderField: "Accept")
        let session = session(timeout: 15)
        defer { session.finishTasksAndInvalidate() }
        let (data, response) = try await session.data(for: request)
        guard (response as? HTTPURLResponse)?.statusCode == 200, let final = response.url, TikTokLink.isTikTokHost(final.host ?? ""),
              let html = String(data: data, encoding: .utf8) else { throw TikTokPreviewError.server }
        guard let preview = parsePage(html, videoID: videoID) else { throw TikTokPreviewError.unavailable }
        return preview
    }

    /// Finds the post matching `videoID` in the page's JSON and reads its cover. Falls back to the page's
    /// `og:image` when the JSON layout changes.
    static func parsePage(_ html: String, videoID: String, readAt: Date = Date()) -> TikTokPreview? {
        var result = TikTokPreview(videoID: videoID)
        if let json = scriptJSON(html, id: "__UNIVERSAL_DATA_FOR_REHYDRATION__") ?? scriptJSON(html, id: "SIGI_STATE"),
           let item = findItem(json, videoID: videoID) {
            let video = item["video"] as? [String: Any]
            var candidates: [Any?] = [video?["cover"], video?["originCover"], video?["dynamicCover"]]
            if let images = (item["imagePost"] as? [String: Any])?["images"] as? [[String: Any]],
               let list = ((images.first?["imageURL"] as? [String: Any])?["urlList"] as? [String]) {
                candidates.insert(list.first, at: 0)
            }
            if let cover = (item["imagePost"] as? [String: Any])?["cover"] as? [String: Any],
               let list = (cover["imageURL"] as? [String: Any])?["urlList"] as? [String] {
                candidates.insert(list.first, at: 0)
            }
            result.thumbnailURL = candidates.lazy.compactMap { ($0 as? String).flatMap(httpsURL) }.first
            if let desc = item["desc"] as? String, !desc.trimmingCharacters(in: .whitespaces).isEmpty { result.title = desc }
            if let d = video?["duration"] as? Int, d > 0 { result.durationSeconds = d }
            else if let d = video?["duration"] as? Double, d > 0 { result.durationSeconds = Int(d.rounded()) }
            let created = (item["createTime"] as? String).flatMap(Double.init) ?? (item["createTime"] as? Double)
            if let created, created > 0 { result.postedAt = Date(timeIntervalSince1970: created) }
            let author = item["author"] as? [String: Any]
            result.authorHandle = author?["uniqueId"] as? String
            if let nick = (author?["nickname"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !nick.isEmpty { result.authorName = nick }
            result.publicStats = publicStats(item, readAt: readAt)
            let authorStats = (item["authorStatsV2"] as? [String: Any]) ?? (item["authorStats"] as? [String: Any])
            result.authorFollowers = authorStats.flatMap { count($0["followerCount"]) }
            var tags: [String] = []
            for entry in (item["textExtra"] as? [[String: Any]]) ?? [] {
                if let tag = (entry["hashtagName"] as? String)?.trimmingCharacters(in: .whitespaces), !tag.isEmpty,
                   !tags.contains(where: { $0.caseInsensitiveCompare(tag) == .orderedSame }) { tags.append(tag) }
            }
            if tags.isEmpty {
                tags = ((item["challenges"] as? [[String: Any]]) ?? []).compactMap { ($0["title"] as? String).flatMap { $0.isEmpty ? nil : $0 } }
            }
            result.hashtags = tags
            result.captionTracks = ((video?["subtitleInfos"] as? [[String: Any]]) ?? []).compactMap { info in
                guard let raw = info["Url"] as? String, let url = httpsURL(raw) else { return nil }
                return TikTokCaptionTrack(url: url, language: info["LanguageCodeName"] as? String,
                                          source: info["Source"] as? String, format: (info["Format"] as? String)?.lowercased())
            }
        }
        if result.thumbnailURL == nil, let og = metaContent(html, property: "og:image") {
            result.thumbnailURL = httpsURL(og)
        }
        return result.thumbnailURL == nil && result.title == nil ? nil : result
    }

    /// Downloads the best caption track: TikTok's captions of the video's own speech (ASR) before translations.
    /// No tracks means the video has no captions, saved as an empty transcript so it isn't checked again.
    /// Returns nil when a track exists but couldn't be read, so it's tried again later.
    static func transcript(from tracks: [TikTokCaptionTrack], now: Date = Date()) async -> PostTranscript? {
        let usable = tracks.filter { ($0.format ?? "webvtt") == "webvtt" }
        guard let track = usable.first(where: { $0.source?.uppercased() == "ASR" }) ?? usable.first else {
            return tracks.isEmpty ? PostTranscript(lines: [], language: nil, fetchedAt: now) : nil
        }
        guard let host = track.url.host?.lowercased(), host.hasSuffix("tiktokcdn.com") || host.hasSuffix("tiktokcdn-us.com") || host.hasSuffix("tiktok.com") else { return nil }
        var request = URLRequest(url: track.url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("https://www.tiktok.com/", forHTTPHeaderField: "Referer")
        let session = session(timeout: 15)
        defer { session.finishTasksAndInvalidate() }
        guard let (data, response) = try? await session.data(for: request),
              (response as? HTTPURLResponse)?.statusCode == 200, data.count < 2_000_000,
              let text = String(data: data, encoding: .utf8) else { return nil }
        let lines = parseWebVTT(text)
        guard !lines.isEmpty || text.hasPrefix("WEBVTT") else { return nil }
        return PostTranscript(lines: lines, language: track.language, fetchedAt: now)
    }

    /// Reads WebVTT cues ("00:00:01.501 --> 00:00:04.881" then text). Tags and cue settings are dropped.
    static func parseWebVTT(_ text: String) -> [TranscriptLine] {
        func seconds(_ raw: Substring) -> Double? {
            let parts = raw.split(separator: ":").map { Double($0.replacingOccurrences(of: ",", with: ".")) }
            guard !parts.isEmpty, parts.allSatisfy({ $0 != nil }) else { return nil }
            return parts.compactMap { $0 }.reduce(0) { $0 * 60 + $1 }
        }
        var lines: [TranscriptLine] = []
        let blocks = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n\n")
        for block in blocks {
            let rows = block.split(separator: "\n", omittingEmptySubsequences: true)
            guard let timeIndex = rows.firstIndex(where: { $0.contains("-->") }) else { continue }
            let times = rows[timeIndex].components(separatedBy: "-->")
            guard times.count == 2,
                  let start = seconds(Substring(times[0].trimmingCharacters(in: .whitespaces))),
                  let end = seconds(Substring(times[1].trimmingCharacters(in: .whitespaces)).split(separator: " ").first ?? "") else { continue }
            let body = rows[(timeIndex + 1)...].joined(separator: " ")
                .replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
                .replacingOccurrences(of: "&amp;", with: "&").replacingOccurrences(of: "&lt;", with: "<")
                .replacingOccurrences(of: "&gt;", with: ">").replacingOccurrences(of: "&#39;", with: "'")
                .replacingOccurrences(of: "&quot;", with: "\"")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            if !body.isEmpty, end >= start { lines.append(TranscriptLine(start: start, end: end, text: body)) }
        }
        return lines.sorted { $0.start < $1.start }
    }

    /// Views are required; the other counts stay nil when TikTok leaves them out. Prefers `statsV2`,
    /// which carries exact counts as strings, over `stats`.
    static func publicStats(_ item: [String: Any], readAt: Date) -> TikTokPublicStats? {
        let v2 = item["statsV2"] as? [String: Any] ?? [:]
        let v1 = item["stats"] as? [String: Any] ?? [:]
        func pick(_ key: String) -> Int? { count(v2[key]) ?? count(v1[key]) }
        guard let views = pick("playCount") else { return nil }
        return TikTokPublicStats(views: views, likes: pick("diggCount"), comments: pick("commentCount"),
                                 shares: pick("shareCount"), saves: pick("collectCount"), readAt: readAt)
    }

    /// A non-negative whole number from JSON that may be a number or a string.
    static func count(_ raw: Any?) -> Int? {
        switch raw {
        case let n as Int: return n >= 0 ? n : nil
        case let d as Double: return d >= 0 && d.isFinite ? Int(d) : nil
        case let s as String: return Int(s.trimmingCharacters(in: .whitespaces)).flatMap { $0 >= 0 ? $0 : nil }
        default: return nil
        }
    }

    private static func httpsURL(_ raw: String) -> URL? {
        guard let u = URL(string: raw), u.scheme == "https", u.host != nil else { return nil }
        return u
    }

    private static func scriptJSON(_ html: String, id: String) -> Any? {
        guard let open = html.range(of: "<script id=\"\(id)\""),
              let tagEnd = html.range(of: ">", range: open.upperBound..<html.endIndex),
              let close = html.range(of: "</script>", range: tagEnd.upperBound..<html.endIndex) else { return nil }
        return try? JSONSerialization.jsonObject(with: Data(html[tagEnd.upperBound..<close.lowerBound].utf8))
    }

    /// Depth-first search for the dictionary describing this post.
    private static func findItem(_ node: Any, videoID: String, depth: Int = 0) -> [String: Any]? {
        guard depth < 14 else { return nil }
        if let dict = node as? [String: Any] {
            if (dict["id"] as? String) == videoID, dict["video"] != nil || dict["imagePost"] != nil { return dict }
            for value in dict.values { if let hit = findItem(value, videoID: videoID, depth: depth + 1) { return hit } }
        } else if let array = node as? [Any] {
            for value in array.prefix(50) { if let hit = findItem(value, videoID: videoID, depth: depth + 1) { return hit } }
        }
        return nil
    }

    private static func metaContent(_ html: String, property: String) -> String? {
        guard let r = html.range(of: "property=\"\(property)\""),
              let tagStart = html.range(of: "<meta", options: .backwards, range: html.startIndex..<r.lowerBound),
              let tagEnd = html.range(of: ">", range: r.upperBound..<html.endIndex) else { return nil }
        let tag = String(html[tagStart.lowerBound..<tagEnd.upperBound])
        guard let c = tag.range(of: "content=\""), let q = tag.range(of: "\"", range: c.upperBound..<tag.endIndex) else { return nil }
        return String(tag[c.upperBound..<q.lowerBound]).replacingOccurrences(of: "&amp;", with: "&")
    }

    /// Downloads a cover image, checking it really is an image.
    static func downloadImage(_ url: URL) async throws -> UIImage {
        var request = URLRequest(url: url)
        request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        let session = session(timeout: 15)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (data, response) = try await session.data(for: request)
            guard (response as? HTTPURLResponse)?.statusCode == 200,
                  (response.mimeType ?? "").hasPrefix("image/"), let image = UIImage(data: data) else { throw TikTokPreviewError.server }
            return image
        } catch let e as URLError where e.code == .notConnectedToInternet {
            throw TikTokPreviewError.offline
        }
    }
}

// MARK: - Image store

/// Covers and the creator image, stored as downscaled JPEGs in Application Support, with an in-memory cache.
enum ImageStore {
    private static let cache = NSCache<NSString, UIImage>()

    static var directory: URL? {
        guard let base = try? FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true) else { return nil }
        let dir = base.appendingPathComponent("Postlore/Images", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }

    /// Saves and returns the new file name.
    @discardableResult
    static func save(_ image: UIImage, maxDimension: CGFloat = 1080) throws -> String {
        let scaled = downscale(image, maxDimension: maxDimension)
        guard let data = scaled.jpegData(compressionQuality: 0.85), let dir = directory else {
            throw CocoaError(.fileWriteUnknown)
        }
        let name = UUID().uuidString + ".jpg"
        try data.write(to: dir.appendingPathComponent(name), options: [.atomic, .completeFileProtection])
        cache.setObject(scaled, forKey: name as NSString)
        return name
    }

    static func image(named name: String?) -> UIImage? {
        guard let name else { return nil }
        if let hit = cache.object(forKey: name as NSString) { return hit }
        guard let dir = directory, let image = UIImage(contentsOfFile: dir.appendingPathComponent(name).path) else { return nil }
        cache.setObject(image, forKey: name as NSString)
        return image
    }

    static func delete(_ name: String?) {
        guard let name, let dir = directory else { return }
        cache.removeObject(forKey: name as NSString)
        try? FileManager.default.removeItem(at: dir.appendingPathComponent(name))
    }

    /// Removes files no post or profile refers to any more.
    static func prune(keeping names: Set<String>) {
        guard let dir = directory, let files = try? FileManager.default.contentsOfDirectory(atPath: dir.path) else { return }
        for f in files where !names.contains(f) { delete(f) }
    }

    private static func downscale(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension, longest > 0 else { return image }
        let scale = maxDimension / longest
        let target = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        return UIGraphicsImageRenderer(size: target, format: format).image { _ in image.draw(in: CGRect(origin: .zero, size: target)) }
    }
}

// MARK: - Frame grabber

/// Last resort for a cover: hosts TikTok's embed player (developers.tiktok.com/doc/embed-player) in an
/// iframe inside an invisible, cookie-free web view, the same way a website embeds it. A small script in
/// the player frame reports its poster image; if none is exposed, Postlore snapshots the first frame.
@MainActor
final class TikTokFrameGrabber: NSObject, WKNavigationDelegate {
    /// The embed player shows an "open the app" screen to phone browsers, so it's opened as desktop Safari.
    static let desktopUserAgent = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/18.0 Safari/605.1.15"
    private var webView: WKWebView?

    static func grab(videoID: String, timeout: TimeInterval = 12) async -> UIImage? {
        let grabber = TikTokFrameGrabber()
        defer { grabber.tearDown() }
        return await grabber.run(videoID: videoID, timeout: timeout)
    }

    private var frameState: PageState?

    private func run(videoID: String, timeout: TimeInterval) async -> UIImage? {
        guard !videoID.isEmpty, videoID.allSatisfy(\.isNumber) else { return nil }
        let src = "https://www.tiktok.com/player/v1/\(videoID)?controls=0&progress_bar=0&play_button=0&volume_control=0&fullscreen_button=0&timestamp=0&loop=0&autoplay=1&muted=1&music_info=0&description=0&rel=0&native_context_menu=0&closed_caption=0&embed_from=oembed"
        // The player is made to run inside an iframe, the way TikTok's own embed code places it.
        let html = """
        <!doctype html><html><head><meta name="viewport" content="width=device-width,initial-scale=1">
        <style>html,body{margin:0;height:100%;background:#000;overflow:hidden}iframe{border:0;width:100%;height:100%}</style></head>
        <body><iframe src="\(src)" allow="autoplay; encrypted-media"></iframe></body></html>
        """

        let config = WKWebViewConfiguration()
        config.websiteDataStore = .nonPersistent()
        config.allowsInlineMediaPlayback = true
        config.mediaTypesRequiringUserActionForPlayback = []
        // Runs inside the TikTok frame and reports the poster and whether a frame is showing.
        let reporter = """
        if (location.hostname.endsWith('tiktok.com')) {
          setInterval(() => {
            const v = document.querySelector('video');
            let poster = v && v.poster ? v.poster : null;
            if (!poster) {
              let best = null, area = 0;
              document.querySelectorAll('img').forEach(i => {
                const a = i.naturalWidth * i.naturalHeight;
                if (i.complete && a > area && i.naturalHeight >= i.naturalWidth) { area = a; best = i.currentSrc || i.src; }
              });
              if (area >= 120000) poster = best;
            }
            window.webkit.messageHandlers.grab.postMessage(JSON.stringify({
              poster: poster, ready: !!(v && v.readyState >= 2 && v.videoWidth > 0)
            }));
          }, 300);
        }
        """
        config.userContentController.addUserScript(WKUserScript(source: reporter, injectionTime: .atDocumentEnd, forMainFrameOnly: false))
        config.userContentController.add(WeakHandler(self), name: "grab")
        // 9:16, the shape of a TikTok cover.
        let web = WKWebView(frame: CGRect(x: 0, y: 0, width: 360, height: 640), configuration: config)
        web.navigationDelegate = self
        web.customUserAgent = Self.desktopUserAgent
        web.isUserInteractionEnabled = false
        web.isOpaque = true
        web.backgroundColor = .black
        // Rendering needs a window. Park it far off screen.
        if let window = UIApplication.shared.connectedScenes.compactMap({ ($0 as? UIWindowScene)?.keyWindow }).first {
            web.frame.origin = CGPoint(x: -4000, y: 0)
            window.addSubview(web)
        }
        webView = web
        web.loadHTMLString(html, baseURL: URL(string: "https://postlore.app/embed"))

        let deadline = Date().addingTimeInterval(timeout)
        var videoReadySince: Date?
        while Date() < deadline {
            try? await Task.sleep(for: .milliseconds(400))
            guard let state = frameState else { continue }
            if let poster = state.poster, let posterURL = URL(string: poster), posterURL.scheme == "https",
               let image = try? await TikTokPreviewService.downloadImage(posterURL) {
                return image
            }
            if state.videoReady {
                // Give the first frame a moment to paint before the snapshot.
                if let since = videoReadySince, Date().timeIntervalSince(since) > 0.6 { return await snapshot() }
                videoReadySince = videoReadySince ?? Date()
            }
        }
        return nil
    }

    fileprivate func receive(_ body: Any) {
        guard let raw = body as? String, let obj = try? JSONSerialization.jsonObject(with: Data(raw.utf8)) as? [String: Any] else { return }
        frameState = PageState(poster: obj["poster"] as? String, videoReady: obj["ready"] as? Bool ?? false)
    }

    private struct PageState { var poster: String?; var videoReady: Bool }

    private func snapshot() async -> UIImage? {
        guard let webView else { return nil }
        let config = WKSnapshotConfiguration()
        config.afterScreenUpdates = true
        return try? await webView.takeSnapshot(configuration: config)
    }

    private func tearDown() {
        webView?.configuration.userContentController.removeScriptMessageHandler(forName: "grab")
        webView?.stopLoading()
        webView?.navigationDelegate = nil
        webView?.removeFromSuperview()
        webView = nil
    }


    /// Stays on TikTok: anything else is cancelled.
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction) async -> WKNavigationActionPolicy {
        guard let url = navigationAction.request.url else { return .cancel }
        // The wrapper page itself, then TikTok only.
        if url.host == "postlore.app" || url.scheme == "about" { return navigationAction.targetFrame?.isMainFrame == true ? .allow : .cancel }
        return TikTokLink.isTikTokHost(url.host ?? "") ? .allow : .cancel
    }
}

/// Avoids a retain cycle between the web view's content controller and the grabber.
private final class WeakHandler: NSObject, WKScriptMessageHandler {
    weak var target: TikTokFrameGrabber?
    init(_ target: TikTokFrameGrabber) { self.target = target }
    func userContentController(_ controller: WKUserContentController, didReceive message: WKScriptMessage) {
        MainActor.assumeIsolated { target?.receive(message.body) }
    }
}
