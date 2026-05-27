//
//  VideoMediaExtractor.swift
//  Scroll and Cook
//
//  Verarbeitet ein lokales Video (z. B. gespeichertes Instagram-Reel oder
//  TikTok) komplett on-device:
//  - extrahiert die Audiospur als kleine .m4a-Datei für Whisper
//  - extrahiert gleichmäßig verteilte Keyframes als JPEGs für die Vision-API
//
//  So muss das große Originalvideo nie an einen Server gehen.
//

import Foundation
import AVFoundation
import UIKit

enum VideoMediaExtractorError: Error, LocalizedError {
    case audioExportFailed(Error?)
    case noAudioTrack
    case frameExtractionFailed(Error)

    var errorDescription: String? {
        switch self {
        case .audioExportFailed(let error):
            return AppLocalization.format("error.video.audioExtract %@", error?.localizedDescription ?? AppLocalization.string("error.unknown"))
        case .noAudioTrack:
            return AppLocalization.string("error.video.noAudio")
        case .frameExtractionFailed(let error):
            return AppLocalization.format("error.video.frames %@", error.localizedDescription)
        }
    }
}

struct VideoExtraction: Sendable {
    var audioData: Data?
    var audioFileExtension: String
    var frames: [Data]
    var durationSeconds: Double
    /// Bestes Cover-Frame aus dem Video – heuristisch (mittleres, möglichst
    /// helles & buntes Bild). Hat etwas mehr Auflösung als die Vision-Frames,
    /// damit es als Rezept-Titelbild brauchbar ist.
    var coverFrame: Data?
}

struct VideoMediaExtractor {
    var frameCount: Int = 5
    var maxFrameDimension: CGFloat = 1024
    var jpegQuality: CGFloat = 0.8

    func extract(from videoURL: URL) async throws -> VideoExtraction {
        let asset = AVURLAsset(url: videoURL)
        let duration = try await asset.load(.duration).seconds

        async let audio = extractAudio(asset: asset)
        async let frames = extractFrames(asset: asset, duration: duration)
        async let cover  = extractCoverFrame(asset: asset, duration: duration)

        return VideoExtraction(
            audioData: try await audio,
            audioFileExtension: "m4a",
            frames: try await frames,
            durationSeconds: duration,
            coverFrame: try await cover
        )
    }

    /// Liefert ein einzelnes, hochauflösenderes Frame als Rezept-Cover.
    /// Wir probieren mehrere Zeitpunkte (jeweils ~30 % / 50 % / 70 % der
    /// Länge) und nehmen das hellste, weil reine schwarze Übergänge oder
    /// Outro-Frames vermieden werden sollen.
    private func extractCoverFrame(asset: AVURLAsset, duration: Double) async throws -> Data? {
        guard duration.isFinite, duration > 0 else { return nil }
        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.5, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)
        generator.maximumSize = CGSize(width: 1600, height: 1600)

        let times: [Double] = [0.30, 0.50, 0.70]
        var best: (UIImage, Double)?
        for fraction in times {
            let time = CMTime(seconds: duration * fraction, preferredTimescale: 600)
            do {
                let (cgImage, _) = try await generator.image(at: time)
                let img = UIImage(cgImage: cgImage)
                let brightness = averageBrightness(of: cgImage)
                if best == nil || brightness > best!.1 {
                    best = (img, brightness)
                }
            } catch {
                continue
            }
        }
        guard let bestImage = best?.0 else { return nil }
        return bestImage.jpegData(compressionQuality: 0.9)
    }

    /// Sehr grobe Helligkeit-Schätzung über ein 16×16-Downsample. Schnell
    /// und gut genug, um „Outro / Schwarzbild“ auszusieben.
    private func averageBrightness(of cgImage: CGImage) -> Double {
        let width = 16, height = 16
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue
        guard let ctx = CGContext(
            data: &pixels,
            width: width, height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: bitmapInfo
        ) else { return 0 }
        ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: width, height: height))
        var sum: Double = 0
        for i in stride(from: 0, to: pixels.count, by: 4) {
            let r = Double(pixels[i])
            let g = Double(pixels[i + 1])
            let b = Double(pixels[i + 2])
            sum += (r + g + b) / 3.0
        }
        return sum / Double(width * height)
    }

    // MARK: - Audio

    private func extractAudio(asset: AVURLAsset) async throws -> Data? {
        let audioTracks = try await asset.loadTracks(withMediaType: .audio)
        guard !audioTracks.isEmpty else { return nil }

        let outputURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("\(UUID().uuidString).m4a")

        guard let exportSession = AVAssetExportSession(
            asset: asset,
            presetName: AVAssetExportPresetAppleM4A
        ) else {
            throw VideoMediaExtractorError.audioExportFailed(nil)
        }
        exportSession.shouldOptimizeForNetworkUse = true

        do {
            try await exportSession.export(to: outputURL, as: .m4a)
        } catch {
            throw VideoMediaExtractorError.audioExportFailed(error)
        }

        defer { try? FileManager.default.removeItem(at: outputURL) }
        return try Data(contentsOf: outputURL)
    }

    // MARK: - Frames

    private func extractFrames(asset: AVURLAsset, duration: Double) async throws -> [Data] {
        guard duration.isFinite, duration > 0 else { return [] }

        let generator = AVAssetImageGenerator(asset: asset)
        generator.appliesPreferredTrackTransform = true
        generator.requestedTimeToleranceBefore = CMTime(seconds: 0.5, preferredTimescale: 600)
        generator.requestedTimeToleranceAfter = CMTime(seconds: 0.5, preferredTimescale: 600)
        generator.maximumSize = CGSize(width: maxFrameDimension, height: maxFrameDimension)

        // Zeitpunkte gleichmäßig über die Video-Länge verteilen, aber Anfang
        // und Ende leicht ausnehmen (Schwarzbilder / Logos vermeiden).
        let count = max(1, frameCount)
        let times: [CMTime] = (0..<count).map { i in
            let fraction = Double(i + 1) / Double(count + 1)
            return CMTime(seconds: duration * fraction, preferredTimescale: 600)
        }

        var jpegs: [Data] = []
        for time in times {
            do {
                let (cgImage, _) = try await generator.image(at: time)
                let uiImage = UIImage(cgImage: cgImage)
                if let data = uiImage.jpegData(compressionQuality: jpegQuality) {
                    jpegs.append(data)
                }
            } catch {
                // Einzelne Frames sind nicht kritisch – weiter zum nächsten.
                continue
            }
        }
        return jpegs
    }
}
