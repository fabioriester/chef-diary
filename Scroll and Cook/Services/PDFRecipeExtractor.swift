//
//  PDFRecipeExtractor.swift
//  Scroll and Cook
//
//  Liest eine PDF-Datei ein und macht daraus einen LLM-tauglichen Payload.
//  Strategie:
//   1) Text aus allen Seiten extrahieren (PDFKit gibt das geschützt zurück,
//      sofern das PDF nicht eine reine Bild-Datei ist)
//   2) Wenn der Text dünn ist (z. B. < 200 Zeichen, gescanntes Rezept-PDF),
//      die ersten paar Seiten als JPEG-Snapshots rendern und an Vision schicken
//   3) Wenn beides vorhanden ist, beides mitsenden – maximale Genauigkeit
//

import Foundation
import PDFKit
import UIKit

struct PDFRecipeExtractor {
    /// Max. Seitenanzahl, die als Bilder gerendert werden (Tokenkosten).
    var maxPagesToRender: Int = 4
    var maxPageDimension: CGFloat = 1400
    var jpegQuality: CGFloat = 0.8
    /// Wenn der extrahierte Text unter diesem Schwellwert liegt, gehen wir
    /// davon aus, dass das PDF gescannt ist und schicken zusätzlich Bilder.
    var minPlainTextLength: Int = 200

    enum ExtractionError: Error, LocalizedError {
        case unreadable
        var errorDescription: String? {
            switch self {
            case .unreadable: return AppLocalization.string("error.pdf.unreadable")
            }
        }
    }

    struct Result {
        var plainText: String
        var pageImages: [Data]
    }

    func extract(from url: URL) throws -> Result {
        guard let document = PDFDocument(url: url) else {
            throw ExtractionError.unreadable
        }

        // Text extrahieren
        var textParts: [String] = []
        for i in 0..<document.pageCount {
            guard let page = document.page(at: i) else { continue }
            if let pageText = page.string?.trimmingCharacters(in: .whitespacesAndNewlines),
               !pageText.isEmpty {
                textParts.append(pageText)
            }
        }
        let plainText = textParts.joined(separator: "\n\n")

        // Bilder rendern, wenn nötig (gescanntes PDF) oder als Backup für Fotos
        var pageImages: [Data] = []
        let needsImages = plainText.count < minPlainTextLength
        if needsImages {
            let pageCount = min(document.pageCount, maxPagesToRender)
            for i in 0..<pageCount {
                guard let page = document.page(at: i) else { continue }
                if let jpeg = render(page: page) {
                    pageImages.append(jpeg)
                }
            }
        }

        return Result(plainText: plainText, pageImages: pageImages)
    }

    private func render(page: PDFPage) -> Data? {
        let pageRect = page.bounds(for: .mediaBox)
        let longest = max(pageRect.width, pageRect.height)
        let scale = longest > maxPageDimension ? maxPageDimension / longest : 1.0
        let scaledSize = CGSize(
            width: pageRect.width * scale,
            height: pageRect.height * scale
        )

        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        let renderer = UIGraphicsImageRenderer(size: scaledSize, format: format)
        let image = renderer.image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: scaledSize))
            ctx.cgContext.saveGState()
            ctx.cgContext.translateBy(x: 0, y: scaledSize.height)
            ctx.cgContext.scaleBy(x: scale, y: -scale)
            page.draw(with: .mediaBox, to: ctx.cgContext)
            ctx.cgContext.restoreGState()
        }
        return image.jpegData(compressionQuality: jpegQuality)
    }
}
