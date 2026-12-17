import AVFoundation
import CoreMotion
import SwiftUI
import UIKit
import UprightCore
import Vision

// MARK: Steps

enum StepSensor {
    private static let pedometer = CMPedometer()
    private static let motion = CMMotionManager()

    /// The motion sensors count steps on their own; the pedometer is a second opinion.
    static var usable: Bool {
        motion.isDeviceMotionAvailable || pedometerAllowed
    }

    static var pedometerAllowed: Bool {
        CMPedometer.isStepCountingAvailable() && CMPedometer.authorizationStatus() == .authorized
    }

    /// Same as `requestAccess`, and returns once the person has answered.
    static func requestAccessAndWait() async {
        guard CMPedometer.isStepCountingAvailable(),
              CMPedometer.authorizationStatus() == .notDetermined else { return }
        await withCheckedContinuation { (continuation: CheckedContinuation<Void, Never>) in
            let now = Date()
            pedometer.queryPedometerData(from: now.addingTimeInterval(-60), to: now) { _, _ in
                continuation.resume()
            }
        }
    }

    /// Asks for Motion access while the alarm is being set up, so the prompt never appears at alarm time.
    static func requestAccess() {
        guard CMPedometer.isStepCountingAvailable(),
              CMPedometer.authorizationStatus() == .notDetermined else { return }
        let now = Date()
        pedometer.queryPedometerData(from: now.addingTimeInterval(-60), to: now) { _, _ in }
    }
}

/// Lives on the motion queue only.
private final class DetectorBox: @unchecked Sendable {
    var detector = StepDetector()
}

/// Two counters run side by side and the higher one wins:
/// the phone's motion sensors (instant, no permission) and the system pedometer (late but sure).
@MainActor
final class StepCounter: ObservableObject {
    @Published private(set) var mission: StepMission
    private let pedometer = CMPedometer()
    private let motion = CMMotionManager()
    private let queue: OperationQueue = {
        let queue = OperationQueue()
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .userInteractive
        return queue
    }()
    private var running = false
    private var finished = false
    private var onDone: (() -> Void)?

    init(target: Int) {
        mission = StepMission(target: target)
    }

    func start(onDone: @escaping () -> Void, onUnavailable: @escaping () -> Void) {
        #if DEBUG
        if ScreenshotMode.active {
            mission.record(total: mission.target * 2 / 3)
            return
        }
        #endif
        // A second onAppear must not restart the count from zero.
        guard !running, !finished else { return }
        self.onDone = onDone
        // After a pause both counters restart at zero, so they add to what is already walked.
        let base = mission.count
        var sources = 0

        if motion.isDeviceMotionAvailable {
            sources += 1
            let box = DetectorBox()
            motion.deviceMotionUpdateInterval = 1.0 / 50
            motion.startDeviceMotionUpdates(to: queue) { [weak self] data, _ in
                guard let data else { return }
                let a = data.userAcceleration
                let g = data.gravity
                let upward = StepDetector.upward(acceleration: (a.x, a.y, a.z), gravity: (g.x, g.y, g.z))
                guard box.detector.add(upward: upward, at: data.timestamp) else { return }
                let total = box.detector.steps
                Task { @MainActor in self?.record(base + total) }
            }
        }

        if StepSensor.pedometerAllowed {
            sources += 1
            pedometer.startUpdates(from: Date()) { [weak self] data, _ in
                // An error here is not fatal: the motion count keeps going.
                guard let steps = data?.numberOfSteps.intValue else { return }
                Task { @MainActor in self?.record(base + steps) }
            }
        }

        guard sources > 0 else {
            onUnavailable()
            return
        }
        running = true
    }

    private func record(_ total: Int) {
        guard running, !finished else { return }
        var next = mission
        next.record(total: total)
        guard next != mission else { return }
        mission = next
        if mission.isComplete {
            finished = true
            stop()
            onDone?()
        }
    }

    func stop() {
        running = false
        motion.stopDeviceMotionUpdates()
        pedometer.stopUpdates()
    }
}

struct StepMissionView: View {
    /// With no new step for this long, sums are offered instead.
    static let stallDelay: Duration = .seconds(25)

    let onDone: () -> Void
    let onUnavailable: () -> Void
    /// The person chose sums after the count stalled.
    let onGiveUp: () -> Void
    @StateObject private var counter: StepCounter
    @State private var offerSums = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(AppStore.self) private var store

    init(
        target: Int,
        onDone: @escaping () -> Void,
        onUnavailable: @escaping () -> Void,
        onGiveUp: @escaping () -> Void
    ) {
        self.onDone = onDone
        self.onUnavailable = onUnavailable
        self.onGiveUp = onGiveUp
        _counter = StateObject(wrappedValue: StepCounter(target: target))
    }

    private var progress: Double {
        Double(counter.mission.count) / Double(counter.mission.target)
    }

    /// When the last step came in. The chip says "counting" while steps keep arriving.
    @State private var lastStepAt: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            // Yorgan reaches for the person walking away; near the door he panics.
            ZStack(alignment: .topTrailing) {
                Yorgan(mood: progress >= 0.7 ? .panic : .pleading, width: 270, reaching: true)
                    .padding(.top, 54)
                SpeechBubble(text: (progress >= 0.7 ? YorganLine.walkLate : YorganLine.walkEarly).text(store.attitude),
                             tail: .leading, maxWidth: 210)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text("\(counter.mission.remaining)").font(Theme.numeral(88)).foregroundStyle(Theme.ink)
                    .contentTransition(.numericText(countsDown: true))
                    .animation(reduceMotion ? nil : .snappy, value: counter.mission.remaining)
                Text(counter.mission.remaining == 1 ? "step to get out of reach" : "steps to get out of reach")
                    .font(Theme.subtitle).foregroundStyle(Theme.ink)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("\(counter.mission.count) of \(counter.mission.target) steps")
            .accessibilityAddTraits(.updatesFrequently)
            EscapeTrack(progress: progress, count: counter.mission.count, target: counter.mission.target)
            TimelineView(.periodic(from: .now, by: 1)) { context in
                LiveChip(live: lastStepAt.map { context.date.timeIntervalSince($0) < 4 } ?? false,
                         liveText: "Counting every step",
                         waitingText: counter.mission.count == 0 ? "Waiting for your first step" : "Keep walking")
            }
            Text("Walk out of the bedroom, phone in your hand. Standing still or shaking the phone doesn't count.")
                .font(Theme.body).foregroundStyle(Theme.inkDim)
            if offerSums {
                Button("Steps not counting? Solve sums instead", action: onGiveUp)
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.sun)
                    .frame(minHeight: 44)
            }
            Spacer(minLength: 0)
        }
        .padding(24)
        .sensoryFeedback(.impact(weight: .light, intensity: 0.7), trigger: counter.mission.count)
        .onAppear { counter.start(onDone: onDone, onUnavailable: onUnavailable) }
        .onDisappear { counter.stop() }
        .onChange(of: counter.mission.count) { _, _ in lastStepAt = .now }
        .task(id: counter.mission.count) {
            // The offer appears after a stall and stays once shown.
            guard !offerSums else { return }
            try? await Task.sleep(for: Self.stallDelay)
            if !Task.isCancelled { offerSums = true }
        }
    }
}

// MARK: Spot photo

/// The saved spot is a file, one per alarm. It is not kept in UserDefaults:
/// the store is rewritten on every change and a photo does not belong in it.
enum SpotStore {
    private static var folder: URL? {
        guard let base = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first else {
            return nil
        }
        let folder = base.appendingPathComponent("Spots", isDirectory: true)
        try? FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    private static func url(_ alarmID: UUID) -> URL? {
        folder?.appendingPathComponent("\(alarmID.uuidString).jpg")
    }

    static func exists(_ alarmID: UUID) -> Bool {
        guard let url = url(alarmID) else { return false }
        return FileManager.default.fileExists(atPath: url.path)
    }

    static func load(_ alarmID: UUID?) -> Data? {
        guard let alarmID, let url = url(alarmID) else { return nil }
        return try? Data(contentsOf: url)
    }

    @discardableResult
    static func save(_ data: Data, for alarmID: UUID) -> Bool {
        guard let url = url(alarmID) else { return false }
        do {
            try data.write(to: url, options: .atomic)
            return true
        } catch {
            return false
        }
    }

    static func delete(_ alarmID: UUID) {
        guard let url = url(alarmID) else { return }
        try? FileManager.default.removeItem(at: url)
    }
}

struct PhotoMissionView: View {
    let reference: Data
    let onDone: () -> Void
    /// The camera or the match cannot be used. Not the person's doing.
    let onUnavailable: () -> Void
    /// The person gave up after photos that did not match.
    let onGiveUp: () -> Void
    @State private var showCamera = false
    @State private var message = String(localized: "Photograph the same spot.")
    @State private var checking = false
    @State private var misses = 0

    var body: some View {
        VStack(spacing: 24) {
            Text("SPOT PHOTO").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
            Text(message).font(Theme.body).foregroundStyle(Theme.inkDim).multilineTextAlignment(.center)
            if let image = UIImage(data: reference) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(height: 160)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .accessibilityLabel("The spot you saved")
            }
            PrimaryButton(title: checking ? "Matching" : "Take the photo", enabled: !checking) {
                guard CameraShot.usable else {
                    onUnavailable()
                    return
                }
                showCamera = true
            }
            if misses >= PhotoMatch.triesBeforeFallback {
                Button("Not matching? Solve sums instead", action: onGiveUp)
                    .font(.subheadline.weight(.semibold)).foregroundStyle(Theme.sun)
                    .frame(minHeight: 44)
            }
            Spacer()
        }
        .padding(24)
        .fullScreenCover(isPresented: $showCamera) {
            CameraShot { image in
                showCamera = false
                guard let image else { return }
                Task { await match(image) }
            }
            .ignoresSafeArea()
        }
    }

    private func match(_ image: UIImage) async {
        checking = true
        defer { checking = false }
        guard let saved = UIImage(data: reference),
              let distance = await FeatureDistance.between(saved, image) else {
            onUnavailable()
            return
        }
        if PhotoMatch.accepts(distance: distance) {
            onDone()
        } else {
            misses += 1
            message = String(localized: "That is not the spot. Try again from the same place.")
        }
    }
}

struct CameraShot: UIViewControllerRepresentable {
    static var usable: Bool {
        let status = AVCaptureDevice.authorizationStatus(for: .video)
        return status != .denied && status != .restricted
            && UIImagePickerController.isSourceTypeAvailable(.camera)
    }

    var onImage: (UIImage?) -> Void

    func makeUIViewController(context: Context) -> UIImagePickerController {
        let picker = UIImagePickerController()
        picker.sourceType = .camera
        picker.cameraCaptureMode = .photo
        picker.delegate = context.coordinator
        return picker
    }

    func updateUIViewController(_ uiViewController: UIImagePickerController, context: Context) {}

    func makeCoordinator() -> Coordinator { Coordinator(onImage: onImage) }

    final class Coordinator: NSObject, UINavigationControllerDelegate, UIImagePickerControllerDelegate {
        let onImage: (UIImage?) -> Void
        init(onImage: @escaping (UIImage?) -> Void) { self.onImage = onImage }
        func imagePickerControllerDidCancel(_ picker: UIImagePickerController) { onImage(nil) }
        func imagePickerController(
            _ picker: UIImagePickerController,
            didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]
        ) {
            onImage(info[.originalImage] as? UIImage)
        }
    }
}

enum SpotJPEG {
    static func data(from image: UIImage, maxSide: CGFloat = 640) -> Data? {
        let longest = max(image.size.width, image.size.height)
        let scale = longest > 0 ? min(1, maxSide / longest) : 1
        let size = CGSize(width: image.size.width * scale, height: image.size.height * scale)
        let renderer = UIGraphicsImageRenderer(size: size)
        let rendered = renderer.image { _ in image.draw(in: CGRect(origin: .zero, size: size)) }
        return rendered.jpegData(compressionQuality: 0.7)
    }
}

enum FeatureDistance {
    /// Both photos go through the same downscale, so the saved one and the new one are compared alike.
    static func between(_ a: UIImage, _ b: UIImage) async -> Float? {
        guard let left = await featurePrint(of: a), let right = await featurePrint(of: b) else { return nil }
        var distance: Float = 0
        do {
            try left.computeDistance(&distance, to: right)
            return distance
        } catch {
            return nil
        }
    }

    private static func featurePrint(of image: UIImage) async -> VNFeaturePrintObservation? {
        guard let data = SpotJPEG.data(from: image),
              let cg = UIImage(data: data)?.cgImage else { return nil }
        return await withCheckedContinuation { continuation in
            DispatchQueue.global(qos: .userInitiated).async {
                // Request and handler are not Sendable, so both live on the worker queue.
                let request = VNGenerateImageFeaturePrintRequest()
                let handler = VNImageRequestHandler(cgImage: cg, orientation: .up)
                try? handler.perform([request])
                continuation.resume(returning: request.results?.first as? VNFeaturePrintObservation)
            }
        }
    }
}
