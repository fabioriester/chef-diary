//
//  CoverImagePicker.swift
//  Scroll and Cook
//
//  Wiederverwendbare Bildauswahl für Kochbücher und Rezepte. Nach dem
//  Auswählen aus der Foto-Library landet das Bild zuerst im `ImageCropperSheet`,
//  damit der Nutzer selbst entscheiden kann, welcher Ausschnitt am Ende
//  als Cover landet (Schrift liegt nie über dem Foto – siehe Karten-Layout).
//
//  Außerdem: bei einem schon vorhandenen Cover (auch lokal gespeicherte
//  Bilder, die ursprünglich automatisch importiert wurden) erscheint ein
//  „Zuschneiden"-Button, der das aktuelle Bild im Cropper öffnet – ohne dass
//  man erst neu auswählen muss.
//

import SwiftUI
import PhotosUI
import UIKit

struct CoverImagePicker: View {
@EnvironmentObject private var language: LanguageManager
    @Binding var imagePath: String?
    var height: CGFloat = 180
    var placeholderIcon: String = "photo"
    var placeholderTitle: String = ""
    /// Ziel-Seitenverhältnis (Breite/Höhe) für den Crop-Rahmen.
    /// Default 4:3 für Kochbuch-Karten; Rezept-Details bekommen 16:9.
    var aspectRatio: CGFloat = 4.0 / 3.0

    @State private var pickerItem: PhotosPickerItem?
    @State private var pendingCropImage: UIImage?
    @State private var isReplacing = false
    @State private var isLoadingForCrop = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                RecipeImageView(
                    path: imagePath,
                    placeholderTitle: placeholderTitle,
                    placeholderSymbol: placeholderIcon
                )
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                if isReplacing || isLoadingForCrop {
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .fill(.black.opacity(0.35))
                    ProgressView().tint(.white)
                }
            }
            .frame(height: height)
            .clipped()

            actionButtons

            if let errorMessage {
                Text(errorMessage)
                    .font(.caption)
                    .foregroundStyle(.red)
            }
        }
        .onChange(of: pickerItem) { _, newItem in
            guard let newItem else { return }
            Task { await load(newItem) }
        }
        .sheet(item: Binding(
            get: { pendingCropImage.map { CroppingImageWrapper(image: $0) } },
            set: { pendingCropImage = $0?.image }
        )) { wrapper in
            ImageCropperSheet(
                image: wrapper.image,
                aspectRatio: aspectRatio
            ) { croppedImage in
                Task { await saveCropped(croppedImage) }
            }
        }
    }

    // MARK: - Action-Buttons (nur Icons – kompakte, runde Pills)

    /// Bei vorhandenem Bild drei runde Icon-Buttons: Zuschneiden · Ersetzen ·
    /// Entfernen. Bei leerem Bild ein größerer Auswahl-Button mit Text.
    @ViewBuilder
    private var actionButtons: some View {
        if imagePath == nil {
            PhotosPicker(
                selection: $pickerItem,
                matching: .images,
                photoLibrary: .shared()
            ) {
                Label(language.localized("cover.pickImage"), systemImage: "photo.on.rectangle")
                    .font(.callout.weight(.medium))
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .frame(maxWidth: .infinity)
                    .background(Capsule().fill(Color.accentColor.opacity(0.12)))
                    .foregroundStyle(Color.accentColor)
            }
        } else {
            HStack(spacing: 14) {
                Spacer()

                Button {
                    Task { await openCurrentImageInCropper() }
                } label: {
                    iconButton(symbol: "crop", tint: .accentColor, accessibility: language.localized("cover.crop"))
                }
                .buttonStyle(.plain)

                PhotosPicker(
                    selection: $pickerItem,
                    matching: .images,
                    photoLibrary: .shared()
                ) {
                    iconButton(symbol: "photo.on.rectangle", tint: .accentColor, accessibility: language.localized("cover.replace"))
                }

                Button(role: .destructive) {
                    ImageStorage.delete(relativePath: imagePath)
                    imagePath = nil
                } label: {
                    iconButton(symbol: "trash", tint: .red, accessibility: language.localized("cover.remove"))
                }
                .buttonStyle(.plain)

                Spacer()
            }
        }
    }

    private func iconButton(symbol: String, tint: Color, accessibility: String) -> some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .frame(width: 44, height: 44)
            .background(Circle().fill(tint.opacity(0.15)))
            .foregroundStyle(tint)
            .accessibilityLabel(accessibility)
    }

    // MARK: - Load + Save

    private func load(_ item: PhotosPickerItem) async {
        errorMessage = nil
        isReplacing = true
        defer {
            isReplacing = false
            pickerItem = nil
        }
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else {
                errorMessage = language.localized("import.error.photoLoad")
                return
            }
            pendingCropImage = image
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    /// Lädt das aktuelle Cover (lokaler Pfad ODER remote URL) und öffnet es
    /// im Cropper. So kann der Nutzer auch automatisch importierte Bilder
    /// nachträglich zurechtschneiden.
    private func openCurrentImageInCropper() async {
        guard let path = imagePath else { return }
        errorMessage = nil
        isLoadingForCrop = true
        defer { isLoadingForCrop = false }

        // Remote-URL (z. B. Apify-Thumbnail) → herunterladen
        if let url = URL(string: path),
           let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https" {
            do {
                let (data, _) = try await URLSession.shared.data(from: url)
                if let img = UIImage(data: data) {
                    pendingCropImage = img
                } else {
                    errorMessage = language.localized("cover.decodeFailed")
                }
            } catch {
                errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            }
            return
        }

        // Lokal gespeichertes Bild
        if let img = ImageStorage.loadImage(at: path) {
            pendingCropImage = img
        } else {
            errorMessage = language.localized("cover.loadFailed")
        }
    }

    private func saveCropped(_ image: UIImage) async {
        errorMessage = nil
        do {
            let oldPath = imagePath
            let newPath = try ImageStorage.save(image)
            imagePath = newPath
            // Altes lokales Bild aufräumen (Remote-URLs werden in delete()
            // selbst übersprungen).
            if let oldPath {
                ImageStorage.delete(relativePath: oldPath)
            }
        } catch {
            errorMessage = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }
}

/// Identifiable-Wrapper, damit `.sheet(item:)` mit einem UIImage arbeiten kann.
private struct CroppingImageWrapper: Identifiable {
    let id = UUID()
    let image: UIImage
}
