//
//  SubscriptionService.swift
//  test_yoga_ios
//

import FirebaseAnalytics
import FirebaseFirestore
import Foundation
import StoreKit

/// Whether the user has YogaGeek Premium, which unlocks building sequences and opening community sequences.
/// It comes from the App Store (following the Apple ID) or from a subscription the signed-in account
/// started on yogatechie.com, which the server records in billing/{uid}.
@Observable
class SubscriptionService {
    static let shared = SubscriptionService()
    static let premiumProductID = "com.yogatechie.yogageek.premium.monthly"
    static let termsURL = URL(string: "https://yogatechie.com/terms.html")!
    static let privacyURL = URL(string: "https://yogatechie.com/privacy.html")!

    /// Subscribed through the App Store
    private(set) var hasAppStoreSubscription = false
    /// Subscribed on the website with the signed-in account, or given Premium as a beta tester
    private(set) var hasWebSubscription = false
    /// A beta tester: Premium is free with a code redeemed on yogatechie.com
    private(set) var hasBetaAccess = false
    var isPremium: Bool { hasAppStoreSubscription || hasWebSubscription }
    /// False until the first status check finishes, so locked screens don't flash before it's known
    private(set) var hasLoadedStatus = false
    /// The App Store gives the free month once per Apple ID
    private(set) var isEligibleForFreeTrial = true

    private var updatesTask: Task<Void, Never>?
    private var webListener: ListenerRegistration?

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
        hasAppStoreSubscription = hasActiveSubscription
        hasLoadedStatus = true

        if !hasActiveSubscription,
           let product = try? await Product.products(for: [Self.premiumProductID]).first,
           let subscription = product.subscription {
            isEligibleForFreeTrial = await subscription.isEligibleForIntroOffer
        }
    }

    /// Follows the account's website subscription; nil (signed out) stops following it
    func followWebSubscription(userId: String?) {
        webListener?.remove()
        webListener = nil
        hasWebSubscription = false
        hasBetaAccess = false
        guard let userId else { return }
        webListener = Firestore.firestore().collection("billing").document(userId).addSnapshotListener { [weak self] snapshot, error in
            if let error {
                print("[SubscriptionService] Web subscription listener failed: \(error.localizedDescription)")
                return
            }
            let premium = snapshot?.data()?["premium"] as? Bool ?? false
            let beta = snapshot?.data()?["beta"] as? Bool ?? false
            Task { @MainActor in
                self?.hasWebSubscription = premium
                self?.hasBetaAccess = premium && beta
                // Testers aren't counted in Analytics, as on the website; the phone remembers this from then on
                if beta { Analytics.setAnalyticsCollectionEnabled(false) }
            }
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
