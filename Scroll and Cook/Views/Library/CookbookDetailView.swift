//
//  CookbookDetailView.swift
//  Scroll and Cook
//

import SwiftUI
import SwiftData

struct CookbookDetailView: View {
@EnvironmentObject private var language: LanguageManager
    @Environment(\.modelContext) private var modelContext
    @Bindable var cookbook: Cookbook

    @State private var searchText: String = ""
    @State private var isEditingCookbook = false
    @State private var isCreatingRecipe = false
    @State private var isExportingPDF = false
    @State private var pdfURL: URL?
    @State private var exportError: String?

    var body: some View {
        Group {
            if filteredRecipes.isEmpty {
                emptyState
            } else {
                recipeList
            }
        }
        .navigationTitle(cookbook.title)
        .navigationBarTitleDisplayMode(.large)
        .searchable(text: $searchText, prompt: language.localized("cookbook.searchInCookbook"))
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button {
                        isCreatingRecipe = true
                    } label: {
                        Label(language.localized("cookbook.newRecipe"), systemImage: "plus")
                    }
                    Button {
                        isEditingCookbook = true
                    } label: {
                        Label(language.localized("cookbook.edit"), systemImage: "pencil")
                    }
                    Divider()
                    Button {
                        Task { await exportPDF() }
                    } label: {
                        Label(language.localized("cookbook.exportPDF"), systemImage: "square.and.arrow.up")
                    }
                    .disabled(cookbook.recipes.isEmpty || isExportingPDF)
                } label: {
                    Image(systemName: "ellipsis.circle")
                }
            }
        }
        .sheet(isPresented: $isEditingCookbook) {
            CookbookEditView(mode: .edit(cookbook))
        }
        .sheet(isPresented: $isCreatingRecipe) {
            NavigationStack {
                RecipeEditView(mode: .create(cookbook: cookbook))
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        .sheet(item: Binding(
            get: { pdfURL.map { PDFShareWrapper(url: $0) } },
            set: { pdfURL = $0?.url }
        )) { wrapper in
            PDFShareSheet(url: wrapper.url)
        }
        .overlay {
            if isExportingPDF {
                ZStack {
                    Color.black.opacity(0.30).ignoresSafeArea()
                    VStack(spacing: 12) {
                        ProgressView().scaleEffect(1.3)
                        Text(language.localized("cookbook.exporting"))
                            .foregroundStyle(.secondary)
                    }
                    .padding(24)
                    .background(.regularMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 16))
                }
            }
        }
        .alert(language.localized("cookbook.exportFailed"), isPresented: Binding(
            get: { exportError != nil },
            set: { if !$0 { exportError = nil } }
        )) {
            Button(language.localized("common.ok"), role: .cancel) { exportError = nil }
        } message: {
            Text(exportError ?? "")
        }
    }

    private func exportPDF() async {
        isExportingPDF = true
        defer { isExportingPDF = false }
        // Generierung läuft synchron auf dem Main-Actor – die Datenmodelle
        // sind SwiftData-Objekte und dürfen nicht in einen Detached-Task.
        // Bei großen Kochbüchern können wir später CT-Frames batchen.
        do {
            let url = try CookbookPDFExporter().generate(cookbook: cookbook)
            pdfURL = url
        } catch {
            exportError = (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
        }
    }

    private var recipeList: some View {
        List {
            Section {
                ForEach(filteredRecipes) { recipe in
                    NavigationLink {
                        RecipeDetailView(recipe: recipe)
                    } label: {
                        RecipeRow(recipe: recipe)
                    }
                }
                .onDelete(perform: deleteRecipes)
            }
        }
        .listStyle(.insetGrouped)
        .scrollDismissesKeyboard(.interactively)
    }

    private var emptyState: some View {
        ContentUnavailableView(
            searchText.isEmpty ? language.localized("cookbook.emptyRecipes") : language.localized("search.noResults"),
            systemImage: searchText.isEmpty ? "fork.knife" : "magnifyingglass",
            description: Text(
                searchText.isEmpty
                ? language.localized("cookbook.addRecipeManually")
                : language.localized("search.tryDifferentShort")
            )
        )
    }

    private var filteredRecipes: [Recipe] {
        let sorted = cookbook.recipes.sorted { $0.updatedAt > $1.updatedAt }
        guard !searchText.isEmpty else { return sorted }
        let query = searchText.lowercased()
        return sorted.filter { recipe in
            recipe.title.lowercased().contains(query)
                || recipe.tags.contains(where: { $0.lowercased().contains(query) })
                || recipe.ingredients.contains(where: { $0.name.lowercased().contains(query) })
        }
    }

    private func deleteRecipes(at offsets: IndexSet) {
        let recipesToDelete = offsets.map { filteredRecipes[$0] }
        for recipe in recipesToDelete {
            modelContext.delete(recipe)
        }
        try? modelContext.save()
    }
}

private struct RecipeRow: View {
    @EnvironmentObject private var language: LanguageManager
    let recipe: Recipe

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(.thinMaterial)
                if let path = recipe.imagePath {
                    RecipeImageView(path: path)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                } else {
                    Image(systemName: "fork.knife")
                        .foregroundStyle(.secondary)
                }
            }
            .frame(width: 56, height: 56)

            VStack(alignment: .leading, spacing: 4) {
                Text(recipe.title)
                    .font(.headline)
                HStack(spacing: 10) {
                    if let total = recipe.totalTimeMinutes {
                        Label(language.localized("recipe.minutes %lld", total), systemImage: "clock")
                    }
                    if let servings = recipe.servings {
                        Label("\(servings)", systemImage: "person.2")
                    }
                    if recipe.isFavorite {
                        Image(systemName: "heart.fill")
                            .foregroundStyle(.pink)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 4)
    }
}

// MARK: - PDF-Share

private struct PDFShareWrapper: Identifiable {
    let id = UUID()
    let url: URL
}

private struct PDFShareSheet: UIViewControllerRepresentable {
    let url: URL

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [url], applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

#Preview {
    NavigationStack {
        CookbookDetailView(cookbook: PreviewData.container.mainContext.firstCookbook)
    }
    .modelContainer(PreviewData.container)
}

private extension ModelContext {
    var firstCookbook: Cookbook {
        let descriptor = FetchDescriptor<Cookbook>()
        return (try? fetch(descriptor).first) ?? Cookbook(title: "Beispiel")
    }
}
