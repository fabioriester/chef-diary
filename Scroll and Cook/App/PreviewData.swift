//
//  PreviewData.swift
//  Scroll and Cook
//
//  In-Memory-Container mit Beispieldaten für SwiftUI-Previews.
//

import Foundation
import SwiftData

@MainActor
enum PreviewData {
    static let container: ModelContainer = {
        let schema = Schema([
            Cookbook.self,
            Recipe.self,
            Ingredient.self,
            InstructionStep.self
        ])
        let configuration = ModelConfiguration(isStoredInMemoryOnly: true)
        let container = try! ModelContainer(for: schema, configurations: [configuration])
        seed(context: container.mainContext)
        return container
    }()

    private static func seed(context: ModelContext) {
        let backbuch = Cookbook(title: "Backbuch", subtitle: "Süßes & Brote")
        let indisch = Cookbook(title: "Indisch", subtitle: "Currys, Dal & Co.")
        let mealPrep = Cookbook(title: "Meal Prep", subtitle: "Wochenküche")
        context.insert(backbuch)
        context.insert(indisch)
        context.insert(mealPrep)

        let zitronenkuchen = Recipe(
            title: "Zitronenkuchen",
            summary: "Saftiger Rührkuchen mit frischer Zitrone.",
            servings: 8,
            prepTimeMinutes: 15,
            cookTimeMinutes: 45,
            totalTimeMinutes: 60,
            sourceType: "manual",
            tags: ["Backen", "Süß"]
        )
        zitronenkuchen.cookbook = backbuch
        zitronenkuchen.ingredients = [
            Ingredient(amount: "250", unit: "g", name: "Mehl", orderIndex: 0),
            Ingredient(amount: "180", unit: "g", name: "Zucker", orderIndex: 1),
            Ingredient(amount: "3", unit: "Stk", name: "Eier", orderIndex: 2),
            Ingredient(amount: "1", unit: "Stk", name: "Bio-Zitrone", note: "Abrieb & Saft", orderIndex: 3)
        ]
        zitronenkuchen.steps = [
            InstructionStep(text: "Ofen auf 180 °C vorheizen.", orderIndex: 0),
            InstructionStep(text: "Alle Zutaten verrühren.", orderIndex: 1, durationMinutes: 5),
            InstructionStep(text: "Im Ofen 45 Minuten backen.", orderIndex: 2, durationMinutes: 45)
        ]
        context.insert(zitronenkuchen)

        let butterChicken = Recipe(
            title: "Cremiges Butter Chicken",
            summary: "Mild-würziges indisches Curry mit Hähnchen, Tomaten und Sahne.",
            servings: 4,
            prepTimeMinutes: 20,
            cookTimeMinutes: 35,
            totalTimeMinutes: 55,
            sourceType: "manual",
            tags: ["Indisch", "Curry", "Abendessen"]
        )
        butterChicken.cookbook = indisch
        butterChicken.ingredients = [
            Ingredient(amount: "600", unit: "g", name: "Hähnchenbrust", note: "gewürfelt", orderIndex: 0),
            Ingredient(amount: "200", unit: "g", name: "Joghurt", orderIndex: 1),
            Ingredient(amount: "400", unit: "g", name: "stückige Tomaten", orderIndex: 2),
            Ingredient(amount: "150", unit: "ml", name: "Sahne", orderIndex: 3)
        ]
        butterChicken.steps = [
            InstructionStep(text: "Hähnchen mit Joghurt, Knoblauch, Ingwer und Gewürzen marinieren.", orderIndex: 0, durationMinutes: 30),
            InstructionStep(text: "Tomaten und Gewürze einkochen.", orderIndex: 1, durationMinutes: 20),
            InstructionStep(text: "Sahne unterrühren und mit Reis servieren.", orderIndex: 2)
        ]
        context.insert(butterChicken)

        try? context.save()
    }
}
