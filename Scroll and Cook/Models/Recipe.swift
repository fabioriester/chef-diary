//
//  Recipe.swift
//  Scroll and Cook
//

import Foundation
import SwiftData

@Model
final class Recipe {
    @Attribute(.unique) var id: UUID
    var title: String
    var summary: String?
    var servings: Int?
    var prepTimeMinutes: Int?
    var cookTimeMinutes: Int?
    var totalTimeMinutes: Int?
    var notes: String?
    var sourceURL: URL?
    var sourceType: String
    var imagePath: String?
    var tags: [String]
    var isFavorite: Bool
    var createdAt: Date
    var updatedAt: Date

    var cookbook: Cookbook?

    @Relationship(deleteRule: .cascade, inverse: \Ingredient.recipe)
    var ingredients: [Ingredient] = []

    @Relationship(deleteRule: .cascade, inverse: \InstructionStep.recipe)
    var steps: [InstructionStep] = []

    init(
        title: String,
        summary: String? = nil,
        servings: Int? = nil,
        prepTimeMinutes: Int? = nil,
        cookTimeMinutes: Int? = nil,
        totalTimeMinutes: Int? = nil,
        notes: String? = nil,
        sourceURL: URL? = nil,
        sourceType: String = "manual",
        imagePath: String? = nil,
        tags: [String] = [],
        isFavorite: Bool = false
    ) {
        self.id = UUID()
        self.title = title
        self.summary = summary
        self.servings = servings
        self.prepTimeMinutes = prepTimeMinutes
        self.cookTimeMinutes = cookTimeMinutes
        self.totalTimeMinutes = totalTimeMinutes
        self.notes = notes
        self.sourceURL = sourceURL
        self.sourceType = sourceType
        self.imagePath = imagePath
        self.tags = tags
        self.isFavorite = isFavorite
        self.createdAt = Date()
        self.updatedAt = Date()
    }
}
