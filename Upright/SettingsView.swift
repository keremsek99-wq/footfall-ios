import StoreKit
import SwiftUI
import UprightCore

enum FootfallLinks {
    static let terms = URL(string: "https://keremsek99-wq.github.io/footfall-ios/terms.html")!
    static let privacy = URL(string: "https://keremsek99-wq.github.io/footfall-ios/privacy.html")!
    static let support = URL(string: "https://github.com/keremsek99-wq/footfall-ios/issues")!
}

/// Plan management and the legal links, reachable after the paywall.
struct SettingsView: View {
    @Environment(AppStore.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var managing = false
    @State private var showPro = false
    @State private var message: String?
    @State private var testBuild = false

    private var version: String {
        let short = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? ""
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        return "Yorgan \(short) (\(build))"
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    heading("MORNING")
                    Card {
                        HStack(spacing: 12) {
                            Image(systemName: "stopwatch").foregroundStyle(Theme.sun).frame(width: 24)
                                .accessibilityHidden(true)
                            Text("Target").font(Theme.body).foregroundStyle(Theme.ink)
                            Spacer()
                            Picker("Target", selection: targetBinding) {
                                ForEach(MorningMath.targetChoices, id: \.self) { seconds in
                                    Text(FloorTimes.clock(seconds)).tag(seconds)
                                }
                            }
                            .pickerStyle(.menu)
                            .tint(Theme.sun)
                        }
                    }
                    Text("Time from the first ring to your feet on the floor.")
                        .font(.footnote).foregroundStyle(Theme.inkDim)
                    heading("YORGAN")
                    Card {
                        VStack(alignment: .leading, spacing: 12) {
                            Text("His attitude").font(Theme.body).foregroundStyle(Theme.ink)
                            Picker("His attitude", selection: Binding(get: { store.attitude }, set: { store.attitude = $0 })) {
                                ForEach(Attitude.allCases) { attitude in
                                    Text(attitude.label).tag(attitude)
                                }
                            }
                            .pickerStyle(.segmented)
                            HStack(alignment: .bottom, spacing: 8) {
                                Yorgan(mood: store.attitude == .unhinged ? .panic : (store.attitude == .polite ? .sweet : .plotting), width: 70)
                                SpeechBubble(text: store.attitude.sample, maxWidth: 220)
                            }
                        }
                    }
                    Text("What he says during missions. Mornings stay just as hard.")
                        .font(.footnote).foregroundStyle(Theme.inkDim)
                    heading("FIRST MINUTES")
                    Card {
                        Toggle(isOn: Binding(get: { store.routineOn }, set: { store.routineOn = $0 })) {
                            Text("Show after the mission").font(Theme.body).foregroundStyle(Theme.ink)
                        }
                        .tint(Theme.sun)
                    }
                    if store.routineOn {
                        ForEach(0..<Routine.defaults.count, id: \.self) { index in
                            Card {
                                HStack(spacing: 12) {
                                    Text(verbatim: "\(index + 1)").font(Theme.label).foregroundStyle(Theme.sun)
                                        .accessibilityHidden(true)
                                    // The suggestion shows as the step itself; typing replaces it.
                                    TextField("", text: stepBinding(index),
                                              prompt: Text(Routine.defaults[index]).foregroundStyle(Theme.ink))
                                        .font(Theme.body).foregroundStyle(Theme.ink)
                                        .submitLabel(.done)
                                    Image(systemName: "pencil").foregroundStyle(Theme.inkDim)
                                        .accessibilityHidden(true)
                                }
                            }
                        }
                        Text("Three small steps after the alarm. Tap one to write your own; clear it to get the suggestion back.")
                            .font(.footnote).foregroundStyle(Theme.inkDim)
                    }
                    if testBuild {
                        heading("TESTING")
                        NavigationLink { NightTestView() } label: { row("Night test", "moon.stars") }
                    }
                    heading("PLAN")
                    if !store.isPro {
                        Button { showPro = true } label: { row("Yorgan Pro", "sun.horizon") }
                        Text("Free: one alarm, with its mission, backups and wake check.")
                            .font(.footnote).foregroundStyle(Theme.inkDim)
                    }
                    Button { managing = true } label: { row("Manage subscription", "creditcard") }
                    Button { Task { await restore() } } label: { row("Restore purchases", "arrow.clockwise") }
                    if let message {
                        Text(message).font(.footnote).foregroundStyle(Theme.sun)
                    }
                    heading("HELP")
                    Link(destination: FootfallLinks.support) { row("Support", "questionmark.circle") }
                    Link(destination: FootfallLinks.privacy) { row("Privacy Policy", "hand.raised") }
                    Link(destination: FootfallLinks.terms) { row("Terms of Use", "doc.text") }
                    Text(version).font(.footnote).foregroundStyle(Theme.inkDim)
                        .frame(maxWidth: .infinity).padding(.top, 12)
                }
                .padding(20)
            }
            .nightScreen()
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } }
            }
            .manageSubscriptionsSheet(isPresented: $managing)
            .sheet(isPresented: $showPro) { PaywallView() }
            .task { testBuild = await NightTestView.isTestBuild() }
        }
    }

    private func stepBinding(_ index: Int) -> Binding<String> {
        Binding(
            get: { store.routineSteps.indices.contains(index) ? store.routineSteps[index] : "" },
            set: { text in
                var steps = store.routineSteps
                while steps.count <= index { steps.append("") }
                steps[index] = text
                store.routineSteps = steps
            }
        )
    }

    private var targetBinding: Binding<Int> {
        Binding(
            get: { store.profile.targetSeconds ?? 120 },
            set: { store.profile.targetSeconds = $0 }
        )
    }

    private func heading(_ text: LocalizedStringKey) -> some View {
        Text(text).font(Theme.label).kerning(2).foregroundStyle(Theme.inkDim).padding(.top, 8)
    }

    private func row(_ title: LocalizedStringKey, _ symbol: String) -> some View {
        Card {
            HStack(spacing: 12) {
                Image(systemName: symbol).foregroundStyle(Theme.sun).frame(width: 24)
                Text(title).font(Theme.body).foregroundStyle(Theme.ink)
                Spacer()
                Image(systemName: "chevron.right").font(.footnote).foregroundStyle(Theme.inkDim)
                    .accessibilityHidden(true)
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
        message = store.isPro ? String(localized: "Your plan is active.") : String(localized: "No active Yorgan plan was found for this Apple Account.")
    }
}
