//
//  InstructionStep.swift
//  Scroll and Cook
//

import Foundation
import SwiftData

@Model
final class InstructionStep {
    @Attribute(.unique) var id: UUID
    var text: String
    var orderIndex: Int
    var durationMinutes: Int?

    var recipe: Recipe?

    init(
        text: String,
        orderIndex: Int,
        durationMinutes: Int? = nil
    ) {
        self.id = UUID()
        self.text = text
        self.orderIndex = orderIndex
        self.durationMinutes = durationMinutes
    }
}
