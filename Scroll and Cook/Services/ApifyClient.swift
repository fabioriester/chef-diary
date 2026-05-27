//
//  ApifyClient.swift
//  Scroll and Cook
//
//  Löst Social-Media-Posts zu strukturierten Daten auf (Caption + Transkript
//  + ggf. Video-/Bild-URL). Mischlösung aus Apify und direkten öffentlichen
//  APIs, je nachdem was pro Plattform am besten funktioniert:
//
//    • Instagram:  Apify  apify~instagram-scraper          (Caption + Video-URL)
//    • TikTok:     Apify  happy_b~tiktok-video-scraper     (Caption + Download-URL)
//    • Pinterest:  Apify  ecomscrape~pinterest-pin-details (Title + Description + Bild)
//    • Reddit:     direkt reddit.com/.json                 (free, kein Apify)
//    • YouTube:    direkt youtube.com Webpage              (free, kein Apify)
//
//  Apify-Token wird im iOS-Keychain abgelegt und nie ins App-Binary geschrieben.
//

import Foundation

// MARK: - Fehler

enum ApifyError: Error, LocalizedError {
    case notConfigured
    case unsupportedPlatform
    case unauthorized
    case invalidResponse(statusCode: Int, body: String?)
    case noContentFound(source: String, availableKeys: [String])
    case emptyResultFromActor(actor: String, rawResponsePreview: String?)
    case decoding(Error)
    case network(Error)

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            return AppLocalization.string("error.apify.notConfigured")
        case .unsupportedPlatform:
            return AppLocalization.string("error.apify.unsupportedURL")
        case .unauthorized:
            return AppLocalization.string("error.apify.invalidToken")
        case .invalidResponse(let code, let body):
            var msg = "API-Fehler (\(code))"
            if code == 403 {
                msg += " — vermutlich fehlt deinem Apify-Account Zugriff auf den verwendeten Actor (Paid-Actor + Free-Plan?). Schau in Apify-Console unter Settings → Subscription."
            } else if code == 402 {
                msg += " — Apify-Plan-Limit erreicht (z. B. Memory-Limit für diesen Actor). Bitte günstigeren Actor verwenden oder Plan upgraden."
            }
            if let body, !body.isEmpty {
                msg += "\n\nServer-Antwort:\n\(body)"
            }
            return msg
        case .noContentFound(let source, let keys):
            if keys.isEmpty {
                return AppLocalization.format("error.apify.noContent %@", source)
            }
            return AppLocalization.format("error.apify.noContentFields %@ %@", source, keys.joined(separator: ", "))
        case .emptyResultFromActor(let actor, let preview):
            var msg = AppLocalization.format("error.apify.emptyActor %@", actor)
            if let preview, !preview.isEmpty {
                msg += "\n\nRoh-Antwort vom Server:\n\(preview)"
            }
            return msg
        case .decoding(let error):
            return AppLocalization.format("error.apify.decode %@", error.localizedDescription)
        case .network(let error):
            return AppLocalization.format("error.apify.network %@", error.localizedDescription)
        }
    }
}

// MARK: - Plattformen

enum ApifyPlatform: String, Sendable {
    case instagram
    case tiktok
    case youtube
    case reddit
    case pinterest

    static func detect(_ url: URL) -> ApifyPlatform? {
        guard let host = url.host?.lowercased() else { return nil }
        if host.contains("instagram.com") || host.contains("instagr.am") { return .instagram }
        if host.contains("tiktok.com")                                  { return .tiktok }
        if host.contains("youtube.com") || host.contains("youtu.be")    { return .youtube }
        if host.contains("reddit.com") || host.contains("redd.it")      { return .reddit }
        if host.contains("pinterest.")  || host.contains("pin.it")      { return .pinterest }
        return nil
    }

    /// Apify Actor-ID für die Plattformen, die Apify benutzen. `nil` für
    /// Plattformen, die wir direkt anfragen (Reddit, YouTube).
    var actorPath: String? {
        switch self {
        case .instagram: return "apify~instagram-scraper"
        case .tiktok:    return "happy_b~tiktok-video-scraper"
        case .pinterest: return "ecomscrape~pinterest-pin-details-scraper"
        case .reddit, .youtube: return nil
        }
    }

    var displayName: String {
        switch self {
        case .instagram: return "Instagram"
        case .tiktok:    return "TikTok"
        case .youtube:   return "YouTube"
        case .reddit:    return "Reddit"
        case .pinterest: return "Pinterest"
        }
    }

    /// JSON-Input für den Apify-Actor (nur für Apify-Plattformen).
    fileprivate func actorInput(for url: URL) -> [String: Any] {
        let urlString = url.absoluteString
        switch self {
        case .instagram:
            return [
                "directUrls": [urlString],
                "resultsType": "details",
                "resultsLimit": 1,
                "addParentData": false
            ]
        case .tiktok:
            return [
                "videoUrls": [urlString]
            ]
        case .pinterest:
            return [
                "urls": [urlString],
                "ignore_url_failures": true
            ]
        case .reddit, .youtube:
            return [:]
        }
    }
}

// MARK: - Result-Typ

/// Aggregiertes Ergebnis eines aufgelösten Social-Media-Posts.
/// Enthält so viel Text wie möglich (Caption + Transkript + Titel) sowie
/// optional eine direkt herunterladbare Video-/Bild-URL als Fallback.
struct ResolvedPost: Sendable {
    var platform: ApifyPlatform
    var title: String?
    var caption: String?
    var transcript: String?
    var author: String?
    var videoURL: URL?
    var imageURL: URL?
    var thumbnailURL: URL?
    var durationSeconds: Double?

    /// Wie der Post in Rezept-Daten umgewandelt werden soll.
    enum ExtractionStrategy: Sendable {
        /// Reiner Text ist genug – schicke `combinedText` direkt an GPT.
        case textOnly
        /// Visual-First: Video oder Bild herunterladen und verarbeiten,
        /// `combinedText` als Zusatz-Kontext mitgeben.
        case visualWithText
    }

    /// Entscheidet pro Plattform, ob der Text alleine reicht oder ob das
    /// Visuelle (Video/Bild) der Hauptträger der Information ist.
    ///
    /// Hintergrund:
    ///  • TikTok-/Instagram-Cooking-Captions enthalten meist die Zutaten.
    ///    Wenn sie >= ~200 Zeichen haben, reicht Text.
    ///  • YouTube-Description ist meist sehr ausführlich (Zutaten + Quellen).
    ///  • Reddit-Selftext ist oft leer; das eigentliche Rezept steckt im
    ///    Video. Kommentare (im `transcript`) sind meistens Noise und
    ///    zählen daher NICHT zur Schwelle.
    ///  • Pinterest: ohne echte User-Description ist das Bild der Inhalt.
    var extractionStrategy: ExtractionStrategy {
        let captionLen    = caption?.count ?? 0
        let transcriptLen = transcript?.count ?? 0

        switch platform {
        case .reddit:
            // Bei Reddit ist nur der Selftext (= caption) eine echte
            // Inhalts-Quelle. Comments im transcript bewusst ignorieren.
            if captionLen >= 200 { return .textOnly }
            if videoURL != nil || imageURL != nil { return .visualWithText }
            return .textOnly

        case .instagram, .tiktok, .youtube, .pinterest:
            if captionLen >= 200 || transcriptLen >= 200 { return .textOnly }
            if videoURL != nil || imageURL != nil { return .visualWithText }
            return .textOnly
        }
    }

    /// Faltet Titel, Autor, Caption und Transkript zu einem einzigen Block
    /// für die LLM-Extraktion. Reihenfolge so gewählt, dass die kontextuell
    /// wichtigsten Infos oben stehen.
    var combinedText: String {
        var parts: [String] = []
        if let title, !title.trimmedIsEmpty {
            parts.append("Titel: \(title.trimmedOrSelf)")
        }
        if let author, !author.trimmedIsEmpty {
            parts.append("Autor: \(author.trimmedOrSelf)")
        }
        if let caption, !caption.trimmedIsEmpty {
            parts.append("Beschreibung / Caption:\n\(caption.trimmedOrSelf)")
        }
        if let transcript, !transcript.trimmedIsEmpty {
            parts.append("Video-Transkript:\n\(transcript.trimmedOrSelf)")
        }
        return parts.joined(separator: "\n\n")
    }
}

// MARK: - Client

struct ApifyClient {
    private let session: URLSession

    init(session: URLSession = .shared) {
        self.session = session
    }

    /// Erkennt die Plattform und routet die Anfrage zur jeweils besten Quelle:
    /// für Reddit/YouTube direkt zur öffentlichen API, sonst über Apify.
    ///
    /// **Wichtig**: Viele Share-Buttons in Apps (TikTok, Reddit, Pinterest)
    /// produzieren Short-URLs (`vm.tiktok.com`, `pin.it`, `reddit.com/.../s/...`)
    /// oder Spezialformate. Wir folgen daher zuerst Redirects und normalisieren
    /// pro Plattform auf das vom Backend erwartete Format.
    func resolve(from postURL: URL) async throws -> ResolvedPost {
        let canonicalURL = await canonicalize(postURL)
        guard let platform = ApifyPlatform.detect(canonicalURL) else {
            throw ApifyError.unsupportedPlatform
        }

        switch platform {
        case .reddit:
            return try await resolveRedditPublic(url: canonicalURL)
        case .youtube:
            return try await resolveYouTubePublic(url: canonicalURL)
        case .instagram, .tiktok, .pinterest:
            return try await resolveViaApify(platform: platform, url: canonicalURL)
        }
    }

    // MARK: - URL-Kanonisierung

    /// Folgt Redirects und säubert die finale URL pro Plattform.
    private func canonicalize(_ url: URL) async -> URL {
        let resolved = await followRedirects(url) ?? url
        guard let platform = ApifyPlatform.detect(resolved) else { return resolved }
        switch platform {
        case .pinterest: return Self.cleanPinterest(resolved)
        case .tiktok:    return Self.cleanTikTok(resolved)
        case .reddit:    return Self.cleanReddit(resolved)
        case .youtube:   return Self.cleanYouTube(resolved)
        case .instagram: return resolved
        }
    }

    private func followRedirects(_ url: URL) async -> URL? {
        var request = URLRequest(url: url, timeoutInterval: 15)
        request.httpMethod = "HEAD"
        request.setValue(Self.mobileUserAgent, forHTTPHeaderField: "User-Agent")

        if let (_, response) = try? await session.data(for: request),
           let http = response as? HTTPURLResponse,
           (200..<400).contains(http.statusCode),
           let finalURL = http.url {
            return finalURL
        }

        request.httpMethod = "GET"
        if let (_, response) = try? await session.data(for: request),
           let http = response as? HTTPURLResponse,
           let finalURL = http.url {
            return finalURL
        }
        return nil
    }

    private static let mobileUserAgent =
        "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) " +
        "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1"

    private static let desktopUserAgent =
        "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) " +
        "AppleWebKit/537.36 (KHTML, like Gecko) Chrome/120.0.0.0 Safari/537.36"

    /// Pinterest: aus jedem URL-Format die nackte Pin-ID extrahieren und auf
    /// `pinterest.com/pin/ID/` mappen.
    private static func cleanPinterest(_ url: URL) -> URL {
        let path = url.path
        if let range = path.range(of: #"/pin/(\d+)"#, options: .regularExpression),
           let idRange = path[range].range(of: #"\d+"#, options: .regularExpression) {
            let pinID = String(path[range][idRange])
            return URL(string: "https://www.pinterest.com/pin/\(pinID)/") ?? url
        }
        return url
    }

    /// TikTok: Tracking-Parameter abstreifen, mobile-Subdomains normalisieren.
    private static func cleanTikTok(_ url: URL) -> URL {
        var comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        comps?.queryItems = nil
        comps?.fragment = nil
        if let host = comps?.host, host.contains("tiktok.com") {
            comps?.host = "www.tiktok.com"
        }
        return comps?.url ?? url
    }

    /// Reddit: Share-Parameter abstreifen, mobile-Subdomains normalisieren.
    private static func cleanReddit(_ url: URL) -> URL {
        var comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        comps?.queryItems = nil
        comps?.fragment = nil
        if let host = comps?.host, host.contains("reddit.com") {
            comps?.host = "www.reddit.com"
        }
        return comps?.url ?? url
    }

    /// YouTube: mobile-Subdomains normalisieren, irrelevante Query-Params abstreifen.
    private static func cleanYouTube(_ url: URL) -> URL {
        var comps = URLComponents(url: url, resolvingAgainstBaseURL: false)
        if let host = comps?.host,
           host == "m.youtube.com" || host == "music.youtube.com" {
            comps?.host = "www.youtube.com"
        }
        if let items = comps?.queryItems {
            comps?.queryItems = items.filter { $0.name == "v" || $0.name == "t" }
            if comps?.queryItems?.isEmpty == true { comps?.queryItems = nil }
        }
        comps?.fragment = nil
        return comps?.url ?? url
    }

    // MARK: - Download / Test-Connection

    /// Lädt eine signierte/öffentliche Video- oder Bild-URL in eine lokale
    /// Temp-Datei. Setzt einen realistischen User-Agent, weil manche CDNs
    /// sonst 403 zurückgeben.
    func downloadVideo(from url: URL) async throws -> URL {
        var request = URLRequest(url: url, timeoutInterval: 120)
        request.setValue(Self.mobileUserAgent, forHTTPHeaderField: "User-Agent")

        let (tempURL, response) = try await sendDownload(request)
        guard let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode else {
            let code = (response as? HTTPURLResponse)?.statusCode ?? -1
            throw ApifyError.invalidResponse(statusCode: code, body: nil)
        }

        let ext = url.pathExtension.isEmpty ? "mp4" : url.pathExtension
        let destination = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("\(UUID().uuidString).\(ext)")
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.moveItem(at: tempURL, to: destination)
        return destination
    }

    /// Validiert den Token gegen `GET /v2/users/me`: 200 = ok, 401 = Token falsch.
    func testConnection() async throws {
        let token = try requireToken()
        var request = URLRequest(
            url: URL(string: "https://api.apify.com/v2/users/me?token=\(token)")!,
            timeoutInterval: 30
        )
        request.httpMethod = "GET"

        let (_, response) = try await sendRequest(request)
        guard let http = response as? HTTPURLResponse else {
            throw ApifyError.invalidResponse(statusCode: -1, body: nil)
        }
        switch http.statusCode {
        case 200: return
        case 401: throw ApifyError.unauthorized
        default:  throw ApifyError.invalidResponse(statusCode: http.statusCode, body: nil)
        }
    }

    // MARK: - Apify-Backend

    private func resolveViaApify(platform: ApifyPlatform, url: URL) async throws -> ResolvedPost {
        let token = try requireToken()
        guard let actorPath = platform.actorPath else {
            throw ApifyError.unsupportedPlatform
        }

        let item = try await runActorAndFirstItem(
            actorPath: actorPath,
            input: platform.actorInput(for: url),
            token: token
        )

        switch platform {
        case .instagram: return Self.normalizeInstagram(item: item)
        case .tiktok:    return Self.normalizeTikTok(item: item)
        case .pinterest: return Self.normalizePinterest(item: item)
        case .reddit, .youtube:
            // wird oben schon ausgefiltert
            throw ApifyError.unsupportedPlatform
        }
    }

    private func runActorAndFirstItem(
        actorPath: String,
        input: [String: Any],
        token: String
    ) async throws -> [String: Any] {
        let endpoint = URL(string:
            "https://api.apify.com/v2/acts/\(actorPath)" +
            "/run-sync-get-dataset-items?token=\(token)&timeout=120"
        )!

        var request = URLRequest(url: endpoint, timeoutInterval: 130)
        request.httpMethod = "POST"
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        request.httpBody = try JSONSerialization.data(withJSONObject: input)

        let (data, response) = try await sendRequest(request)
        try Self.ensureSuccess(response: response, data: data)

        let parsed: Any
        do {
            parsed = try JSONSerialization.jsonObject(with: data)
        } catch {
            throw ApifyError.decoding(error)
        }
        guard let array = parsed as? [[String: Any]] else {
            throw ApifyError.decoding(NSError(
                domain: "ApifyClient", code: 0,
                userInfo: [NSLocalizedDescriptionKey: "Antwort ist keine Liste"]
            ))
        }
        guard let first = array.first else {
            let preview = String(data: data, encoding: .utf8)?.prefix(400).description
            throw ApifyError.emptyResultFromActor(
                actor: actorPath,
                rawResponsePreview: preview
            )
        }
        return first
    }

    // MARK: - Reddit-Direkt-API
    //
    // Reddit erlaubt jedem Post `.json` anzuhängen und kriegt JSON zurück.
    // Vollständig, kostenlos, kein Auth nötig. Wir parsen Title + Selftext
    // + die Top-Kommentare (da stehen oft Mengenangaben drin).

    private func resolveRedditPublic(url: URL) async throws -> ResolvedPost {
        // Pfad endet bereits auf `/`? Egal — wir hängen `.json` an.
        let base = url.absoluteString.hasSuffix("/")
            ? String(url.absoluteString.dropLast())
            : url.absoluteString
        guard let jsonURL = URL(string: base + ".json?limit=10&raw_json=1") else {
            throw ApifyError.unsupportedPlatform
        }

        var request = URLRequest(url: jsonURL, timeoutInterval: 30)
        request.setValue(Self.desktopUserAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("application/json", forHTTPHeaderField: "Accept")

        let (data, response) = try await sendRequest(request)
        try Self.ensureSuccess(response: response, data: data)

        let parsed = try JSONSerialization.jsonObject(with: data)
        guard let listings = parsed as? [[String: Any]], listings.count >= 1 else {
            throw ApifyError.decoding(NSError(
                domain: "Reddit", code: 0,
                userInfo: [NSLocalizedDescriptionKey: "Unerwartetes Reddit-JSON-Format"]
            ))
        }

        // Erstes Listing = der Post, zweites = Kommentare
        guard let postData = (((listings[0]["data"] as? [String: Any])?["children"] as? [[String: Any]])?
                .first?["data"]) as? [String: Any] else {
            throw ApifyError.noContentFound(source: "Reddit-JSON", availableKeys: [])
        }

        let title  = Self.string("title", in: postData)
        let body   = Self.string("selftext", in: postData)
        let author = Self.string("author", in: postData)
        let thumb  = Self.string("thumbnail", in: postData)
            .flatMap { $0.hasPrefix("http") ? $0 : nil }

        // Top-Kommentare (max. 5) – als Zusatz-Kontext, NICHT als Caption.
        // Begründung: Caption fließt in die Strategy-Entscheidung ein und
        // bestimmt, ob wir das Video runterladen oder nicht. Wenn ich
        // 500 Zeichen Comment-Noise als "Caption" ablege, würde die
        // Heuristik fälschlich Text-Only wählen, obwohl das eigentliche
        // Rezept im Video steckt.
        var commentTexts: [String] = []
        if listings.count >= 2,
           let comments = ((listings[1]["data"] as? [String: Any])?["children"] as? [[String: Any]]) {
            for c in comments.prefix(5) {
                guard let d = c["data"] as? [String: Any],
                      let body = Self.string("body", in: d) else { continue }
                let by = Self.string("author", in: d) ?? "anon"
                commentTexts.append("Kommentar von \(by):\n\(body)")
            }
        }
        let commentsBlob: String? = commentTexts.isEmpty
            ? nil
            : commentTexts.joined(separator: "\n\n")

        let caption: String? = body

        // Video / Bild
        var videoURL: URL?
        if let media = postData["media"] as? [String: Any],
           let rv = media["reddit_video"] as? [String: Any],
           let fb = Self.string("fallback_url", in: rv) {
            videoURL = URL(string: fb)
        } else if let urlStr = Self.string("url_overridden_by_dest", in: postData) ?? Self.string("url", in: postData),
                  urlStr.hasSuffix(".mp4") || urlStr.hasSuffix(".gif") {
            videoURL = URL(string: urlStr)
        }

        var imageURL: URL?
        if videoURL == nil,
           let preview = postData["preview"] as? [String: Any],
           let images = preview["images"] as? [[String: Any]],
           let first = images.first,
           let source = first["source"] as? [String: Any],
           let urlStr = Self.string("url", in: source) {
            imageURL = URL(string: urlStr)
        }
        if imageURL == nil,
           let urlStr = Self.string("url", in: postData),
           urlStr.hasSuffix(".jpg") || urlStr.hasSuffix(".jpeg") || urlStr.hasSuffix(".png") {
            imageURL = URL(string: urlStr)
        }

        let duration: Double? = {
            guard let media = postData["media"] as? [String: Any],
                  let rv = media["reddit_video"] as? [String: Any] else { return nil }
            return rv["duration"] as? Double
        }()

        return ResolvedPost(
            platform: .reddit,
            title: title,
            caption: caption,
            transcript: commentsBlob,
            author: author,
            videoURL: videoURL,
            imageURL: imageURL,
            thumbnailURL: thumb.flatMap(URL.init(string:)),
            durationSeconds: duration
        )
    }

    // MARK: - YouTube-Webpage-Scraping
    //
    // YouTube zeigt die volle Video-Beschreibung in einem JSON-Snippet
    // mitten in der HTML-Seite: `"shortDescription":"..."`. Bei deutschen
    // Cooking-Shorts steht da typischerweise die komplette Zutatenliste.
    // Komplett kostenlos, kein Auth.

    private func resolveYouTubePublic(url: URL) async throws -> ResolvedPost {
        var request = URLRequest(url: url, timeoutInterval: 30)
        request.setValue(Self.desktopUserAgent, forHTTPHeaderField: "User-Agent")
        request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")

        let (data, response) = try await sendRequest(request)
        try Self.ensureSuccess(response: response, data: data)

        guard let html = String(data: data, encoding: .utf8) else {
            throw ApifyError.decoding(NSError(
                domain: "YouTube", code: 0,
                userInfo: [NSLocalizedDescriptionKey: "HTML konnte nicht dekodiert werden"]
            ))
        }

        // og:title ist verlässlich der Video-Titel. Der bare "title"-Key im HTML
        // matched dagegen oft den Subscribe-Button-Tooltip ("Abonnieren").
        let title       = Self.extractMeta(property: "og:title", from: html)
            ?? Self.extractJSONString(key: "title", from: html)
        let description = Self.unescapeJSONString(
            Self.extractJSONString(key: "shortDescription", from: html) ??
            Self.extractMeta(property: "og:description", from: html) ?? ""
        )
        let author      = Self.extractJSONString(key: "author", from: html)
            ?? Self.extractMeta(property: "og:video:tag", from: html)
        let thumbnail   = Self.extractMeta(property: "og:image", from: html)
        let durationStr = Self.extractJSONString(key: "lengthSeconds", from: html)
        let duration    = durationStr.flatMap(Double.init)

        return ResolvedPost(
            platform: .youtube,
            title: title,
            caption: description.trimmedIsEmpty ? nil : description,
            transcript: nil,
            author: author,
            videoURL: nil,
            imageURL: nil,
            thumbnailURL: thumbnail.flatMap(URL.init(string:)),
            durationSeconds: duration
        )
    }

    /// Liest `"key":"value"` aus einer JSON-eingebetteten HTML-Seite.
    /// Naiv, aber für YouTube robust genug, weil dort die Schlüssel
    /// `shortDescription`, `title` usw. eindeutig sind.
    private static func extractJSONString(key: String, from html: String) -> String? {
        // Suche nach "key":"…" mit Escape-Handling für \"
        let pattern = "\"\(key)\":\"((?:\\\\.|[^\"\\\\])*)\""
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
              match.numberOfRanges >= 2,
              let range = Range(match.range(at: 1), in: html) else {
            return nil
        }
        return String(html[range])
    }

    /// JSON-Escapes (`\n`, `\"`, `\u00e4`, …) in echtes UTF-8 zurückwandeln.
    private static func unescapeJSONString(_ raw: String) -> String {
        let wrapped = "\"\(raw)\""
        if let data = wrapped.data(using: .utf8),
           let str  = try? JSONSerialization.jsonObject(
                with: data,
                options: [.fragmentsAllowed]
           ) as? String {
            return str
        }
        // Fallback: einfache Escapes manuell
        return raw
            .replacingOccurrences(of: "\\n", with: "\n")
            .replacingOccurrences(of: "\\\"", with: "\"")
            .replacingOccurrences(of: "\\u0026", with: "&")
    }

    /// Liest `<meta property="…" content="…">` aus HTML.
    private static func extractMeta(property: String, from html: String) -> String? {
        let escaped = NSRegularExpression.escapedPattern(for: property)
        let pattern = "<meta[^>]*?(?:property|name)=[\"']\(escaped)[\"'][^>]*?content=[\"']([^\"']+)[\"']"
        guard let regex = try? NSRegularExpression(pattern: pattern, options: .caseInsensitive),
              let match = regex.firstMatch(in: html, range: NSRange(html.startIndex..., in: html)),
              match.numberOfRanges >= 2,
              let range = Range(match.range(at: 1), in: html) else {
            return nil
        }
        return String(html[range])
    }

    // MARK: - HTTP-Helper

    private func requireToken() throws -> String {
        guard let token = try? KeychainService.shared.loadApifyToken(),
              !token.trimmingCharacters(in: .whitespaces).isEmpty else {
            throw ApifyError.notConfigured
        }
        return token
    }

    private func sendRequest(_ request: URLRequest) async throws -> (Data, URLResponse) {
        do {
            return try await session.data(for: request)
        } catch {
            throw ApifyError.network(error)
        }
    }

    private func sendDownload(_ request: URLRequest) async throws -> (URL, URLResponse) {
        do {
            return try await session.download(for: request)
        } catch {
            throw ApifyError.network(error)
        }
    }

    private static func ensureSuccess(response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else {
            throw ApifyError.invalidResponse(statusCode: -1, body: nil)
        }
        if http.statusCode == 401 { throw ApifyError.unauthorized }
        guard 200..<300 ~= http.statusCode else {
            let raw = String(data: data, encoding: .utf8) ?? ""
            let body: String? = raw.isEmpty ? "(0 Bytes)" : String(raw.prefix(500))
            throw ApifyError.invalidResponse(statusCode: http.statusCode, body: body)
        }
    }

    // MARK: - Normalisierung pro Apify-Plattform

    private static func normalizeInstagram(item: [String: Any]) -> ResolvedPost {
        let caption =
            string("caption",     in: item) ??
            string("description", in: item)
        let video =
            string("videoUrl", in: item)
        let thumb =
            string("displayUrl",   in: item) ??
            string("thumbnailUrl", in: item)
        let author =
            string("ownerUsername", in: item) ??
            string("ownerFullName", in: item)
        let duration = item["videoDuration"] as? Double

        // Falls's eindeutig ein Foto-Post ist, geben wir auch eine Bild-URL mit.
        let isPhoto = (item["type"] as? String).map { $0.lowercased().contains("image") } ?? false
        let imageURL = isPhoto ? string("displayUrl", in: item) : nil

        return ResolvedPost(
            platform: .instagram,
            title: nil,
            caption: caption,
            transcript: nil,
            author: author,
            videoURL: video.flatMap(URL.init(string:)),
            imageURL: imageURL.flatMap(URL.init(string:)),
            thumbnailURL: thumb.flatMap(URL.init(string:)),
            durationSeconds: duration
        )
    }

    /// happy_b/tiktok-video-scraper liefert die volle Caption im Feld
    /// `description` (manchmal mit Zutatenliste!) plus mehrere Download-URLs.
    private static func normalizeTikTok(item: [String: Any]) -> ResolvedPost {
        let caption =
            string("description", in: item) ??
            string("desc",        in: item) ??
            string("caption",     in: item)

        let author =
            string("authorNickname", in: item) ??
            string("authorUniqueId", in: item) ??
            string("authorName",     in: item) ??
            string("username",       in: item)

        // Reihenfolge: bevorzugt Download-URLs ohne Wasserzeichen, dann
        // mit, dann Play-URL, dann Page-URL (kein direkter Download).
        let videoURL =
            string("videoDownloadNoWatermarkUrl", in: item) ??
            string("videoDownloadUrl",            in: item) ??
            string("videoPlayUrl",                in: item) ??
            string("videoUrl",                    in: item)

        let cover =
            string("videoCoverUrl", in: item) ??
            string("coverUrl",      in: item) ??
            string("thumbnailUrl",  in: item)

        let durationMs = item["videoDurationMs"] as? Double
        let duration: Double? = durationMs.map { $0 / 1000.0 }
            ?? item["duration"] as? Double

        return ResolvedPost(
            platform: .tiktok,
            title: nil,
            caption: caption,
            transcript: nil,
            author: author,
            videoURL: videoURL.flatMap(URL.init(string:)),
            imageURL: nil,
            thumbnailURL: cover.flatMap(URL.init(string:)),
            durationSeconds: duration
        )
    }

    private static func normalizePinterest(item: [String: Any]) -> ResolvedPost {
        // ecomscrape-Format: `images_orig`, `images_736x`, etc. sind DICTS
        // mit einem `url`-Schlüssel (NICHT flache Strings).
        //
        // SEO-Felder (seo_title/seo_description) ignorieren wir bewusst –
        // das sind generische Marketing-Strings ("Cooking recipes,
        // Healthy recipes …"), nie das echte Rezept.
        let title =
            string("title",      in: item) ??
            string("grid_title", in: item)

        // Reihenfolge: echte User-Description → AI-generierter Alt-Text
        // (immerhin beschreibt der oft was auf dem Bild zu sehen ist).
        let description =
            string("description",                  in: item) ??
            string("closeup_unified_description",  in: item) ??
            string("seo_alt_text",                 in: item)

        let isVideo = (item["is_video"] as? Bool) ?? false

        // Höchste verfügbare Bild-Auflösung (zur Übergabe an Vision-API bei
        // textlosen Pins).
        let imageURL: String? =
            urlFromImageDict(item["images_orig"]) ??
            urlFromImageDict(item["images_736x"]) ??
            urlFromImageDict(item["images_564x"]) ??
            urlFromImageDict(item["images_474x"]) ??
            urlFromImageDict(item["images_236x"])

        // Video-URL kann in `videos.video_list.V_720P.url` o. ä. stehen
        let videoURL: String? = {
            guard isVideo, let videos = item["videos"] as? [String: Any],
                  let list = videos["video_list"] as? [String: Any] else { return nil }
            // bevorzugt höchste Auflösung
            for key in ["V_720P", "V_540P", "V_480P", "V_360P", "V_HLSV4_MOBILE"] {
                if let bucket = list[key] as? [String: Any],
                   let u = string("url", in: bucket) {
                    return u
                }
            }
            return nil
        }()

        let pinner = item["pinner"] as? [String: Any]
        let author =
            pinner.flatMap { string("username", in: $0) } ??
            pinner.flatMap { string("full_name", in: $0) }

        return ResolvedPost(
            platform: .pinterest,
            title: title,
            caption: description,
            transcript: nil,
            author: author,
            videoURL: videoURL.flatMap(URL.init(string:)),
            imageURL: imageURL.flatMap(URL.init(string:)),
            thumbnailURL: imageURL.flatMap(URL.init(string:)),
            durationSeconds: nil
        )
    }

    private static func urlFromImageDict(_ raw: Any?) -> String? {
        if let d = raw as? [String: Any], let url = string("url", in: d) { return url }
        if let s = raw as? String, !s.isEmpty { return s }
        return nil
    }

    // MARK: - Generische Helper

    private static func string(_ key: String, in dict: [String: Any]) -> String? {
        guard let raw = dict[key] as? String else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

// MARK: - String-Helfer

private extension String {
    var trimmedIsEmpty: Bool {
        trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }
    var trimmedOrSelf: String {
        trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
