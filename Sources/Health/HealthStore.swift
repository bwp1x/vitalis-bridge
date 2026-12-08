import Foundation
import HealthKit
import Combine

final class HealthStore: ObservableObject {
    @Published private(set) var isAuthorized = false
    @Published var errorMessage: String?

    private let store = HKHealthStore()
    private var lastSaved: [SampleKind: Date] = [:]

    var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    private var writeTypes: Set<HKSampleType> {
        var types: Set<HKSampleType> = []
        let identifiers: [HKQuantityTypeIdentifier] = [
            .heartRate, .oxygenSaturation, .stepCount, .distanceWalkingRunning,
            .activeEnergyBurned, .heartRateVariabilitySDNN, .bodyTemperature
        ]
        for identifier in identifiers {
            if let type = HKQuantityType.quantityType(forIdentifier: identifier) {
                types.insert(type)
            }
        }
        return types
    }

    private var readTypes: Set<HKObjectType> {
        var types: Set<HKObjectType> = []
        if let birth = HKCharacteristicType.characteristicType(forIdentifier: .dateOfBirth) {
            types.insert(birth)
        }
        return types
    }

    func requestAuthorization() {
        guard isAvailable else {
            errorMessage = "HealthKit não está disponível neste aparelho."
            return
        }
        store.requestAuthorization(toShare: writeTypes, read: readTypes) { [weak self] success, error in
            DispatchQueue.main.async {
                self?.isAuthorized = success
                if let error {
                    self?.errorMessage = "Saúde: \(error.localizedDescription)"
                }
            }
        }
    }

    func refreshAuthorizationStatus() {
        guard isAvailable else { return }
        isAuthorized = store.authorizationStatus(for: HKObjectType.workoutType()) != .notDetermined
    }

    /// Idade estimada a partir da data de nascimento cadastrada no app Saúde.
    func age() -> Int? {
        guard isAvailable else { return nil }
        guard let components = try? store.dateOfBirthComponents(),
              let birth = Calendar.current.date(from: components) else { return nil }
        return Calendar.current.dateComponents([.year], from: birth, to: Date()).year
    }

    func save(_ records: [HistoryRecord]) {
        guard isAvailable else { return }
        for record in records {
            if let last = lastSaved[record.kind], record.date <= last { continue }
            save(kind: record.kind, value: record.value, date: record.date)
            lastSaved[record.kind] = record.date
        }
    }

    func save(kind: SampleKind, value: Double, date: Date) {
        guard isAvailable else { return }
        if let last = lastSaved[kind], date <= last { return }

        let quantity: HKQuantity?
        let identifier: HKQuantityTypeIdentifier
        let unit: HKUnit

        switch kind {
        case .heartRate:
            identifier = .heartRate
            unit = HKUnit.count().unitDivided(by: .minute())
            quantity = HKQuantity(unit: unit, doubleValue: value)
        case .spo2:
            identifier = .oxygenSaturation
            unit = .percent()
            quantity = HKQuantity(unit: unit, doubleValue: value / 100.0)
        case .steps:
            identifier = .stepCount
            unit = .count()
            quantity = HKQuantity(unit: unit, doubleValue: value)
        case .distanceKm:
            identifier = .distanceWalkingRunning
            unit = .meter()
            quantity = HKQuantity(unit: unit, doubleValue: value * 1000)
        case .activeKcal:
            identifier = .activeEnergyBurned
            unit = .kilocalorie()
            quantity = HKQuantity(unit: unit, doubleValue: value)
        case .hrv:
            identifier = .heartRateVariabilitySDNN
            unit = .secondUnit(with: .milli)
            quantity = HKQuantity(unit: unit, doubleValue: value)
        case .temperature:
            identifier = .bodyTemperature
            unit = .degreeCelsius()
            quantity = HKQuantity(unit: unit, doubleValue: value)
        }

        guard let quantity, let type = HKQuantityType.quantityType(forIdentifier: identifier) else { return }
        let sample = HKQuantitySample(type: type, quantity: quantity, start: date, end: date,
                                      metadata: [HKMetadataKeyDeviceName: "Ola88 Ultra"])
        store.save(sample) { [weak self] success, error in
            if !success, let error {
                DispatchQueue.main.async {
                    self?.errorMessage = "Saúde: \(error.localizedDescription)"
                }
            }
        }
        lastSaved[kind] = date
    }
}
