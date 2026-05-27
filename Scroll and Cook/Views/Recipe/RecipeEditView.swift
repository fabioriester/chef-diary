//
//  RecipeEditView.swift
//  Scroll and Cook
//

import SwiftUI
import SwiftData

struct RecipeEditView: View {
@EnvironmentObject private var language: LanguageManager
    enum Mode {
        case create(cookbook: Cookbook)
        case edit(Recipe)
        case importing(
            ExtractedRecipeDTO,
            sourceURL: URL?,
            sourceType: String,
            suggestedCookbook: Cookbook?,
            /// Direkt mit dem Import mitgelieferte Bilddaten (z. B. Kamera-
            /// Foto, Video-Cover-Frame, heruntergeladener Pinterest-Pin) –
            /// wird automatisch lokal abgelegt und als Rezept-Cover gesetzt.
            preFetchedCoverImageData: Data? = nil
        )
    }

    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    let mode: Mode

    @Query(sort: \Cookbook.title) private var allCookbooks: [Cookbook]

    @State private var title: String = ""
    @State private var summary: String = ""
    @State private var servingsText: String = ""
    @State private var prepTimeText: String = ""
    @State private var cookTimeText: String = ""
    @State private var totalTimeText: String = ""
    @State private var notes: String = ""
    /// Lokal abgespeichertes Bild (`RecipeImages/<uuid>.jpg`) – Hauptquelle.
    @State private var coverImagePath: String? = nil
    /// Falls die Quelle (Webseite oder API) eine Bild-URL liefert, hier zwischenspeichern.
    @State private var imagePath: String = ""
    @State private var imageActionMessage: String? = nil
    @State private var sourceURLText: String = ""
    @State private var tagsText: String = ""

    @State private var ingredients: [EditableIngredient] = []
    @State private var steps: [EditableStep] = []
    @State private var selectedCookbookID: UUID?

    @State private var didLoad = false
    @State private var showVoiceEdit = false

    var body: some View {
        Form {
            Section(language.localized("recipe.section.general")) {
                TextField(language.localized("recipe.field.title"), text: $title)
                TextField(language.localized("recipe.field.summary"), text: $summary, axis: .vertical)
                    .lineLimit(1...4)

                Picker(language.localized("recipe.field.cookbook"), selection: $selectedCookbookID) {
                    ForEach(allCookbooks) { cookbook in
                        Text(cookbook.title).tag(Optional(cookbook.id))
                    }
                }
            }

            Section(language.localized("recipe.section.time")) {
                NumberRow(label: language.localized("recipe.field.servings"), suffix: nil, text: $servingsText)
                NumberRow(label: language.localized("recipe.field.prepTime"), suffix: language.localized("common.min"), text: $prepTimeText)
                NumberRow(label: language.localized("recipe.field.cookTime"), suffix: language.localized("common.min"), text: $cookTimeText)
                NumberRow(label: language.localized("recipe.field.totalTime"), suffix: language.localized("common.min"), text: $totalTimeText)
            }

            Section {
                ForEach($ingredients) { $ingredient in
                    IngredientEditRow(ingredient: $ingredient)
                }
                .onDelete { offsets in
                    ingredients.remove(atOffsets: offsets)
                }
                .onMove { source, destination in
                    ingredients.move(fromOffsets: source, toOffset: destination)
                }
                Button {
                    ingredients.append(EditableIngredient())
                } label: {
                    Label(language.localized("recipe.addIngredient"), systemImage: "plus.circle")
                }
            } header: {
                HStack {
                    Text(language.localized("recipe.ingredients"))
                    Spacer()
                    if !ingredients.isEmpty {
                        EditButton().font(.caption)
                    }
                }
            }

            Section {
                ForEach($steps) { $step in
                    StepEditRow(step: $step)
                }
                .onDelete { offsets in
                    steps.remove(atOffsets: offsets)
                }
                .onMove { source, destination in
                    steps.move(fromOffsets: source, toOffset: destination)
                }
                Button {
                    steps.append(EditableStep())
                } label: {
                    Label(language.localized("recipe.addStep"), systemImage: "plus.circle")
                }
            } header: {
                HStack {
                    Text(language.localized("recipe.steps"))
                    Spacer()
                    if !steps.isEmpty {
                        EditButton().font(.caption)
                    }
                }
            }

            Section(language.localized("recipe.section.notesTags")) {
                TextField(language.localized("recipe.field.notes"), text: $notes, axis: .vertical)
                    .lineLimit(1...6)
                TextField(language.localized("recipe.field.tags"), text: $tagsText)
                    .textInputAutocapitalization(.never)
            }

            Section(language.localized("recipe.section.image")) {
                CoverImagePicker(
                    imagePath: $coverImagePath,
                    height: 200,
                    placeholderIcon: "fork.knife",
                    placeholderTitle: title,
                    aspectRatio: 16.0 / 9.0
                )
                .padding(.vertical, 4)
                if !imagePath.isEmpty {
                    LabeledContent(language.localized("recipe.suggestionFromSource")) {
                        Text(imagePath)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .truncationMode(.middle)
                    }
                    Button(language.localized("recipe.applySuggestion")) {
                        Task { await adoptSuggestedImage() }
                    }
                    .font(.callout)
                }
                if let imageActionMessage {
                    Text(imageActionMessage)
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }

            Section(language.localized("recipe.section.source")) {
                TextField(language.localized("recipe.field.sourceURL"), text: $sourceURLText)
                    .textInputAutocapitalization(.never)
                    .keyboardType(.URL)
            }

            if case .edit(let recipe) = mode {
                Section {
                    Button(role: .destructive) {
                        modelContext.delete(recipe)
                        try? modelContext.save()
                        dismiss()
                    } label: {
                        Label(language.localized("recipe.delete"), systemImage: "trash")
                    }
                }
            }
        }
        .scrollDismissesKeyboard(.interactively)
        .navigationTitle(navigationTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button(language.localized("common.cancel")) { dismiss() }
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    showVoiceEdit = true
                } label: {
                    Image(systemName: "mic.fill")
                }
                .tint(.pink)
                .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                .accessibilityLabel(language.localized("recipe.voiceEdit"))
            }
            ToolbarItem(placement: .confirmationAction) {
                Button(language.localized("common.save")) { save() }
                    .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
            }
        }
        .sheet(isPresented: $showVoiceEdit) {
            VoiceEditSheet(currentRecipe: currentDTO()) { updated in
                applyDTO(updated)
            }
            .presentationDetents([.large])
        }
        .onAppear {
            guard !didLoad else { return }
            didLoad = true
            load()
        }
    }

    // MARK: - Voice-Edit Helpers

    /// Aktuelle Form-Eingaben als DTO – wird der KI als Ausgangs-Rezept übergeben.
    private func currentDTO() -> ExtractedRecipeDTO {
        ExtractedRecipeDTO(
            title: title,
            summary: nonEmpty(summary),
            servings: Int(servingsText),
            prepTimeMinutes: Int(prepTimeText),
            cookTimeMinutes: Int(cookTimeText),
            totalTimeMinutes: Int(totalTimeText),
            ingredients: ingredients.compactMap { ed in
                let name = ed.name.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { return nil }
                return ExtractedIngredientDTO(
                    amount: nonEmpty(ed.amount),
                    unit: nonEmpty(ed.unit),
                    name: name,
                    note: nonEmpty(ed.note)
                )
            },
            steps: steps.compactMap { ed in
                let text = ed.text.trimmingCharacters(in: .whitespaces)
                guard !text.isEmpty else { return nil }
                return ExtractedStepDTO(
                    text: text,
                    durationMinutes: Int(ed.durationMinutesText)
                )
            },
            notes: nonEmpty(notes),
            tags: tagsText
                .split(separator: ",")
                .map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.isEmpty },
            imageSuggestion: nil
        )
    }

    /// Übernimmt das von der KI zurückgegebene DTO zurück in die Form-Felder.
    private func applyDTO(_ dto: ExtractedRecipeDTO) {
        title = dto.title
        summary = dto.summary ?? ""
        servingsText = dto.servings.map(String.init) ?? ""
        prepTimeText = dto.prepTimeMinutes.map(String.init) ?? ""
        cookTimeText = dto.cookTimeMinutes.map(String.init) ?? ""
        totalTimeText = dto.totalTimeMinutes.map(String.init) ?? ""
        notes = dto.notes ?? ""
        tagsText = dto.tags.joined(separator: ", ")
        ingredients = dto.ingredients.map { EditableIngredient($0) }
        steps = dto.steps.map { EditableStep($0) }
        // Bild lassen wir bewusst stehen – Voice-Edit ändert keine Cover.
    }

    private var navigationTitle: String {
        switch mode {
        case .create: return language.localized("recipe.new")
        case .edit: return language.localized("recipe.edit")
        case .importing: return language.localized("recipe.import")
        }
    }

    // MARK: - Laden

    private func load() {
        switch mode {
        case .create(let cookbook):
            selectedCookbookID = cookbook.id
            ingredients = [EditableIngredient()]
            steps = [EditableStep()]

        case .edit(let recipe):
            title = recipe.title
            summary = recipe.summary ?? ""
            servingsText = recipe.servings.map(String.init) ?? ""
            prepTimeText = recipe.prepTimeMinutes.map(String.init) ?? ""
            cookTimeText = recipe.cookTimeMinutes.map(String.init) ?? ""
            totalTimeText = recipe.totalTimeMinutes.map(String.init) ?? ""
            notes = recipe.notes ?? ""
            assignImage(from: recipe.imagePath)
            sourceURLText = recipe.sourceURL?.absoluteString ?? ""
            tagsText = recipe.tags.joined(separator: ", ")
            selectedCookbookID = recipe.cookbook?.id
            ingredients = recipe.ingredients
                .sorted(by: { $0.orderIndex < $1.orderIndex })
                .map { EditableIngredient($0) }
            steps = recipe.steps
                .sorted(by: { $0.orderIndex < $1.orderIndex })
                .map { EditableStep($0) }

        case .importing(let dto, let sourceURL, _, let suggestedCookbook, let coverData):
            title = dto.title
            summary = dto.summary ?? ""
            servingsText = dto.servings.map(String.init) ?? ""
            prepTimeText = dto.prepTimeMinutes.map(String.init) ?? ""
            cookTimeText = dto.cookTimeMinutes.map(String.init) ?? ""
            totalTimeText = dto.totalTimeMinutes.map(String.init) ?? ""
            notes = dto.notes ?? ""
            // Bevorzugt vorhandene Bilddaten lokal speichern – das spart
            // dem Nutzer den Extra-Klick "Vorschlag übernehmen".
            if let coverData,
               let saved = try? ImageStorage.save(data: coverData, fileExtension: "jpg") {
                coverImagePath = saved
                imagePath = ""
            } else {
                assignImage(from: dto.imageSuggestion)
            }
            sourceURLText = sourceURL?.absoluteString ?? ""
            tagsText = dto.tags.joined(separator: ", ")
            selectedCookbookID = suggestedCookbook?.id ?? allCookbooks.first?.id
            ingredients = dto.ingredients.map { EditableIngredient($0) }
            steps = dto.steps.map { EditableStep($0) }
        }
    }

    /// Sortiert einen Pfad in das richtige Feld: lokaler Pfad → coverImagePath,
    /// Remote-URL → imagePath (als Vorschlag, den der Nutzer übernehmen kann).
    private func assignImage(from raw: String?) {
        guard let raw, !raw.isEmpty else {
            coverImagePath = nil
            imagePath = ""
            return
        }
        if raw.lowercased().hasPrefix("http") {
            coverImagePath = nil
            imagePath = raw
        } else {
            coverImagePath = raw
            imagePath = ""
        }
    }

    /// Lädt das vorgeschlagene Remote-Bild herunter und speichert es lokal.
    private func adoptSuggestedImage() async {
        imageActionMessage = nil
        guard let url = URL(string: imagePath.trimmingCharacters(in: .whitespaces)),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https" else {
            imageActionMessage = language.localized("recipe.image.invalidURL")
            return
        }
        do {
            var request = URLRequest(url: url, timeoutInterval: 20)
            request.setValue("Mozilla/5.0", forHTTPHeaderField: "User-Agent")
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, 200..<300 ~= http.statusCode else {
                imageActionMessage = language.localized("recipe.image.unreachable")
                return
            }
            guard let image = UIImage(data: data) else {
                imageActionMessage = language.localized("recipe.image.invalidData")
                return
            }
            let oldLocal = coverImagePath
            let path = try ImageStorage.save(image)
            coverImagePath = path
            imagePath = ""
            if let oldLocal {
                ImageStorage.delete(relativePath: oldLocal)
            }
        } catch {
            imageActionMessage = error.localizedDescription
        }
    }

    // MARK: - Speichern

    private func save() {
        let resolvedCookbook = allCookbooks.first { $0.id == selectedCookbookID }
        let parsedURL = URL(string: sourceURLText.trimmingCharacters(in: .whitespaces))
        let parsedTags = tagsText
            .split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }

        switch mode {
        case .create:
            let recipe = makeNewRecipe(
                sourceURL: parsedURL,
                sourceType: "manual",
                tags: parsedTags
            )
            modelContext.insert(recipe)
            recipe.cookbook = resolvedCookbook
            resolvedCookbook?.updatedAt = Date()

        case .edit(let recipe):
            apply(to: recipe, tags: parsedTags, sourceURL: parsedURL)
            recipe.cookbook = resolvedCookbook
            resolvedCookbook?.updatedAt = Date()

        case .importing(_, _, let sourceType, _, _):
            let recipe = makeNewRecipe(
                sourceURL: parsedURL,
                sourceType: sourceType,
                tags: parsedTags
            )
            modelContext.insert(recipe)
            recipe.cookbook = resolvedCookbook
            resolvedCookbook?.updatedAt = Date()
        }

        try? modelContext.save()
        dismiss()
    }

    private func makeNewRecipe(
        sourceURL: URL?,
        sourceType: String,
        tags: [String]
    ) -> Recipe {
        let recipe = Recipe(
            title: title.trimmingCharacters(in: .whitespaces),
            summary: nonEmpty(summary),
            servings: Int(servingsText),
            prepTimeMinutes: Int(prepTimeText),
            cookTimeMinutes: Int(cookTimeText),
            totalTimeMinutes: Int(totalTimeText),
            notes: nonEmpty(notes),
            sourceURL: sourceURL,
            sourceType: sourceType,
            imagePath: resolvedImagePath(),
            tags: tags
        )
        recipe.ingredients = buildIngredients()
        recipe.steps = buildSteps()
        return recipe
    }

    private func apply(to recipe: Recipe, tags: [String], sourceURL: URL?) {
        recipe.title = title.trimmingCharacters(in: .whitespaces)
        recipe.summary = nonEmpty(summary)
        recipe.servings = Int(servingsText)
        recipe.prepTimeMinutes = Int(prepTimeText)
        recipe.cookTimeMinutes = Int(cookTimeText)
        recipe.totalTimeMinutes = Int(totalTimeText)
        recipe.notes = nonEmpty(notes)
        let newPath = resolvedImagePath()
        if recipe.imagePath != newPath {
            // Wenn das alte Bild lokal war und durch ein neues lokales Bild
            // ersetzt wurde, das alte aus dem Documents-Ordner löschen.
            if let old = recipe.imagePath,
               !old.lowercased().hasPrefix("http"),
               old != newPath {
                ImageStorage.delete(relativePath: old)
            }
        }
        recipe.imagePath = newPath
        recipe.sourceURL = sourceURL
        recipe.tags = tags
        recipe.updatedAt = Date()

        for old in recipe.ingredients { modelContext.delete(old) }
        recipe.ingredients = buildIngredients()

        for old in recipe.steps { modelContext.delete(old) }
        recipe.steps = buildSteps()
    }

    private func resolvedImagePath() -> String? {
        if let coverImagePath, !coverImagePath.isEmpty { return coverImagePath }
        let trimmedURL = imagePath.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmedURL.isEmpty ? nil : trimmedURL
    }

    private func buildIngredients() -> [Ingredient] {
        ingredients
            .enumerated()
            .compactMap { index, editable -> Ingredient? in
                let name = editable.name.trimmingCharacters(in: .whitespaces)
                guard !name.isEmpty else { return nil }
                return Ingredient(
                    amount: nonEmpty(editable.amount),
                    unit: nonEmpty(editable.unit),
                    name: name,
                    note: nonEmpty(editable.note),
                    orderIndex: index
                )
            }
    }

    private func buildSteps() -> [InstructionStep] {
        steps
            .enumerated()
            .compactMap { index, editable -> InstructionStep? in
                let text = editable.text.trimmingCharacters(in: .whitespaces)
                guard !text.isEmpty else { return nil }
                return InstructionStep(
                    text: text,
                    orderIndex: index,
                    durationMinutes: Int(editable.durationMinutesText)
                )
            }
    }

    private func nonEmpty(_ string: String) -> String? {
        let trimmed = string.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

// MARK: - Editable Helfer

struct EditableIngredient: Identifiable {
    let id = UUID()
    var amount: String = ""
    var unit: String = ""
    var name: String = ""
    var note: String = ""

    init() {}

    init(_ source: Ingredient) {
        amount = source.amount ?? ""
        unit = source.unit ?? ""
        name = source.name
        note = source.note ?? ""
    }

    init(_ dto: ExtractedIngredientDTO) {
        amount = dto.amount ?? ""
        unit = dto.unit ?? ""
        name = dto.name
        note = dto.note ?? ""
    }
}

struct EditableStep: Identifiable {
    let id = UUID()
    var text: String = ""
    var durationMinutesText: String = ""

    init() {}

    init(_ source: InstructionStep) {
        text = source.text
        durationMinutesText = source.durationMinutes.map(String.init) ?? ""
    }

    init(_ dto: ExtractedStepDTO) {
        text = dto.text
        durationMinutesText = dto.durationMinutes.map(String.init) ?? ""
    }
}

private struct IngredientEditRow: View {
    @EnvironmentObject private var language: LanguageManager
    @Binding var ingredient: EditableIngredient

    var body: some View {
        VStack(spacing: 8) {
            HStack {
                TextField(language.localized("recipe.ingredient.amount"), text: $ingredient.amount)
                    .frame(maxWidth: 70)
                TextField(language.localized("recipe.ingredient.unit"), text: $ingredient.unit)
                    .frame(maxWidth: 70)
                TextField(language.localized("recipe.ingredient.name"), text: $ingredient.name)
            }
            TextField(language.localized("recipe.ingredient.note"), text: $ingredient.note)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }
}

private struct StepEditRow: View {
    @EnvironmentObject private var language: LanguageManager
    @Binding var step: EditableStep

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            TextField(language.localized("recipe.step.instruction"), text: $step.text, axis: .vertical)
                .lineLimit(1...4)
            TextField(language.localized("recipe.step.duration"), text: $step.durationMinutesText)
                .keyboardType(.numberPad)
                .font(.caption)
        }
    }
}

/// Zahleingabe mit klarer Beschriftung links und Einheit rechts vom Wert.
struct NumberRow: View {
    @EnvironmentObject private var language: LanguageManager
    let label: String
    let suffix: String?
    @Binding var text: String

    var body: some View {
        HStack {
            Text(label)
            Spacer()
            TextField(language.localized("–"), text: $text)
                .keyboardType(.numberPad)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: 80)
            if let suffix {
                Text(suffix)
                    .foregroundStyle(.secondary)
                    .frame(minWidth: 28, alignment: .leading)
            }
        }
    }
}
