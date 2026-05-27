//
//  ImportPhotoVideoSheet.swift
//  Scroll and Cook
//
//  Foto/Screenshot/Video aus der Fotos-App holen. PhotosPicker macht beides:
//  ein Foto schickt die App durch die Vision-Pipeline (OCR), ein Video wird
//  on-device in Tonspur + Standbilder zerlegt und gemeinsam ausgewertet.
//

import SwiftUI
import PhotosUI

struct ImportPhotoVideoSheet: View {
@EnvironmentObject private var language: LanguageManager
    @Environment(\.dismiss) private var dismiss

    enum Result {
        case photo(UIImage)
        case video(url: URL, caption: String)
    }
    let onSubmit: (Result) -> Void

    @State private var photoItem: PhotosPickerItem?
    @State private var videoItem: PhotosPickerItem?
    @State private var videoCaption: String = ""
    @State private var isLoading = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    PhotosPicker(
                        selection: $photoItem,
                        matching: .any(of: [.images, .screenshots]),
                        photoLibrary: .shared()
                    ) {
                        Label(language.localized("import.photoVideo.pickPhoto"), systemImage: "photo.on.rectangle.angled")
                    }
                    .disabled(isLoading)
                } header: {
                    Text(language.localized("import.photoVideo.photoSection"))
                } footer: {
                    Text(language.localized("import.photoVideo.photoHint"))
                }

                Section {
                    PhotosPicker(
                        selection: $videoItem,
                        matching: .videos,
                        photoLibrary: .shared()
                    ) {
                        Label(language.localized("import.photoVideo.pickVideo"), systemImage: "film")
                    }
                    .disabled(isLoading)

                    TextField(
                        language.localized("import.photoVideo.captionPlaceholder"),
                        text: $videoCaption,
                        axis: .vertical
                    )
                    .lineLimit(2...5)
                } header: {
                    Text(language.localized("import.photoVideo.videoSection"))
                } footer: {
                    Text(language.localized("import.photoVideo.videoHint"))
                }

                if let errorMessage {
                    Section {
                        Label(errorMessage, systemImage: "exclamationmark.triangle")
                            .foregroundStyle(.red)
                            .font(.callout)
                    }
                }
            }
            .navigationTitle(language.localized("import.photoVideo.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.localized("common.cancel")) { dismiss() }
                }
            }
            .overlay {
                if isLoading {
                    Color.black.opacity(0.25).ignoresSafeArea()
                    ProgressView(language.localized("import.photoVideo.preparing"))
                        .padding(24)
                        .background(.regularMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 16))
                }
            }
            .onChange(of: photoItem) { _, item in
                guard let item else { return }
                Task { await loadPhoto(item) }
            }
            .onChange(of: videoItem) { _, item in
                guard let item else { return }
                Task { await loadVideo(item) }
            }
        }
    }

    private func loadPhoto(_ item: PhotosPickerItem) async {
        errorMessage = nil
        isLoading = true
        defer { isLoading = false; photoItem = nil }
        do {
            guard let data = try await item.loadTransferable(type: Data.self),
                  let image = UIImage(data: data) else {
                errorMessage = language.localized("import.error.photoLoad")
                return
            }
            onSubmit(.photo(image))
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func loadVideo(_ item: PhotosPickerItem) async {
        errorMessage = nil
        isLoading = true
        defer { isLoading = false; videoItem = nil }
        do {
            guard let videoFile = try await item.loadTransferable(type: PickedVideoFile.self) else {
                errorMessage = language.localized("import.error.videoLoad")
                return
            }
            let trimmedCaption = videoCaption.trimmingCharacters(in: .whitespacesAndNewlines)
            onSubmit(.video(url: videoFile.url, caption: trimmedCaption))
            dismiss()
        } catch {
            errorMessage = error.localizedDescription
        }
    }
}
