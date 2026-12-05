import Foundation
import UIKit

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

/// Public previews only: a link never unlocks watch time, retention, followers, or sales.
/// Uses TikTok's documented oEmbed endpoint (developers.tiktok.com/doc/embed-videos). It needs no
/// credentials. A real cover for every video requires TikTok's Display API, which needs an approved
/// developer app, the creator's OAuth consent (video.list scope), and a token-exchange backend.
enum TikTokPreviewService {
    static func fetch(videoID: String, canonicalURL: String) async throws -> TikTokPreview {
        var comps = URLComponents(string: "https://www.tiktok.com/oembed")!
        comps.queryItems = [URLQueryItem(name: "url", value: canonicalURL)]
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 12
        config.httpCookieStorage = nil
        let session = URLSession(configuration: config)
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

    /// Downloads a cover image, checking it really is an image.
    static func downloadImage(_ url: URL) async throws -> UIImage {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 15
        let session = URLSession(configuration: config)
        defer { session.finishTasksAndInvalidate() }
        do {
            let (data, response) = try await session.data(from: url)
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
