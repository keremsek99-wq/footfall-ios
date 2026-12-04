import SwiftUI
import UprightCore
import VisionKit

/// Barcode scanner used both to register the anchor and to verify it in the morning.
/// Runs fully on device; only the barcode payload string is stored.
struct AnchorScanView: View {
    enum Mode: Equatable {
        case register
        case verify(expected: String)
    }

    /// Shown in verify mode after this long, for an anchor that is gone or will not scan.
    static let fallbackDelay: Duration = .seconds(45)

    @MainActor static var scannerUsable: Bool {
        DataScannerViewController.isSupported && DataScannerViewController.isAvailable
    }

    let mode: Mode
    let onMatch: (String) -> Void
    var onFallback: (() -> Void)? = nil
    @State private var mismatch = false
    @State private var offerFallback = false

    var body: some View {
        ZStack(alignment: .bottom) {
            if Self.scannerUsable {
                ScannerRepresentable { code in handle(code) }.ignoresSafeArea()
            } else {
                VStack(spacing: 12) {
                    Image(systemName: "camera.fill").font(.largeTitle).foregroundStyle(Theme.sun)
                    Text("Camera unavailable. Allow camera access in Settings.")
                        .font(Theme.body).foregroundStyle(Theme.inkDim).multilineTextAlignment(.center)
                }
                .padding(32).nightScreen()
            }
            VStack(spacing: 6) {
                Text(title).font(.headline).foregroundStyle(Theme.ink)
                if mismatch {
                    Text("That's not your anchor.").font(.subheadline).foregroundStyle(Theme.sun)
                }
                if offerFallback, let onFallback {
                    Button("Anchor gone? Solve sums instead", action: onFallback)
                        .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.sun)
                        .frame(minHeight: 44)
                }
            }
            .padding(18).frame(maxWidth: .infinity)
            .background(.ultraThinMaterial)
        }
        .task {
            guard onFallback != nil else { return }
            try? await Task.sleep(for: Self.fallbackDelay)
            if !Task.isCancelled { offerFallback = true }
        }
    }

    private var title: String {
        switch mode {
        case .register: return String(localized: "Scan the barcode of your anchor")
        case .verify: return String(localized: "Get up and scan your anchor")
        }
    }

    private func handle(_ code: String) {
        switch mode {
        case .register:
            onMatch(code)
        case .verify(let expected):
            if BarcodeMatch.compare(scanned: code, registered: expected) == .match {
                onMatch(BarcodeMatch.normalize(code))
            } else if !mismatch {
                mismatch = true
                AccessibilityNotification.Announcement(String(localized: "That's not your anchor.")).post()
            }
        }
    }
}

private struct ScannerRepresentable: UIViewControllerRepresentable {
    let onCode: (String) -> Void

    func makeCoordinator() -> Coordinator { Coordinator(onCode: onCode) }

    func makeUIViewController(context: Context) -> DataScannerViewController {
        let scanner = DataScannerViewController(
            recognizedDataTypes: [.barcode()],
            qualityLevel: .balanced,
            recognizesMultipleItems: false,
            isHighFrameRateTrackingEnabled: false,
            isHighlightingEnabled: true
        )
        scanner.delegate = context.coordinator
        return scanner
    }

    /// Started once the scanner is on screen; starting it before that can fail without a word.
    func updateUIViewController(_ controller: DataScannerViewController, context: Context) {
        guard !controller.isScanning else { return }
        try? controller.startScanning()
    }

    static func dismantleUIViewController(_ controller: DataScannerViewController, coordinator: Coordinator) {
        controller.stopScanning()
    }

    final class Coordinator: NSObject, DataScannerViewControllerDelegate {
        let onCode: (String) -> Void
        init(onCode: @escaping (String) -> Void) { self.onCode = onCode }

        func dataScanner(_ dataScanner: DataScannerViewController,
                         didAdd addedItems: [RecognizedItem],
                         allItems: [RecognizedItem]) {
            for item in addedItems {
                if case .barcode(let barcode) = item, let payload = barcode.payloadStringValue {
                    onCode(payload)
                    return
                }
            }
        }
    }
}
