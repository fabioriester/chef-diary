//
//  RecipeDetailView.swift
//  Scroll and Cook
//

import SwiftUI
import SwiftData

struct RecipeDetailView: View {
@EnvironmentObject private var language: LanguageManager
    @Environment(\.modelContext) private var modelContext
    @Bindable var recipe: Recipe
    @State private var isEditing = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                RecipeImageView(
                    path: recipe.imagePath,
                    placeholderTitle: recipe.title,
                    placeholderSymbol: "fork.knife"
                )
                .frame(maxWidth: .infinity)
                .frame(height: 240)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))

                header

                if let summary = recipe.summary, !summary.isEmpty {
                    Text(summary)
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }

                if !recipe.tags.isEmpty {
                    TagFlow(tags: recipe.tags)
                }

                if !recipe.ingredients.isEmpty {
                    ingredientsSection
                }

                if !recipe.steps.isEmpty {
                    stepsSection
                }

                if let notes = recipe.notes, !notes.isEmpty {
                    notesSection(notes)
                }

                if let url = recipe.sourceURL {
                    Link(destination: url) {
                        Label(language.localized("recipe.openSource"), systemImage: "safari")
                    }
                    .font(.subheadline)
                }
            }
            .padding()
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.visible)
        .navigationTitle(recipe.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    recipe.isFavorite.toggle()
                    recipe.updatedAt = Date()
                    try? modelContext.save()
                } label: {
                    Image(systemName: recipe.isFavorite ? "heart.fill" : "heart")
                }
                .tint(.pink)
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(language.localized("recipe.editButton")) { isEditing = true }
            }
        }
        .sheet(isPresented: $isEditing) {
            NavigationStack {
                RecipeEditView(mode: .edit(recipe))
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
    }

    private var header: some View {
        HStack(spacing: 16) {
            if let total = recipe.totalTimeMinutes {
                metaItem(systemImage: "clock", text: language.localized("recipe.minutes %lld", total))
            }
            if let servings = recipe.servings {
                metaItem(systemImage: "person.2", text: language.localized("recipe.portions %lld", servings))
            }
            if let prep = recipe.prepTimeMinutes {
                metaItem(systemImage: "timer", text: language.localized("recipe.minutesPrep %lld", prep))
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private func metaItem(systemImage: String, text: String) -> some View {
        Label(text, systemImage: systemImage)
            .labelStyle(.titleAndIcon)
    }

    private var ingredientsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(language.localized("recipe.ingredients"))
                .font(.title3.bold())
            VStack(alignment: .leading, spacing: 8) {
                ForEach(recipe.ingredients.sorted(by: { $0.orderIndex < $1.orderIndex })) { ingredient in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Image(systemName: "circle.fill")
                            .font(.system(size: 5))
                            .foregroundStyle(.tertiary)
                            .padding(.top, 6)
                        Text(formatted(ingredient))
                    }
                }
            }
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private var stepsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(language.localized("recipe.steps"))
                .font(.title3.bold())
            VStack(alignment: .leading, spacing: 16) {
                ForEach(Array(recipe.steps.sorted(by: { $0.orderIndex < $1.orderIndex }).enumerated()), id: \.element.id) { index, step in
                    HStack(alignment: .top, spacing: 12) {
                        Text("\(index + 1)")
                            .font(.headline)
                            .frame(width: 24, height: 24)
                            .background(Color.accentColor.opacity(0.12))
                            .clipShape(Circle())
                        VStack(alignment: .leading, spacing: 4) {
                            Text(step.text)
                            if let duration = step.durationMinutes {
                                Label(language.localized("recipe.minutes %lld", duration), systemImage: "timer")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
        }
    }

    private func notesSection(_ notes: String) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(language.localized("recipe.notes"))
                .font(.title3.bold())
            Text(notes)
                .font(.callout)
                .foregroundStyle(.secondary)
        }
        .padding()
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
    }

    private func formatted(_ ingredient: Ingredient) -> String {
        var parts: [String] = []
        if let amount = ingredient.amount, !amount.isEmpty { parts.append(amount) }
        if let unit = ingredient.unit, !unit.isEmpty { parts.append(unit) }
        parts.append(ingredient.name)
        var line = parts.joined(separator: " ")
        if let note = ingredient.note, !note.isEmpty {
            line += " (\(note))"
        }
        return line
    }
}

private struct TagFlow: View {
    let tags: [String]

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(tags, id: \.self) { tag in
                Text(tag)
                    .font(.caption)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 4)
                    .background(Color.accentColor.opacity(0.12))
                    .clipShape(Capsule())
            }
        }
    }
}

/// Sehr kleines FlowLayout für Tag-Chips.
private struct FlowLayout: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxWidth = proposal.width ?? .infinity
        var currentRowWidth: CGFloat = 0
        var currentRowHeight: CGFloat = 0
        var totalHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if currentRowWidth + size.width > maxWidth {
                totalHeight += currentRowHeight + spacing
                currentRowWidth = size.width + spacing
                currentRowHeight = size.height
            } else {
                currentRowWidth += size.width + spacing
                currentRowHeight = max(currentRowHeight, size.height)
            }
        }
        totalHeight += currentRowHeight
        return CGSize(width: maxWidth.isFinite ? maxWidth : currentRowWidth, height: totalHeight)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX
        var y = bounds.minY
        var rowHeight: CGFloat = 0

        for subview in subviews {
            let size = subview.sizeThatFits(.unspecified)
            if x + size.width > bounds.maxX {
                x = bounds.minX
                y += rowHeight + spacing
                rowHeight = 0
            }
            subview.place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(size))
            x += size.width + spacing
            rowHeight = max(rowHeight, size.height)
        }
    }
}
