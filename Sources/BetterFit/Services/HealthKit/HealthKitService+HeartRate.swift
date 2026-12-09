import Foundation

#if os(iOS) || os(watchOS)
    import HealthKit
#endif

extension HealthKitService {
    public struct HeartRateSample: Identifiable, Sendable {
        public let id: UUID
        public let date: Date
        public let bpm: Double
    }

    /// Observes samples written to Apple Health since a workout started.
    /// Cancelling the caller's task stops the query.
    @MainActor
    public func observeWorkoutHeartRate(
        since startDate: Date,
        onUpdate: ([HeartRateSample]) -> Void
    ) async throws {
        #if os(iOS) || os(watchOS)
            guard let healthStore else { return }
            let predicate = HKQuery.predicateForSamples(withStart: startDate, end: nil, options: .strictStartDate)
            let query = HKAnchoredObjectQueryDescriptor(
                predicates: [.quantitySample(type: HKQuantityType(.heartRate), predicate: predicate)],
                anchor: nil
            )
            let unit = HKUnit.count().unitDivided(by: .minute())
            var samples: [UUID: HeartRateSample] = [:]

            for try await update in query.results(for: healthStore) {
                try Task.checkCancellation()
                for sample in update.addedSamples {
                    let bpm = sample.quantity.doubleValue(for: unit)
                    guard bpm.isFinite, bpm > 0 else { continue }
                    samples[sample.uuid] = HeartRateSample(id: sample.uuid, date: sample.endDate, bpm: bpm)
                }
                for sample in update.deletedObjects {
                    samples.removeValue(forKey: sample.uuid)
                }
                let recentSamples = samples.values.sorted { $0.date < $1.date }.suffix(240)
                onUpdate(Array(recentSamples))
            }
        #endif
    }
}
