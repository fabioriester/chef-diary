//
//  CookbookPickerView.swift
//  Scroll and Cook
//
//  Auswahl-Sheet, in welches Kochbuch ein importiertes Rezept wandern soll.
//  Erlaubt auch das Anlegen eines neuen Kochbuchs direkt im Import-Flow.
//

import SwiftUI
import SwiftData

struct CookbookPickerView: View {
@EnvironmentObject private var language: LanguageManager
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \Cookbook.title) private var cookbooks: [Cookbook]
    @Binding var selection: Cookbook?

    @State private var isCreating = false
    @State private var newTitle = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(cookbooks) { cookbook in
                        Button {
                            selection = cookbook
                            dismiss()
                        } label: {
                            HStack {
                                Image(systemName: cookbook.id == selection?.id ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(.tint)
                                Text(cookbook.title)
                                    .foregroundStyle(.primary)
                                Spacer()
                                Text("\(cookbook.recipes.count)")
                                    .foregroundStyle(.secondary)
                                    .font(.caption)
                            }
                        }
                    }
                }

                Section {
                    Button {
                        isCreating = true
                    } label: {
                        Label(language.localized("cookbookPicker.create"), systemImage: "plus.circle")
                    }
                }
            }
            .navigationTitle(language.localized("cookbookPicker.title"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(language.localized("cookbookPicker.close")) { dismiss() }
                }
            }
            .alert(language.localized("cookbookPicker.createPrompt"), isPresented: $isCreating) {
                TextField(language.localized("cookbookPicker.createPlaceholder"), text: $newTitle)
                Button(language.localized("common.create")) {
                    let trimmed = newTitle.trimmingCharacters(in: .whitespaces)
                    guard !trimmed.isEmpty else { return }
                    let cookbook = Cookbook(title: trimmed)
                    modelContext.insert(cookbook)
                    try? modelContext.save()
                    selection = cookbook
                    newTitle = ""
                    dismiss()
                }
                Button(language.localized("common.cancel"), role: .cancel) {
                    newTitle = ""
                }
            }
        }
    }
}
