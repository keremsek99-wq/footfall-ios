import AVFoundation
import CoreMotion
import SwiftUI
import UIKit
import UprightCore
import Vision

struct MissionPicker: View {
    @Binding var selection: MissionID
    var excluding: MissionID?
    var difficulty: MissionDifficulty

    private var choices: [MissionID] {
        MissionID.allCases.filter { $0 != excluding }
    }

    var body: some View {
        VStack(spacing: 10) {
            ForEach(choices) { kind in
                Button { selection = kind } label: {
                    HStack(spacing: 14) {
                        Image(systemName: kind.symbol)
                            .font(.title2)
                            .foregroundStyle(Theme.sun)
                            .frame(width: 32)
                        VStack(alignment: .leading, spacing: 4) {
                            Text(kind.title).font(.headline).foregroundStyle(Theme.ink)
                            Text(kind.detail).font(.subheadline).foregroundStyle(Theme.inkDim)
                            Text(kind.preview(difficulty: difficulty))
                                .font(Theme.label).foregroundStyle(Theme.sun)
                        }
                        Spacer()
                        Image(systemName: selection == kind ? "checkmark.circle.fill" : "circle")
                            .foregroundStyle(selection == kind ? Theme.sun : Theme.inkDim)
                    }
                    .padding(16)
                    .background(Theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .stroke(selection == kind ? Theme.sun : Theme.line, lineWidth: selection == kind ? 1.5 : 1)
                    )
                }
                .accessibilityLabel(kind.title)
                .accessibilityHint(kind.preview(difficulty: difficulty))
                .accessibilityAddTraits(selection == kind ? .isSelected : [])
            }
        }
    }
}

struct DifficultyPicker: View {
    @Binding var difficulty: MissionDifficulty

    var body: some View {
        HStack(spacing: 8) {
            ForEach(MissionDifficulty.allCases) { level in
                Button { difficulty = level } label: {
                    Text(level.title)
                        .font(Theme.label)
                        .frame(maxWidth: .infinity)
                        .frame(minHeight: 44)
                        .foregroundStyle(difficulty == level ? Theme.night : Theme.ink)
                        .background(difficulty == level ? Theme.sun : Theme.surface)
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .accessibilityAddTraits(difficulty == level ? .isSelected : [])
            }
        }
    }
}

extension MissionDifficulty {
    var title: String {
        switch self {
        case .light: return "Light"
        case .steady: return "Steady"
        case .hard: return "Hard"
        }
    }
}

@MainActor
final class StepCounter: ObservableObject {
    @Published var mission: StepMission
    private let pedometer = CMPedometer()
    private var finished = false

    init(difficulty: MissionDifficulty) {
        mission = StepMission(difficulty: difficulty)
    }

    func start(onDone: @escaping () -> Void, onUnavailable: @escaping () -> Void) {
        let status = CMPedometer.authorizationStatus()
        guard CMPedometer.isStepCountingAvailable(), status != .denied, status != .restricted else {
            onUnavailable()
            return
        }
        pedometer.startUpdates(from: Date()) { [weak self] data, error in
            let steps = data?.numberOfSteps.intValue
            let failed = error != nil || steps == nil
            Task { @MainActor in
                guard let self, !self.finished else { return }
                if failed {
                    self.finished = true
                    self.pedometer.stopUpdates()
                    onUnavailable()
                    return
                }
                var next = self.mission
                next.record(total: steps ?? 0)
                self.mission = next
                if self.mission.isComplete {
                    self.finished = true
                    self.pedometer.stopUpdates()
                    onDone()
                }
            }
        }
    }

    func stop() { pedometer.stopUpdates() }
}

struct StepMissionView: View {
    let onDone: () -> Void
    let onUnavailable: () -> Void
    @StateObject private var counter: StepCounter

    init(difficulty: MissionDifficulty, onDone: @escaping () -> Void, onUnavailable: @escaping () -> Void) {
        self.onDone = onDone
        self.onUnavailable = onUnavailable
        _counter = StateObject(wrappedValue: StepCounter(difficulty: difficulty))
    }

    var body: some View {
        VStack(spacing: 24) {
            Text("WALK IT OFF").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
            Text("\(counter.mission.count)").font(Theme.numeral(84)).foregroundStyle(Theme.ink)
                .accessibilityLabel("\(counter.mission.count) of \(counter.mission.target) steps")
            Text("of \(counter.mission.target) steps").font(Theme.body).foregroundStyle(Theme.inkDim)
            Text("Leave the bed. The count starts from now.")
                .font(Theme.body).foregroundStyle(Theme.inkDim).multilineTextAlignment(.center)
            Spacer()
        }
        .padding(24)
        .onAppear { counter.start(onDone: onDone, onUnavailable: onUnavailable) }
        .onDisappear { counter.stop() }
    }
}

@MainActor
final class SteadyCounter: ObservableObject {
    @Published var hold: SteadyHold
    private let motion = CMMotionManager()
    private var finished = false

    init(difficulty: MissionDifficulty) {
        hold = SteadyHold(difficulty: difficulty)
    }

    func start(onDone: @escaping () -> Void, onUnavailable: @escaping () -> Void) {
        guard motion.isDeviceMotionAvailable else {
            onUnavailable()
            return
        }
        motion.deviceMotionUpdateInterval = 0.2
        motion.startDeviceMotionUpdates(to: .main) { [weak self] data, error in
            Task { @MainActor in
                guard let self, !self.finished else { return }
                guard let data, error == nil else {
                    self.finished = true
                    self.motion.stopDeviceMotionUpdates()
                    onUnavailable()
                    return
                }
                let g = data.gravity
                var next = self.hold
                next.apply(upright: SteadyHold.isUpright(x: g.x, y: g.y, z: g.z), dt: 0.2)
                self.hold = next
                if self.hold.isComplete {
                    self.finished = true
                    self.motion.stopDeviceMotionUpdates()
                    onDone()
                }
            }
        }
    }

    func stop() { motion.stopDeviceMotionUpdates() }
}

struct SteadyMissionView: View {
    let onDone: () -> Void
    let onUnavailable: () -> Void
    @StateObject private var counter: SteadyCounter

    init(difficulty: MissionDifficulty, onDone: @escaping () -> Void, onUnavailable: @escaping () -> Void) {
        self.onDone = onDone
        self.onUnavailable = onUnavailable
        _counter = StateObject(wrappedValue: SteadyCounter(difficulty: difficulty))
    }

    var body: some View {
        VStack(spacing: 24) {
            Text("HOLD STEADY").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
            Text(String(format: "%.0f", min(counter.hold.held, counter.hold.required)))
                .font(Theme.numeral(84)).foregroundStyle(Theme.ink)
                .accessibilityLabel("\(Int(counter.hold.held)) of \(Int(counter.hold.required)) seconds")
            Text("of \(Int(counter.hold.required)) seconds upright").font(Theme.body).foregroundStyle(Theme.inkDim)
            Text("A tilt clears the count.")
                .font(Theme.body).foregroundStyle(Theme.inkDim)
            Spacer()
        }
        .padding(24)
        .onAppear { counter.start(onDone: onDone, onUnavailable: onUnavailable) }
        .onDisappear { counter.stop() }
    }
}

struct MemoryMissionView: View {
    let difficulty: MissionDifficulty
    let onDone: () -> Void
    @State private var round: MemoryRound
    @State private var lit: Int?
    @State private var accepting = false
    @State private var wrong = false

    init(difficulty: MissionDifficulty, onDone: @escaping () -> Void) {
        self.difficulty = difficulty
        self.onDone = onDone
        _round = State(initialValue: MemoryRound.make(difficulty: difficulty, seed: UInt64.random(in: 1...UInt64.max)))
    }

    var body: some View {
        VStack(spacing: 24) {
            Text("MEMORY PADS").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
            Text(accepting ? "Tap them back." : "Watch.")
                .font(Theme.body).foregroundStyle(Theme.inkDim)
            if wrong {
                Text("Wrong. Watch again.").font(Theme.body).foregroundStyle(Theme.sun)
            }
            LazyVGrid(columns: [GridItem(), GridItem()], spacing: 12) {
                ForEach(0..<4, id: \.self) { pad in
                    Button { tap(pad) } label: {
                        RoundedRectangle(cornerRadius: 22, style: .continuous)
                            .fill(lit == pad ? Theme.sun : Theme.surface)
                            .frame(height: 110)
                            .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).stroke(Theme.line))
                    }
                    .disabled(!accepting)
                    .accessibilityLabel("Pad \(pad + 1)")
                }
            }
            Spacer()
        }
        .padding(24)
        .task { await play() }
    }

    private func tap(_ pad: Int) {
        let ok = round.tap(pad)
        if round.isComplete {
            onDone()
            return
        }
        if !ok {
            wrong = true
            accepting = false
            Task { await play() }
        }
    }

    private func play() async {
        accepting = false
        try? await Task.sleep(for: .milliseconds(400))
        for pad in round.sequence {
            lit = pad
            try? await Task.sleep(for: .milliseconds(420))
            lit = nil
            try? await Task.sleep(for: .milliseconds(180))
        }
        wrong = false
        accepting = true
    }
}

struct CommitmentMissionView: View {
    let expected: String
    let onDone: () -> Void
    let onUnavailable: () -> Void
    @State private var typed = ""
    @State private var wrong = false

    var body: some View {
        VStack(spacing: 24) {
            Text("SAY IT BACK").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
            Text("Type the sentence you set. Caps and extra spaces do not matter.")
                .font(Theme.body).foregroundStyle(Theme.inkDim)
            TextField("Your sentence", text: $typed, axis: .vertical)
                .font(Theme.body)
                .foregroundStyle(Theme.ink)
                .padding()
                .background(Theme.surface)
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .accessibilityLabel("Your sentence")
            if wrong {
                Text("That is not the sentence.").font(Theme.body).foregroundStyle(Theme.sun)
            }
            PrimaryButton(title: "Check", enabled: !typed.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) {
                if CommitmentMatch.matches(typed: typed, expected: expected) {
                    onDone()
                } else {
                    wrong = true
                }
            }
            Spacer()
        }
        .padding(24)
        .onAppear {
            if !CommitmentMatch.isUsable(expected) { onUnavailable() }
        }
    }
}

struct PhotoMissionView: View {
    let reference: Data
    let difficulty: MissionDifficulty
    let onDone: () -> Void
    let onUnavailable: () -> Void
    @State private var showCamera = false
    @State private var message = "Photograph the same spot."
    @State private var checking = false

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
                let status = AVCaptureDevice.authorizationStatus(for: .video)
                guard status != .denied, status != .restricted, UIImagePickerController.isSourceTypeAvailable(.camera) else {
                    onUnavailable()
                    return
                }
                showCamera = true
            }
            Spacer()
        }
        .padding(24)
        .sheet(isPresented: $showCamera) {
            CameraShot { image in
                showCamera = false
                guard let image else { return }
                Task { await match(image) }
            }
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
        if PhotoMatch.accepts(distance: distance, difficulty: difficulty) {
            onDone()
        } else {
            message = "That is not the spot. Try again from the same place."
        }
    }
}

struct CameraShot: UIViewControllerRepresentable {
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
    static func between(_ a: UIImage, _ b: UIImage) async -> Float? {
        guard let left = await print(of: a), let right = await print(of: b) else { return nil }
        var distance: Float = 0
        do {
            try left.computeDistance(&distance, to: right)
            return distance
        } catch {
            return nil
        }
    }

    private static func print(of image: UIImage) async -> VNFeaturePrintObservation? {
        guard let cg = image.cgImage else { return nil }
        return await withCheckedContinuation { continuation in
            let request = VNGenerateImageFeaturePrintRequest()
            let handler = VNImageRequestHandler(cgImage: cg, orientation: .up)
            DispatchQueue.global(qos: .userInitiated).async {
                try? handler.perform([request])
                continuation.resume(returning: request.results?.first as? VNFeaturePrintObservation)
            }
        }
    }
}
