//
//  ImportTextSheet.swift
//  Scroll and Cook
//
//  Universelles Text-Eingabesheet. Eine einzige Eingabe für alles, was sich
//  „abtippen oder einfügen“ lässt:
//    • Rezept-Text (handgeschrieben, kopiert, aus E-Mail)
//    • Webseiten-Link (Blog, Chefkoch, etc.)
//    • Social-Media-Link (Instagram, TikTok, YouTube, Reddit, Pinterest)
//
//  Die Erkennung passiert oben in `ImportView` – dieses Sheet weiß nur:
//  „User hat etwas eingetippt und auf Importieren getippt“.
//

import SwiftUI

struct ImportTextSheet: View {
@EnvironmentObject private var language: LanguageManager
    @Environment(\.dismiss) private var dismiss
    let onSubmit: (String) -> Void

    @State private var input: String = ""
    @FocusState private var isFocused: Bool

    private var trimmed: String {
        input.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private var canSubmit: Bool { !trimmed.isEmpty }

    private var detectedKind: DetectedKind {
        if let url = URL(string: trimmed),
           let scheme = url.scheme?.lowercased(),
           scheme == "http" || scheme == "https" {
            if ApifyPlatform.detect(url) != nil { return .social }
            return .webLink
        }
        return trimmed.isEmpty ? .empty : .freeText
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(
                        language.localized("import.fromText.placeholder"),
                        text: $input,
                        axis: .vertical
                    )
                    .lineLimit(8...20)
                    .focused($isFocused)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.sentences)
                } header: {
                    Text(language.localized("import.fromText.hint"))
                } footer: {
                    Text(detectedKind.hint)
                        .foregroundStyle(detectedKind.tintColor)
                        .animation(.snappy, value: detectedKind)
                }

                Section {
                    Button {
                        if let pasted = UIPasteboard.general.string,
                           !pasted.isEmpty {
                            input = pasted
                            isFocused = true
                        }
                    } label: {
                        Label(language.localized("import.fromText.paste"), systemImage: "doc.on.clipboard")
                    }
                }
            }
            .navigationTitle(language.localized("import.fromText.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.localized("common.cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(language.localized("common.import")) {
                        onSubmit(trimmed)
                        dismiss()
                    }
                    .disabled(!canSubmit)
                }
            }
            .onAppear { isFocused = true }
        }
    }

    enum DetectedKind: Equatable {
        case empty, freeText, webLink, social

        var hint: String {
            switch self {
            case .empty:
                return AppLocalization.string("import.fromText.hintEmpty")
            case .freeText:
                return AppLocalization.string("import.fromText.hintPlain")
            case .webLink:
                return AppLocalization.string("import.fromText.hintWeb")
            case .social:
                return AppLocalization.string("import.fromText.hintSocial")
            }
        }

        var tintColor: Color {
            switch self {
            case .empty:    return .secondary
            case .freeText: return .blue
            case .webLink:  return .indigo
            case .social:   return .pink
            }
        }
    }
}
