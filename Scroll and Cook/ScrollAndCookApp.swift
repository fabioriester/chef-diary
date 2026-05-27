//
//  ScrollAndCookApp.swift
//  Scroll and Cook
//

import SwiftUI
import SwiftData

@main
struct ScrollAndCookApp: App {
    @StateObject private var inboxWatcher = InboxWatcher()
    @StateObject private var subscriptionManager = SubscriptionManager()
    @StateObject private var languageManager = LanguageManager()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootTabView()
                .environmentObject(inboxWatcher)
                .environmentObject(subscriptionManager)
                .environmentObject(languageManager)
                .environment(\.locale, languageManager.locale)
                .id(languageManager.selectedLanguageCode)
                .onAppear { syncPremiumAccess() }
                .onChange(of: subscriptionManager.hasAccess) { _, _ in syncPremiumAccess() }
                #if DEBUG
                .onChange(of: subscriptionManager.debugSkipPaywall) { _, _ in syncPremiumAccess() }
                #endif
                .onChange(of: scenePhase) { _, newPhase in
                    if newPhase == .active {
                        syncPremiumAccess()
                        inboxWatcher.refresh()
                        Task { await subscriptionManager.refreshEntitlements() }
                    }
                }
                .onOpenURL { url in
                    if url.scheme?.lowercased() == "scrollandcook" {
                        inboxWatcher.refresh()
                    }
                }
        }
        .modelContainer(for: [
            Cookbook.self,
            Recipe.self,
            Ingredient.self,
            InstructionStep.self
        ])
    }

    private func syncPremiumAccess() {
        inboxWatcher.isPremiumUnlocked = subscriptionManager.isUnlocked
        if subscriptionManager.isUnlocked {
            inboxWatcher.refresh()
        }
    }
}
