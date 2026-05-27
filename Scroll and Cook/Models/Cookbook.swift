//
//  Cookbook.swift
//  Scroll and Cook
//

import Foundation
import SwiftData

@Model
final class Cookbook {
    @Attribute(.unique) var id: UUID
    var title: String
    var subtitle: String?
    var createdAt: Date
    var updatedAt: Date
    var coverImagePath: String?

    @Relationship(deleteRule: .cascade, inverse: \Recipe.cookbook)
    var recipes: [Recipe] = []

    init(
        title: String,
        subtitle: String? = nil,
        coverImagePath: String? = nil
    ) {
        self.id = UUID()
        self.title = title
        self.subtitle = subtitle
        self.createdAt = Date()
        self.updatedAt = Date()
        self.coverImagePath = coverImagePath
    }
}
