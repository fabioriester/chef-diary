//
//  CookbookListView.swift
//  Scroll and Cook
//
//  Hauptansicht: zeigt entweder das Kochbuch-Raster oder – sobald der Nutzer
//  oben tippt und etwas in das Suchfeld eingibt – die globalen Treffer über
//  alle Rezepte aller Kochbücher.
//

import SwiftUI
import SwiftData

struct CookbookListView: View {
@EnvironmentObject private var language: LanguageManager
    @Binding var showSettings: Bool

    @Query(sort: \Cookbook.updatedAt, order: .reverse) private var cookbooks: [Cookbook]
    @Query(sort: \Recipe.updatedAt, order: .reverse) private var allRecipes: [Recipe]

    @State private var isCreatingCookbook = false
    @State private var searchText: String = ""
    @State private var onlyFavorites: Bool = false
    @State private var isSearchActive: Bool = false

    private let columns = [
        GridItem(.flexible(), spacing: 16),
        GridItem(.flexible(), spacing: 16)
    ]

    private var isSearching: Bool {
        isSearchActive || !searchText.isEmpty || onlyFavorites
    }

    var body: some View {
        NavigationStack {
            Group {
                if isSearching {
                    searchResultsList
                } else if cookbooks.isEmpty {
                    emptyState
                } else {
                    cookbookGrid
                }
            }
            .navigationTitle(isSearching ? language.localized("cookbooks.search") : language.localized("cookbooks.title"))
            .searchable(
                text: $searchText,
                isPresented: $isSearchActive,
                placement: .navigationBarDrawer(displayMode: .automatic),
                prompt: language.localized("cookbooks.searchPrompt")
            )
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button {
                        onlyFavorites.toggle()
                    } label: {
                        Image(systemName: onlyFavorites ? "heart.fill" : "heart")
                    }
                    .tint(.pink)
                    .accessibilityLabel(onlyFavorites ? language.localized("cookbooks.allRecipes") : language.localized("cookbooks.onlyFavorites"))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isSearchActive = true
                    } label: {
                        Image(systemName: "magnifyingglass")
                    }
                    .accessibilityLabel(language.localized("cookbooks.searchAction"))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        isCreatingCookbook = true
                    } label: {
                        Image(systemName: "plus")
                    }
                    .accessibilityLabel(language.localized("cookbooks.new"))
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showSettings = true
                    } label: {
                        Image(systemName: "gearshape")
                            .font(.subheadline)
                    }
                    .accessibilityLabel(language.localized("common.settings"))
                }
            }
            .sheet(isPresented: $isCreatingCookbook) {
                CookbookEditView(mode: .create)
            }
        }
    }

    // MARK: - Grid

    private var cookbookGrid: some View {
        ScrollView {
            LazyVGrid(columns: columns, spacing: 16) {
                ForEach(cookbooks) { cookbook in
                    NavigationLink {
                        CookbookDetailView(cookbook: cookbook)
                    } label: {
                        CookbookCardView(cookbook: cookbook)
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding()
        }
        .background(Color(.systemBackground))
    }

    // MARK: - Suche

    private var searchResultsList: some View {
        List {
            if filteredRecipes.isEmpty {
                ContentUnavailableView(
                    searchText.isEmpty && onlyFavorites
                        ? language.localized("search.noFavorites")
                        : searchText.isEmpty
                            ? language.localized("search.whatAreYouLookingFor")
                            : language.localized("search.noResults"),
                    systemImage: "magnifyingglass",
                    description: Text(
                        searchText.isEmpty && onlyFavorites
                        ? language.localized("search.favoritesHint")
                        : searchText.isEmpty
                            ? language.localized("search.typeHint")
                            : language.localized("search.tryDifferent")
                    )
                )
                .listRowBackground(Color.clear)
            } else {
                Section {
                    ForEach(filteredRecipes) { recipe in
                        NavigationLink {
                            RecipeDetailView(recipe: recipe)
                        } label: {
                            SearchRecipeRow(recipe: recipe)
                        }
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .scrollDismissesKeyboard(.interactively)
    }

    private var filteredRecipes: [Recipe] {
        var result = allRecipes
        if onlyFavorites {
            result = result.filter(\.isFavorite)
        }
        let query = searchText.lowercased().trimmingCharacters(in: .whitespaces)
        guard !query.isEmpty else { return result }
        return result.filter { recipe in
            recipe.title.lowercased().contains(query)
                || recipe.tags.contains(where: { $0.lowercased().contains(query) })
                || recipe.ingredients.contains(where: { $0.name.lowercased().contains(query) })
                || (recipe.summary?.lowercased().contains(query) ?? false)
        }
    }

    // MARK: - Empty State

    private var emptyState: some View {
        ContentUnavailableView {
            Label(language.localized("cookbooks.emptyTitle"), systemImage: "book.closed")
        } description: {
            Text(language.localized("cookbooks.emptyHint"))
        } actions: {
            Button(language.localized("cookbooks.create")) {
                isCreatingCookbook = true
            }
            .buttonStyle(.borderedProminent)
        }
    }
}

/// Zeile im globalen Such-Ergebnis: Bild + Titel + Kochbuch.
private struct SearchRecipeRow: View {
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
                    .lineLimit(2)
                HStack(spacing: 10) {
                    if let cookbook = recipe.cookbook {
                        Label(cookbook.title, systemImage: "book.closed")
                    }
                    if recipe.isFavorite {
                        Image(systemName: "heart.fill")
                            .foregroundStyle(.pink)
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
    }
}

#Preview {
    CookbookListView(showSettings: .constant(false))
        .modelContainer(PreviewData.container)
}
