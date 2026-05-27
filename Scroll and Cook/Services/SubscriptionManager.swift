//
//  SubscriptionManager.swift
//  Scroll and Cook
//

import Combine
import Foundation
import StoreKit

@MainActor
final class SubscriptionManager: ObservableObject {
    @Published private(set) var hasAccess = false
    @Published private(set) var isLoading = true
    @Published private(set) var yearlyProduct: Product?
    @Published private(set) var isPurchasing = false
    @Published private(set) var productLoadFailed = false
    @Published var purchaseError: String?

    #if DEBUG
    @Published var debugSkipPaywall: Bool {
        didSet { UserDefaults.standard.set(debugSkipPaywall, forKey: SubscriptionFlags.debugSkipPaywall) }
    }
    #endif

    var isProductAvailable: Bool { yearlyProduct != nil }

    var isUnlocked: Bool {
        #if DEBUG
        return hasAccess || debugSkipPaywall
        #else
        return hasAccess
        #endif
    }

    private var transactionUpdatesTask: Task<Void, Never>?

    init() {
        #if DEBUG
        if UserDefaults.standard.object(forKey: SubscriptionFlags.debugSkipPaywall) == nil {
            UserDefaults.standard.set(true, forKey: SubscriptionFlags.debugSkipPaywall)
        }
        debugSkipPaywall = UserDefaults.standard.bool(forKey: SubscriptionFlags.debugSkipPaywall)
        #endif

        transactionUpdatesTask = Task { [weak self] in
            await self?.listenForTransactionUpdates()
        }
        Task { await bootstrap() }
    }

    deinit {
        transactionUpdatesTask?.cancel()
    }

    func bootstrap() async {
        isLoading = true
        defer { isLoading = false }

        await loadProducts()
        await refreshEntitlements()
    }

    func loadProducts() async {
        productLoadFailed = false

        do {
            let products = try await Product.products(for: SubscriptionProducts.allProductIDs)
            yearlyProduct = products.first { $0.id == SubscriptionProducts.yearlyPremiumID }
            productLoadFailed = yearlyProduct == nil

            if productLoadFailed {
                purchaseError = productUnavailableMessage
            }
        } catch {
            yearlyProduct = nil
            productLoadFailed = true
            purchaseError = AppLocalization.format("subscription.error.productsLoad %@", error.localizedDescription)
        }
    }

    func reloadProducts() async {
        purchaseError = nil
        await loadProducts()
    }

    #if DEBUG
    func enableTestAccess() {
        debugSkipPaywall = true
    }
    #endif

    private var productUnavailableMessage: String {
        AppLocalization.format("subscription.error.productUnavailable %@", SubscriptionProducts.yearlyPremiumID)
    }

    func refreshEntitlements() async {
        var entitled = false

        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            guard SubscriptionProducts.allProductIDs.contains(transaction.productID) else { continue }
            guard transaction.revocationDate == nil else { continue }
            if let expiration = transaction.expirationDate, expiration <= Date() { continue }
            entitled = true
            break
        }

        hasAccess = entitled
    }

    func purchaseYearly() async {
        if yearlyProduct == nil {
            await reloadProducts()
        }

        guard let product = yearlyProduct else {
            purchaseError = productUnavailableMessage
            return
        }

        isPurchasing = true
        purchaseError = nil
        defer { isPurchasing = false }

        do {
            let result = try await product.purchase()

            switch result {
            case .success(let verification):
                let transaction = try checkVerified(verification)
                await transaction.finish()
                await refreshEntitlements()

            case .userCancelled:
                break

            case .pending:
                purchaseError = AppLocalization.string("subscription.error.pending")

            @unknown default:
                purchaseError = AppLocalization.string("subscription.error.unknownStatus")
            }
        } catch {
            purchaseError = AppLocalization.format("subscription.error.purchaseFailed %@", error.localizedDescription)
        }
    }

    func restorePurchases() async {
        isPurchasing = true
        purchaseError = nil
        defer { isPurchasing = false }

        do {
            try await AppStore.sync()
            await refreshEntitlements()

            if !hasAccess {
                purchaseError = AppLocalization.string("subscription.error.noActiveSubscription")
            }
        } catch {
            purchaseError = AppLocalization.format("subscription.error.restoreFailed %@", error.localizedDescription)
        }
    }

    var trialDescription: String {
        guard
            let offer = yearlyProduct?.subscription?.introductoryOffer,
            offer.paymentMode == .freeTrial
        else {
            return AppLocalization.string("subscription.trialFallback")
        }

        let count = offer.period.value
        let unit = localizedPeriodUnit(offer.period.unit, count: count)
        return AppLocalization.format("subscription.trialFormatted %lld %@", count, unit)
    }

    var priceDescription: String {
        if let product = yearlyProduct {
            return AppLocalization.format("subscription.priceFormatted %@", product.displayPrice)
        }
        return AppLocalization.string("subscription.priceFallback")
    }

    var renewalFinePrint: String {
        AppLocalization.format("subscription.renewalFinePrint %@", priceDescription)
    }

    private func listenForTransactionUpdates() async {
        for await result in Transaction.updates {
            guard case .verified(let transaction) = result else { continue }
            await transaction.finish()
            await refreshEntitlements()
        }
    }

    private func checkVerified<T>(_ result: VerificationResult<T>) throws -> T {
        switch result {
        case .unverified(_, let error):
            throw error
        case .verified(let value):
            return value
        }
    }

    private func localizedPeriodUnit(_ unit: Product.SubscriptionPeriod.Unit, count: Int) -> String {
        switch unit {
        case .day:
            return count == 1 ? AppLocalization.string("subscription.unit.day") : AppLocalization.string("subscription.unit.days")
        case .week:
            return count == 1 ? AppLocalization.string("subscription.unit.week") : AppLocalization.string("subscription.unit.weeks")
        case .month:
            return count == 1 ? AppLocalization.string("subscription.unit.month") : AppLocalization.string("subscription.unit.months")
        case .year:
            return count == 1 ? AppLocalization.string("subscription.unit.year") : AppLocalization.string("subscription.unit.years")
        @unknown default:
            return AppLocalization.string("subscription.unit.period")
        }
    }
}
