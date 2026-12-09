import CoreHaptics
import UIKit
import UprightCore

/// Footfall's own haptics (scores in `HapticScore`). Core Haptics where the phone has it,
/// a plain heavy impact otherwise. Never part of the alarm itself.
@MainActor
enum MorningHaptics {
    private static var engine: CHHapticEngine?
    private static var holdPlayer: CHHapticAdvancedPatternPlayer?
    private static let supported = CHHapticEngine.capabilitiesForHardware().supportsHaptics

    /// The signature step, timed to `MorningSound.playResolve()`. Start both together.
    static func footfall() {
        if !play(.footfall) {
            UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
        }
    }

    /// A hum that grows while a hold button fills. `duration` is the button's hold time.
    static func beginHold(duration: Double) {
        endHold()
        guard let engine = startedEngine(),
              let pattern = try? pattern(for: .hold(duration: duration)),
              let player = try? engine.makeAdvancedPlayer(with: pattern) else { return }
        holdPlayer = player
        try? player.start(atTime: CHHapticTimeImmediate)
    }

    static func endHold() {
        try? holdPlayer?.stop(atTime: CHHapticTimeImmediate)
        holdPlayer = nil
    }

    @discardableResult
    private static func play(_ score: HapticScore) -> Bool {
        guard let engine = startedEngine(),
              let pattern = try? pattern(for: score),
              let player = try? engine.makePlayer(with: pattern) else { return false }
        do {
            try player.start(atTime: CHHapticTimeImmediate)
            return true
        } catch {
            return false
        }
    }

    private static func startedEngine() -> CHHapticEngine? {
        guard supported else { return nil }
        if engine == nil {
            guard let made = try? CHHapticEngine() else { return nil }
            made.playsHapticsOnly = true
            made.isAutoShutdownEnabled = true
            // After a reset or a stop, the next use builds a new engine.
            made.resetHandler = { Task { @MainActor in MorningHaptics.drop() } }
            made.stoppedHandler = { _ in Task { @MainActor in MorningHaptics.drop() } }
            engine = made
        }
        do {
            try engine?.start()
        } catch {
            drop()
            return nil
        }
        return engine
    }

    private static func drop() {
        engine = nil
        holdPlayer = nil
    }

    private static func pattern(for score: HapticScore) throws -> CHHapticPattern {
        var events = score.taps.map { tap in
            CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(tap.intensity)),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(tap.sharpness))
                ],
                relativeTime: tap.at
            )
        }
        var curves: [CHHapticParameterCurve] = []
        if let swell = score.swell {
            events.append(CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(swell.intensity)),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(swell.sharpness))
                ],
                relativeTime: swell.at,
                duration: swell.duration
            ))
            // The curve scales the whole pattern; the taps end before the swell starts.
            curves.append(CHHapticParameterCurve(
                parameterID: .hapticIntensityControl,
                controlPoints: swell.envelope.map {
                    CHHapticParameterCurve.ControlPoint(relativeTime: $0.time, value: Float($0.level))
                },
                relativeTime: swell.at
            ))
        }
        return try CHHapticPattern(events: events, parameterCurves: curves)
    }
}
