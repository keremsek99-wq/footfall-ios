import SwiftUI
import UprightCore

/// One choice in a list of cards: icon, title, a line or two, and a mark on the right.
struct ChoiceCard: View {
    var title: String
    var detail: String
    var symbol: String
    var selected: Bool
    var locked = false
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 14) {
                Image(systemName: symbol)
                    .font(.title3)
                    .foregroundStyle(Theme.sun)
                    .frame(width: 28)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(.headline).foregroundStyle(Theme.ink)
                    Text(detail).font(.footnote).foregroundStyle(Theme.inkDim)
                }
                .multilineTextAlignment(.leading)
                Spacer(minLength: 8)
                Image(systemName: locked ? "lock.fill" : (selected ? "checkmark.circle.fill" : "circle"))
                    .foregroundStyle(selected ? Theme.sun : Theme.inkDim)
                    .accessibilityHidden(true)
            }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.surface)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                .stroke(selected ? Theme.sun : Theme.line, lineWidth: selected ? 1.5 : 1))
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

/// The mission page of the alarm editor: every mission with what it asks of you,
/// and the setup an anchor or a spot photo needs, right under the chosen one.
struct MissionChoiceView: View {
    @Environment(AppStore.self) private var store
    @Binding var mission: MissionKind
    let alarmID: UUID
    /// A spot photographed here. The editor writes it to disk when the alarm is saved.
    @Binding var newSpot: Data?

    @State private var showScanner = false
    @StateObject private var tagReader = TagReader()
    @State private var tagMessage: String?
    @State private var showSpotCamera = false

    private var hasSpot: Bool { newSpot != nil || SpotStore.exists(alarmID) }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("The alarm ends when this is done. Walking needs no setup. The anchor is the strictest.")
                    .font(.subheadline).foregroundStyle(Theme.inkDim)
                HStack(alignment: .bottom, spacing: 6) {
                    Spacer(minLength: 0)
                    SpeechBubble(text: YorganLine.choice(mission), tail: .trailing, maxWidth: 210)
                    Yorgan(mood: YorganLine.choiceMood(mission), width: 84)
                }
                .padding(.bottom, 6)
                .animation(.snappy, value: mission)
                ForEach(MissionKind.editorOrder) { kind in
                    ChoiceCard(title: kind.title, detail: kind.detail, symbol: kind.symbol,
                               selected: mission == kind) { choose(kind) }
                    if mission == kind && kind == .anchor { anchorSetup.padding(.vertical, 6) }
                    if mission == kind && kind == .photo { photoSetup.padding(.vertical, 6) }
                }
            }
            .padding(20)
        }
        .nightScreen()
        .navigationTitle("Mission")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showScanner) {
            AnchorScanView(mode: .register) { code in
                store.anchorCode = code
                showScanner = false
            }
        }
        .fullScreenCover(isPresented: $showSpotCamera) {
            CameraShot { image in
                showSpotCamera = false
                if let image { newSpot = SpotJPEG.data(from: image) }
            }
            .ignoresSafeArea()
        }
    }

    private func choose(_ kind: MissionKind) {
        mission = kind
        if kind == .steps { StepSensor.requestAccess() }
        if kind == .light { LightMeter.requestAccess() }
    }

    private var anchorSetup: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("YOUR ANCHOR").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
            Text("Something that lives far from your bed. Tomorrow you scan it again to end the alarm.")
                .font(.footnote).foregroundStyle(Theme.inkDim)
            let saved = store.anchorCode
            let isBarcode = saved.map { !AnchorCode.isTag($0) } == true
            let isTag = saved.map(AnchorCode.isTag) == true
            ChoiceCard(title: isBarcode ? String(localized: "Barcode saved") : String(localized: "Scan a barcode"),
                       detail: String(localized: "Toothpaste, a coffee jar. Anything with a barcode."),
                       symbol: "barcode.viewfinder",
                       selected: isBarcode) { showScanner = true }
            if TagReader.usable {
                ChoiceCard(title: isTag ? String(localized: "Tag saved") : String(localized: "Tap an NFC tag"),
                           detail: String(localized: "Any NFC sticker. Faster than a barcode and works in the dark."),
                           symbol: "wave.3.right",
                           selected: isTag, action: registerTag)
                    .disabled(tagReader.reading)
            }
            if let tagMessage {
                Text(tagMessage).font(.footnote).foregroundStyle(Theme.sun)
            }
        }
    }

    private var photoSetup: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("YOUR SPOT").font(Theme.label).kerning(2).foregroundStyle(Theme.sun)
            ChoiceCard(title: hasSpot ? String(localized: "Spot saved. Retake it.") : String(localized: "Photograph the spot"),
                       detail: String(localized: "Somewhere you have to walk to, such as the bathroom sink."),
                       symbol: "camera.viewfinder",
                       selected: hasSpot) {
                guard CameraShot.usable else { return }
                showSpotCamera = true
            }
            if !CameraShot.usable {
                Text("Camera access is off. Allow it in Settings to save a spot.")
                    .font(.footnote).foregroundStyle(Theme.warning)
            }
        }
    }

    /// Any NFC sticker works: only its identifier is read. Put it where you have to walk to.
    private func registerTag() {
        tagMessage = nil
        tagReader.read(prompt: String(localized: "Hold the top of your iPhone near the tag you want as your anchor.")) { code in
            if let code {
                store.anchorCode = code
                tagMessage = String(localized: "Tag saved. Leave it far from your bed.")
            } else {
                tagMessage = String(localized: "No tag was read. Try again.")
            }
        }
    }
}

/// The sound page of the alarm editor, with a real test ring at the bottom.
struct SoundChoiceView: View {
    @Binding var tone: AlarmTone
    var locked: Set<AlarmTone>
    var onLocked: () -> Void

    private enum TestState { case idle, waiting, set, failed }
    @State private var test: TestState = .idle

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                Text("Tap a sound to hear it.")
                    .font(.subheadline).foregroundStyle(Theme.inkDim)
                    .padding(.bottom, 6)
                TonePicker(tone: $tone, locked: locked, onLocked: onLocked)
                testRing.padding(.top, 14)
            }
            .padding(20)
        }
        .nightScreen()
        .navigationTitle("Sound")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: tone) { _, _ in test = .idle }
    }

    /// The preview above plays inside the app. This is the alarm itself: it rings through
    /// Silent and Focus, at the volume the morning will have.
    private var testRing: some View {
        VStack(alignment: .leading, spacing: 8) {
            ChoiceCard(title: String(localized: "Test the alarm"),
                       detail: String(localized: "Rings in 10 seconds with this sound, through Silent and Focus. Lock your phone to hear it as you will in the morning."),
                       symbol: "alarm.waves.left.and.right",
                       selected: test == .set) {
                guard test != .waiting else { return }
                test = .waiting
                Task {
                    test = await AlarmScheduler.testRing(tone: tone) ? .set : .failed
                }
            }
            switch test {
            case .set:
                Text("Ringing in 10 seconds.").font(.footnote).foregroundStyle(Theme.sun)
            case .failed:
                Text("The test did not schedule. Check that alarms are allowed for Yorgan in Settings.")
                    .font(.footnote).foregroundStyle(Theme.warning)
            case .idle, .waiting:
                EmptyView()
            }
        }
    }
}
