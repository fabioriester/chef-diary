//
//  ImageStorage.swift
//  Scroll and Cook
//
//  Persistente Bildablage im App-Sandbox-Documents-Ordner. Bilder werden als
//  JPEG (Qualität 0.85) gespeichert und mit einer relativen Pfadangabe
//  referenziert, sodass die SwiftData-Modelle keine UIImage-Daten enthalten.
//

import Foundation
import UIKit

enum ImageStorageError: Error, LocalizedError {
    case encodingFailed
    case writeFailed(Error)

    var errorDescription: String? {
        switch self {
        case .encodingFailed: return AppLocalization.string("error.image.encodingFailed")
        case .writeFailed(let error): return AppLocalization.format("error.image.writeFailed %@", error.localizedDescription)
        }
    }
}

struct ImageStorage {
    static let folderName = "RecipeImages"

    private static var folderURL: URL {
        let base = FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)
            .first!
        let folder = base.appendingPathComponent(folderName, isDirectory: true)
        if !FileManager.default.fileExists(atPath: folder.path) {
            try? FileManager.default.createDirectory(
                at: folder,
                withIntermediateDirectories: true
            )
        }
        return folder
    }

    /// Speichert ein UIImage und gibt den relativen Pfad (z. B. "RecipeImages/<uuid>.jpg") zurück.
    @discardableResult
    static func save(_ image: UIImage, quality: CGFloat = 0.85) throws -> String {
        let resized = downscale(image, maxDimension: 1600)
        guard let data = resized.jpegData(compressionQuality: quality) else {
            throw ImageStorageError.encodingFailed
        }
        let filename = "\(UUID().uuidString).jpg"
        let fileURL = folderURL.appendingPathComponent(filename)
        do {
            try data.write(to: fileURL, options: .atomic)
        } catch {
            throw ImageStorageError.writeFailed(error)
        }
        return "\(folderName)/\(filename)"
    }

    /// Speichert rohe Bilddaten unverändert (für bereits komprimierte Bilder).
    @discardableResult
    static func save(data: Data, fileExtension: String = "jpg") throws -> String {
        let filename = "\(UUID().uuidString).\(fileExtension)"
        let fileURL = folderURL.appendingPathComponent(filename)
        do {
            try data.write(to: fileURL, options: .atomic)
        } catch {
            throw ImageStorageError.writeFailed(error)
        }
        return "\(folderName)/\(filename)"
    }

    /// Lädt das Bild für einen gespeicherten relativen Pfad.
    static func loadImage(at relativePath: String) -> UIImage? {
        let base = FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)
            .first!
        let fileURL = base.appendingPathComponent(relativePath)
        return UIImage(contentsOfFile: fileURL.path)
    }

    /// Löscht das Bild, falls vorhanden. Fehler werden bewusst geschluckt.
    static func delete(relativePath: String?) {
        guard let relativePath, !relativePath.isEmpty else { return }
        guard !relativePath.lowercased().hasPrefix("http") else { return }
        let base = FileManager.default
            .urls(for: .documentDirectory, in: .userDomainMask)
            .first!
        let fileURL = base.appendingPathComponent(relativePath)
        try? FileManager.default.removeItem(at: fileURL)
    }

    // MARK: - Helpers

    private static func downscale(_ image: UIImage, maxDimension: CGFloat) -> UIImage {
        let size = image.size
        let longest = max(size.width, size.height)
        guard longest > maxDimension else { return image }
        let scale = maxDimension / longest
        let newSize = CGSize(width: size.width * scale, height: size.height * scale)
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: newSize, format: format)
        return renderer.image { _ in
            image.draw(in: CGRect(origin: .zero, size: newSize))
        }
    }
}
