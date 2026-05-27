//
//  APIKeyView.swift
//  Scroll and Cook
//

import SwiftUI

struct APIKeyView: View {
@EnvironmentObject private var language: LanguageManager
    @Environment(\.dismiss) private var dismiss

    @State private var apiKey: String = ""
    @State private var isLoaded = false
    @State private var isTesting = false
    @State private var statusMessage: StatusMessage?
    @State private var showRevealedKey = false

    private struct StatusMessage: Identifiable {
        enum Kind { case success, error }
        let id = UUID()
        let kind: Kind
        let text: String
    }

    var body: some View {
        Form {
            Section {
                if showRevealedKey {
                    TextField(language.localized("api.openAIKey"), text: $apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(.body, design: .monospaced))
                } else {
                    SecureField(language.localized("api.openAIKey"), text: $apiKey)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
            } header: {
                Text(language.localized("api.openAIKey"))
            } footer: {
                Text(language.localized("api.openAIHint"))
            }

            Section {
                Toggle(language.localized("api.showKey"), isOn: $showRevealedKey)
                Button {
                    save()
                } label: {
                    Label(language.localized("api.save"), systemImage: "lock.fill")
                }
                .disabled(apiKey.trimmingCharacters(in: .whitespaces).isEmpty)

                Button {
                    Task { await testConnection() }
                } label: {
                    if isTesting {
                        HStack {
                            ProgressView()
                            Text(language.localized("api.testing"))
                        }
                    } else {
                        Label(language.localized("api.testConnection"), systemImage: "wifi")
                    }
                }
                .disabled(apiKey.trimmingCharacters(in: .whitespaces).isEmpty || isTesting)
            }

            if let statusMessage {
                Section {
                    Label(statusMessage.text, systemImage: statusMessage.kind == .success ? "checkmark.circle" : "exclamationmark.triangle")
                        .foregroundStyle(statusMessage.kind == .success ? .green : .red)
                }
            }

            Section {
                Button(role: .destructive) {
                    delete()
                } label: {
                    Label(language.localized("api.deleteKey"), systemImage: "trash")
                }
            }
        }
        .navigationTitle(language.localized("api.title"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: loadIfNeeded)
    }

    // MARK: - Aktionen

    private func loadIfNeeded() {
        guard !isLoaded else { return }
        isLoaded = true
        do {
            apiKey = try KeychainService.shared.loadAPIKey() ?? ""
        } catch {
            statusMessage = StatusMessage(kind: .error, text: error.localizedDescription)
        }
    }

    private func save() {
        do {
            try KeychainService.shared.saveAPIKey(apiKey.trimmingCharacters(in: .whitespacesAndNewlines))
            statusMessage = StatusMessage(kind: .success, text: language.localized("api.saved"))
        } catch {
            statusMessage = StatusMessage(kind: .error, text: error.localizedDescription)
        }
    }

    private func delete() {
        do {
            try KeychainService.shared.deleteAPIKey()
            apiKey = ""
            statusMessage = StatusMessage(kind: .success, text: language.localized("api.keyRemoved"))
        } catch {
            statusMessage = StatusMessage(kind: .error, text: error.localizedDescription)
        }
    }

    private func testConnection() async {
        let trimmed = apiKey.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }

        // Wir speichern den Key vor dem Test, damit der Provider ihn aus dem
        // Keychain lesen kann. Falls der Test fehlschlägt, bleibt der Key trotzdem
        // gespeichert – der Nutzer kann ihn dann anpassen.
        do {
            try KeychainService.shared.saveAPIKey(trimmed)
        } catch {
            statusMessage = StatusMessage(kind: .error, text: error.localizedDescription)
            return
        }

        isTesting = true
        defer { isTesting = false }

        let provider = OpenAIRecipeExtractionProvider()
        do {
            try await provider.testConnection()
            statusMessage = StatusMessage(kind: .success, text: language.localized("api.connectionSuccess"))
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            statusMessage = StatusMessage(kind: .error, text: message)
        }
    }
}

#Preview {
    NavigationStack {
        APIKeyView()
    }
}
