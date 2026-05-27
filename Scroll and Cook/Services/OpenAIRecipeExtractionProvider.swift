//
//  OpenAIRecipeExtractionProvider.swift
//  Scroll and Cook
//
//  Konkrete Implementierung des RecipeExtractionProvider für die OpenAI
//  Chat-Completions-API mit JSON-Mode plus Whisper für Audio-Eingaben.
//

import Foundation

struct OpenAIRecipeExtractionProvider: RecipeExtractionProvider {
    private let chatEndpoint = URL(string: "https://api.openai.com/v1/chat/completions")!
    private let audioEndpoint = URL(string: "https://api.openai.com/v1/audio/transcriptions")!
    private let chatModel: String
    private let visionModel: String
    private let whisperModel: String
    private let session: URLSession
    private let linkFetcher = LinkContentFetcher()

    init(
        chatModel: String = "gpt-4o-mini",
        visionModel: String = "gpt-4o-mini",
        whisperModel: String = "whisper-1",
        session: URLSession = .shared
    ) {
        self.chatModel = chatModel
        self.visionModel = visionModel
        self.whisperModel = whisperModel
        self.session = session
    }

    // MARK: - Public

    func extractRecipe(from payload: RecipeExtractionPayload) async throws -> ExtractedRecipeDTO {
        let apiKey = try requireAPIKey()
        let prepared = try await prepare(payload: payload, apiKey: apiKey)

        let contentParts = prepared.contentParts
        guard !contentParts.isEmpty else { throw APIError.emptyContent }

        let modelToUse = prepared.hasImage ? visionModel : chatModel

        let body = ChatRequestBody(
            model: modelToUse,
            response_format: .init(type: "json_object"),
            messages: [
                .text(role: "system", text: Self.recipeParserPrompt),
                .multipart(role: "user", parts: contentParts)
            ],
            temperature: 0.2
        )

        let request = try makeJSONRequest(url: chatEndpoint, body: body, apiKey: apiKey)
        let (data, response) = try await sendRequest(request)
        try Self.ensureSuccess(response: response, data: data)

        let chatResponse: ChatResponseBody
        do {
            chatResponse = try JSONDecoder().decode(ChatResponseBody.self, from: data)
        } catch {
            throw APIError.decoding(error)
        }

        guard let jsonContent = chatResponse.choices.first?.message.content,
              let jsonData = jsonContent.data(using: .utf8) else {
            throw APIError.emptyContent
        }

        do {
            return try JSONDecoder().decode(ExtractedRecipeDTO.self, from: jsonData)
        } catch {
            throw APIError.decoding(error)
        }
    }

    func applyVoiceEdit(
        to current: ExtractedRecipeDTO,
        audioData: Data,
        audioFileExtension: String
    ) async throws -> ExtractedRecipeDTO {
        let apiKey = try requireAPIKey()
        let transcript = try await transcribe(
            audioData: audioData,
            fileExtension: audioFileExtension,
            apiKey: apiKey
        ).trimmingCharacters(in: .whitespacesAndNewlines)

        guard !transcript.isEmpty else { throw APIError.emptyContent }

        let currentJSON = try jsonString(of: current)

        let body = ChatRequestBody(
            model: chatModel,
            response_format: .init(type: "json_object"),
            messages: [
                .text(role: "system", text: Self.voiceEditPrompt),
                .text(role: "user", text: "Aktuelles Rezept (JSON):\n\(currentJSON)"),
                .text(role: "user", text: "Sprach-Anweisung des Nutzers (Transkript):\n\"\(transcript)\"")
            ],
            temperature: 0.2
        )

        let request = try makeJSONRequest(url: chatEndpoint, body: body, apiKey: apiKey)
        let (data, response) = try await sendRequest(request)
        try Self.ensureSuccess(response: response, data: data)

        let chatResponse: ChatResponseBody
        do {
            chatResponse = try JSONDecoder().decode(ChatResponseBody.self, from: data)
        } catch { throw APIError.decoding(error) }

        guard let jsonContent = chatResponse.choices.first?.message.content,
              let jsonData = jsonContent.data(using: .utf8) else {
            throw APIError.emptyContent
        }

        do {
            return try JSONDecoder().decode(ExtractedRecipeDTO.self, from: jsonData)
        } catch { throw APIError.decoding(error) }
    }

    private func jsonString(of dto: ExtractedRecipeDTO) throws -> String {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        let data = try encoder.encode(dto)
        return String(data: data, encoding: .utf8) ?? "{}"
    }

    func testConnection() async throws {
        let apiKey = try requireAPIKey()
        let body = ChatRequestBody(
            model: chatModel,
            response_format: nil,
            messages: [.text(role: "user", text: "ping")],
            temperature: 0
        )
        let request = try makeJSONRequest(url: chatEndpoint, body: body, apiKey: apiKey)
        let (data, response) = try await sendRequest(request)
        try Self.ensureSuccess(response: response, data: data)
    }

    // MARK: - Vorbereitung der Eingaben

    private struct PreparedInput {
        var contentParts: [ContentPart]
        var hasImage: Bool
    }

    private func prepare(payload: RecipeExtractionPayload, apiKey: String) async throws -> PreparedInput {
        var parts: [ContentPart] = []
        var hasImage = false

        switch payload.inputType {
        case .url:
            if let urlString = payload.sourceURL, let url = URL(string: urlString) {
                parts.append(.text("Quelle: \(url.absoluteString)"))
                let content = try await linkFetcher.fetch(url: url)
                if let title = content.title { parts.append(.text("Titel der Seite: \(title)")) }
                if let site = content.siteName { parts.append(.text("Website: \(site)")) }
                if let image = content.imageURL {
                    parts.append(.text("Vorschau-Bild: \(image.absoluteString)"))
                }
                if !content.plainText.isEmpty {
                    parts.append(.text("Seiteninhalt:\n\(content.plainText)"))
                }
            }

        case .text:
            if let text = payload.text, !text.isEmpty {
                parts.append(.text("Text:\n\(text)"))
            }

        case .image:
            if let image = payload.imageData {
                parts.append(.text(
                    "Du erhältst ein Foto oder einen Screenshot eines Rezepts. " +
                    "Extrahiere alle erkennbaren Zutaten und Schritte."
                ))
                if let extra = payload.additionalContext, !extra.isEmpty {
                    parts.append(.text("Zusatztext:\n\(extra)"))
                }
                parts.append(.imageBase64(image, mimeType: "image/jpeg", detail: .high))
                hasImage = true
            }

        case .audio:
            if let audio = payload.audioData {
                let transcript = try await transcribe(
                    audioData: audio,
                    fileExtension: payload.audioFileExtension ?? "m4a",
                    apiKey: apiKey
                )
                parts.append(.text(
                    "Du erhältst die Transkription einer Sprachnachricht, " +
                    "in der ein Rezept beschrieben wird. Extrahiere daraus die Zutaten und Schritte."
                ))
                parts.append(.text("Transkript:\n\(transcript)"))
                if let extra = payload.additionalContext, !extra.isEmpty {
                    parts.append(.text("Zusatztext:\n\(extra)"))
                }
            }

        case .video:
            if let videoURL = payload.videoURL {
                parts.append(.text(
                    "Du erhältst einen Link zu einem Video. Das eigentliche Video kannst du " +
                    "nicht abspielen – nutze ausschließlich den Link selbst sowie den vom Nutzer " +
                    "ergänzten Zusatztext (z. B. Caption oder Beschreibung), um das Rezept bestmöglich zu rekonstruieren."
                ))
                parts.append(.text("Video-Link: \(videoURL)"))
            }
            if let extra = payload.additionalContext, !extra.isEmpty {
                parts.append(.text("Zusatztext:\n\(extra)"))
            }

        case .videoFile:
            // Audio transkribieren (sofern vorhanden) und Frames als Vision-
            // Bilder anhängen. Modell bekommt also Audio-Text + Standbilder.
            parts.append(.text(
                "Du erhältst Material aus einem Koch-Video (z. B. ein gespeichertes " +
                "Instagram-Reel oder TikTok). Du bekommst die Tonspur als Transkript " +
                "und einige Standbilder aus dem Video. Rekonstruiere daraus das vollständige Rezept."
            ))
            if let audio = payload.audioData {
                let transcript = try await transcribe(
                    audioData: audio,
                    fileExtension: payload.audioFileExtension ?? "m4a",
                    apiKey: apiKey
                )
                if !transcript.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    parts.append(.text("Audio-Transkript:\n\(transcript)"))
                }
            }
            if let extra = payload.additionalContext, !extra.isEmpty {
                parts.append(.text("Caption / Beschreibung:\n\(extra)"))
            }
            if let urlString = payload.sourceURL {
                parts.append(.text("Quell-Link: \(urlString)"))
            }
            if let frames = payload.imageFrames, !frames.isEmpty {
                parts.append(.text("Folgend \(frames.count) Standbilder aus dem Video:"))
                for frame in frames {
                    parts.append(.imageBase64(frame, mimeType: "image/jpeg", detail: .low))
                }
                hasImage = true
            }

        case .pdf:
            parts.append(.text(
                "Du erhältst Material aus einer PDF-Datei mit einem Rezept (z. B. ein Webseiten-Druck, " +
                "eine eingescannte Kochbuchseite oder ein geteiltes Dokument). Nutze sowohl den extrahierten " +
                "Text als auch die ggf. mitgesendeten Seiten-Snapshots, um das Rezept vollständig zu rekonstruieren."
            ))
            if let text = payload.text, !text.isEmpty {
                parts.append(.text("PDF-Text:\n\(text)"))
            }
            if let extra = payload.additionalContext, !extra.isEmpty {
                parts.append(.text("Zusatztext / Dateiname:\n\(extra)"))
            }
            if let frames = payload.imageFrames, !frames.isEmpty {
                parts.append(.text("Folgend \(frames.count) Seiten-Snapshots der PDF:"))
                for frame in frames {
                    parts.append(.imageBase64(frame, mimeType: "image/jpeg", detail: .high))
                }
                hasImage = true
            }

        case .mixed:
            if let text = payload.text, !text.isEmpty {
                parts.append(.text("Text:\n\(text)"))
            }
            if let urlString = payload.sourceURL {
                parts.append(.text("Quelle: \(urlString)"))
            }
            if let extra = payload.additionalContext, !extra.isEmpty {
                parts.append(.text("Zusatztext:\n\(extra)"))
            }
            if let image = payload.imageData {
                parts.append(.imageBase64(image, mimeType: "image/jpeg", detail: .high))
                hasImage = true
            }
            if let frames = payload.imageFrames, !frames.isEmpty {
                for frame in frames {
                    parts.append(.imageBase64(frame, mimeType: "image/jpeg", detail: .high))
                }
                hasImage = true
            }
        }

        return PreparedInput(contentParts: parts, hasImage: hasImage)
    }

    // MARK: - Whisper-Transkription

    private func transcribe(audioData: Data, fileExtension: String, apiKey: String) async throws -> String {
        let boundary = "Boundary-\(UUID().uuidString)"
        var request = URLRequest(url: audioEndpoint, timeoutInterval: 120)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("multipart/form-data; boundary=\(boundary)", forHTTPHeaderField: "Content-Type")

        var body = Data()
        func appendField(name: String, value: String) {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(name)\"\r\n\r\n".data(using: .utf8)!)
            body.append("\(value)\r\n".data(using: .utf8)!)
        }
        func appendFile(name: String, filename: String, mimeType: String, data: Data) {
            body.append("--\(boundary)\r\n".data(using: .utf8)!)
            body.append("Content-Disposition: form-data; name=\"\(name)\"; filename=\"\(filename)\"\r\n".data(using: .utf8)!)
            body.append("Content-Type: \(mimeType)\r\n\r\n".data(using: .utf8)!)
            body.append(data)
            body.append("\r\n".data(using: .utf8)!)
        }

        appendField(name: "model", value: whisperModel)
        appendField(name: "language", value: "de")
        appendField(name: "response_format", value: "json")
        appendFile(
            name: "file",
            filename: "audio.\(fileExtension)",
            mimeType: mimeType(for: fileExtension),
            data: audioData
        )
        body.append("--\(boundary)--\r\n".data(using: .utf8)!)
        request.httpBody = body

        let (data, response) = try await sendRequest(request)
        try Self.ensureSuccess(response: response, data: data)

        struct WhisperResponse: Decodable { let text: String }
        do {
            return try JSONDecoder().decode(WhisperResponse.self, from: data).text
        } catch {
            throw APIError.decoding(error)
        }
    }

    private func mimeType(for fileExtension: String) -> String {
        switch fileExtension.lowercased() {
        case "mp3": return "audio/mpeg"
        case "m4a": return "audio/m4a"
        case "wav": return "audio/wav"
        case "mp4": return "audio/mp4"
        case "webm": return "audio/webm"
        case "flac": return "audio/flac"
        case "ogg", "oga": return "audio/ogg"
        default: return "application/octet-stream"
        }
    }

    // MARK: - Helpers

    private func requireAPIKey() throws -> String {
        guard let key = try? KeychainService.shared.loadAPIKey(),
              !key.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw APIError.missingAPIKey
        }
        return key
    }

    private func makeJSONRequest(url: URL, body: ChatRequestBody, apiKey: String) throws -> URLRequest {
        var request = URLRequest(url: url, timeoutInterval: 120)
        request.httpMethod = "POST"
        request.setValue("Bearer \(apiKey)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
        let encoder = JSONEncoder()
        request.httpBody = try encoder.encode(body)
        return request
    }

    private func sendRequest(_ request: URLRequest) async throws -> (Data, URLResponse) {
        do {
            return try await session.data(for: request)
        } catch {
            throw APIError.network(error)
        }
    }

    private static func ensureSuccess(response: URLResponse, data: Data) throws {
        guard let http = response as? HTTPURLResponse else {
            throw APIError.invalidResponse(statusCode: -1, body: nil)
        }
        guard 200..<300 ~= http.statusCode else {
            let body = String(data: data, encoding: .utf8)
            throw APIError.invalidResponse(statusCode: http.statusCode, body: body)
        }
    }

    // MARK: - System-Prompt

    private static let recipeParserPrompt = """
    Du bist ein präziser Rezept-Parser.
    Extrahiere aus dem übergebenen Inhalt ein vollständiges Kochrezept.
    Der Inhalt kann ein Link, Social-Media-Post, Pinterest-Post, Bild, Video, Screenshot, Text oder eine Sprachnachricht sein.
    Gib ausschließlich valides JSON zurück.
    Struktur:
    {
      "title": string,
      "summary": string | null,
      "servings": number | null,
      "prepTimeMinutes": number | null,
      "cookTimeMinutes": number | null,
      "totalTimeMinutes": number | null,
      "ingredients": [
        {
          "amount": string | null,
          "unit": string | null,
          "name": string,
          "note": string | null
        }
      ],
      "steps": [
        {
          "text": string,
          "durationMinutes": number | null
        }
      ],
      "notes": string | null,
      "tags": [string],
      "imageSuggestion": string | null
    }
    Regeln:
    - Keine erfundenen Zutaten.
    - Fehlende Mengen als null setzen.
    - Kurze, klare Schrittanweisungen.
    - Sprache: Deutsch.
    - Titel schön und kochbuchtauglich formulieren.
    - Wenn das Rezept unvollständig ist, bestmöglich strukturieren und fehlende Felder mit null füllen.
    - Wenn im Inhalt eine Bild-URL vorhanden ist, gib sie in "imageSuggestion" zurück.
    - Schreibe die summary liebevoll und einladend, max. 2-3 Sätze. Bei Video- und Social-Media-Quellen darf die Beschreibung ruhig etwas ausführlicher und atmosphärischer werden (Wer hat es gekocht? Welche Stimmung? Wozu passt es?).
    - Schritte freundlich, klar und nicht zu knapp – lieber „Den Knoblauch fein hacken und in heißer Butter goldgelb anbraten" als „Knoblauch anbraten".
    - Tags sind klein, kurz, prägnant und auf Deutsch (z. B. "italienisch", "schnell", "vegetarisch").
    """

    private static let voiceEditPrompt = """
    Du bist ein präziser Rezept-Editor.
    Du bekommst ein bestehendes Rezept als JSON sowie eine Sprach-Anweisung des Nutzers, die beschreibt, was geändert werden soll.
    Gib das aktualisierte Rezept als gleichstrukturiertes JSON zurück (selbe Struktur, alle Felder vorhanden).
    Regeln:
    - Nur das ändern, was die Anweisung sagt – alles andere unverändert lassen.
    - Mengen, Titel, Notizen und Tags dürfen geändert werden, wenn der Nutzer es so beschreibt.
    - Neue Zutaten oder neue Schritte einfügen ist erlaubt.
    - Sprache: Deutsch.
    - Antwort: AUSSCHLIESSLICH valides JSON, gleicher Schema-Aufbau wie das Eingabe-JSON.
    """
}

// MARK: - Multimodale Message-Inhalte

/// Detail-Level für Vision-Bilder (kontrolliert Tokenkosten).
fileprivate enum VisionDetail: String {
    case low
    case high
    case auto
}

/// Ein einzelner Teil einer User-Message (Text oder Bild).
fileprivate enum ContentPart {
    case text(String)
    case imageBase64(Data, mimeType: String, detail: VisionDetail)
}

fileprivate enum MessageContent: Encodable {
    case text(String)
    case parts([ContentPart])

    func encode(to encoder: Encoder) throws {
        switch self {
        case .text(let value):
            var container = encoder.singleValueContainer()
            try container.encode(value)
        case .parts(let parts):
            var container = encoder.unkeyedContainer()
            for part in parts {
                switch part {
                case .text(let text):
                    try container.encode(TextPart(type: "text", text: text))
                case .imageBase64(let data, let mimeType, let detail):
                    let dataURL = "data:\(mimeType);base64,\(data.base64EncodedString())"
                    try container.encode(ImageURLPart(
                        type: "image_url",
                        image_url: ImageURLPart.ImageURL(url: dataURL, detail: detail.rawValue)
                    ))
                }
            }
        }
    }

    private struct TextPart: Encodable {
        let type: String
        let text: String
    }

    private struct ImageURLPart: Encodable {
        struct ImageURL: Encodable {
            let url: String
            let detail: String
        }
        let type: String
        let image_url: ImageURL
    }
}

fileprivate struct ChatMessage: Encodable {
    let role: String
    let content: MessageContent

    static func text(role: String, text: String) -> ChatMessage {
        ChatMessage(role: role, content: .text(text))
    }

    static func multipart(role: String, parts: [ContentPart]) -> ChatMessage {
        // Wenn nur Text vorhanden ist, schicken wir der API einen einfachen
        // String – einige Modelle mögen reine Multipart-Content-Arrays mit
        // ausschließlich Text-Parts weniger.
        if parts.allSatisfy({
            if case .text = $0 { return true } else { return false }
        }) {
            let combined = parts.compactMap {
                if case .text(let t) = $0 { return t } else { return nil }
            }.joined(separator: "\n\n")
            return ChatMessage(role: role, content: .text(combined))
        }
        return ChatMessage(role: role, content: .parts(parts))
    }
}

fileprivate struct ChatRequestBody: Encodable {
    struct ResponseFormat: Encodable {
        let type: String
    }
    let model: String
    let response_format: ResponseFormat?
    let messages: [ChatMessage]
    let temperature: Double
}

fileprivate struct ChatResponseBody: Decodable {
    struct Choice: Decodable {
        struct Message: Decodable {
            let content: String
        }
        let message: Message
    }
    let choices: [Choice]
}
