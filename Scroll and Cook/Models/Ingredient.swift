//
//  Ingredient.swift
//  Scroll and Cook
//

import Foundation
import SwiftData

@Model
final class Ingredient {
    @Attribute(.unique) var id: UUID
    var amount: String?
    var unit: String?
    var name: String
    var note: String?
    var orderIndex: Int

    var recipe: Recipe?

    init(
        amount: String? = nil,
        unit: String? = nil,
        name: String,
        note: String? = nil,
        orderIndex: Int
    ) {
        self.id = UUID()
        self.amount = amount
        self.unit = unit
        self.name = name
        self.note = note
        self.orderIndex = orderIndex
    }
}
