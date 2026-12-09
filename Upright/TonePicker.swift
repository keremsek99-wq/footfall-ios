import AVFoundation
import SwiftUI

/// Plays a few seconds of a tone so it can be heard before it is picked.
/// Starts partway in, because every tone begins quiet.
@MainActor
final class TonePreview: ObservableObject {
    @Published private(set) var playing: AlarmTone?
    private var player: AVAudioPlayer?
    private var stopTask: Task<Void, Never>?

    func play(_ tone: AlarmTone) {
        stop()
        guard let file = tone.fileName,
              let url = Bundle.main.url(forResource: file, withExtension: nil) else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, options: [.duckOthers])
        try? session.setActive(true)
        guard let player = try? AVAudioPlayer(contentsOf: url) else { return }
        player.currentTime = 8
        player.volume = 0.8
        player.play()
        self.player = player
        playing = tone
        stopTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(5))
            guard !Task.isCancelled else { return }
            self?.stop()
        }
    }

    func stop() {
        stopTask?.cancel()
        stopTask = nil
        player?.stop()
        player = nil
        if playing != nil {
            try? AVAudioSession.sharedInstance().setActive(false, options: .notifyOthersOnDeactivation)
        }
        playing = nil
    }
}

/// Tone list for the alarm editor. Tapping a row picks it and plays a preview.
struct TonePicker: View {
    @Binding var tone: AlarmTone
    /// Pro tones without Pro: they play a preview, then open the plans instead of being chosen.
    var locked: Set<AlarmTone> = []
    var onLocked: () -> Void = {}
    @StateObject private var preview = TonePreview()

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(AlarmTone.allCases) { option in
                let selected = tone == option
                let isLocked = locked.contains(option)
                Button {
                    preview.play(option)
                    if isLocked { onLocked() } else { tone = option }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: preview.playing == option ? "speaker.wave.3.fill" : "speaker.wave.1")
                            .foregroundStyle(Theme.sun)
                            .frame(width: 28)
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(option.title).font(.headline).foregroundStyle(Theme.ink)
                            Text(option.detail).font(.footnote).foregroundStyle(Theme.inkDim)
                        }
                        .multilineTextAlignment(.leading)
                        Spacer()
                        Image(systemName: isLocked ? "lock.fill" : (selected ? "checkmark.circle.fill" : "circle"))
                            .foregroundStyle(selected ? Theme.sun : Theme.inkDim)
                            .accessibilityHidden(true)
                    }
                    .padding(14)
                    .background(Theme.surface)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(selected ? Theme.sun : Theme.line, lineWidth: selected ? 1.5 : 1))
                }
                .accessibilityAddTraits(selected ? .isSelected : [])
                .accessibilityHint(isLocked ? "Plays a preview. Comes with Footfall Pro." : (option.fileName == nil ? "" : "Plays a preview."))
            }
            Text("Footfall tones start quieter and get louder over the first 20 seconds.")
                .font(.footnote).foregroundStyle(Theme.inkDim)
        }
        .onDisappear { preview.stop() }
    }
}
