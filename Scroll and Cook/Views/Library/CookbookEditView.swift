//
//  CookbookEditView.swift
//  Scroll and Cook
//

import SwiftUI
import SwiftData

struct CookbookEditView: View {
@EnvironmentObject private var language: LanguageManager
    enum Mode {
        case create
        case edit(Cookbook)
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let mode: Mode

    @State private var title: String = ""
    @State private var subtitle: String = ""
    @State private var coverImagePath: String? = nil

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    CoverImagePicker(
                        imagePath: $coverImagePath,
                        height: 200,
                        placeholderIcon: "book.closed",
                        placeholderTitle: title,
                        aspectRatio: 4.0 / 3.0
                    )
                    .padding(.vertical, 4)
                } header: {
                    Text(language.localized("cookbook.cover"))
                } footer: {
                    Text(language.localized("cookbook.coverHint"))
                }

                Section(language.localized("cookbook.section.title")) {
                    TextField(language.localized("cookbook.field.titleExample"), text: $title)
                }
                Section(language.localized("cookbook.section.subtitle")) {
                    TextField(language.localized("common.optional"), text: $subtitle)
                }

                if case .edit(let cookbook) = mode {
                    Section {
                        Button(role: .destructive) {
                            ImageStorage.delete(relativePath: cookbook.coverImagePath)
                            modelContext.delete(cookbook)
                            try? modelContext.save()
                            dismiss()
                        } label: {
                            Label(language.localized("cookbook.delete"), systemImage: "trash")
                        }
                    }
                }
            }
            .navigationTitle(navigationTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.localized("common.cancel")) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(language.localized("common.save")) { save() }
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear {
                if case .edit(let cookbook) = mode {
                    title = cookbook.title
                    subtitle = cookbook.subtitle ?? ""
                    coverImagePath = cookbook.coverImagePath
                }
            }
        }
    }

    private var navigationTitle: String {
        switch mode {
        case .create: return language.localized("cookbook.new")
        case .edit: return language.localized("cookbook.edit")
        }
    }

    private func save() {
        let trimmedTitle = title.trimmingCharacters(in: .whitespaces)
        let trimmedSubtitle = subtitle.trimmingCharacters(in: .whitespaces)

        switch mode {
        case .create:
            let cookbook = Cookbook(
                title: trimmedTitle,
                subtitle: trimmedSubtitle.isEmpty ? nil : trimmedSubtitle,
                coverImagePath: coverImagePath
            )
            modelContext.insert(cookbook)
        case .edit(let cookbook):
            cookbook.title = trimmedTitle
            cookbook.subtitle = trimmedSubtitle.isEmpty ? nil : trimmedSubtitle
            cookbook.coverImagePath = coverImagePath
            cookbook.updatedAt = Date()
        }

        try? modelContext.save()
        dismiss()
    }
}

#Preview("Neu") {
    CookbookEditView(mode: .create)
        .modelContainer(PreviewData.container)
}
