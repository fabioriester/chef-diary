//
//  CookbookCardView.swift
//  Scroll and Cook
//

import SwiftUI
import SwiftData

struct CookbookCardView: View {
    @EnvironmentObject private var language: LanguageManager
    let cookbook: Cookbook

    private var recipeCountLabel: String {
        let count = cookbook.recipes.count
        if count == 1 {
            return language.localized("cookbook.recipeCount %lld", count)
        }
        return language.localized("cookbook.recipeCountPlural %lld", count)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Wir geben der Bildfläche ihre Höhe IMMER über das Spacer-
            // Pattern: ein durchsichtiges Rechteck im Ziel-Seitenverhältnis
            // bestimmt die Höhe, das eigentliche Bild liegt als Overlay
            // drauf und wird sauber geclippt. So kann `scaledToFill` keine
            // unkontrollierten Karten-Größen verursachen.
            Color.clear
                .aspectRatio(4.0 / 3.0, contentMode: .fit)
                .overlay {
                    RecipeImageView(
                        path: cookbook.coverImagePath,
                        placeholderTitle: cookbook.title,
                        placeholderSymbol: "book.closed"
                    )
                }
                .clipped()
                .clipShape(
                    .rect(
                        topLeadingRadius: 18,
                        bottomLeadingRadius: 0,
                        bottomTrailingRadius: 0,
                        topTrailingRadius: 18
                    )
                )

            VStack(alignment: .leading, spacing: 4) {
                Text(cookbook.title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.primary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)

                Text(recipeCountLabel)
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 10)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(Color.black.opacity(0.06), lineWidth: 0.5)
        )
    }
}

#Preview {
    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 16) {
        CookbookCardView(cookbook: Cookbook(title: "Mein Backbuch", subtitle: "Süß"))
        CookbookCardView(cookbook: Cookbook(title: "Asia-Küche"))
        CookbookCardView(cookbook: Cookbook(title: "Mein und Fabios Lieblingsrezepte"))
    }
    .padding()
    .modelContainer(PreviewData.container)
}
