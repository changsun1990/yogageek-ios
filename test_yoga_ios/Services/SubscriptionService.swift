//
//  SubscriptionService.swift
//  test_yoga_ios
//

import Foundation
import StoreKit

/// Whether the user has YogaGeek Premium, which unlocks building sequences and opening community sequences.
/// Status comes from the App Store, so it follows the Apple ID rather than the signed-in account.
@Observable
class SubscriptionService {
    static let shared = SubscriptionService()
    static let premiumProductID = "changsun.test-yoga-ios.premium.monthly"
    static let termsURL = URL(string: "https://yogatechie.com/terms.html")!
    static let privacyURL = URL(string: "https://yogatechie.com/privacy.html")!

    private(set) var isPremium = false
    /// False until the first status check finishes, so locked screens don't flash before it's known
    private(set) var hasLoadedStatus = false
    /// The App Store gives the free month once per Apple ID
    private(set) var isEligibleForFreeTrial = true

    private var updatesTask: Task<Void, Never>?

    private init() {}

    /// Call once at launch: checks the current status, then keeps it current as purchases,
    /// renewals and refunds arrive (including ones made on other devices)
    func start() {
        guard updatesTask == nil else { return }
        updatesTask = Task {
            await refreshStatus()
            for await update in Transaction.updates {
                if case .verified(let transaction) = update {
                    await transaction.finish()
                }
                await refreshStatus()
            }
        }
    }

    /// Expiry doesn't arrive as an update, so this also runs whenever the app comes to the foreground
    func refreshStatus() async {
        var hasActiveSubscription = false
        for await entitlement in Transaction.currentEntitlements {
            if case .verified(let transaction) = entitlement,
               transaction.productID == Self.premiumProductID,
               transaction.revocationDate == nil {
                hasActiveSubscription = true
            }
        }
        isPremium = hasActiveSubscription
        hasLoadedStatus = true

        if !hasActiveSubscription,
           let product = try? await Product.products(for: [Self.premiumProductID]).first,
           let subscription = product.subscription {
            isEligibleForFreeTrial = await subscription.isEligibleForIntroOffer
        }
    }

    /// For the paywall: records a completed purchase right away instead of waiting for the update stream
    func handlePurchase(_ result: Product.PurchaseResult) async {
        if case .success(.verified(let transaction)) = result {
            await transaction.finish()
        }
        await refreshStatus()
    }
}
