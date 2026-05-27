//
//  RecipeExtractionProvider.swift
//  Scroll and Cook
//
//  Anbieter-Abstraktion: Hier können später Anthropic, Gemini,
//  ein eigener Backend-Server o. Ä. zusätzlich implementiert werden.
//

import Foundation

protocol RecipeExtractionProvider: Sendable {
    func extractRecipe(from payload: RecipeExtractionPayload) async throws -> ExtractedRecipeDTO
    func testConnection() async throws

    /// Wendet eine eingesprochene Änderung auf ein bestehendes Rezept an.
    /// Beispiele: „Mach das vegetarisch ohne Speck“, „Verdopple die Mengen“,
    /// „Schritt 3 ist nicht 200 Grad sondern 180“, „Tag Asiatisch hinzufügen“.
    /// Liefert ein bereits aktualisiertes DTO zurück – die App ersetzt damit
    /// einfach die aktuelle Form-Eingabe.
    func applyVoiceEdit(
        to current: ExtractedRecipeDTO,
        audioData: Data,
        audioFileExtension: String
    ) async throws -> ExtractedRecipeDTO
}
