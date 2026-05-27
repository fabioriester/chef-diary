//
//  ExtractedRecipeDTO.swift
//  Scroll and Cook
//
//  Datentransfer-Objekt für die strukturierte Antwort eines Rezept-Extraktors.
//  Kein SwiftData-Modell – nur zum Zwischenparken zwischen API und Vorschau.
//

import Foundation

struct ExtractedRecipeDTO: Codable, Sendable {
    var title: String
    var summary: String?
    var servings: Int?
    var prepTimeMinutes: Int?
    var cookTimeMinutes: Int?
    var totalTimeMinutes: Int?
    var ingredients: [ExtractedIngredientDTO]
    var steps: [ExtractedStepDTO]
    var notes: String?
    var tags: [String]
    var imageSuggestion: String?
}

struct ExtractedIngredientDTO: Codable, Sendable {
    var amount: String?
    var unit: String?
    var name: String
    var note: String?
}

struct ExtractedStepDTO: Codable, Sendable {
    var text: String
    var durationMinutes: Int?
}
