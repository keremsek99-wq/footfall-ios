@preconcurrency import CoreNFC
import SwiftUI
import UprightCore

/// What a reader session found. Written on the NFC queue, read once when the session ends.
fileprivate final class TagResult: @unchecked Sendable {
    private let lock = NSLock()
    private var stored: String?
    var code: String? {
        get { lock.withLock { stored } }
        set { lock.withLock { stored = newValue } }
    }
}

/// Reads the identifier of an NFC sticker. Only the identifier is used; nothing is written to the tag.
@MainActor
final class TagReader: NSObject, ObservableObject {
    @Published private(set) var reading = false
    private var session: NFCTagReaderSession?
    /// Shared with the NFC queue; cleared at the start of every read.
    fileprivate nonisolated let result = TagResult()
    private var completion: ((String?) -> Void)?

    static var usable: Bool { NFCTagReaderSession.readingAvailable }

    /// `completion` gets "NFC:<hex>", or nil when the person cancelled or the read failed.
    func read(prompt: String, completion: @escaping (String?) -> Void) {
        guard Self.usable, !reading else { return }
        guard let session = NFCTagReaderSession(pollingOption: [.iso14443, .iso15693], delegate: self, queue: nil) else {
            completion(nil)
            return
        }
        self.completion = completion
        result.code = nil
        reading = true
        session.alertMessage = prompt
        self.session = session
        session.begin()
    }

    fileprivate func finish(_ code: String?) {
        reading = false
        session = nil
        let completion = self.completion
        self.completion = nil
        completion?(code)
    }
}

extension TagReader: NFCTagReaderSessionDelegate {
    nonisolated func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {}

    /// The only way out of a session. It runs after `invalidate()` too, so the result is read here.
    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        Task { @MainActor in
            self.finish(self.result.code)
        }
    }

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        guard let tag = tags.first else { return }
        let result = self.result
        session.connect(to: tag) { error in
            guard error == nil, let code = AnchorCode.tag(identifier: Self.identifier(of: tag)) else {
                session.invalidate(errorMessage: String(localized: "That tag could not be read. Try again."))
                return
            }
            result.code = code
            session.alertMessage = String(localized: "Got it.")
            session.invalidate()
        }
    }

    nonisolated private static func identifier(of tag: NFCTag) -> [UInt8] {
        switch tag {
        case .miFare(let tag): return [UInt8](tag.identifier)
        case .iso7816(let tag): return [UInt8](tag.identifier)
        case .iso15693(let tag): return [UInt8](tag.identifier)
        case .feliCa(let tag): return [UInt8](tag.currentIDm)
        @unknown default: return []
        }
    }
}

/// The morning check for an NFC anchor: the system sheet opens by itself; tap the phone on the tag.
struct TagAnchorView: View {
    /// Shown after this long, for a tag that is gone or will not read.
    static let fallbackDelay: Duration = .seconds(45)

    let expected: String
    let onMatch: () -> Void
    let onFallback: () -> Void
    @StateObject private var reader = TagReader()
    @State private var message = String(localized: "Walk to your tag and hold the top of your iPhone near it.")
    @State private var offerFallback = false

    var body: some View {
        VStack(spacing: 24) {
            Text("ANCHOR TAG").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
            Image(systemName: "wave.3.right.circle.fill")
                .font(.system(size: 96))
                .foregroundStyle(Theme.sun)
                .symbolEffect(.variableColor.iterative, isActive: reader.reading)
                .accessibilityHidden(true)
            Text(message).font(Theme.body).foregroundStyle(Theme.inkDim).multilineTextAlignment(.center)
            PrimaryButton(title: reader.reading ? "Reading" : "Tap your tag", enabled: !reader.reading, action: read)
            if offerFallback {
                Button("Tag gone? Solve sums instead", action: onFallback)
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.sun)
                    .frame(minHeight: 44)
            }
            Spacer()
        }
        .padding(24)
        .task {
            // Opens the reader once on arrival; after that the button does.
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { read() }
        }
        .task {
            try? await Task.sleep(for: Self.fallbackDelay)
            if !Task.isCancelled { offerFallback = true }
        }
    }

    private func read() {
        reader.read(prompt: String(localized: "Hold the top of your iPhone near your anchor tag.")) { code in
            guard let code else {
                message = String(localized: "Not read yet. Walk to your tag and tap the button.")
                return
            }
            if BarcodeMatch.compare(scanned: code, registered: expected) == .match {
                onMatch()
            } else {
                message = String(localized: "That is a different tag. Find your anchor tag.")
                AccessibilityNotification.Announcement(String(localized: "That is a different tag.")).post()
            }
        }
    }
}
