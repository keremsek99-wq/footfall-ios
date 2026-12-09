import Foundation

/// Footfall's haptics as data: taps (transient) and at most one swell (continuous, with an
/// intensity envelope). The app turns a score into a Core Haptics pattern. Kept here so the
/// timing against the sounds can be tested.
public struct HapticScore: Equatable, Sendable {
    public struct Tap: Equatable, Sendable {
        public var at: Double
        public var intensity: Double
        public var sharpness: Double
    }

    public struct Point: Equatable, Sendable {
        /// Seconds from the start of the swell.
        public var time: Double
        /// 0...1, multiplies the swell's intensity.
        public var level: Double
    }

    public struct Swell: Equatable, Sendable {
        public var at: Double
        public var duration: Double
        public var intensity: Double
        public var sharpness: Double
        public var envelope: [Point]
    }

    public var taps: [Tap]
    /// One at most: Core Haptics applies an intensity curve to the whole pattern.
    public var swell: Swell?

    /// Seconds, from the first event to the end of the last.
    public var length: Double {
        let tapEnd = taps.map(\.at).max() ?? 0
        let swellEnd = swell.map { $0.at + $0.duration } ?? 0
        return max(tapEnd, swellEnd)
    }

    /// When the chord in `footfall-resolve.wav` turns from suspended to major
    /// (Brand/sounds-src/make_tones.py, `resolve`).
    public static let chordSettles = 0.5

    /// The signature: a step landing, heel then toe, then a slow swell that rises
    /// with the major chord and fades with it.
    public static let footfall = HapticScore(
        taps: [
            Tap(at: 0, intensity: 1.0, sharpness: 0.3),
            Tap(at: 0.09, intensity: 0.55, sharpness: 0.18)
        ],
        swell: Swell(
            at: chordSettles,
            duration: 0.9,
            intensity: 0.45,
            sharpness: 0.1,
            envelope: [Point(time: 0, level: 0), Point(time: 0.15, level: 1), Point(time: 0.9, level: 0)]
        )
    )

    /// While a hold button fills: a hum that grows until the hold completes.
    public static func hold(duration: Double) -> HapticScore {
        let duration = max(duration, 0.1)
        return HapticScore(
            taps: [],
            swell: Swell(
                at: 0,
                duration: duration,
                intensity: 0.7,
                sharpness: 0.35,
                envelope: [Point(time: 0, level: 0.2), Point(time: duration * 0.7, level: 0.6), Point(time: duration, level: 1)]
            )
        )
    }
}
