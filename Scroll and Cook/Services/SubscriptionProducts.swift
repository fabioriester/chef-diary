//
//  SubscriptionProducts.swift
//  Scroll and Cook
//

import Foundation

enum SubscriptionProducts {
    /// Muss exakt mit App Store Connect übereinstimmen.
    static let yearlyPremiumID = "com.sparetimeprojects.scrollandcook.premium.yearly"

    static let allProductIDs: Set<String> = [yearlyPremiumID]
}

enum SubscriptionLegalLinks {
    /// GitHub Pages (Repo: `scroll-and-cook`, Ordner: `/docs`).
    /// Nach dem ersten Deploy `DEIN-USERNAME` durch deinen GitHub-Namen ersetzen.
    private static let pagesBase = "https://fabioriester.github.io/scroll-and-cook"

    static let support = URL(string: "\(pagesBase)/")!
    static let privacyPolicy = URL(string: "\(pagesBase)/privacy.html")!

    /// Apple-Standard-EULA ist für viele Apps ausreichend.
    static let termsOfUse = URL(string: "https://www.apple.com/legal/internet-services/itunes/dev/stdeula/")!

    static let manageSubscriptions = URL(string: "https://apps.apple.com/account/subscriptions")!
}
