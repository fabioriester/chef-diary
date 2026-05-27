//
//  ImportView.swift
//  Scroll and Cook
//
//  Großzügig gestaltetes „Hinzufügen“-Center mit drei klar getrennten Wegen
//  ins Rezept:
//
//    1. Aus Text (Freier Text, Webseiten-Link, Social-Media-Post)
//    2. Aus Fotos & Videos
//    3. Aus PDF
//
//  Plus zwei Schnellwege:
//    • Foto JETZT mit der Kamera aufnehmen
//    • Rezept einsprechen (in-App Aufnahme)
//
//  Jeder Weg führt zum selben Endpunkt: ein vorausgefülltes Rezept-Sheet,
//  in dem der Nutzer noch korrigieren kann, bevor gespeichert wird.
//

import SwiftUI
import SwiftData
import UIKit
import UniformTypeIdentifiers

struct ImportView: View {
    @EnvironmentObject private var language: LanguageManager
    @Binding var showSettings: Bool

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \Cookbook.updatedAt, order: .reverse) private var cookbooks: [Cookbook]

    @State private var selectedCookbook: Cookbook?
    @State private var showCookbookPicker = false

    @State private var activeSheet: ImportSheet?
    @State private var pendingPreview: PendingPreview?

    @State private var isExtracting = false
    @State private var loadingMessage = ""
    @State private var errorMessage: String?

    private let provider: RecipeExtractionProvider = OpenAIRecipeExtractionProvider()

    private enum ImportSheet: Identifiable, Hashable {
        case text
        case photoVideo
        case pdf
        case camera
        case voice

        var id: Self { self }
    }

    private struct PendingPreview: Identifiable {
        let id = UUID()
        let dto: ExtractedRecipeDTO
        let sourceURL: URL?
        let sourceType: String
        let preFetchedCoverImageData: Data?
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 16) {
                    cookbookPicker
                    primaryButtons
                    quickActions

                    if let errorMessage {
                        errorBox(errorMessage)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .navigationTitle(language.localized("import.title"))
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.subheadline)
                    }
                    .accessibilityLabel(language.localized("common.settings"))
                }
            }
            .onAppear {
                if loadingMessage.isEmpty {
                    loadingMessage = language.localized("import.extracting")
                }
                if cookbooks.isEmpty {
                    _ = CookbookDefaults.ensureDefault(in: modelContext)
                }
                if selectedCookbook == nil {
                    selectedCookbook = cookbooks.first
                }
            }
            .sheet(isPresented: $showCookbookPicker) {
                CookbookPickerView(selection: $selectedCookbook)
            }
            .sheet(item: $activeSheet, content: sheetContent)
            .sheet(item: $pendingPreview) { preview in
                NavigationStack {
                    RecipeEditView(
                        mode: .importing(
                            preview.dto,
                            sourceURL: preview.sourceURL,
                            sourceType: preview.sourceType,
                            suggestedCookbook: selectedCookbook,
                            preFetchedCoverImageData: preview.preFetchedCoverImageData
                        )
                    )
                }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
            }
            .overlay {
                if isExtracting { extractingOverlay }
            }
        }
    }

    // MARK: - Cookbook-Picker

    private var cookbookPicker: some View {
        Button {
            showCookbookPicker = true
        } label: {
            HStack(spacing: 12) {
                Image(systemName: "book.closed.fill")
                    .font(.title3)
                    .foregroundStyle(.tint)
                VStack(alignment: .leading, spacing: 2) {
                    Text(language.localized("import.targetCookbook"))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Text(selectedCookbook?.title ?? language.localized("import.selectCookbook"))
                        .font(.headline)
                        .foregroundStyle(selectedCookbook == nil ? .secondary : .primary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
            }
            .padding(14)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    // MARK: - Drei Hauptbuttons

    private var primaryButtons: some View {
        VStack(spacing: 12) {
            BigImportButton(
                icon: "doc.text",
                title: language.localized("import.fromText"),
                tint: .blue
            ) {
                activeSheet = .text
            }
            BigImportButton(
                icon: "photo.on.rectangle.angled",
                title: language.localized("import.photosVideos"),
                tint: .orange
            ) {
                activeSheet = .photoVideo
            }
            BigImportButton(
                icon: "doc.richtext",
                title: language.localized("import.pdf"),
                tint: .indigo
            ) {
                activeSheet = .pdf
            }
        }
        .disabled(isExtracting)
    }

    // MARK: - Schnellzugriffe

    private var quickActions: some View {
        HStack(spacing: 12) {
            QuickActionButton(icon: "camera.fill", tint: .green) {
                activeSheet = .camera
            }
            QuickActionButton(icon: "mic.fill", tint: .pink) {
                activeSheet = .voice
            }
        }
        .disabled(isExtracting)
    }

    private func errorBox(_ message: String) -> some View {
        Label(message, systemImage: "exclamationmark.triangle")
            .font(.callout)
            .foregroundStyle(.red)
            .padding(14)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.red.opacity(0.1))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var extractingOverlay: some View {
        ZStack {
            Color.black.opacity(0.30).ignoresSafeArea()
            VStack(spacing: 16) {
                ProgressView()
                    .scaleEffect(1.4)
                Text(loadingMessage)
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }
            .padding(28)
            .background(.regularMaterial)
            .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        }
    }

    // MARK: - Sub-Sheets

    @ViewBuilder
    private func sheetContent(for sheet: ImportSheet) -> some View {
        switch sheet {
        case .text:
            ImportTextSheet { text in
                Task { await handleTextSubmit(text) }
            }
        case .photoVideo:
            ImportPhotoVideoSheet { result in
                Task { await handlePhotoVideoSubmit(result) }
            }
        case .pdf:
            ImportPDFSheet { url in
                Task { await handlePDFSubmit(url) }
            }
        case .camera:
            CameraCaptureView { image in
                Task { await handleCameraImage(image) }
            }
            .ignoresSafeArea()
        case .voice:
            VoiceRecorderSheet { data, ext in
                Task { await handleVoiceFinish(data: data, ext: ext) }
            }
        }
    }

    // MARK: - Handler

    private func handleTextSubmit(_ raw: String) async {
        errorMessage = nil
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        // Webseiten- vs. Social-vs. Freitext-Erkennung
        if let url = URL(string: trimmed),
           let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https" {
            if ApifyPlatform.detect(url) != nil {
                await importFromSocialMedia(url: url)
                return
            }
            loadingMessage = language.localized("import.loading.web")
            await extract(
                payload: RecipeExtractionPayload(inputType: .url, sourceURL: url.absoluteString),
                sourceURL: url,
                sourceType: "url",
                preFetchedCoverImageData: nil
            )
            return
        }

        loadingMessage = language.localized("import.loading.text")
        await extract(
            payload: RecipeExtractionPayload(inputType: .text, text: trimmed),
            sourceURL: nil,
            sourceType: "text",
            preFetchedCoverImageData: nil
        )
    }

    private func handlePhotoVideoSubmit(_ result: ImportPhotoVideoSheet.Result) async {
        errorMessage = nil
        switch result {
        case .photo(let image):
            await importPhoto(image, sourceType: "image")
        case .video(let url, let caption):
            await importVideo(url: url, caption: caption)
        }
    }

    private func handlePDFSubmit(_ pdfURL: URL) async {
        errorMessage = nil
        isExtracting = true
        defer { isExtracting = false }

        do {
            loadingMessage = language.localized("import.loading.pdf")
            let extraction = try PDFRecipeExtractor().extract(from: pdfURL)
            let payload = RecipeExtractionPayload(
                inputType: .pdf,
                text: extraction.plainText.isEmpty ? nil : extraction.plainText,
                imageFrames: extraction.pageImages.isEmpty ? nil : extraction.pageImages,
                additionalContext: pdfURL.lastPathComponent
            )
            loadingMessage = extraction.pageImages.isEmpty
                ? language.localized("import.loading.text")
                : language.localized("import.loading.pdfImages")

            let dto = try await provider.extractRecipe(from: payload)
            pendingPreview = PendingPreview(
                dto: dto,
                sourceURL: nil,
                sourceType: "pdf",
                preFetchedCoverImageData: extraction.pageImages.first
            )
            try? FileManager.default.removeItem(at: pdfURL)
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func handleCameraImage(_ image: UIImage) async {
        errorMessage = nil
        await importPhoto(image, sourceType: "camera")
    }

    private func handleVoiceFinish(data: Data, ext: String) async {
        errorMessage = nil
        loadingMessage = language.localized("import.loading.transcribe")
        await extract(
            payload: RecipeExtractionPayload(
                inputType: .audio,
                audioData: data,
                audioFileExtension: ext,
                additionalContext: language.localized("import.voice.spokenRecipe")
            ),
            sourceURL: nil,
            sourceType: "voice",
            preFetchedCoverImageData: nil
        )
    }

    // MARK: - Konkrete Pipelines

    private func importPhoto(_ image: UIImage, sourceType: String) async {
        loadingMessage = language.localized("import.loading.analyzePhoto")
        guard let jpeg = image.jpegData(compressionQuality: 0.9) else {
            errorMessage = language.localized("import.error.photoProcess")
            return
        }
        await extract(
            payload: RecipeExtractionPayload(inputType: .image, imageData: jpeg),
            sourceURL: nil,
            sourceType: sourceType,
            // Foto-Eingabe = Foto IST das Cover
            preFetchedCoverImageData: jpeg
        )
    }

    private func importVideo(url: URL, caption: String) async {
        isExtracting = true
        defer {
            isExtracting = false
            try? FileManager.default.removeItem(at: url)
        }

        do {
            loadingMessage = language.localized("import.loading.videoPrep")
            let extraction = try await VideoMediaExtractor().extract(from: url)
            loadingMessage = extraction.audioData == nil
                ? language.localized("import.loading.videoImages")
                : language.localized("import.loading.videoAudio")

            let extra = caption.trimmingCharacters(in: .whitespacesAndNewlines)
            let payload = RecipeExtractionPayload(
                inputType: .videoFile,
                imageFrames: extraction.frames.isEmpty ? nil : extraction.frames,
                audioData: extraction.audioData,
                audioFileExtension: extraction.audioFileExtension,
                additionalContext: extra.isEmpty ? nil : extra
            )
            let dto = try await provider.extractRecipe(from: payload)
            pendingPreview = PendingPreview(
                dto: dto,
                sourceURL: nil,
                sourceType: "video",
                preFetchedCoverImageData: extraction.coverFrame ?? extraction.frames.first
            )
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    /// Komplette Social-Media-Pipeline (Apify → Text/Video/Bild → OpenAI)
    /// plus automatisches Cover (Thumbnail oder heruntergeladenes Bild).
    private func importFromSocialMedia(url: URL) async {
        guard let platform = ApifyPlatform.detect(url) else { return }
        errorMessage = nil
        isExtracting = true
        defer { isExtracting = false }

        do {
            loadingMessage = language.localized("import.loading.social %@", platform.displayName)
            let apify = ApifyClient()
            let resolved = try await apify.resolve(from: url)
            let combined = resolved.combinedText
            let extra = combined.isEmpty ? nil : combined

            // Cover-Kandidat einsammeln: bevorzugt Thumbnail (fix, schnell),
            // sonst das eigentliche Bild (Pinterest), sonst Video-Frame.
            var coverData: Data? = nil
            if let thumb = resolved.thumbnailURL {
                coverData = try? await downloadData(from: thumb)
            }

            let payload: RecipeExtractionPayload
            switch resolved.extractionStrategy {
            case .textOnly:
                loadingMessage = language.localized("import.loading.fromDescription")
                payload = RecipeExtractionPayload(
                    inputType: .text,
                    text: combined,
                    additionalContext: "Quelle: \(platform.displayName)"
                )

            case .visualWithText:
                if let videoURL = resolved.videoURL {
                    loadingMessage = language.localized("import.loading.downloadVideo %@", platform.displayName)
                    let local = try await apify.downloadVideo(from: videoURL)
                    defer { try? FileManager.default.removeItem(at: local) }
                    loadingMessage = language.localized("import.loading.videoPrep")
                    let extraction = try await VideoMediaExtractor().extract(from: local)
                    loadingMessage = extraction.audioData == nil
                        ? language.localized("import.loading.videoImages")
                        : language.localized("import.loading.videoAudio")
                    payload = RecipeExtractionPayload(
                        inputType: .videoFile,
                        imageFrames: extraction.frames.isEmpty ? nil : extraction.frames,
                        audioData: extraction.audioData,
                        audioFileExtension: extraction.audioFileExtension,
                        additionalContext: extra
                    )
                    if coverData == nil { coverData = extraction.coverFrame ?? extraction.frames.first }
                } else if let imageURL = resolved.imageURL {
                    loadingMessage = language.localized("import.loading.downloadImage %@", platform.displayName)
                    let local = try await apify.downloadVideo(from: imageURL)
                    defer { try? FileManager.default.removeItem(at: local) }
                    let data = try Data(contentsOf: local)
                    payload = RecipeExtractionPayload(
                        inputType: .image,
                        imageData: data,
                        additionalContext: extra
                    )
                    if coverData == nil { coverData = data }
                } else if !combined.isEmpty {
                    payload = RecipeExtractionPayload(
                        inputType: .text,
                        text: combined,
                        additionalContext: "Quelle: \(platform.displayName)"
                    )
                } else {
                    throw ApifyError.noContentFound(
                        source: platform.actorPath ?? platform.displayName,
                        availableKeys: []
                    )
                }
            }

            let dto = try await provider.extractRecipe(from: payload)
            pendingPreview = PendingPreview(
                dto: dto,
                sourceURL: url,
                sourceType: platform.rawValue,
                preFetchedCoverImageData: coverData
            )
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func extract(
        payload: RecipeExtractionPayload,
        sourceURL: URL?,
        sourceType: String,
        preFetchedCoverImageData: Data?
    ) async {
        isExtracting = true
        defer { isExtracting = false }

        do {
            let dto = try await provider.extractRecipe(from: payload)
            // Wenn keine direkten Cover-Daten reinkommen, aber das DTO eine
            // Bild-URL vorschlägt, holen wir die hier kurz nach – sodass das
            // Cover im Preview schon angezeigt wird.
            var cover = preFetchedCoverImageData
            if cover == nil, let suggestion = dto.imageSuggestion,
               let url = URL(string: suggestion),
               let scheme = url.scheme?.lowercased(),
               scheme == "http" || scheme == "https" {
                cover = try? await downloadData(from: url)
            }
            pendingPreview = PendingPreview(
                dto: dto,
                sourceURL: sourceURL,
                sourceType: sourceType,
                preFetchedCoverImageData: cover
            )
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private func downloadData(from url: URL) async throws -> Data {
        var request = URLRequest(url: url, timeoutInterval: 20)
        request.setValue(
            "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) " +
            "AppleWebKit/605.1.15 (KHTML, like Gecko) Version/17.0 Mobile/15E148 Safari/604.1",
            forHTTPHeaderField: "User-Agent"
        )
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode else {
            throw URLError(.badServerResponse)
        }
        return data
    }
}

// MARK: - UI-Bausteine

private struct BigImportButton: View {
    let icon: String
    let title: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                ZStack {
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .fill(tint.opacity(0.15))
                    Image(systemName: icon)
                        .font(.title2)
                        .foregroundStyle(tint)
                }
                .frame(width: 52, height: 52)

                Text(title)
                    .font(.headline)
                    .foregroundStyle(.primary)

                Spacer(minLength: 4)

                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundStyle(.tertiary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(.plain)
    }
}

private struct QuickActionButton: View {
    @EnvironmentObject private var language: LanguageManager
    let icon: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            ZStack {
                Circle()
                    .fill(tint.opacity(0.18))
                Image(systemName: icon)
                    .font(.title2)
                    .foregroundStyle(tint)
            }
            .frame(width: 56, height: 56)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 12)
            .background(Color(.secondarySystemGroupedBackground))
            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(icon == "camera.fill"
                            ? language.localized("import.takePhoto")
                            : language.localized("import.speakRecipe"))
    }
}

/// Liest ein gewähltes Video aus der Foto-Library als Datei-URL im
/// temporären Ordner – nötig, weil AVAsset einen File-URL braucht.
struct PickedVideoFile: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { file in
            SentTransferredFile(file.url)
        } importing: { received in
            let ext = received.file.pathExtension.isEmpty ? "mp4" : received.file.pathExtension
            let copy = URL(fileURLWithPath: NSTemporaryDirectory())
                .appendingPathComponent("\(UUID().uuidString).\(ext)")
            if FileManager.default.fileExists(atPath: copy.path) {
                try FileManager.default.removeItem(at: copy)
            }
            try FileManager.default.copyItem(at: received.file, to: copy)
            return PickedVideoFile(url: copy)
        }
    }
}

#Preview {
    ImportView(showSettings: .constant(false))
        .modelContainer(PreviewData.container)
}
