//
//  LinkContentFetcher.swift
//  Scroll and Cook
//
//  Lädt eine URL und extrahiert Title, OpenGraph-Bild und sichtbaren Text.
//  Bewusst ohne externe Library: ein einfacher, robuster HTML-Stripper genügt
//  für die Vorverarbeitung, das eigentliche Strukturieren erledigt das LLM.
//

import Foundation

struct LinkContent: Sendable {
    var url: URL
    var title: String?
    var siteName: String?
    var imageURL: URL?
    var plainText: String
}

struct LinkContentFetcher: Sendable {
    /// Maximal-Länge des Plain-Texts, um Token-Kosten und Latenz im Zaum zu halten.
    private let maxPlainTextLength = 12_000

    func fetch(url: URL) async throws -> LinkContent {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue(
            "Mozilla/5.0 (Macintosh; Intel Mac OS X 13_0) AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Safari/605.1.15",
            forHTTPHeaderField: "User-Agent"
        )
        request.setValue("text/html,application/xhtml+xml", forHTTPHeaderField: "Accept")

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await URLSession.shared.data(for: request)
        } catch {
            throw APIError.linkUnreachable(url)
        }

        guard let http = response as? HTTPURLResponse, 200..<400 ~= http.statusCode else {
            throw APIError.linkUnreachable(url)
        }

        let html = String(data: data, encoding: .utf8)
            ?? String(data: data, encoding: .isoLatin1)
            ?? ""

        let title = Self.extractOGContent(html: html, property: "og:title")
            ?? Self.extractTitleTag(html: html)
        let siteName = Self.extractOGContent(html: html, property: "og:site_name")
        let imageURLString = Self.extractOGContent(html: html, property: "og:image")
        let imageURL = imageURLString.flatMap { resolve(relative: $0, base: url) }

        let body = Self.stripHTML(html: html, limit: maxPlainTextLength)

        return LinkContent(
            url: url,
            title: title,
            siteName: siteName,
            imageURL: imageURL,
            plainText: body
        )
    }

    private func resolve(relative: String, base: URL) -> URL? {
        if let absolute = URL(string: relative), absolute.scheme != nil {
            return absolute
        }
        return URL(string: relative, relativeTo: base)?.absoluteURL
    }

    // MARK: - HTML-Helfer

    private static func extractOGContent(html: String, property: String) -> String? {
        let patterns = [
            "<meta[^>]+property=[\"']\(property)[\"'][^>]+content=[\"']([^\"']+)[\"']",
            "<meta[^>]+content=[\"']([^\"']+)[\"'][^>]+property=[\"']\(property)[\"']",
            "<meta[^>]+name=[\"']\(property)[\"'][^>]+content=[\"']([^\"']+)[\"']"
        ]
        for pattern in patterns {
            if let match = firstCapture(in: html, pattern: pattern) {
                return decodeHTMLEntities(match)
            }
        }
        return nil
    }

    private static func extractTitleTag(html: String) -> String? {
        firstCapture(in: html, pattern: "<title[^>]*>([\\s\\S]*?)</title>")
            .map { decodeHTMLEntities($0).trimmingCharacters(in: .whitespacesAndNewlines) }
    }

    private static func firstCapture(in text: String, pattern: String) -> String? {
        guard let regex = try? NSRegularExpression(
            pattern: pattern,
            options: [.caseInsensitive]
        ) else {
            return nil
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: range),
              match.numberOfRanges > 1,
              let captureRange = Range(match.range(at: 1), in: text) else {
            return nil
        }
        return String(text[captureRange])
    }

    private static func stripHTML(html: String, limit: Int) -> String {
        var cleaned = html

        let removalPatterns = [
            "<script[\\s\\S]*?</script>",
            "<style[\\s\\S]*?</style>",
            "<noscript[\\s\\S]*?</noscript>",
            "<svg[\\s\\S]*?</svg>"
        ]
        for pattern in removalPatterns {
            cleaned = cleaned.replacingOccurrences(
                of: pattern,
                with: " ",
                options: [.regularExpression, .caseInsensitive]
            )
        }

        cleaned = cleaned.replacingOccurrences(
            of: "<[^>]+>",
            with: " ",
            options: .regularExpression
        )

        cleaned = decodeHTMLEntities(cleaned)

        cleaned = cleaned.replacingOccurrences(
            of: "\\s+",
            with: " ",
            options: .regularExpression
        )
        .trimmingCharacters(in: .whitespacesAndNewlines)

        if cleaned.count > limit {
            return String(cleaned.prefix(limit))
        }
        return cleaned
    }

    private static func decodeHTMLEntities(_ string: String) -> String {
        var result = string
        let replacements: [(String, String)] = [
            ("&amp;", "&"),
            ("&lt;", "<"),
            ("&gt;", ">"),
            ("&quot;", "\""),
            ("&#39;", "'"),
            ("&apos;", "'"),
            ("&nbsp;", " "),
            ("&auml;", "ä"),
            ("&ouml;", "ö"),
            ("&uuml;", "ü"),
            ("&Auml;", "Ä"),
            ("&Ouml;", "Ö"),
            ("&Uuml;", "Ü"),
            ("&szlig;", "ß")
        ]
        for (entity, replacement) in replacements {
            result = result.replacingOccurrences(of: entity, with: replacement)
        }
        if let regex = try? NSRegularExpression(pattern: "&#(\\d+);") {
            let range = NSRange(result.startIndex..<result.endIndex, in: result)
            let matches = regex.matches(in: result, options: [], range: range).reversed()
            for match in matches {
                guard match.numberOfRanges > 1,
                      let captureRange = Range(match.range(at: 1), in: result),
                      let fullRange = Range(match.range, in: result),
                      let code = UInt32(result[captureRange]),
                      let scalar = Unicode.Scalar(code) else {
                    continue
                }
                result.replaceSubrange(fullRange, with: String(Character(scalar)))
            }
        }
        return result
    }
}
