import Foundation
import Combine

final class SettingsStore: ObservableObject {
    private enum Keys {
        static let server = "vitalis.server"
        static let token = "vitalis.token"
        static let height = "vitalis.height"
        static let weight = "vitalis.weight"
        static let age = "vitalis.age"
        static let male = "vitalis.male"
        static let autoMeasure = "vitalis.autoMeasure"
        static let lastRing = "vitalis.lastRing"
    }

    private let defaults = UserDefaults.standard

    @Published var server: String { didSet { defaults.set(server, forKey: Keys.server) } }
    @Published var token: String { didSet { defaults.set(token, forKey: Keys.token) } }
    @Published var heightCm: Int { didSet { defaults.set(heightCm, forKey: Keys.height) } }
    @Published var weightKg: Int { didSet { defaults.set(weightKg, forKey: Keys.weight) } }
    @Published var age: Int { didSet { defaults.set(age, forKey: Keys.age) } }
    @Published var male: Bool { didSet { defaults.set(male, forKey: Keys.male) } }
    @Published var autoMeasure: Bool { didSet { defaults.set(autoMeasure, forKey: Keys.autoMeasure) } }
    @Published var lastRing: String? { didSet { defaults.set(lastRing, forKey: Keys.lastRing) } }

    init() {
        server = defaults.string(forKey: Keys.server) ?? "https://vitalis-eu8br38s.manus.space"
        token = defaults.string(forKey: Keys.token) ?? ""
        heightCm = defaults.object(forKey: Keys.height) as? Int ?? 178
        weightKg = defaults.object(forKey: Keys.weight) as? Int ?? 78
        age = defaults.object(forKey: Keys.age) as? Int ?? 30
        male = defaults.object(forKey: Keys.male) as? Bool ?? true
        autoMeasure = defaults.object(forKey: Keys.autoMeasure) as? Bool ?? true
        lastRing = defaults.string(forKey: Keys.lastRing)
    }

    var hasBridge: Bool { token.nilIfEmpty != nil }
}
