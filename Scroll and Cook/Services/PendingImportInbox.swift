//
//  PendingImportInbox.swift
//  Scroll and Cook
//
//  Gemeinsamer "Postkasten" zwischen Share-Extension und Haupt-App.
//  Liegt in der App-Group-Container-Sandbox, sodass beide Targets dieselben
//  Dateien sehen.
//
//  WICHTIG: Diese Datei existiert als IDENTISCHE Kopie auch in
//  `ShareExtension/PendingImportInbox.swift`. Wenn du hier etwas änderst,
//  bitte dort genauso anpassen, sonst geraten die Codable-Formate
//  auseinander.
//

import Foundation

enum AppGroup {
    static let identifier = "group.com.sparetimeprojects.scrollandcook"
}

struct PendingImportItem: Codable, Identifiable, Sendable {
    enum Kind: String, Codable, Sendable {
        case url
        case text
        case image
        case video
    }

    let id: UUID
    let createdAt: Date
    let kind: Kind
    let url: String?
    let text: String?
    let mediaFilename: String?
    let originalFilename: String?

    init(
        id: UUID = UUID(),
        createdAt: Date = Date(),
        kind: Kind,
        url: String? = nil,
        text: String? = nil,
        mediaFilename: String? = nil,
        originalFilename: String? = nil
    ) {
        self.id = id
        self.createdAt = createdAt
        self.kind = kind
        self.url = url
        self.text = text
        self.mediaFilename = mediaFilename
        self.originalFilename = originalFilename
    }
}

enum PendingImportInbox {
    enum InboxError: Error {
        case noContainer
    }

    static var inboxURL: URL? {
        guard let container = FileManager.default.containerURL(
            forSecurityApplicationGroupIdentifier: AppGroup.identifier
        ) else {
            return nil
        }
        let inbox = container.appendingPathComponent("Inbox", isDirectory: true)
        if !FileManager.default.fileExists(atPath: inbox.path) {
            try? FileManager.default.createDirectory(
                at: inbox,
                withIntermediateDirectories: true
            )
        }
        return inbox
    }

    @discardableResult
    static func append(_ item: PendingImportItem) throws -> URL {
        guard let inbox = inboxURL else { throw InboxError.noContainer }

        // Gleiche URL nicht doppelt ablegen (Safari liefert oft URL + Text).
        if item.kind == .url,
           let urlString = normalizedURLString(item.url),
           let existing = list().first(where: {
               $0.kind == .url && normalizedURLString($0.url) == urlString
           }) {
            return inbox.appendingPathComponent("\(existing.id.uuidString).json")
        }

        let url = inbox.appendingPathComponent("\(item.id.uuidString).json")
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(item)
        try data.write(to: url, options: .atomic)
        return url
    }

    private static func normalizedURLString(_ raw: String?) -> String? {
        guard let raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func saveMediaFromData(_ data: Data, suggestedExtension: String) throws -> String {
        guard let inbox = inboxURL else { throw InboxError.noContainer }
        let filename = "\(UUID().uuidString).\(suggestedExtension)"
        let url = inbox.appendingPathComponent(filename)
        try data.write(to: url, options: .atomic)
        return filename
    }

    static func saveMediaFromURL(_ source: URL) throws -> String {
        guard let inbox = inboxURL else { throw InboxError.noContainer }
        let ext = source.pathExtension.isEmpty ? "dat" : source.pathExtension
        let filename = "\(UUID().uuidString).\(ext)"
        let dest = inbox.appendingPathComponent(filename)
        if FileManager.default.fileExists(atPath: dest.path) {
            try FileManager.default.removeItem(at: dest)
        }
        try FileManager.default.copyItem(at: source, to: dest)
        return filename
    }

    static func list() -> [PendingImportItem] {
        guard let inbox = inboxURL,
              let contents = try? FileManager.default.contentsOfDirectory(
                at: inbox,
                includingPropertiesForKeys: nil
              ) else {
            return []
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let items: [PendingImportItem] = contents
            .filter { $0.pathExtension == "json" }
            .compactMap { url in
                guard let data = try? Data(contentsOf: url) else { return nil }
                return try? decoder.decode(PendingImportItem.self, from: data)
            }
        return items.sorted { $0.createdAt < $1.createdAt }
    }

    static func mediaURL(for item: PendingImportItem) -> URL? {
        guard let inbox = inboxURL, let filename = item.mediaFilename else { return nil }
        return inbox.appendingPathComponent(filename)
    }

    static func remove(_ item: PendingImportItem) {
        guard let inbox = inboxURL else { return }
        let json = inbox.appendingPathComponent("\(item.id.uuidString).json")
        try? FileManager.default.removeItem(at: json)
        if let media = item.mediaFilename {
            try? FileManager.default.removeItem(at: inbox.appendingPathComponent(media))
        }
    }
}
