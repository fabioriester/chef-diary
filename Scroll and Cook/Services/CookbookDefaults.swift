//
//  CookbookDefaults.swift
//  Scroll and Cook
//
//  Sorgt dafür, dass es im SwiftData-Store IMMER mindestens ein Kochbuch
//  gibt. Wird beim App-Start aufgerufen und außerdem überall, wo ein Import
//  beginnt – damit der Nutzer nie auf einen Picker stößt, in dem nichts
//  drinsteht.
//

import Foundation
import SwiftData

enum CookbookDefaults {
    @discardableResult
    @MainActor
    static func ensureDefault(in context: ModelContext, locale: Locale = .current) -> Cookbook? {
        let descriptor = FetchDescriptor<Cookbook>(
            sortBy: [SortDescriptor(\.updatedAt, order: .reverse)]
        )
        if let existing = try? context.fetch(descriptor), let first = existing.first {
            return first
        }

        let title = AppLocalization.string("cookbooks.defaultTitle", locale: locale)
        let cookbook = Cookbook(title: title)
        context.insert(cookbook)
        try? context.save()
        return cookbook
    }
}
