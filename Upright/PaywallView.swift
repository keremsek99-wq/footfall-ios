import StoreKit
import SwiftUI
import UprightCore
import UserNotifications

/// Shown once after onboarding, with "Start with one free alarm" under the plans, and
/// later as a sheet when a Pro feature is tapped. It restates the plan the person made,
/// says what Pro adds, then the price. Price, trial and renewal are read from StoreKit, and
/// a trial is shown only to an account that is eligible for it. No countdown timers and
/// no fake discounts.
struct PaywallView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    /// Set after onboarding: the free choice. Nil in the sheet, which has a close button instead.
    var onContinueFree: (() -> Void)?
    @State private var products: [Product] = []
    @State private var selected: Product?
    @State private var trialEligible: Set<String> = []
    @State private var busy = false
    @State private var message: String?
    @State private var loadFailed = false
    @State private var remind = true

    static let productIDs = StoreCatalog.all
    // Apple requires both links on the paywall.
    private let termsURL = FootfallLinks.terms
    private let privacyURL = FootfallLinks.privacy

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            ScrollView {
                VStack(alignment: .leading, spacing: 20) {
                    hero
                    howItWorks
                    VStack(spacing: 10) {
                        ForEach(products, id: \.id) { product in planCard(product) }
                    }
                    if loadFailed {
                        Button("Try again") { Task { await loadPlans() } }
                            .font(Theme.label).foregroundStyle(Theme.sun).frame(minHeight: 44)
                    }
                    if let steps = trialSteps { trialCard(steps) }
                    if let message {
                        Text(message).font(.footnote).foregroundStyle(Theme.sun)
                    }
                }
            }
            PrimaryButton(title: busy ? "…" : ctaTitle, enabled: selected != nil && !busy, action: buy)
            Text(renewalNote).font(.caption2).foregroundStyle(Theme.inkDim)
                .frame(maxWidth: .infinity).multilineTextAlignment(.center)
            if let onContinueFree {
                Button(action: onContinueFree) {
                    Text("Start with one free alarm")
                        .font(Theme.label).foregroundStyle(Theme.ink)
                        .frame(maxWidth: .infinity).frame(minHeight: 44)
                }
            }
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
        .overlay(alignment: .topTrailing) {
            if onContinueFree == nil {
                Button { dismiss() } label: {
                    Image(systemName: "xmark").font(.body.weight(.semibold)).foregroundStyle(Theme.inkDim)
                        .frame(width: 44, height: 44)
                }
                .accessibilityLabel("Close")
                .padding(.trailing, 8)
            }
        }
        .nightScreen()
        .task {
            await EntitlementRefresh.apply(to: store)
            await loadPlans()
        }
    }

    // MARK: Sections

    private var hero: some View {
        VStack(alignment: .leading, spacing: 10) {
            // A plan that works is Yorgan's worst news.
            HStack(alignment: .bottom, spacing: 6) {
                Spacer(minLength: 0)
                SpeechBubble(text: onContinueFree == nil ? "Pro? Now it's personal." : "A plan? That's cheating.",
                             tail: .trailing, maxWidth: 190)
                Yorgan(mood: .panic, width: 96)
            }
            .padding(.trailing, onContinueFree == nil ? 36 : 0)
            Text(onContinueFree == nil ? LocalizedStringKey("YORGAN PRO") : LocalizedStringKey("YOUR PLAN")).font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
            if onContinueFree == nil {
                Text("More alarms, your record,\nevery sound.")
                    .font(Theme.title).foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
            } else if let minutes = store.profile.minutesToUp,
               let target = store.profile.targetSeconds,
               let from = MorningMath.label(forMinutes: minutes) {
                Text("From \(from)\nto \(FloorTimes.spoken(target)).")
                    .font(Theme.title).foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
                let back = MorningMath.hoursBack(currentMinutes: minutes, targetSeconds: target)
                if back > 0 {
                    Text("About \(back) hours a year back, estimated from your answer.")
                        .font(Theme.body).foregroundStyle(Theme.inkDim)
                }
            } else {
                Text("Get out of bed faster.\nStarting tomorrow.")
                    .font(Theme.title).foregroundStyle(Theme.ink)
                    .accessibilityAddTraits(.isHeader)
            }
            if onContinueFree != nil, let alarm = store.alarms.first {
                Label("Your \(alarm.timeText) alarm is armed. It stays free; Pro adds the rest.", systemImage: "alarm")
                    .font(Theme.body).foregroundStyle(Theme.ink)
            }
        }
    }

    /// What Pro adds. The free alarm already rings through Silent with backups and a mission.
    private var howItWorks: some View {
        VStack(alignment: .leading, spacing: 14) {
            feature("alarm.waves.left.and.right", String(localized: "Every alarm you need"),
                    String(localized: "Weekdays, weekends and naps, each with its own mission and backups."))
            feature("chart.bar.xaxis", String(localized: "Your 30-day record"),
                    String(localized: "Time to floor, how steady your wake-up is, and sleep from Health."))
            feature("speaker.wave.2.fill", String(localized: "Every sound"),
                    String(localized: "Pulse, Chime, Siren and Drum, besides Sunrise."))
            Text("Free: one alarm, with its mission, backups and wake check.")
                .font(.footnote).foregroundStyle(Theme.inkDim)
        }
    }

    private func feature(_ symbol: String, _ title: String, _ detail: String) -> some View {
        HStack(alignment: .top, spacing: 14) {
            Image(systemName: symbol).font(.title3).foregroundStyle(Theme.sun)
                .frame(width: 28).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(Theme.ink)
                Text(detail).font(.subheadline).foregroundStyle(Theme.inkDim)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func trialCard(_ steps: [(String, String)]) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 0) {
                let symbols = ["lock.open.fill", remind ? "bell.fill" : "calendar", "creditcard.fill"]
                ForEach(Array(steps.enumerated()), id: \.offset) { index, step in
                    TimelineStep(title: step.0, detail: step.1,
                                 symbol: symbols[min(index, symbols.count - 1)],
                                 first: index == 0, last: index == steps.count - 1)
                }
                Divider().overlay(Theme.line).padding(.vertical, 10)
                Toggle(isOn: $remind) {
                    Text("Remind me a day before it ends").font(.subheadline).foregroundStyle(Theme.ink)
                }
                .tint(Theme.sun)
            }
        }
    }

    // MARK: Copy derived from StoreKit

    private var introOffer: Product.SubscriptionOffer? {
        guard let selected, trialEligible.contains(selected.id),
              let offer = selected.subscription?.introductoryOffer,
              offer.paymentMode == .freeTrial else { return nil }
        return offer
    }

    private var ctaTitle: LocalizedStringKey {
        guard let offer = introOffer else { return "Start Yorgan" }
        return "Start my free \(periodText(offer.period))"
    }

    private var trialSteps: [(String, String)]? {
        guard let offer = introOffer, let product = selected else { return nil }
        return [
            (String(localized: "Today"), String(localized: "Full access. Your alarm is armed.")),
            (String(localized: "A day before it ends"),
             remind ? String(localized: "A reminder that the trial is ending.") : String(localized: "Cancel any time in Settings and you pay nothing.")),
            (String(localized: "After \(periodText(offer.period))"), String(localized: "\(billing(product)), unless you cancelled."))
        ]
    }

    private var renewalNote: String {
        guard let product = selected else { return "" }
        if product.subscription == nil {
            return String(localized: "One payment. It does not renew. Restore it on any iPhone with the same Apple Account.")
        }
        if let offer = introOffer {
            return String(localized: "Nothing to pay today. Free for \(periodText(offer.period)), then \(billing(product)). Renews automatically until cancelled.")
        }
        return String(localized: "\(billing(product)). Renews automatically until cancelled.")
    }

    /// "7 days", "1 month". Whole phrases, so each language can word them its own way.
    private func periodText(_ period: Product.SubscriptionPeriod) -> String {
        let n = period.value
        switch period.unit {
        case .day: return n == 1 ? String(localized: "1 day") : String(localized: "\(n) days")
        case .week: return n == 1 ? String(localized: "1 week") : String(localized: "\(n) weeks")
        case .month: return n == 1 ? String(localized: "1 month") : String(localized: "\(n) months")
        case .year: return n == 1 ? String(localized: "1 year") : String(localized: "\(n) years")
        @unknown default: return "\(n)"
        }
    }

    /// "$29.99 a year", or "$59.99 once" for lifetime.
    private func billing(_ product: Product) -> String {
        guard let period = product.subscription?.subscriptionPeriod else {
            return String(localized: "\(product.displayPrice) once")
        }
        let price = product.displayPrice
        let n = period.value
        switch (period.unit, n) {
        case (.day, 1): return String(localized: "\(price) a day")
        case (.week, 1): return String(localized: "\(price) a week")
        case (.month, 1): return String(localized: "\(price) a month")
        case (.year, 1): return String(localized: "\(price) a year")
        default: return String(localized: "\(price) every \(periodText(period))")
        }
    }

    // MARK: Plans

    private func planCard(_ product: Product) -> some View {
        let isSelected = selected?.id == product.id
        return Button { selected = product } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(planName(product)).font(.headline).foregroundStyle(Theme.ink)
                        if let percent = saving(product) {
                            Text("Save \(percent)%")
                                .font(.caption.weight(.bold)).foregroundStyle(Theme.night)
                                .padding(.horizontal, 8).padding(.vertical, 3)
                                .background(Theme.sun).clipShape(Capsule())
                        }
                    }
                    Text(priceLine(product)).font(.subheadline).foregroundStyle(Theme.inkDim)
                    if let trial = trialLine(product) {
                        Text(trial).font(.subheadline.weight(.semibold)).foregroundStyle(Theme.sun)
                    }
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
        .accessibilityLabel("\(planName(product)), \(priceLine(product))")
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }

    // Every figure below is computed from the StoreKit prices. Nothing is typed in.

    private func isYearly(_ product: Product) -> Bool {
        guard let period = product.subscription?.subscriptionPeriod else { return false }
        return period.unit == .year && period.value == 1
    }

    /// The plan's name comes from the app, not from App Store Connect, so the card reads
    /// the same in every language whatever the purchase is called there.
    private func planName(_ product: Product) -> String {
        guard let period = product.subscription?.subscriptionPeriod else {
            return String(localized: "Lifetime")
        }
        switch (period.unit, period.value) {
        case (.year, 1): return String(localized: "Yearly")
        case (.month, 1): return String(localized: "Monthly")
        default: return product.displayName
        }
    }

    private func priceLine(_ product: Product) -> String {
        if product.subscription == nil {
            return String(localized: "\(billing(product)), yours to keep")
        }
        if isYearly(product) {
            let monthly = (product.price / 12).formatted(product.priceFormatStyle)
            return String(localized: "\(billing(product)), \(monthly) a month")
        }
        return billing(product)
    }

    private func trialLine(_ product: Product) -> String? {
        guard trialEligible.contains(product.id),
              let offer = product.subscription?.introductoryOffer,
              offer.paymentMode == .freeTrial else { return nil }
        return String(localized: "\(periodText(offer.period)) free")
    }

    /// What the yearly plan saves against twelve months of the monthly plan.
    private func saving(_ product: Product) -> Int? {
        guard isYearly(product),
              let monthly = products.first(where: {
                  $0.subscription?.subscriptionPeriod.unit == .month && $0.subscription?.subscriptionPeriod.value == 1
              }) else { return nil }
        let year = NSDecimalNumber(decimal: product.price).doubleValue
        let twelve = NSDecimalNumber(decimal: monthly.price).doubleValue * 12
        guard twelve > 0, year < twelve else { return nil }
        return Int(((1 - year / twelve) * 100).rounded(.down))
    }

    // MARK: Purchases

    private func loadPlans() async {
        loadFailed = false
        message = nil
        do {
            let loaded = try await Product.products(for: Self.productIDs)
                .sorted { StoreCatalog.rank($0.id) < StoreCatalog.rank($1.id) }
            var eligible: Set<String> = []
            for product in loaded {
                guard let subscription = product.subscription else { continue }
                let isEligible = await subscription.isEligibleForIntroOffer
                if isEligible { eligible.insert(product.id) }
            }
            trialEligible = eligible
            products = loaded
            selected = loaded.first
            if loaded.isEmpty {
                loadFailed = true
                message = String(localized: "The plans did not load. Try again in a moment.")
            }
        } catch {
            loadFailed = true
            message = String(localized: "The plans did not load. Check your connection and try again.")
        }
    }

    private func buy() {
        guard let selected else { return }
        let trial = introOffer
        let after = billing(selected)
        let wantsReminder = remind
        busy = true
        Task {
            defer { busy = false }
            do {
                let result = try await selected.purchase()
                if case .success(let verification) = result, case .verified(let transaction) = verification {
                    await transaction.finish()
                    if let trial, wantsReminder {
                        await TrialReminder.schedule(purchasedAt: transaction.purchaseDate, period: trial.period, after: after)
                    }
                    EntitlementRefresh.grantVerifiedPurchase(store)
                    if onContinueFree == nil { dismiss() }
                }
            } catch {
                message = String(localized: "Purchase failed. Try again.")
            }
        }
    }

    private func restore() async {
        do {
            try await StoreKit.AppStore.sync()
        } catch {
            message = String(localized: "Could not restore purchases.")
            return
        }
        await EntitlementRefresh.apply(to: store)
        if !store.isPro {
            message = String(localized: "No active Yorgan plan was found for this Apple Account.")
        } else if onContinueFree == nil {
            dismiss()
        }
    }
}

/// A local notification a day before a free trial ends. Nothing leaves the phone.
/// It is only scheduled if the person left the option on and allows notifications.
enum TrialReminder {
    static let identifier = "footfall.trial-ends"

    @MainActor
    static func schedule(purchasedAt: Date, period: Product.SubscriptionPeriod, after: String) async {
        let calendar = Calendar.current
        let ends: Date?
        switch period.unit {
        case .day: ends = calendar.date(byAdding: .day, value: period.value, to: purchasedAt)
        case .week: ends = calendar.date(byAdding: .day, value: 7 * period.value, to: purchasedAt)
        case .month: ends = calendar.date(byAdding: .month, value: period.value, to: purchasedAt)
        case .year: ends = calendar.date(byAdding: .year, value: period.value, to: purchasedAt)
        @unknown default: ends = nil
        }
        guard let ends, let fire = TrialMath.reminderDate(trialEnds: ends, now: .now) else { return }
        let center = UNUserNotificationCenter.current()
        let granted = (try? await center.requestAuthorization(options: [.alert, .sound])) ?? false
        guard granted else { return }
        let content = UNMutableNotificationContent()
        content.title = String(localized: "Your Yorgan trial ends tomorrow")
        content.body = String(localized: "Then it is \(after). Cancel in Settings before then and you pay nothing.")
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(fire.timeIntervalSinceNow, 60), repeats: false)
        try? await center.add(UNNotificationRequest(identifier: identifier, content: content, trigger: trigger))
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
