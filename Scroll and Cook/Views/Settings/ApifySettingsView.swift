//
//  ApifySettingsView.swift
//  Scroll and Cook
//
//  Verwaltung des Apify-Tokens (im iOS-Keychain).
//  Wird gebraucht, damit die App Instagram-Reels und TikTok-Links
//  direkt über die Apify-Scraper-Actors auflösen kann.
//

import SwiftUI

struct ApifySettingsView: View {
@EnvironmentObject private var language: LanguageManager
    @State private var token: String = ""
    @State private var showRevealed = false
    @State private var isLoaded = false
    @State private var isTesting = false
    @State private var statusMessage: StatusMessage?

    private struct StatusMessage: Identifiable {
        enum Kind { case success, error }
        let id = UUID()
        let kind: Kind
        let text: String
    }

    var body: some View {
        Form {
            Section {
                if showRevealed {
                    TextField(language.localized("apify_api_…"), text: $token)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(.body, design: .monospaced))
                } else {
                    SecureField(language.localized("apify_api_…"), text: $token)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Toggle(language.localized("apify.showToken"), isOn: $showRevealed)
            } header: {
                Text(language.localized("apify.token"))
            } footer: {
                Text(language.localized("apify.hint"))
            }

            Section {
                Button {
                    save()
                } label: {
                    Label(language.localized("apify.save"), systemImage: "tray.and.arrow.down")
                }
                .disabled(token.trimmingCharacters(in: .whitespaces).isEmpty)

                Button {
                    Task { await testConnection() }
                } label: {
                    if isTesting {
                        HStack {
                            ProgressView()
                            Text(language.localized("apify.testing"))
                        }
                    } else {
                        Label(language.localized("apify.testConnection"), systemImage: "antenna.radiowaves.left.and.right")
                    }
                }
                .disabled(token.trimmingCharacters(in: .whitespaces).isEmpty || isTesting)
            }

            if let statusMessage {
                Section {
                    Label(
                        statusMessage.text,
                        systemImage: statusMessage.kind == .success
                            ? "checkmark.circle"
                            : "exclamationmark.triangle"
                    )
                    .foregroundStyle(statusMessage.kind == .success ? .green : .red)
                }
            }

            Section {
                Button(role: .destructive) {
                    delete()
                } label: {
                    Label(language.localized("apify.deleteToken"), systemImage: "trash")
                }
            }

            Section(language.localized("apify.usageSection")) {
                VStack(alignment: .leading, spacing: 8) {
                    Label(language.localized("apify.tokenNeeded"), systemImage: "key.fill")
                        .font(.callout.weight(.semibold))
                    Text(language.localized("apify.tokenNeededHint"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                VStack(alignment: .leading, spacing: 8) {
                    Label(language.localized("apify.withoutToken"), systemImage: "checkmark.shield")
                        .font(.callout.weight(.semibold))
                    Text(language.localized("apify.withoutTokenHint"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Link(destination: URL(string: "https://console.apify.com/account/integrations")!) {
                    Label(language.localized("apify.openToken"), systemImage: "safari")
                }
            }
        }
        .navigationTitle(language.localized("apify.title"))
        .navigationBarTitleDisplayMode(.inline)
        .onAppear(perform: loadIfNeeded)
    }

    private func loadIfNeeded() {
        guard !isLoaded else { return }
        isLoaded = true
        do {
            token = try KeychainService.shared.loadApifyToken() ?? ""
        } catch {
            statusMessage = StatusMessage(kind: .error, text: error.localizedDescription)
        }
    }

    private func save() {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try KeychainService.shared.saveApifyToken(trimmed)
            statusMessage = StatusMessage(kind: .success, text: language.localized("apify.tokenSaved"))
        } catch {
            statusMessage = StatusMessage(kind: .error, text: error.localizedDescription)
        }
    }

    private func delete() {
        do {
            try KeychainService.shared.deleteApifyToken()
            token = ""
            statusMessage = StatusMessage(kind: .success, text: language.localized("apify.tokenRemoved"))
        } catch {
            statusMessage = StatusMessage(kind: .error, text: error.localizedDescription)
        }
    }

    private func testConnection() async {
        save()
        isTesting = true
        defer { isTesting = false }

        do {
            try await ApifyClient().testConnection()
            statusMessage = StatusMessage(kind: .success, text: language.localized("apify.tokenValid"))
        } catch {
            let message = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
            statusMessage = StatusMessage(kind: .error, text: message)
        }
    }
}

#Preview {
    NavigationStack {
        ApifySettingsView()
    }
}
