//
//  SettingsView.swift
//  Scroll and Cook
//

import SwiftUI

struct SettingsView: View {
    @EnvironmentObject private var subscription: SubscriptionManager
    @EnvironmentObject private var language: LanguageManager
    @State private var showOnboarding = false
    @State private var showPaywall = false

    var body: some View {
        Form {
            Section(language.localized("settings.languageSection")) {
                Picker(language.localized("settings.languageSection"), selection: $language.selectedLanguageCode) {
                    ForEach(AppLanguage.allCases) { option in
                        Text(option.nativeName).tag(option.rawValue)
                    }
                }
                .pickerStyle(.menu)

                Text(language.localized("settings.languageHint"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Section(language.localized("settings.subscriptionSection")) {
                if subscription.isUnlocked {
                    Label(language.localized("settings.subscriptionActive"), systemImage: "checkmark.seal.fill")
                        .foregroundStyle(.green)
                    Text(language.localized("settings.subscriptionActiveHint"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } else {
                    Text(language.localized("settings.subscriptionInactiveHint"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)

                    Button(language.localized("settings.unlockSubscription")) {
                        showPaywall = true
                    }
                }

                Button(language.localized("settings.restorePurchases")) {
                    Task { await subscription.restorePurchases() }
                }

                Link(language.localized("settings.manageSubscriptions"), destination: SubscriptionLegalLinks.manageSubscriptions)
            }

            #if DEBUG
            Section(language.localized("settings.debugSection")) {
                Toggle(language.localized("settings.debugSkipPaywall"), isOn: $subscription.debugSkipPaywall)
                Text(language.localized("settings.debugSkipPaywallHint"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            #endif

            Section {
                Label {
                    Text(language.localized("settings.costWarning"))
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } icon: {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .foregroundStyle(.orange)
                }
            }

            Section(language.localized("settings.apiKeys")) {
                NavigationLink {
                    APIKeyView()
                } label: {
                    Label(language.localized("settings.openAIKey"), systemImage: "key")
                }
                NavigationLink {
                    ApifySettingsView()
                } label: {
                    Label(language.localized("settings.apifyKey"), systemImage: "play.rectangle")
                }
            }

            Section {
                Button {
                    showOnboarding = true
                } label: {
                    Label(language.localized("settings.helpTour"), systemImage: "questionmark.circle")
                }
            }

            Section(language.localized("settings.privacySection")) {
                Text(language.localized("settings.privacyText"))
                    .font(.footnote)
                    .foregroundStyle(.secondary)

                Link(language.localized("paywall.privacy"), destination: SubscriptionLegalLinks.privacyPolicy)
                Link(language.localized("paywall.terms"), destination: SubscriptionLegalLinks.termsOfUse)
            }
        }
        .navigationTitle(language.localized("settings.title"))
        .sheet(isPresented: $showOnboarding) {
            OnboardingView()
                .environmentObject(language)
        }
        .fullScreenCover(isPresented: $showPaywall) {
            PaywallView()
                .environmentObject(subscription)
                .environmentObject(language)
        }
    }
}

#Preview {
    NavigationStack {
        SettingsView()
            .environmentObject(SubscriptionManager())
            .environmentObject(LanguageManager())
    }
}
