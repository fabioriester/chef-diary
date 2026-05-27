//
//  ImportPDFSheet.swift
//  Scroll and Cook
//
//  PDF-Datei (z. B. exportierter Online-Rezeptdruck, eingescannte
//  Kochbuchseite, geteiltes Notion/Pages-Dokument) auswählen und einlesen.
//

import SwiftUI
import UniformTypeIdentifiers

struct ImportPDFSheet: View {
@EnvironmentObject private var language: LanguageManager
    @Environment(\.dismiss) private var dismiss

    /// Callback mit der lokalen PDF-URL (Sandbox-Kopie).
    let onSubmit: (URL) -> Void

    @State private var showPicker = false
    @State private var errorMessage: String?

    var body: some View {
        NavigationStack {
            VStack(spacing: 24) {
                Image(systemName: "doc.richtext")
                    .font(.system(size: 64))
                    .foregroundStyle(.tint)
                    .padding(.top, 32)

                VStack(spacing: 10) {
                    Text(language.localized("import.pdf.headline"))
                        .font(.title3.weight(.semibold))
                    Text(language.localized("import.pdf.hint"))
                        .font(.callout)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }

                Button {
                    showPicker = true
                } label: {
                    Label(language.localized("import.pdf.pickFile"), systemImage: "folder")
                        .font(.headline)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                }
                .buttonStyle(.borderedProminent)
                .padding(.horizontal)

                if let errorMessage {
                    Label(errorMessage, systemImage: "exclamationmark.triangle")
                        .font(.callout)
                        .foregroundStyle(.red)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)
                }

                Spacer()
            }
            .padding()
            .navigationTitle(language.localized("import.pdf.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.localized("common.cancel")) { dismiss() }
                }
            }
            .fileImporter(
                isPresented: $showPicker,
                allowedContentTypes: [UTType.pdf],
                allowsMultipleSelection: false
            ) { result in
                handlePick(result)
            }
        }
    }

    private func handlePick(_ result: Result<[URL], Error>) {
        errorMessage = nil
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            // Datei in Sandbox kopieren, damit security-scope nach Dismiss
            // nicht mehr relevant ist.
            do {
                let needsScope = url.startAccessingSecurityScopedResource()
                defer { if needsScope { url.stopAccessingSecurityScopedResource() } }
                let copy = URL(fileURLWithPath: NSTemporaryDirectory())
                    .appendingPathComponent("\(UUID().uuidString).pdf")
                try FileManager.default.copyItem(at: url, to: copy)
                onSubmit(copy)
                dismiss()
            } catch {
                errorMessage = language.localized("import.pdf.readError %@", error.localizedDescription)
            }
        case .failure(let error):
            errorMessage = error.localizedDescription
        }
    }
}
