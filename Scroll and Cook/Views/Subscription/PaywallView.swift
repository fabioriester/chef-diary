//
//  PaywallView.swift
//  Scroll and Cook
//

import SwiftUI

struct PaywallView: View {
    @Environment(\.openURL) private var openURL
    @EnvironmentObject private var subscription: SubscriptionManager
    @EnvironmentObject private var language: LanguageManager

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 24) {
                    header
                    featureList
                    pricingCard

                    if subscription.productLoadFailed {
                        productUnavailableBanner
                    }

                    if let error = subscription.purchaseError {
                        Text(error)
                            .font(.footnote)
                            .foregroundStyle(.red)
                            .multilineTextAlignment(.center)
                    }

                    #if DEBUG
                    if !subscription.isUnlocked {
                        Button(language.localized("paywall.debugUnlock")) {
                            subscription.enableTestAccess()
                        }
                        .font(.footnote.weight(.semibold))
                    }
                    #endif

                    secondaryActions

                    Text(subscription.renewalFinePrint)
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                        .padding(.top, 4)
                }
                .padding(.horizontal, 20)
                .padding(.top, 24)
                .padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground).ignoresSafeArea())
            .safeAreaInset(edge: .bottom) {
                bottomBar
            }
            .navigationTitle(language.localized("paywall.title"))
            .navigationBarTitleDisplayMode(.inline)
        }
        .interactiveDismissDisabled(true)
    }

    private var header: some View {
        VStack(spacing: 12) {
            Image(systemName: "book.closed.fill")
                .font(.system(size: 52))
                .foregroundStyle(.indigo)
                .padding(.top, 8)

            Text(language.localized("paywall.headline"))
                .font(.title2.weight(.bold))
                .multilineTextAlignment(.center)

            Text(language.localized("paywall.subtitle %@", subscription.priceDescription))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
    }

    private var featureList: some View {
        VStack(alignment: .leading, spacing: 12) {
            featureRow(language.localized("paywall.feature1"))
            featureRow(language.localized("paywall.feature2"))
            featureRow(language.localized("paywall.feature3"))
            featureRow(language.localized("paywall.feature4"))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color(.secondarySystemGroupedBackground))
        )
    }

    private func featureRow(_ text: String) -> some View {
        Label {
            Text(text)
                .font(.subheadline)
        } icon: {
            Image(systemName: "checkmark.circle.fill")
                .foregroundStyle(.green)
        }
    }

    private var pricingCard: some View {
        VStack(spacing: 8) {
            Text(subscription.trialDescription)
                .font(.headline)
            Text(language.localized("paywall.thenPrice %@", subscription.priceDescription))
                .font(.subheadline)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
        .padding(16)
        .background(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .fill(Color.indigo.opacity(0.08))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(Color.indigo.opacity(0.25), lineWidth: 1)
        )
    }

    private var productUnavailableBanner: some View {
        VStack(alignment: .leading, spacing: 10) {
            Label(language.localized("paywall.productUnavailableTitle"), systemImage: "exclamationmark.triangle.fill")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.orange)

            Text(language.localized("paywall.productUnavailableHint"))
                .font(.footnote)
                .foregroundStyle(.secondary)

            Button(language.localized("paywall.reloadProducts")) {
                Task { await subscription.reloadProducts() }
            }
            .font(.footnote.weight(.semibold))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(14)
        .background(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(Color.orange.opacity(0.1))
        )
    }

    private var bottomBar: some View {
        VStack(spacing: 12) {
            primaryAction

            HStack(spacing: 24) {
                legalLinkButton(language.localized("paywall.privacy"), url: SubscriptionLegalLinks.privacyPolicy)
                legalLinkButton(language.localized("paywall.terms"), url: SubscriptionLegalLinks.termsOfUse)
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 12)
        .padding(.bottom, 8)
        .background(.ultraThinMaterial)
    }

    private func legalLinkButton(_ title: String, url: URL) -> some View {
        Button(title) {
            openURL(url)
        }
        .font(.caption.weight(.medium))
        .foregroundStyle(.tint)
        .buttonStyle(.plain)
        .padding(.vertical, 8)
        .padding(.horizontal, 4)
        .contentShape(Rectangle())
    }

    private var primaryAction: some View {
        Button {
            Task { await subscription.purchaseYearly() }
        } label: {
            Group {
                if subscription.isPurchasing {
                    ProgressView()
                        .tint(.white)
                } else {
                    Text(subscription.isProductAvailable
                         ? language.localized("paywall.startTrial")
                         : language.localized("paywall.loadAndTry"))
                        .font(.headline)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 16)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderedProminent)
        .tint(.indigo)
        .disabled(subscription.isPurchasing)
    }

    private var secondaryActions: some View {
        VStack(spacing: 12) {
            Button(language.localized("settings.restorePurchases")) {
                Task { await subscription.restorePurchases() }
            }
            .font(.footnote.weight(.medium))
            .disabled(subscription.isPurchasing)

            Link(language.localized("settings.manageSubscriptions"), destination: SubscriptionLegalLinks.manageSubscriptions)
                .font(.footnote)
        }
    }
}

#Preview {
    PaywallView()
        .environmentObject(SubscriptionManager())
        .environmentObject(LanguageManager())
}
