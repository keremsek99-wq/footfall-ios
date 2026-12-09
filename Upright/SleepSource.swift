import Foundation
import HealthKit

/// Reads sleep from Health, on this iPhone, for the Insights screen. Read only, nothing is
/// stored or sent. HealthKit does not tell an app whether read access was given: a refusal
/// looks the same as having no sleep data.
enum SleepSource {
    private static let store = HKHealthStore()
    private static let askedKey = "footfall.sleep.asked"
    private static var sleepType: HKCategoryType { HKCategoryType(.sleepAnalysis) }

    static var available: Bool { HKHealthStore.isHealthDataAvailable() }

    /// True once the Health sheet has been shown.
    static var asked: Bool { UserDefaults.standard.bool(forKey: askedKey) }

    /// Shows the Health sheet (only the first time). True when the request went through.
    static func requestAccess() async -> Bool {
        guard available else { return false }
        do {
            try await store.requestAuthorization(toShare: [], read: [sleepType])
            UserDefaults.standard.set(true, forKey: askedKey)
            return true
        } catch {
            return false
        }
    }

    /// Asleep time in any stage (core, deep, REM, unspecified) between the two dates.
    /// "In bed" is left out: it is not sleep.
    static func asleep(from start: Date, to end: Date) async -> [DateInterval] {
        guard available, start < end else { return [] }
        let descriptor = HKSampleQueryDescriptor(
            predicates: [.categorySample(type: sleepType, predicate: HKQuery.predicateForSamples(withStart: start, end: end))],
            sortDescriptors: [SortDescriptor(\.startDate)]
        )
        guard let samples = try? await descriptor.result(for: store) else { return [] }
        let asleep = Set(HKCategoryValueSleepAnalysis.allAsleepValues.map(\.rawValue))
        return samples
            .filter { asleep.contains($0.value) && $0.endDate > $0.startDate }
            .map { DateInterval(start: $0.startDate, end: $0.endDate) }
    }
}
