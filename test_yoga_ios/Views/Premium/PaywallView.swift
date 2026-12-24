//
//  PaywallView.swift
//  test_yoga_ios
//

import StoreKit
import SwiftUI

/// The App Store's subscription sheet for YogaGeek Premium, with what Premium includes above it.
/// StoreKit shows the price, the free month (when the Apple ID is still eligible) and handles the purchase.
struct PaywallView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        SubscriptionStoreView(productIDs: [SubscriptionService.premiumProductID]) {
            VStack(spacing: 20) {
                Image(.yogaGeekLogo)
                    .resizable()
                    .frame(width: 72, height: 72)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))

                VStack(spacing: 6) {
                    Text("YogaGeek Premium")
                        .font(.yogaTitle(30))

                    if SubscriptionService.shared.isEligibleForFreeTrial {
                        Text("Your first month is free")
                            .font(.yogaHeadline())
                            .foregroundStyle(Color.yogaPrimary)
                    }
                }

                VStack(alignment: .leading, spacing: 14) {
                    PremiumFeatureRow(
                        icon: "list.bullet.rectangle",
                        title: "Build your own sequences",
                        detail: "Design, organize and edit sequences for any class or practice."
                    )
                    PremiumFeatureRow(
                        icon: "person.3",
                        title: "Community sequences",
                        detail: "Open, practice, like and save the sequences other yogis share."
                    )
                    PremiumFeatureRow(
                        icon: "timer",
                        title: "Guided practice",
                        detail: "Practice your sequences with timers, voice cues and music."
                    )
                }

                Text("Exploring every pose and joining community discussions are always free.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            .padding()
        }
        .subscriptionStoreButtonLabel(.multiline)
        .storeButton(.visible, for: .restorePurchases, .policies)
        .subscriptionStorePolicyDestination(url: SubscriptionService.termsURL, for: .termsOfService)
        .subscriptionStorePolicyDestination(url: SubscriptionService.privacyURL, for: .privacyPolicy)
        .containerBackground(Color.yogaSurface, for: .subscriptionStoreFullHeight)
        .tint(Color.yogaPrimary)
        .onInAppPurchaseCompletion { _, result in
            guard case .success(let purchase) = result else { return }
            await SubscriptionService.shared.handlePurchase(purchase)
            if SubscriptionService.shared.isPremium {
                dismiss()
            }
        }
    }
}

private struct PremiumFeatureRow: View {
    let icon: String
    let title: String
    let detail: String

    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: icon)
                .font(.title3)
                .foregroundStyle(Color.yogaPrimary)
                .frame(width: 28)

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline)
                    .fontWeight(.semibold)
                Text(detail)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A Premium action a non-subscriber tapped, held while the paywall is up so it can go ahead once they subscribe
struct PremiumAction: Identifiable {
    let id = UUID()
    let perform: () -> Void
}

extension View {
    /// Shows the paywall while `action` is set; if the user subscribes, the action they tapped goes ahead
    func paywallSheet(for action: Binding<PremiumAction?>) -> some View {
        modifier(PaywallSheet(action: action))
    }
}

private struct PaywallSheet: ViewModifier {
    @Binding var action: PremiumAction?
    /// The sheet clears `action` before onDismiss runs, so it's kept here
    @State private var shownAction: PremiumAction?

    func body(content: Content) -> some View {
        content.sheet(item: $action, onDismiss: {
            if SubscriptionService.shared.isPremium {
                shownAction?.perform()
            }
            shownAction = nil
        }) { action in
            PaywallView()
                .onAppear { shownAction = action }
        }
    }
}

/// Stands in for a Premium screen when the user isn't subscribed
struct PremiumLockedView: View {
    let icon: String
    let title: String
    let message: String
    @State private var showingPaywall = false

    var body: some View {
        ContentUnavailableView {
            Label(title, systemImage: icon)
        } description: {
            Text(message)
        } actions: {
            Button {
                showingPaywall = true
            } label: {
                Text(SubscriptionService.shared.isEligibleForFreeTrial ? "Start Your Free Month" : "Get Premium")
                    .font(.yogaHeadline())
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
            }
            .buttonStyle(.borderedProminent)
            .tint(Color.yogaPrimary)
        }
        .sheet(isPresented: $showingPaywall) {
            PaywallView()
        }
    }
}

/// A small "Premium" tag for sections that open the paywall when the user isn't subscribed
struct PremiumBadge: View {
    var body: some View {
        Label("Premium", systemImage: "lock.fill")
            .font(.caption2)
            .fontWeight(.semibold)
            .foregroundStyle(Color.yogaPrimary)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(Color.yogaPrimary.opacity(0.12))
            .clipShape(Capsule())
    }
}

#Preview {
    PaywallView()
}
