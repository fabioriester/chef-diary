//
//  RecipeCardView.swift
//  Scroll and Cook
//

import SwiftUI

struct RecipeCardView: View {
    @EnvironmentObject private var language: LanguageManager
    let recipe: Recipe

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            RecipeImageView(
                path: recipe.imagePath,
                placeholderTitle: recipe.title,
                placeholderSymbol: "fork.knife"
            )
            .frame(height: 180)
            .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

            Text(recipe.title)
                .font(.headline)

            HStack(spacing: 12) {
                if let total = recipe.totalTimeMinutes {
                    Label(language.localized("recipeCard.minutes %lld", total), systemImage: "clock")
                }
                if let servings = recipe.servings {
                    Label(language.localized("recipeCard.portions %lld", servings), systemImage: "person.2")
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
        }
        .padding()
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 28, style: .continuous))
    }
}
