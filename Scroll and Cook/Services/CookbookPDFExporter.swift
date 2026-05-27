//
//  CookbookPDFExporter.swift
//  Scroll and Cook
//
//  Erzeugt ein hochwertiges Kochbuch-PDF im klassischen Doppelseiten-Layout:
//
//   • Cover-Seite (Bild full-bleed + Titel + Untertitel, mit Verlauf)
//   • Pro Rezept eine Doppelseite:
//        Linke Seite – Foto vollflächig
//        Rechte Seite – Kapitel-Headline, großer Serifen-Titel,
//                       Meta-Zeile (Portionen · Zeit · Tags), Zutaten links,
//                       Schritte rechts, Notizen am Ende (kursiv)
//   • Seitenzahlen unten zentriert
//
//  Lange Rezepte brechen sauber auf zusätzliche Folge-Seiten um – ABER nur
//  wenn der Text wirklich nicht passt, kein unnötiges „Fortsetzung"-Doppel.
//

import Foundation
import UIKit
import CoreText

struct CookbookPDFExporter {

    enum ExportError: Error, LocalizedError {
        case emptyCookbook

        var errorDescription: String? {
            switch self {
            case .emptyCookbook: return AppLocalization.string("pdf.emptyCookbook")
            }
        }
    }

    // A4 in Punkten (1 pt = 1/72 inch)
    private let pageSize = CGSize(width: 595.27, height: 841.89)
    private let outerMargin: CGFloat = 48
    private let innerMargin: CGFloat = 56

    private let titleFont        = UIFont(name: "Georgia-Bold",   size: 30) ?? .boldSystemFont(ofSize: 30)
    private let coverTitleFont   = UIFont(name: "Georgia-Bold",   size: 44) ?? .boldSystemFont(ofSize: 44)
    private let subtitleFont     = UIFont(name: "Georgia-Italic", size: 18) ?? .italicSystemFont(ofSize: 18)
    private let chapterFont      = UIFont(name: "Georgia-Bold",   size: 9)  ?? .boldSystemFont(ofSize: 9)
    private let metaFont         = UIFont(name: "Georgia-Italic", size: 10) ?? .italicSystemFont(ofSize: 10)
    private let sectionLabelFont = UIFont(name: "Georgia-Bold",   size: 9)  ?? .boldSystemFont(ofSize: 9)
    private let ingredientFont   = UIFont(name: "Georgia-Italic", size: 10) ?? .italicSystemFont(ofSize: 10)
    private let notesFont        = UIFont(name: "Georgia-Italic", size: 10) ?? .italicSystemFont(ofSize: 10)
    private let pageNumberFont   = UIFont(name: "Georgia",        size: 9)  ?? .systemFont(ofSize: 9)

    private let chapterColor = UIColor.darkGray
    private let bodyColor    = UIColor(white: 0.15, alpha: 1)
    private let metaColor    = UIColor(white: 0.35, alpha: 1)
    private let accentRule   = UIColor(white: 0.75, alpha: 1)

    /// Erzeugt eine PDF-Datei aus dem Kochbuch im temporären Ordner und gibt
    /// die URL zurück – die kann direkt an einen `ShareLink` weitergegeben
    /// werden.
    func generate(cookbook: Cookbook) throws -> URL {
        let recipes = cookbook.recipes.sorted { $0.updatedAt > $1.updatedAt }
        guard !recipes.isEmpty else { throw ExportError.emptyCookbook }

        let safeName = sanitize(cookbook.title)
        let fileURL = URL(fileURLWithPath: NSTemporaryDirectory())
            .appendingPathComponent("\(safeName).pdf")
        try? FileManager.default.removeItem(at: fileURL)

        let renderer = UIGraphicsPDFRenderer(
            bounds: CGRect(origin: .zero, size: pageSize),
            format: pdfMetadata(for: cookbook)
        )

        try renderer.writePDF(to: fileURL) { ctx in
            // Cover-Seite (Seite 1, ohne Seitenzahl)
            ctx.beginPage()
            drawCoverPage(cookbook, in: ctx)

            // Pro Rezept: Foto-Seite (links) + Rezept-Seite (rechts) =
            // klassische Doppelseite.
            var pageNumber = 1
            for recipe in recipes {
                ctx.beginPage()
                pageNumber += 1
                drawPhotoPage(recipe: recipe, in: ctx)
                drawPageNumber(pageNumber, in: ctx)

                ctx.beginPage()
                pageNumber += 1
                drawRecipePage(recipe: recipe, in: ctx, pageNumber: pageNumber)
            }
        }

        return fileURL
    }

    // MARK: - Cover

    private func drawCoverPage(_ cookbook: Cookbook, in ctx: UIGraphicsPDFRendererContext) {
        let coverImage: UIImage = {
            if let path = cookbook.coverImagePath,
               let img = ImageStorage.loadImage(at: path) {
                return img
            }
            return PlaceholderImage.render(
                title: cookbook.title,
                symbol: "book.closed",
                size: CGSize(width: pageSize.width * 2, height: pageSize.height * 2)
            )
        }()
        drawAspectFill(image: coverImage, in: CGRect(origin: .zero, size: pageSize))

        // Verlauf unten für Schriftkontrast (sanfter als vorher, damit das
        // Cover-Foto nicht erschlagen wird)
        if let cg = ctx.cgContext as CGContext? {
            let colors = [
                UIColor.black.withAlphaComponent(0).cgColor,
                UIColor.black.withAlphaComponent(0.75).cgColor
            ] as CFArray
            let space = CGColorSpaceCreateDeviceRGB()
            if let gradient = CGGradient(colorsSpace: space, colors: colors, locations: [0, 1]) {
                cg.drawLinearGradient(
                    gradient,
                    start: CGPoint(x: 0, y: pageSize.height * 0.35),
                    end: CGPoint(x: 0, y: pageSize.height),
                    options: []
                )
            }
        }

        // Titel + Untertitel unten – Titel mit Word-Wrapping über bis zu
        // drei Zeilen (kein „abgeschnitten" mehr).
        let titleStyle = NSMutableParagraphStyle()
        titleStyle.alignment = .center
        titleStyle.lineBreakMode = .byWordWrapping
        titleStyle.lineHeightMultiple = 1.05

        let titleAttr: [NSAttributedString.Key: Any] = [
            .font: coverTitleFont,
            .foregroundColor: UIColor.white,
            .paragraphStyle: titleStyle,
            .shadow: dropShadow()
        ]
        let title = NSAttributedString(string: cookbook.title, attributes: titleAttr)

        // Tatsächlich benötigte Höhe bestimmen (max 3 Zeilen)
        let availableWidth = pageSize.width - 2 * outerMargin
        let titleBox = title.boundingRect(
            with: CGSize(width: availableWidth, height: .greatestFiniteMagnitude),
            options: [.usesLineFragmentOrigin, .usesFontLeading],
            context: nil
        )
        let titleHeight = min(titleBox.height, coverTitleFont.lineHeight * 3.2)

        let subtitleHeight: CGFloat = (cookbook.subtitle?.isEmpty == false) ? 26 : 0
        let bottomPadding: CGFloat = 70
        let titleY = pageSize.height - bottomPadding - subtitleHeight - titleHeight

        title.draw(
            with: CGRect(x: outerMargin, y: titleY, width: availableWidth, height: titleHeight),
            options: .usesLineFragmentOrigin,
            context: nil
        )

        if let subtitle = cookbook.subtitle, !subtitle.isEmpty {
            let subStyle = NSMutableParagraphStyle()
            subStyle.alignment = .center
            let subAttr: [NSAttributedString.Key: Any] = [
                .font: subtitleFont,
                .foregroundColor: UIColor.white.withAlphaComponent(0.95),
                .paragraphStyle: subStyle,
                .shadow: dropShadow()
            ]
            let subString = NSAttributedString(string: subtitle, attributes: subAttr)
            subString.draw(
                with: CGRect(
                    x: outerMargin,
                    y: titleY + titleHeight + 6,
                    width: availableWidth,
                    height: 26
                ),
                options: .usesLineFragmentOrigin,
                context: nil
            )
        }
    }

    private func dropShadow() -> NSShadow {
        let s = NSShadow()
        s.shadowColor = UIColor.black.withAlphaComponent(0.55)
        s.shadowOffset = CGSize(width: 0, height: 1)
        s.shadowBlurRadius = 4
        return s
    }

    // MARK: - Foto-Seite

    private func drawPhotoPage(recipe: Recipe, in ctx: UIGraphicsPDFRendererContext) {
        let image = loadCover(for: recipe)
        drawAspectFill(image: image, in: CGRect(origin: .zero, size: pageSize))
    }

    private func loadCover(for recipe: Recipe) -> UIImage {
        if let path = recipe.imagePath {
            if let scheme = URL(string: path)?.scheme?.lowercased(),
               scheme == "http" || scheme == "https",
               let url = URL(string: path),
               let data = try? Data(contentsOf: url),
               let img = UIImage(data: data) {
                return img
            }
            if let img = ImageStorage.loadImage(at: path) {
                return img
            }
        }
        return PlaceholderImage.render(
            title: recipe.title,
            symbol: "fork.knife",
            size: CGSize(width: pageSize.width * 2, height: pageSize.height * 2)
        )
    }

    // MARK: - Rezept-Seite

    /// Zeichnet die Rezept-Seite (Zutaten/Schritte/Notizen) auf EINE Seite.
    /// Wenn der Schritt-Text bei Standard-Abständen nicht passt, werden
    /// `paragraphSpacing` und `lineHeightMultiple` schrittweise reduziert –
    /// notfalls auch die Schriftgröße – bis alles passt. So bleibt jedes
    /// Rezept immer auf einer Doppelseite (Foto links, Text rechts).
    private func drawRecipePage(
        recipe: Recipe,
        in ctx: UIGraphicsPDFRendererContext,
        pageNumber: Int
    ) {
        let chapterHeader: String = {
            if let title = recipe.cookbook?.title {
                return AppLocalization.format("pdf.chapter %@", title).uppercased()
            }
            return AppLocalization.string("pdf.recipesFallback")
        }()

        let titleString = NSAttributedString(
            string: recipe.title,
            attributes: [
                .font: titleFont,
                .foregroundColor: bodyColor,
                .paragraphStyle: rightStyle
            ]
        )

        let ingredientText = buildIngredientText(recipe.ingredients)
        let metaLine       = buildMetaLine(for: recipe)
        let notesText      = buildNotesText(recipe.notes)
        let summaryText    = buildSummaryText(recipe.summary)

        // Layout-Konstanten
        let contentBottom: CGFloat = pageSize.height - 64
        let columnGap: CGFloat = 22
        let leftWidth  = (pageSize.width - 2 * innerMargin) * 0.32
        let rightWidth = (pageSize.width - 2 * innerMargin) - leftWidth - columnGap
        let columnLeftX  = innerMargin
        let columnRightX = innerMargin + leftWidth + columnGap

        // Header (Kapitel + Titel) – die Seite wurde bereits in generate() geöffnet
        drawRecipePageHeader(chapter: chapterHeader, titleString: titleString)

        // Meta-Zeile (Portionen · Zeit · Tags) unter dem Titel
        var yCursor: CGFloat = 196
        if !metaLine.string.isEmpty {
            metaLine.draw(
                with: CGRect(
                    x: innerMargin,
                    y: yCursor,
                    width: pageSize.width - 2 * innerMargin,
                    height: 32
                ),
                options: .usesLineFragmentOrigin,
                context: nil
            )
            yCursor += metaLine.singleLineHeight + 6
        }
        drawHairline(at: yCursor)
        yCursor += 14

        // Optionaler Summary-Block (über beide Spalten)
        if !summaryText.string.isEmpty {
            let summaryHeight = summaryText.boundingRect(
                with: CGSize(width: pageSize.width - 2 * innerMargin, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            ).height
            let cappedHeight = min(summaryHeight, 70)
            summaryText.draw(
                with: CGRect(x: innerMargin, y: yCursor, width: pageSize.width - 2 * innerMargin, height: cappedHeight),
                options: .usesLineFragmentOrigin,
                context: nil
            )
            yCursor += cappedHeight + 14
        }

        // Section-Labels über den Spalten
        let columnTop = yCursor + 4
        drawSectionLabel(AppLocalization.string("pdf.ingredients"),   x: columnLeftX,  y: columnTop, width: leftWidth,  alignment: .right)
        drawSectionLabel(AppLocalization.string("pdf.preparation"), x: columnRightX, y: columnTop, width: rightWidth, alignment: .left)

        let columnContentTop = columnTop + 22

        // Notiz-Block am Ende (falls vorhanden) reservieren
        var bottomReserved: CGFloat = 0
        let notesHeight: CGFloat
        if !notesText.string.isEmpty {
            let nh = notesText.boundingRect(
                with: CGSize(width: pageSize.width - 2 * innerMargin, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            ).height
            notesHeight = min(nh, 110)
            bottomReserved = notesHeight + 28 + 14 // Inhalt + Label + Hairline-Abstand
        } else {
            notesHeight = 0
        }

        let availableColumnHeight = contentBottom - columnContentTop - bottomReserved

        // Zutaten links
        let leftFrame = CGRect(
            x: columnLeftX,
            y: columnContentTop,
            width: leftWidth,
            height: availableColumnHeight
        )
        ingredientText.draw(with: leftFrame, options: .usesLineFragmentOrigin, context: nil)

        // Schritte rechts – mit dynamischer Spacing-Anpassung damit ALLES passt.
        let rightFrame = CGRect(
            x: columnRightX,
            y: columnContentTop,
            width: rightWidth,
            height: availableColumnHeight
        )
        drawStepsFitting(
            steps: recipe.steps,
            in: rightFrame
        )

        // Notizen am Seitenende
        if !notesText.string.isEmpty {
            let notesBlockHeight = notesHeight + 18
            let notesY = contentBottom - notesBlockHeight
            drawHairline(at: notesY - 8)
            drawSectionLabel(
                "NOTIZEN",
                x: innerMargin, y: notesY,
                width: pageSize.width - 2 * innerMargin,
                alignment: .left
            )
            notesText.draw(
                with: CGRect(
                    x: innerMargin,
                    y: notesY + 16,
                    width: pageSize.width - 2 * innerMargin,
                    height: notesHeight
                ),
                options: .usesLineFragmentOrigin,
                context: nil
            )
        }

        drawPageNumber(pageNumber, in: ctx)
    }

    /// Zeichnet die Schritte und passt Abstände/Schrift dynamisch an, bis
    /// alles im verfügbaren Rechteck Platz findet. Reihenfolge:
    ///   1. paragraphSpacing 10 → 8 → 6 → 4 → 2
    ///   2. lineHeightMultiple 1.30 → 1.22 → 1.15 → 1.08
    ///   3. Schriftgröße 11 → 10.5 → 10 → 9.5 → 9
    /// Wenn dann immer noch zu viel: nimm die kompakteste Variante, der
    /// Inhalt wird ggf. unten weich abgeschnitten – das passiert in der
    /// Praxis nur bei extrem langen Rezepten.
    private func drawStepsFitting(steps: [InstructionStep], in rect: CGRect) {
        let sortedSteps = steps.sorted { $0.orderIndex < $1.orderIndex }

        // Mögliche Spacing/Font-Kombinationen, in aufsteigender „Verdichtung":
        struct Variant { let spacing: CGFloat; let lineMult: CGFloat; let fontSize: CGFloat }
        let variants: [Variant] = [
            .init(spacing: 10, lineMult: 1.30, fontSize: 11),
            .init(spacing:  8, lineMult: 1.30, fontSize: 11),
            .init(spacing:  6, lineMult: 1.25, fontSize: 11),
            .init(spacing:  6, lineMult: 1.20, fontSize: 11),
            .init(spacing:  4, lineMult: 1.18, fontSize: 11),
            .init(spacing:  4, lineMult: 1.15, fontSize: 10.5),
            .init(spacing:  3, lineMult: 1.12, fontSize: 10.5),
            .init(spacing:  3, lineMult: 1.10, fontSize: 10),
            .init(spacing:  2, lineMult: 1.08, fontSize: 10),
            .init(spacing:  2, lineMult: 1.05, fontSize: 9.5),
            .init(spacing:  2, lineMult: 1.00, fontSize: 9)
        ]

        for variant in variants {
            let text = buildStepsText(
                sortedSteps,
                paragraphSpacing: variant.spacing,
                lineHeightMultiple: variant.lineMult,
                fontSize: variant.fontSize
            )
            let needed = text.boundingRect(
                with: CGSize(width: rect.width, height: .greatestFiniteMagnitude),
                options: [.usesLineFragmentOrigin, .usesFontLeading],
                context: nil
            ).height
            if needed <= rect.height {
                text.draw(with: rect, options: .usesLineFragmentOrigin, context: nil)
                return
            }
        }

        // Fallback: kompakteste Variante, akzeptiere Überlauf-Beschnitt.
        let last = variants.last!
        let text = buildStepsText(
            sortedSteps,
            paragraphSpacing: last.spacing,
            lineHeightMultiple: last.lineMult,
            fontSize: last.fontSize
        )
        text.draw(with: rect, options: .usesLineFragmentOrigin, context: nil)
    }

    private func drawRecipePageHeader(
        chapter: String,
        titleString: NSAttributedString
    ) {
        let chapterAttr: [NSAttributedString.Key: Any] = [
            .font: chapterFont,
            .foregroundColor: chapterColor,
            .kern: 2.5,
            .paragraphStyle: rightStyle
        ]
        let chapterText = NSAttributedString(string: chapter, attributes: chapterAttr)
        chapterText.draw(with: CGRect(
            x: innerMargin,
            y: 48,
            width: pageSize.width - 2 * innerMargin,
            height: 14
        ), options: .usesLineFragmentOrigin, context: nil)

        let titleRect = CGRect(
            x: innerMargin,
            y: 78,
            width: pageSize.width - 2 * innerMargin,
            height: 110
        )
        titleString.draw(with: titleRect, options: .usesLineFragmentOrigin, context: nil)
    }

    // MARK: - Text-Bausteine

    private func buildMetaLine(for recipe: Recipe) -> NSAttributedString {
        var parts: [String] = []

        if let servings = recipe.servings, servings > 0 {
            parts.append("\(servings) \(servings == 1 ? AppLocalization.string("pdf.portion") : AppLocalization.string("pdf.portions"))")
        }
        if let total = recipe.totalTimeMinutes, total > 0 {
            parts.append(formatMinutes(total))
        } else {
            let prep = recipe.prepTimeMinutes ?? 0
            let cook = recipe.cookTimeMinutes ?? 0
            if prep + cook > 0 {
                parts.append(formatMinutes(prep + cook))
            }
        }
        if !recipe.tags.isEmpty {
            let tagPart = recipe.tags
                .prefix(4)
                .map { "#\($0)" }
                .joined(separator: "  ")
            parts.append(tagPart)
        }

        guard !parts.isEmpty else { return NSAttributedString() }

        let style = NSMutableParagraphStyle()
        style.alignment = .left
        style.lineBreakMode = .byTruncatingTail

        let separator = "   ·   "
        return NSAttributedString(
            string: parts.joined(separator: separator),
            attributes: [
                .font: metaFont,
                .foregroundColor: metaColor,
                .paragraphStyle: style,
                .kern: 0.2
            ]
        )
    }

    private func formatMinutes(_ minutes: Int) -> String {
        if minutes >= 60 {
            let hours = minutes / 60
            let rest = minutes % 60
            if rest == 0 { return "\(hours) Std" }
            return "\(hours) Std \(rest) Min"
        }
        return "\(minutes) Min"
    }

    private func buildSummaryText(_ summary: String?) -> NSAttributedString {
        guard let summary, !summary.isEmpty else { return NSAttributedString() }
        let trimmed = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return NSAttributedString() }

        let style = NSMutableParagraphStyle()
        style.alignment = .left
        style.lineBreakMode = .byWordWrapping
        style.lineHeightMultiple = 1.2

        return NSAttributedString(
            string: trimmed,
            attributes: [
                .font: UIFont(name: "Georgia-Italic", size: 11) ?? .italicSystemFont(ofSize: 11),
                .foregroundColor: metaColor,
                .paragraphStyle: style
            ]
        )
    }

    private func buildNotesText(_ notes: String?) -> NSAttributedString {
        guard let notes, !notes.isEmpty else { return NSAttributedString() }
        let trimmed = notes.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return NSAttributedString() }

        let style = NSMutableParagraphStyle()
        style.alignment = .left
        style.lineBreakMode = .byWordWrapping
        style.lineHeightMultiple = 1.25

        return NSAttributedString(
            string: trimmed,
            attributes: [
                .font: notesFont,
                .foregroundColor: bodyColor,
                .paragraphStyle: style
            ]
        )
    }

    private func buildIngredientText(_ ingredients: [Ingredient]) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.alignment = .right
        style.lineBreakMode = .byWordWrapping
        style.paragraphSpacing = 6
        style.lineHeightMultiple = 1.25

        let attr: [NSAttributedString.Key: Any] = [
            .font: ingredientFont,
            .foregroundColor: bodyColor,
            .paragraphStyle: style
        ]
        let result = NSMutableAttributedString()
        let sorted = ingredients.sorted { $0.orderIndex < $1.orderIndex }
        for ingredient in sorted {
            let line = formatIngredient(ingredient)
            result.append(NSAttributedString(string: line + "\n", attributes: attr))
        }
        return result
    }

    private func formatIngredient(_ i: Ingredient) -> String {
        var parts: [String] = []
        if let amount = i.amount, !amount.isEmpty { parts.append(amount) }
        if let unit = i.unit, !unit.isEmpty { parts.append(unit) }
        parts.append(i.name)
        if let note = i.note, !note.isEmpty {
            return parts.joined(separator: " ") + " (\(note))"
        }
        return parts.joined(separator: " ")
    }

    private func buildStepsText(
        _ steps: [InstructionStep],
        paragraphSpacing: CGFloat = 10,
        lineHeightMultiple: CGFloat = 1.3,
        fontSize: CGFloat = 11
    ) -> NSAttributedString {
        let style = NSMutableParagraphStyle()
        style.alignment = .justified
        style.lineBreakMode = .byWordWrapping
        style.paragraphSpacing = paragraphSpacing
        style.lineHeightMultiple = lineHeightMultiple

        let bodyVariant     = UIFont(name: "Georgia",      size: fontSize) ?? .systemFont(ofSize: fontSize)
        let bodyBoldVariant = UIFont(name: "Georgia-Bold", size: fontSize) ?? .boldSystemFont(ofSize: fontSize)

        let result = NSMutableAttributedString()
        let sorted = steps.sorted { $0.orderIndex < $1.orderIndex }
        for (idx, step) in sorted.enumerated() {
            let numberAttr: [NSAttributedString.Key: Any] = [
                .font: bodyBoldVariant,
                .foregroundColor: bodyColor,
                .paragraphStyle: style
            ]
            let textAttr: [NSAttributedString.Key: Any] = [
                .font: bodyVariant,
                .foregroundColor: bodyColor,
                .paragraphStyle: style
            ]
            result.append(NSAttributedString(string: "\(idx + 1). ", attributes: numberAttr))
            result.append(NSAttributedString(string: step.text, attributes: textAttr))
            if idx < sorted.count - 1 {
                result.append(NSAttributedString(string: "\n\n", attributes: textAttr))
            }
        }
        return result
    }

    // MARK: - Core-Text Helper

    /// Zeichnet einen attributed-String in ein Rechteck und gibt den
    /// gezeichneten Range (NSRange) zurück. So können wir den Rest auf eine
    /// Folgeseite verschieben.
    @discardableResult
    private func drawAttributedString(_ string: NSAttributedString, in rect: CGRect) -> NSRange {
        guard let ctx = UIGraphicsGetCurrentContext() else {
            return NSRange(location: string.length, length: 0)
        }
        guard string.length > 0 else {
            return NSRange(location: 0, length: 0)
        }
        let framesetter = CTFramesetterCreateWithAttributedString(string)
        let path = CGMutablePath()
        path.addRect(CGRect(x: rect.minX, y: 0, width: rect.width, height: rect.height))

        ctx.saveGState()
        ctx.translateBy(x: 0, y: rect.maxY)
        ctx.scaleBy(x: 1, y: -1)

        let frame = CTFramesetterCreateFrame(framesetter, CFRangeMake(0, 0), path, nil)
        CTFrameDraw(frame, ctx)
        let visibleRange = CTFrameGetVisibleStringRange(frame)
        ctx.restoreGState()

        return NSRange(location: visibleRange.location, length: visibleRange.length)
    }

    private func drawPageNumber(_ number: Int, in ctx: UIGraphicsPDFRendererContext) {
        let attr: [NSAttributedString.Key: Any] = [
            .font: pageNumberFont,
            .foregroundColor: chapterColor,
            .paragraphStyle: centeredStyle
        ]
        let str = NSAttributedString(string: "\(number)", attributes: attr)
        str.draw(with: CGRect(
            x: 0,
            y: pageSize.height - 36,
            width: pageSize.width,
            height: 16
        ), options: .usesLineFragmentOrigin, context: nil)
    }

    // MARK: - Drawing Helpers

    private func drawSectionLabel(
        _ text: String,
        x: CGFloat,
        y: CGFloat,
        width: CGFloat,
        alignment: NSTextAlignment
    ) {
        let style = NSMutableParagraphStyle()
        style.alignment = alignment
        let attr: [NSAttributedString.Key: Any] = [
            .font: sectionLabelFont,
            .foregroundColor: chapterColor,
            .kern: 2.0,
            .paragraphStyle: style
        ]
        let str = NSAttributedString(string: text, attributes: attr)
        str.draw(
            with: CGRect(x: x, y: y, width: width, height: 14),
            options: .usesLineFragmentOrigin,
            context: nil
        )
    }

    private func drawHairline(at y: CGFloat) {
        guard let cg = UIGraphicsGetCurrentContext() else { return }
        cg.saveGState()
        cg.setStrokeColor(accentRule.cgColor)
        cg.setLineWidth(0.5)
        cg.beginPath()
        cg.move(to: CGPoint(x: innerMargin, y: y))
        cg.addLine(to: CGPoint(x: pageSize.width - innerMargin, y: y))
        cg.strokePath()
        cg.restoreGState()
    }

    private var centeredStyle: NSParagraphStyle {
        let s = NSMutableParagraphStyle()
        s.alignment = .center
        return s
    }

    private var rightStyle: NSParagraphStyle {
        let s = NSMutableParagraphStyle()
        s.alignment = .right
        s.lineBreakMode = .byWordWrapping
        return s
    }

    /// Zeichnet ein Bild als "aspect-fill" in einem Rechteck – Überstand wird
    /// abgeschnitten.
    private func drawAspectFill(image: UIImage, in rect: CGRect) {
        guard let ctx = UIGraphicsGetCurrentContext() else { return }
        ctx.saveGState()
        ctx.addRect(rect)
        ctx.clip()

        let imageRatio = image.size.width / image.size.height
        let rectRatio = rect.width / rect.height
        var drawRect = rect
        if imageRatio > rectRatio {
            let scaledWidth = rect.height * imageRatio
            drawRect = CGRect(
                x: rect.midX - scaledWidth / 2,
                y: rect.minY,
                width: scaledWidth,
                height: rect.height
            )
        } else {
            let scaledHeight = rect.width / imageRatio
            drawRect = CGRect(
                x: rect.minX,
                y: rect.midY - scaledHeight / 2,
                width: rect.width,
                height: scaledHeight
            )
        }
        image.draw(in: drawRect)
        ctx.restoreGState()
    }

    private func pdfMetadata(for cookbook: Cookbook) -> UIGraphicsPDFRendererFormat {
        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: cookbook.title,
            kCGPDFContextAuthor as String: "Scroll and Cook",
            kCGPDFContextCreator as String: "Scroll and Cook"
        ]
        return format
    }

    private func sanitize(_ name: String) -> String {
        let invalid = CharacterSet(charactersIn: "/\\?%*|\"<>:")
        return name
            .components(separatedBy: invalid)
            .joined(separator: "-")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

// MARK: - NSAttributedString helper

private extension NSAttributedString {
    /// Höhe einer einzelnen Zeile in dieser Schrift (für Metadata-Lines).
    var singleLineHeight: CGFloat {
        guard length > 0 else { return 0 }
        let font = attribute(.font, at: 0, effectiveRange: nil) as? UIFont
        return (font?.lineHeight ?? 12) + 2
    }
}
