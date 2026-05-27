//
//  PlaceholderImage.swift
//  Scroll and Cook
//
//  Erzeugt einen warmen, kochbuchartigen Default-Cover-Look für Rezepte und
//  Kochbücher, die noch kein eigenes Bild haben. Die Farb-Komposition wird
//  deterministisch aus dem Titel abgeleitet, sodass „dasselbe“ Kochbuch
//  immer dasselbe Cover bekommt – nicht bei jedem Build ein anderes.
//

import SwiftUI
import UIKit

enum PlaceholderImage {
    /// SwiftUI-View, die für einen gegebenen Titel ein gerendertes Default-
    /// Cover zeichnet (Verlauf + Symbol + Initiale). Verwendet werden kann
    /// das überall, wo aktuell `Image(systemName:)` als Fallback steht.
    struct Cover: View {
        let title: String
        let symbol: String

        var body: some View {
            let palette = paletteFor(title: title)
            ZStack {
                LinearGradient(
                    colors: palette.colors,
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )

                // Sehr dezente Textur durch übereinandergelegte Kreise.
                Circle()
                    .fill(.white.opacity(0.06))
                    .scaleEffect(1.4)
                    .offset(x: 60, y: -40)
                Circle()
                    .fill(.white.opacity(0.04))
                    .scaleEffect(0.9)
                    .offset(x: -50, y: 50)

                VStack(spacing: 4) {
                    Image(systemName: symbol)
                        .font(.system(size: 36, weight: .light))
                        .foregroundStyle(.white.opacity(0.92))
                    if let initial = initial(for: title) {
                        Text(initial)
                            .font(.system(size: 28, weight: .semibold, design: .serif))
                            .foregroundStyle(.white.opacity(0.85))
                    }
                }
            }
        }
    }

    /// Rendert ein Cover als UIImage – z. B. um es im PDF-Export oder als
    /// `imagePath` dauerhaft zu speichern.
    static func render(title: String, symbol: String, size: CGSize) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: size)
        let palette = paletteFor(title: title)
        return renderer.image { ctx in
            // Gradient als CGGradient
            let cgContext = ctx.cgContext
            let colors = palette.uiColors.map { $0.cgColor } as CFArray
            let space = CGColorSpaceCreateDeviceRGB()
            guard let gradient = CGGradient(
                colorsSpace: space,
                colors: colors,
                locations: [0, 1]
            ) else {
                UIColor.systemGray5.setFill()
                cgContext.fill(CGRect(origin: .zero, size: size))
                return
            }
            cgContext.drawLinearGradient(
                gradient,
                start: .zero,
                end: CGPoint(x: size.width, y: size.height),
                options: []
            )

            // Symbol mittig
            let config = UIImage.SymbolConfiguration(
                pointSize: size.height * 0.22,
                weight: .light
            )
            if let symbolImage = UIImage(systemName: symbol, withConfiguration: config) {
                let tinted = symbolImage.withTintColor(
                    UIColor.white.withAlphaComponent(0.92),
                    renderingMode: .alwaysOriginal
                )
                let rect = CGRect(
                    x: (size.width - tinted.size.width) / 2,
                    y: size.height / 2 - tinted.size.height - 6,
                    width: tinted.size.width,
                    height: tinted.size.height
                )
                tinted.draw(in: rect)
            }

            // Initiale unten
            if let initial = initial(for: title) {
                let font = UIFont.systemFont(ofSize: size.height * 0.18, weight: .semibold)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: font,
                    .foregroundColor: UIColor.white.withAlphaComponent(0.85)
                ]
                let text = NSAttributedString(string: initial, attributes: attrs)
                let textSize = text.size()
                let rect = CGRect(
                    x: (size.width - textSize.width) / 2,
                    y: size.height / 2 + 6,
                    width: textSize.width,
                    height: textSize.height
                )
                text.draw(in: rect)
            }
        }
    }

    // MARK: - Farbauswahl

    private struct Palette {
        let colors: [Color]
        let uiColors: [UIColor]
    }

    /// 8 warme Paletten passend zu einem Kochbuch-Look (Beere, Olive, Senf,
    /// Tomate, Salbei, …). Auswahl deterministisch über den Titel-Hash.
    private static func paletteFor(title: String) -> Palette {
        let palettes: [(Color, Color, UIColor, UIColor)] = [
            (Color(red: 0.85, green: 0.45, blue: 0.40), Color(red: 0.55, green: 0.20, blue: 0.20),
             UIColor(red: 0.85, green: 0.45, blue: 0.40, alpha: 1),
             UIColor(red: 0.55, green: 0.20, blue: 0.20, alpha: 1)),

            (Color(red: 0.40, green: 0.55, blue: 0.40), Color(red: 0.15, green: 0.30, blue: 0.20),
             UIColor(red: 0.40, green: 0.55, blue: 0.40, alpha: 1),
             UIColor(red: 0.15, green: 0.30, blue: 0.20, alpha: 1)),

            (Color(red: 0.95, green: 0.70, blue: 0.35), Color(red: 0.65, green: 0.35, blue: 0.10),
             UIColor(red: 0.95, green: 0.70, blue: 0.35, alpha: 1),
             UIColor(red: 0.65, green: 0.35, blue: 0.10, alpha: 1)),

            (Color(red: 0.55, green: 0.40, blue: 0.65), Color(red: 0.30, green: 0.15, blue: 0.40),
             UIColor(red: 0.55, green: 0.40, blue: 0.65, alpha: 1),
             UIColor(red: 0.30, green: 0.15, blue: 0.40, alpha: 1)),

            (Color(red: 0.45, green: 0.60, blue: 0.70), Color(red: 0.20, green: 0.35, blue: 0.45),
             UIColor(red: 0.45, green: 0.60, blue: 0.70, alpha: 1),
             UIColor(red: 0.20, green: 0.35, blue: 0.45, alpha: 1)),

            (Color(red: 0.80, green: 0.55, blue: 0.55), Color(red: 0.45, green: 0.25, blue: 0.30),
             UIColor(red: 0.80, green: 0.55, blue: 0.55, alpha: 1),
             UIColor(red: 0.45, green: 0.25, blue: 0.30, alpha: 1)),

            (Color(red: 0.55, green: 0.50, blue: 0.35), Color(red: 0.30, green: 0.25, blue: 0.15),
             UIColor(red: 0.55, green: 0.50, blue: 0.35, alpha: 1),
             UIColor(red: 0.30, green: 0.25, blue: 0.15, alpha: 1)),

            (Color(red: 0.35, green: 0.55, blue: 0.55), Color(red: 0.10, green: 0.30, blue: 0.30),
             UIColor(red: 0.35, green: 0.55, blue: 0.55, alpha: 1),
             UIColor(red: 0.10, green: 0.30, blue: 0.30, alpha: 1))
        ]
        let hash = abs(title.unicodeScalars.reduce(5381) { ($0 &* 33) &+ Int($1.value) })
        let p = palettes[hash % palettes.count]
        return Palette(colors: [p.0, p.1], uiColors: [p.2, p.3])
    }

    private static func initial(for title: String) -> String? {
        let trimmed = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let first = trimmed.first else { return nil }
        return String(first).uppercased()
    }
}
