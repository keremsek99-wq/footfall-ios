import AVFoundation
import CoreMedia
import ImageIO
import SwiftUI
import UIKit
import UprightCore

/// The session is started and stopped on the camera queue only.
private final class SessionBox: @unchecked Sendable {
    let session = AVCaptureSession()
}

/// Reads the scene brightness the camera reports with every frame. Nothing is recorded or kept.
@MainActor
final class LightMeter: NSObject, ObservableObject {
    @Published private(set) var check = LightCheck()
    fileprivate let box = SessionBox()
    private let queue = DispatchQueue(label: "com.keremsekerci.footfall.light")
    private var configured = false
    private var running = false
    private var lastReading: TimeInterval = 0
    private var onDone: (() -> Void)?

    static var usable: Bool {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        return status != .denied && status != .restricted
            && AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) != nil
    }

    /// Asks for the camera while the alarm is being set up, so the prompt never appears at alarm time.
    static func requestAccess() {
        guard AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined else { return }
        AVCaptureDevice.requestAccess(for: .video) { _ in }
    }

    var session: AVCaptureSession { box.session }

    func start(onDone: @escaping () -> Void, onUnavailable: @escaping () -> Void) {
        #if DEBUG
        if ScreenshotMode.active {
            check.add(brightness: -3, at: 0)
            check.add(brightness: -1, at: 0.1)
            return
        }
        #endif
        guard !running, !check.isComplete else { return }
        self.onDone = onDone
        Task {
            if AVCaptureDevice.authorizationStatus(for: .video) == .notDetermined {
                _ = await AVCaptureDevice.requestAccess(for: .video)
            }
            guard AVCaptureDevice.authorizationStatus(for: .video) == .authorized, configure() else {
                onUnavailable()
                return
            }
            running = true
            let box = self.box
            queue.async { box.session.startRunning() }
        }
    }

    func stop() {
        running = false
        let box = self.box
        queue.async { box.session.stopRunning() }
    }

    private func configure() -> Bool {
        if configured { return true }
        guard let camera = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let input = try? AVCaptureDeviceInput(device: camera) else { return false }
        let session = box.session
        session.beginConfiguration()
        defer { session.commitConfiguration() }
        session.sessionPreset = .low
        guard session.canAddInput(input) else { return false }
        session.addInput(input)
        let output = AVCaptureVideoDataOutput()
        output.alwaysDiscardsLateVideoFrames = true
        output.setSampleBufferDelegate(self, queue: queue)
        guard session.canAddOutput(output) else { return false }
        session.addOutput(output)
        configured = true
        return true
    }

    fileprivate func record(_ brightness: Double, at time: TimeInterval) {
        // Ten readings a second are plenty.
        guard running, time - lastReading >= 0.1 else { return }
        lastReading = time
        var next = check
        next.add(brightness: brightness, at: time)
        check = next
        if check.isComplete {
            stop()
            onDone?()
        }
    }
}

extension LightMeter: AVCaptureVideoDataOutputSampleBufferDelegate {
    nonisolated func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        let exif = CMGetAttachment(sampleBuffer, key: kCGImagePropertyExifDictionary, attachmentModeOut: nil) as? [String: Any]
        let brightness: Double
        if let value = exif?[kCGImagePropertyExifBrightnessValue as String] as? NSNumber {
            brightness = value.doubleValue
        } else if let device = (connection.inputPorts.first?.input as? AVCaptureDeviceInput)?.device,
                  let estimate = LightCheck.brightness(aperture: Double(device.lensAperture),
                                                       exposure: device.exposureDuration.seconds,
                                                       iso: Double(device.iso)) {
            // Some frames carry no EXIF; the exposure the camera chose says the same thing.
            brightness = estimate
        } else {
            return
        }
        let time = CMSampleBufferGetPresentationTimeStamp(sampleBuffer).seconds
        Task { @MainActor in self.record(brightness, at: time) }
    }
}

/// The camera picture, so the person can see where the phone points.
private struct CameraPreview: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewView {
        let view = PreviewView()
        view.previewLayer.session = session
        view.previewLayer.videoGravity = .resizeAspectFill
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ view: PreviewView, context: Context) {}
}

struct LightMissionView: View {
    /// Shown after this long, for a room with no light that can be turned on.
    static let fallbackDelay: Duration = .seconds(45)

    let onDone: () -> Void
    let onUnavailable: () -> Void
    let onGiveUp: () -> Void
    @StateObject private var meter = LightMeter()
    @State private var offerSums = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppStore.self) private var store

    private var status: String {
        if meter.check.isComplete { return String(localized: "Lights on.") }
        if meter.check.isBright { return String(localized: "That's it. Hold it there.") }
        if meter.check.level == nil { return String(localized: "Starting the camera") }
        if meter.check.startedLit { return String(localized: "Already lit. Point it at the lamp or the window.") }
        return meter.check.progress > 0.3 ? String(localized: "Brighter. Keep going.") : String(localized: "Still dark.")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Light is the one thing Yorgan cannot stand.
            HStack(alignment: .bottom, spacing: 6) {
                Yorgan(mood: .hiss, width: 140)
                SpeechBubble(text: YorganLine.light.text(store.attitude), maxWidth: 180)
            }
            CameraPreview(session: meter.session)
                .frame(maxWidth: .infinity)
                .frame(height: 170)
                .clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous)
                    .stroke(meter.check.isBright ? Theme.sun : Theme.line, lineWidth: 2))
                .overlay(alignment: .topLeading) {
                    Text("CAMERA · NOTHING IS SAVED").font(.caption2.weight(.bold)).kerning(1)
                        .foregroundStyle(.white.opacity(0.85)).padding(12)
                }
                .accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text("Dark room")
                    Spacer()
                    Text("Bright enough")
                }
                .font(.footnote).foregroundStyle(Theme.inkDim)
                ProgressTrack(progress: meter.check.progress * 0.88, mark: 0.88)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(status)
            .accessibilityValue("\(Int(meter.check.progress * 100)) percent of the light needed")
            .accessibilityAddTraits(.updatesFrequently)
            Text(status).font(Theme.title).foregroundStyle(Theme.ink)
            LiveChip(live: meter.check.level != nil,
                     liveText: meter.check.isBright ? "Hold it there for 2 seconds" : "Reading the light live",
                     waitingText: "Starting the camera")
            Text("Turn on the main light or open the curtains, then point the phone at it. A bright screen in your hand doesn't count.")
                .font(Theme.body).foregroundStyle(Theme.inkDim)
            if offerSums {
                Button("No light to turn on? Solve sums instead", action: onGiveUp)
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.sun)
                    .frame(minHeight: 44)
            }
            Spacer(minLength: 0)
        }
        .padding(24)
        .sensoryFeedback(.success, trigger: meter.check.isBright) { _, bright in bright }
        .onAppear { meter.start(onDone: onDone, onUnavailable: onUnavailable) }
        .onDisappear { meter.stop() }
        .task {
            try? await Task.sleep(for: Self.fallbackDelay)
            if !Task.isCancelled { offerSums = true }
        }
    }
}
