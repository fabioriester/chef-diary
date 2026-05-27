//
//  InboxWatcher.swift
//  Scroll and Cook
//
//  ObservableObject auf App-Ebene. Übernimmt die komplette Verarbeitung von
//  Items aus der Share-Extension-Inbox: holt sich neue Items, schickt sie
//  durch die Extraktions-Pipeline (Apify / OpenAI), und legt am Ende ein
//  „fertiges DTO" zur Anzeige in einem Preview-Sheet bereit.
//
//  Wichtig: die Verarbeitung läuft NICHT modal in einem Sheet. Stattdessen
//  zeigt die App während des Ladens nur eine kleine Pille oben rechts an –
//  der Nutzer kann derweil ganz normal weiter in Kochbüchern stöbern.
//
//  Anti-Loop-Strategie: das Item wird BEIM START der Verarbeitung sofort aus
//  der Inbox gelöscht. So kann ein versehentliches `refresh()` (z. B. weil
//  SwiftUI's Sheet beim Öffnen unerwartet `onDisappear` triggert) das gleiche
//  Item nicht ein zweites Mal aufnehmen. Das laufende Item lebt nur noch im
//  In-Memory-State (`activeItem`) – auch beim Fehler ist es weg, der Nutzer
//  müsste einmal neu teilen statt in einer Endlos-Schleife festzuhängen.
//

import Foundation
import Combine
import UIKit

@MainActor
final class InboxWatcher: ObservableObject {
    @Published var isProcessing: Bool = false
    @Published var statusMessage: String = ""
    @Published var errorMessage: String?
    @Published var pendingPreview: ReadyImportPreview?

    /// Share-Import nur mit aktivem Premium-Abo / Trial.
    var isPremiumUnlocked = false

    /// Das gerade in Bearbeitung befindliche Item – nur im RAM, nicht mehr
    /// auf Disk. Für Retry-Funktion und Logging.
    private var activeItem: PendingImportItem?

    private let provider: RecipeExtractionProvider = OpenAIRecipeExtractionProvider()
    private var processingTask: Task<Void, Never>?
    private var refreshTask: Task<Void, Never>?

    /// Wird vom App-Lifecycle (Foreground, onOpenURL) gerufen. Mehrere
    /// Aufrufe kurz hintereinander (onAppear + scenePhase + onOpenURL) werden
    /// zu einem gebündelt.
    func refresh() {
        refreshTask?.cancel()
        refreshTask = Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(250))
            guard !Task.isCancelled else { return }
            performRefresh()
        }
    }

    private func performRefresh() {
        guard isPremiumUnlocked else { return }

        guard !isProcessing,
              pendingPreview == nil,
              errorMessage == nil,
              activeItem == nil
        else { return }

        guard let next = PendingImportInbox.list().first else { return }
        startProcessing(item: next)
    }

    /// Wird vom Preview-Sheet beim Schließen aufgerufen. Setzt nur den
    /// In-Memory-State zurück und holt – falls vorhanden – das nächste Item.
    func acknowledgePreview() {
        pendingPreview = nil
        activeItem = nil
        refresh()
    }

    /// Wird vom Fehler-Banner gerufen: aktuelle Sitzung verwerfen.
    func skipCurrent() {
        processingTask?.cancel()
        processingTask = nil
        activeItem = nil
        errorMessage = nil
        isProcessing = false
        refresh()
    }

    /// Wird vom Lade-Banner gerufen: aktuellen Import abbrechen.
    func cancelCurrent() {
        processingTask?.cancel()
        processingTask = nil
        activeItem = nil
        isProcessing = false
        statusMessage = ""
    }

    /// Letzten Fehler erneut versuchen – das Item ist allerdings schon aus
    /// der Inbox raus, also bleibt das in dieser Variante eine reine
    /// „Banner verwerfen"-Aktion.
    func dismissError() {
        errorMessage = nil
        activeItem = nil
        refresh()
    }

    // MARK: - Verarbeitung

    private func startProcessing(item: PendingImportItem) {
        PendingImportInbox.remove(item)
        purgeDuplicateURLItems(matching: item)

        activeItem = item
        isProcessing = true
        errorMessage = nil
        statusMessage = initialMessage(for: item)

        processingTask?.cancel()
        let captured = item
        processingTask = Task { [weak self] in
            guard let self else { return }
            do {
                let (payload, cover) = try await self.buildPayloadAndCover(for: captured)
                try Task.checkCancellation()
                await MainActor.run {
                    self.statusMessage = self.runMessage(for: captured)
                }
                let dto = try await self.provider.extractRecipe(from: payload)
                try Task.checkCancellation()

                // Wenn kein direkter Cover-Kandidat reinkommt, das DTO aber
                // eine Bild-URL vorschlägt → die noch nachladen.
                var finalCover = cover
                if finalCover == nil,
                   let suggestion = dto.imageSuggestion,
                   let url = URL(string: suggestion),
                   let scheme = url.scheme?.lowercased(),
                   scheme == "http" || scheme == "https",
                   let (data, _) = try? await URLSession.shared.data(from: url) {
                    finalCover = data
                }

                try Task.checkCancellation()
                await MainActor.run {
                    self.pendingPreview = ReadyImportPreview(
                        dto: dto,
                        sourceURL: captured.url.flatMap(URL.init(string:)),
                        sourceType: captured.kind.rawValue
                    )
                    // coverImageData separat über die `ReadyImportPreview`-
                    // Property gesetzt, weil Init mit großen Data weh tut.
                    self.pendingPreview?.coverImageData = finalCover
                    self.isProcessing = false
                    self.statusMessage = ""
                }
            } catch is CancellationError {
                await MainActor.run {
                    self.isProcessing = false
                    self.statusMessage = ""
                    self.activeItem = nil
                }
            } catch {
                let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
                await MainActor.run {
                    self.errorMessage = message
                    self.isProcessing = false
                    self.statusMessage = ""
                    // activeItem auf nil lassen wir hier bewusst: der Nutzer
                    // sieht den Fehler im Banner, kann ihn weg-wischen und
                    // den Share notfalls neu auslösen. Kein automatisches
                    // Retry → kein Loop.
                    self.activeItem = nil
                }
            }
        }
    }

    /// Entfernt weitere Inbox-Einträge mit derselben URL (Legacy-Doppelte).
    private func purgeDuplicateURLItems(matching item: PendingImportItem) {
        guard item.kind == .url,
              let url = item.url?.trimmingCharacters(in: .whitespacesAndNewlines),
              !url.isEmpty
        else { return }

        for duplicate in PendingImportInbox.list() {
            guard duplicate.kind == .url,
                  duplicate.url?.trimmingCharacters(in: .whitespacesAndNewlines) == url
            else { continue }
            PendingImportInbox.remove(duplicate)
        }
    }

    private func initialMessage(for item: PendingImportItem) -> String {
        switch item.kind {
        case .url:
            if let urlStr = item.url, let url = URL(string: urlStr),
               let platform = ApifyPlatform.detect(url) {
                return AppLocalization.format("inbox.fetchPlatform %@", platform.displayName)
            }
            return AppLocalization.string("inbox.loadWebsite")
        case .text:  return AppLocalization.string("inbox.readText")
        case .image: return AppLocalization.string("inbox.analyzeImage")
        case .video: return AppLocalization.string("inbox.prepareVideo")
        }
    }

    private func runMessage(for item: PendingImportItem) -> String {
        switch item.kind {
        case .url, .text: return AppLocalization.string("inbox.buildRecipe")
        case .image:      return AppLocalization.string("inbox.readImage")
        case .video:      return AppLocalization.string("inbox.processAV")
        }
    }

    // MARK: - Payload-Aufbau (analog zu ImportView)

    private nonisolated func buildPayloadAndCover(
        for item: PendingImportItem
    ) async throws -> (RecipeExtractionPayload, Data?) {
        switch item.kind {
        case .url:
            guard let urlString = item.url, let url = URL(string: urlString) else {
                throw URLError(.badURL)
            }
            if ApifyPlatform.detect(url) != nil {
                return try await buildPayloadViaApify(url: url)
            }
            return (RecipeExtractionPayload(inputType: .url, sourceURL: urlString), nil)

        case .text:
            return (RecipeExtractionPayload(inputType: .text, text: item.text ?? ""), nil)

        case .image:
            guard let mediaURL = PendingImportInbox.mediaURL(for: item),
                  let data = try? Data(contentsOf: mediaURL) else {
                throw URLError(.cannotOpenFile)
            }
            return (RecipeExtractionPayload(inputType: .image, imageData: data), data)

        case .video:
            guard let mediaURL = PendingImportInbox.mediaURL(for: item) else {
                throw URLError(.fileDoesNotExist)
            }
            let extraction = try await VideoMediaExtractor().extract(from: mediaURL)
            let payload = RecipeExtractionPayload(
                inputType: .videoFile,
                imageFrames: extraction.frames.isEmpty ? nil : extraction.frames,
                audioData: extraction.audioData,
                audioFileExtension: extraction.audioFileExtension
            )
            return (payload, extraction.coverFrame ?? extraction.frames.first)
        }
    }

    private nonisolated func buildPayloadViaApify(url: URL) async throws -> (RecipeExtractionPayload, Data?) {
        let apify = ApifyClient()
        let resolved = try await apify.resolve(from: url)
        let combined = resolved.combinedText
        let extra    = combined.isEmpty ? nil : combined

        var cover: Data? = nil
        if let thumb = resolved.thumbnailURL,
           let (data, _) = try? await URLSession.shared.data(from: thumb) {
            cover = data
        }

        switch resolved.extractionStrategy {
        case .textOnly:
            let payload = RecipeExtractionPayload(
                inputType: .text,
                text: combined,
                additionalContext: "Quelle: \(resolved.platform.displayName)"
            )
            return (payload, cover)

        case .visualWithText:
            if let videoURL = resolved.videoURL {
                let local = try await apify.downloadVideo(from: videoURL)
                defer { try? FileManager.default.removeItem(at: local) }
                let extraction = try await VideoMediaExtractor().extract(from: local)
                let payload = RecipeExtractionPayload(
                    inputType: .videoFile,
                    imageFrames: extraction.frames.isEmpty ? nil : extraction.frames,
                    audioData: extraction.audioData,
                    audioFileExtension: extraction.audioFileExtension,
                    additionalContext: extra
                )
                let videoCover = cover ?? extraction.coverFrame ?? extraction.frames.first
                return (payload, videoCover)
            }
            if let imageURL = resolved.imageURL {
                let local = try await apify.downloadVideo(from: imageURL)
                defer { try? FileManager.default.removeItem(at: local) }
                let data = try Data(contentsOf: local)
                let payload = RecipeExtractionPayload(
                    inputType: .image,
                    imageData: data,
                    additionalContext: extra
                )
                return (payload, cover ?? data)
            }
            if !combined.isEmpty {
                let payload = RecipeExtractionPayload(
                    inputType: .text,
                    text: combined,
                    additionalContext: "Quelle: \(resolved.platform.displayName)"
                )
                return (payload, cover)
            }
            throw ApifyError.noContentFound(
                source: resolved.platform.actorPath ?? resolved.platform.displayName,
                availableKeys: []
            )
        }
    }
}

// MARK: - DTO für das Preview-Sheet

struct ReadyImportPreview: Identifiable {
    let id = UUID()
    let dto: ExtractedRecipeDTO
    let sourceURL: URL?
    let sourceType: String
    var coverImageData: Data?

    init(dto: ExtractedRecipeDTO, sourceURL: URL?, sourceType: String, coverImageData: Data? = nil) {
        self.dto = dto
        self.sourceURL = sourceURL
        self.sourceType = sourceType
        self.coverImageData = coverImageData
    }
}
