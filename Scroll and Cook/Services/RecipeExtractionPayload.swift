//
//  RecipeExtractionPayload.swift
//  Scroll and Cook
//
//  Eingabe für den Rezept-Extraktor – anbieter-agnostisch.
//  Konkrete Provider (z. B. OpenAI) übersetzen das in ihr API-Format.
//

import Foundation

enum RecipeInputType: String, Codable, Sendable {
    case url
    case text
    case image
    case audio
    /// Reiner Video-Link (URL) ohne Inhaltsdaten – Lösungsweg für Plattformen,
    /// die ihre Inhalte öffentlich ausliefern.
    case video
    /// Lokal vorhandene Videodatei (z. B. gespeichertes Instagram-Reel oder
    /// TikTok). Wird on-device in Audio + Standbilder zerlegt.
    case videoFile
    /// PDF-Datei – wird vor dem Verschicken in Text + ggf. Seiten-JPEGs zerlegt.
    case pdf
    case mixed
}

struct RecipeExtractionPayload: Sendable {
    var inputType: RecipeInputType
    var sourceURL: String?
    var text: String?
    /// JPEG/PNG-Bilddaten (Foto, Screenshot) – einzelnes Vision-Bild.
    var imageData: Data?
    /// Mehrere Keyframes aus einem Video – jeweils JPEGs.
    var imageFrames: [Data]?
    /// Audio-Daten (m4a / mp3 / wav) – wird ggf. zuerst transkribiert.
    var audioData: Data?
    /// Datei-Endung des Audio-Inhalts (z. B. "m4a", "mp3", "wav").
    var audioFileExtension: String?
    /// Roh-Link zu einem Video (YouTube, Instagram, TikTok, …).
    var videoURL: String?
    /// Optionaler Zusatztext, z. B. der gepostete Caption-Text.
    var additionalContext: String?
    var preferredLanguage: String
    var outputStyle: String

    init(
        inputType: RecipeInputType,
        sourceURL: String? = nil,
        text: String? = nil,
        imageData: Data? = nil,
        imageFrames: [Data]? = nil,
        audioData: Data? = nil,
        audioFileExtension: String? = nil,
        videoURL: String? = nil,
        additionalContext: String? = nil,
        preferredLanguage: String = "de",
        outputStyle: String = "minimal cookbook"
    ) {
        self.inputType = inputType
        self.sourceURL = sourceURL
        self.text = text
        self.imageData = imageData
        self.imageFrames = imageFrames
        self.audioData = audioData
        self.audioFileExtension = audioFileExtension
        self.videoURL = videoURL
        self.additionalContext = additionalContext
        self.preferredLanguage = preferredLanguage
        self.outputStyle = outputStyle
    }
}
