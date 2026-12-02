import StoreKit
import SwiftUI
import UprightCore

/// Hard paywall: shown right after onboarding, no close button, no free tier.
/// Everything about price, trial and renewal is read from StoreKit. Nothing is hard-coded,
/// so the screen can never promise a trial or a price the store does not actually offer.
/// No countdown timers and no fake discounts.
struct PaywallView: View {
    @Environment(AppStore.self) private var store
    @State private var products: [Product] = []
    @State private var selected: Product?
    @State private var busy = false
    @State private var message: String?

    static let productIDs = StoreCatalog.all
    // Served by GitHub Pages from /docs on main. Apple requires both links on the paywall.
    private let termsURL = URL(string: "https://keremsek99-wq.github.io/footfall-ios/terms.html")!
    private let privacyURL = URL(string: "https://keremsek99-wq.github.io/footfall-ios/privacy.html")!

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    Text(headline).font(Theme.title).foregroundStyle(Theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    if let alarm = store.alarms.first {
                        Text("Your \(alarm.timeText) alarm is set up. It is armed as soon as you subscribe.")
                            .font(Theme.body).foregroundStyle(Theme.inkDim)
                    }
                    VStack(alignment: .leading, spacing: 10) {
                        bullet("Rings through Silent and Focus")
                        bullet("Keeps ringing until the mission is done")
                        bullet("Wake check catches you going back to bed")
                    }
                    ForEach(products, id: \.id) { product in planCard(product) }
                    if let trial = trialSteps {
                        Card {
                            VStack(alignment: .leading, spacing: 10) {
                                ForEach(trial, id: \.0) { step in
                                    HStack(alignment: .top, spacing: 10) {
                                        Circle().fill(Theme.sun).frame(width: 8, height: 8).padding(.top, 7)
                                        VStack(alignment: .leading, spacing: 2) {
                                            Text(step.0).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.ink)
                                            Text(step.1).font(.footnote).foregroundStyle(Theme.inkDim)
                                        }
                                    }
                                }
                            }
                        }
                    }
                    if let message {
                        Text(message).font(.footnote).foregroundStyle(Theme.sun)
                    }
                }
            }
            PrimaryButton(title: busy ? "..." : ctaTitle, enabled: selected != nil && !busy, action: buy)
            Text(renewalNote).font(.caption2).foregroundStyle(Theme.inkDim)
                .frame(maxWidth: .infinity).multilineTextAlignment(.center)
            HStack(spacing: 18) {
                Button("Restore") { Task { await restore() } }
                Link("Terms", destination: termsURL)
                Link("Privacy", destination: privacyURL)
                #if DEBUG
                Button("DEBUG skip") { EntitlementRefresh.grantVerifiedPurchase(store) }
                #endif
            }
            .font(.footnote).foregroundStyle(Theme.inkDim).frame(maxWidth: .infinity)
        }
        .padding(24)
        .nightScreen()
        .accessibilityHint("There is no close button. The alarm is armed after you subscribe.")
        .task {
            await EntitlementRefresh.apply(to: store)
            do {
                products = try await Product.products(for: Self.productIDs)
                    .sorted { StoreCatalog.rank($0.id) < StoreCatalog.rank($1.id) }
                selected = products.first
                if products.isEmpty { message = "Plans are not configured yet." }
            } catch {
                message = "Could not load plans. Check your connection."
            }
        }
    }

    // MARK: Copy derived from the profile and from StoreKit

    private var headline: String {
        switch store.profile.goal {
        case "Stop snoozing": return "Stop snoozing.\nStarting tomorrow."
        case "Wake up earlier": return "Wake up earlier.\nStarting tomorrow."
        case "Never be late again": return "Be on time.\nStarting tomorrow."
        default: return "Your alarm is set.\nMake it count."
        }
    }

    private var introOffer: Product.SubscriptionOffer? {
        guard let offer = selected?.subscription?.introductoryOffer, offer.paymentMode == .freeTrial else { return nil }
        return offer
    }

    private var ctaTitle: String {
        guard let offer = introOffer else { return "Subscribe" }
        return "Try free for \(periodText(offer.period))"
    }

    private var trialSteps: [(String, String)]? {
        guard let offer = introOffer, let product = selected else { return nil }
        return [
            ("Today", "Full access. Your alarm is armed."),
            ("Before the trial ends", "Cancel any time in Settings and you are not charged."),
            ("After \(periodText(offer.period))", "\(product.displayPrice) is charged and the plan renews.")
        ]
    }

    private var renewalNote: String {
        guard let product = selected, let period = product.subscription?.subscriptionPeriod else { return "" }
        let length = period.value == 1
            ? unitText(period.unit)
            : "\(period.value) \(unitText(period.unit))s"
        return "\(product.displayPrice) per \(length). Renews automatically until cancelled."
    }

    private func periodText(_ period: Product.SubscriptionPeriod) -> String {
        "\(period.value) \(unitText(period.unit))\(period.value == 1 ? "" : "s")"
    }

    private func unitText(_ unit: Product.SubscriptionPeriod.Unit) -> String {
        switch unit {
        case .day: return "day"
        case .week: return "week"
        case .month: return "month"
        case .year: return "year"
        @unknown default: return "period"
        }
    }

    // MARK: Pieces

    private func planCard(_ product: Product) -> some View {
        let isSelected = selected?.id == product.id
        return Button { selected = product } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(product.displayName).font(.headline).foregroundStyle(Theme.ink)
                    Text(product.displayPrice).font(.subheadline).foregroundStyle(Theme.inkDim)
                }
                Spacer()
                Image(systemName: isSelected ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(Theme.sun)
                    .accessibilityHidden(true)
            }
            .padding(18)
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous)
                .stroke(isSelected ? Theme.sun : Theme.line, lineWidth: isSelected ? 1.5 : 1))
        }
        .accessibilityLabel("\(product.displayName), \(product.displayPrice)")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    private func bullet(_ text: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "checkmark").foregroundStyle(Theme.sun)
                .accessibilityHidden(true)
            Text(text).font(Theme.body).foregroundStyle(Theme.ink)
        }
    }

    // MARK: Purchases

    private func buy() {
        guard let selected else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                let result = try await selected.purchase()
                if case .success(let verification) = result, case .verified(let transaction) = verification {
                    await transaction.finish()
                    EntitlementRefresh.grantVerifiedPurchase(store)
                }
            } catch {
                message = "Purchase failed. Try again."
            }
        }
    }

    private func restore() async {
        do {
            try await StoreKit.AppStore.sync()
        } catch {
            message = "Could not restore purchases."
            return
        }
        await EntitlementRefresh.apply(to: store)
        if !store.isPro {
            message = "No active Footfall plan was found for this Apple Account."
        }
    }
}

enum EntitlementRefresh {
    /// Bumped when a purchase just finished, so an older entitlement scan cannot clear it.
    @MainActor private static var generation = 0

    /// `Transaction.currentEntitlements` is the StoreKit record of an active plan.
    /// A revoked transaction does not count.
    @MainActor
    static func apply(to store: AppStore) async {
        generation += 1
        let token = generation
        var entitled = false
        for await result in Transaction.currentEntitlements {
            guard case .verified(let transaction) = result else { continue }
            guard StoreCatalog.all.contains(transaction.productID) else { continue }
            guard transaction.revocationDate == nil else { continue }
            entitled = true
        }
        guard token == generation else { return }
        store.isPro = entitled
    }

    @MainActor
    static func grantVerifiedPurchase(_ store: AppStore) {
        generation += 1
        store.isPro = true
    }
}
