//
//  ImageCropperSheet.swift
//  Scroll and Cook
//
//  Eigenes Crop-Sheet für Rezept- und Kochbuch-Cover. Der Nutzer wählt einen
//  Ausschnitt im Ziel-Seitenverhältnis (z. B. 4:3 für Kochbuch-Karten):
//  zoomen mit zwei Fingern, verschieben mit einem.
//
//  Garantien dieser Implementierung:
//   • KEIN schwarzer Rand: das Bild füllt den Crop-Rahmen IMMER vollständig.
//     - minScale = 1.0 (zoom-out unter „füllt den Rahmen" ist verboten)
//     - Pan-Offset wird so geklemmt, dass die Bildkanten den Rahmen nicht
//       freigeben.
//   • Die Crop-Berechnung verwendet exakt die selbe Bildschirm-Geometrie
//     wie die Anzeige (`baseFillScale * userScale`), damit das gespeicherte
//     Bild 1:1 dem entspricht, was der Nutzer sieht.
//

import SwiftUI
import UIKit

struct ImageCropperSheet: View {
@EnvironmentObject private var language: LanguageManager
    @Environment(\.dismiss) private var dismiss

    let image: UIImage
    /// Breite / Höhe, z. B. 4/3 für klassische Kochbuch-Cover.
    let aspectRatio: CGFloat
    let onCrop: (UIImage) -> Void

    @State private var scale: CGFloat = 1.0
    @State private var accumulatedScale: CGFloat = 1.0
    @State private var offset: CGSize = .zero
    @State private var accumulatedOffset: CGSize = .zero
    @State private var lastCropFrameSize: CGSize = .zero

    var body: some View {
        NavigationStack {
            GeometryReader { geo in
                let cropFrame = computeCropFrame(in: geo.size)
                let base = baseFillScale(forCropSize: cropFrame.size)
                let displayedW = image.size.width * base * scale
                let displayedH = image.size.height * base * scale

                ZStack {
                    Color.black.ignoresSafeArea()

                    // Das gesamte Bild – frei verschiebbar und zoombar, aber
                    // immer mindestens so groß wie der Crop-Rahmen.
                    Image(uiImage: image)
                        .resizable()
                        .interpolation(.high)
                        .frame(width: displayedW, height: displayedH)
                        .offset(offset)
                        .frame(width: geo.size.width, height: geo.size.height)
                        .gesture(combinedGesture(in: cropFrame.size, displayed: CGSize(width: displayedW, height: displayedH)))
                        .clipped()

                    // Abdunkler-Maske außerhalb des Crop-Rahmens
                    Path { path in
                        path.addRect(CGRect(origin: .zero, size: geo.size))
                        path.addRect(cropFrame)
                    }
                    .fill(Color.black.opacity(0.55), style: FillStyle(eoFill: true))
                    .allowsHitTesting(false)

                    // Crop-Rahmen
                    Rectangle()
                        .strokeBorder(Color.white, lineWidth: 2)
                        .frame(width: cropFrame.width, height: cropFrame.height)
                        .position(x: cropFrame.midX, y: cropFrame.midY)
                        .allowsHitTesting(false)

                    // Drittel-Raster (klassische Foto-Komposition)
                    GridOverlay()
                        .stroke(Color.white.opacity(0.35), lineWidth: 0.5)
                        .frame(width: cropFrame.width, height: cropFrame.height)
                        .position(x: cropFrame.midX, y: cropFrame.midY)
                        .allowsHitTesting(false)
                }
                .overlay(alignment: .bottom) {
                    bottomBar
                        .padding(.bottom, 24)
                }
                .onAppear {
                    lastCropFrameSize = cropFrame.size
                }
                .onChange(of: geo.size) { _, newSize in
                    lastCropFrameSize = computeCropFrame(in: newSize).size
                }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.localized("common.cancel")) { dismiss() }
                        .foregroundStyle(.white)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(language.localized("common.reset")) { reset() }
                        .foregroundStyle(.white)
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
            .navigationTitle(language.localized("crop.title"))
            .navigationBarTitleDisplayMode(.inline)
            .preferredColorScheme(.dark)
        }
    }

    // MARK: - Bottom-Bar mit Übernehmen-Button

    private var bottomBar: some View {
        Button {
            performCrop()
        } label: {
            Label(language.localized("crop.apply"), systemImage: "checkmark")
                .font(.headline)
                .padding(.horizontal, 28)
                .padding(.vertical, 14)
                .background(
                    Capsule()
                        .fill(Color.white)
                        .shadow(color: .black.opacity(0.3), radius: 8, y: 2)
                )
                .foregroundStyle(.black)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Gesten

    /// Magnification + Drag kombiniert. Beim Loslassen wird der Offset
    /// geklemmt, sodass die Bildkanten den Crop-Rahmen nie freigeben.
    private func combinedGesture(in cropSize: CGSize, displayed: CGSize) -> some Gesture {
        SimultaneousGesture(
            MagnificationGesture()
                .onChanged { value in
                    let proposed = accumulatedScale * value
                    scale = min(max(proposed, 1.0), 6.0)
                    offset = clampOffset(
                        offset,
                        cropSize: cropSize,
                        displayedSize: CGSize(
                            width: image.size.width * baseFillScale(forCropSize: cropSize) * scale,
                            height: image.size.height * baseFillScale(forCropSize: cropSize) * scale
                        )
                    )
                }
                .onEnded { _ in
                    accumulatedScale = scale
                    accumulatedOffset = offset
                },
            DragGesture()
                .onChanged { value in
                    let proposed = CGSize(
                        width: accumulatedOffset.width + value.translation.width,
                        height: accumulatedOffset.height + value.translation.height
                    )
                    offset = clampOffset(proposed, cropSize: cropSize, displayedSize: displayed)
                }
                .onEnded { _ in
                    accumulatedOffset = offset
                }
        )
    }

    /// Begrenzt den Offset so, dass die Bildkanten nie in den Crop-Rahmen
    /// hineinragen können. Maximaler Verschiebebetrag = halbe Differenz aus
    /// angezeigter Bildgröße und Crop-Rahmen-Größe.
    private func clampOffset(
        _ proposed: CGSize,
        cropSize: CGSize,
        displayedSize: CGSize
    ) -> CGSize {
        let maxX = max(0, (displayedSize.width  - cropSize.width)  / 2)
        let maxY = max(0, (displayedSize.height - cropSize.height) / 2)
        return CGSize(
            width:  min(max(proposed.width,  -maxX), maxX),
            height: min(max(proposed.height, -maxY), maxY)
        )
    }

    private func reset() {
        withAnimation(.snappy) {
            scale = 1
            accumulatedScale = 1
            offset = .zero
            accumulatedOffset = .zero
        }
    }

    // MARK: - Layout

    /// Crop-Rahmen: in die Mitte gesetzt, möglichst groß, aber im
    /// Ziel-Seitenverhältnis innerhalb der verfügbaren Fläche.
    /// Lässt unten 140pt Platz für den Übernehmen-Button.
    private func computeCropFrame(in size: CGSize) -> CGRect {
        let horizontalInset: CGFloat = 24
        let topInset: CGFloat        = 24
        let bottomInset: CGFloat     = 130    // Button
        let availableWidth  = size.width - 2 * horizontalInset
        let availableHeight = size.height - topInset - bottomInset

        let frameWidth: CGFloat
        let frameHeight: CGFloat
        if availableWidth / availableHeight > aspectRatio {
            frameHeight = availableHeight
            frameWidth = availableHeight * aspectRatio
        } else {
            frameWidth = availableWidth
            frameHeight = availableWidth / aspectRatio
        }
        return CGRect(
            x: (size.width - frameWidth) / 2,
            y: topInset + (availableHeight - frameHeight) / 2,
            width: frameWidth,
            height: frameHeight
        )
    }

    /// Basis-Skalierung: damit das Bild den Crop-Rahmen mindestens
    /// vollständig ausfüllt (= scaledToFill auf den Crop-Rahmen).
    private func baseFillScale(forCropSize cropSize: CGSize) -> CGFloat {
        let imgSize = image.size
        guard imgSize.width > 0 && imgSize.height > 0 else { return 1 }
        return max(cropSize.width / imgSize.width, cropSize.height / imgSize.height)
    }

    // MARK: - Crop-Berechnung

    private func performCrop() {
        let cropSize = lastCropFrameSize == .zero
            ? CGSize(width: 300, height: 300 / aspectRatio)
            : lastCropFrameSize

        let cropped = renderCroppedImage(forCropSize: cropSize)
        onCrop(cropped)
        dismiss()
    }

    /// Rechnet den User-sichtbaren Crop-Rahmen in Original-Bildkoordinaten
    /// um und schneidet das Bild dort heraus. Garantiert, dass NIE über die
    /// Bildkanten hinaus gecroppt wird (also kein schwarzer Rand entsteht).
    private func renderCroppedImage(forCropSize cropSize: CGSize) -> UIImage {
        let normalized = image.normalizedOrientation()
        let imageSize = normalized.size
        guard imageSize.width > 0 && imageSize.height > 0 else { return normalized }

        let base = baseFillScale(forCropSize: cropSize)
        let effective = base * scale          // Pt-pro-Bild-Pixel auf Bildschirm
        guard effective > 0 else { return normalized }

        // Sichtbarer Bild-Ausschnitt in Bild-Pixeln:
        let cropWidthInImage  = cropSize.width  / effective
        let cropHeightInImage = cropSize.height / effective

        // Offset auf dem Bildschirm → Offset im Bild:
        // 1 Bildschirm-Punkt entspricht 1/effective Bild-Pixeln.
        let offsetXInImage = offset.width  / effective
        let offsetYInImage = offset.height / effective

        // Mittelpunkt des Crop-Rechtecks im Bild (positive Offset-Y nach
        // unten in SwiftUI = Bild nach unten verschieben = Crop wandert
        // nach oben).
        var centerX = imageSize.width  / 2 - offsetXInImage
        var centerY = imageSize.height / 2 - offsetYInImage

        // Sicher in die Bild-Bounds klemmen (sollte durch Pan-Clamp schon
        // erfüllt sein, aber als Hardcheck gegen Rundungsfehler):
        centerX = max(cropWidthInImage  / 2, min(centerX, imageSize.width  - cropWidthInImage  / 2))
        centerY = max(cropHeightInImage / 2, min(centerY, imageSize.height - cropHeightInImage / 2))

        var cropRect = CGRect(
            x: centerX - cropWidthInImage  / 2,
            y: centerY - cropHeightInImage / 2,
            width: cropWidthInImage,
            height: cropHeightInImage
        ).integral

        // Letzte Sicherheit: nicht über die Bild-Bounds hinaus.
        cropRect.origin.x = max(0, min(cropRect.origin.x, imageSize.width  - cropRect.size.width))
        cropRect.origin.y = max(0, min(cropRect.origin.y, imageSize.height - cropRect.size.height))

        // UIImage.size ist in Points (×scale = Pixel). Wir cropen das
        // CGImage in Pixel-Koordinaten → Multiplikation mit normalized.scale.
        let pxRect = CGRect(
            x: cropRect.origin.x * normalized.scale,
            y: cropRect.origin.y * normalized.scale,
            width:  cropRect.size.width  * normalized.scale,
            height: cropRect.size.height * normalized.scale
        ).integral

        if let cg = normalized.cgImage?.cropping(to: pxRect) {
            return UIImage(cgImage: cg, scale: normalized.scale, orientation: .up)
        }
        return normalized
    }
}

// MARK: - Helpers

private extension UIImage {
    /// Wandelt das Bild in eine Variante mit `.up`-Orientierung, damit nachfolgende
    /// CGImage-Operationen keine verdrehten Ergebnisse liefern.
    func normalizedOrientation() -> UIImage {
        guard imageOrientation != .up else { return self }
        let renderer = UIGraphicsImageRenderer(size: size, format: .default())
        return renderer.image { _ in
            draw(in: CGRect(origin: .zero, size: size))
        }
    }
}

private struct GridOverlay: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let thirdW = rect.width / 3
        let thirdH = rect.height / 3
        for i in 1...2 {
            let x = rect.minX + CGFloat(i) * thirdW
            path.move(to: CGPoint(x: x, y: rect.minY))
            path.addLine(to: CGPoint(x: x, y: rect.maxY))
            let y = rect.minY + CGFloat(i) * thirdH
            path.move(to: CGPoint(x: rect.minX, y: y))
            path.addLine(to: CGPoint(x: rect.maxX, y: y))
        }
        return path
    }
}
