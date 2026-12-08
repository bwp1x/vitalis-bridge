import Foundation
import Combine

struct Reading: Equatable {
    let value: Double
    let date: Date
}

struct LogEntry: Identifiable, Equatable {
    let id = UUID()
    let date: Date
    let message: String
}

@MainActor
final class SyncEngine: ObservableObject {
    let settings = SettingsStore()
    let health = HealthStore()
    let ble = BLEManager()

    @Published var log: [LogEntry] = []
    @Published var heartRate: Reading?
    @Published var spo2: Reading?
    @Published var steps = 0
    @Published var distanceKm = 0.0
    @Published var activeKcal = 0
    @Published var battery: Int?
    @Published var firmware: String?
    @Published var deviceId: UInt16?
    @Published var measuring: String?
    @Published var historyStatus: String?
    @Published var uploadStatus = "Aguardando"
    @Published var lastUpload: Date?
    @Published var pendingCount = 0

    private let uploader = Uploader()
    private let history = HistorySync()
    private var pending: [Sample] = []
    private var cancellables: Set<AnyCancellable>
    private var flushLoop: Task<Void, Never>?
    private var measurementLoops: [Task<Void, Never>] = []
    private var historyTimeout: Task<Void, Never>?
    private var started = false

    nonisolated init() {
        var bag = Set<AnyCancellable>()
        ble.onFrames = { [weak self] frames in
            Task { @MainActor in self?.handle(frames) }
        }
        ble.onReady = { [weak self] in
            Task { @MainActor in await self?.didBecomeReady() }
        }
        ble.onDisconnected = { [weak self] in
            Task { @MainActor in
                self?.historyStatus = nil
                self?.measuring = nil
                self?.log("Anel desconectado.")
            }
        }
        ble.onLog = { [weak self] message in
            Task { @MainActor in self?.log(message) }
        }
        ble.objectWillChange
            .sink { [weak self] _ in
                Task { @MainActor in self?.objectWillChange.send() }
            }
            .store(in: &bag)
        cancellables = bag
    }

    func start() {
        guard !started else { return }
        started = true
        health.refreshAuthorizationStatus()
        flushLoop = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 10_000_000_000)
                await self?.flush()
            }
        }
        log("Pronto. Conecte o anel para começar.")
    }

    // MARK: Frames

    private func handle(_ frames: [RingFrame]) {
        for frame in frames {
            if frame.type == 0x05 {
                handleHistory(frame)
                continue
            }
            for event in RingDecoder.decode(frame) {
                apply(event)
            }
        }
    }

    private func handleHistory(_ frame: RingFrame) {
        let result = history.handle(frame)
        result.writes.forEach { ble.send($0) }
        if !result.records.isEmpty {
            ingest(result.records)
            log("Histórico: \(result.records.count) registro(s) recebido(s).")
        }
        armHistoryTimeout()
        if !history.isBusy {
            historyStatus = nil
        }
    }

    private func apply(_ event: RingEvent) {
        switch event {
        case .heartRate(let bpm):
            heartRate = Reading(value: Double(bpm), date: Date())
            save(kind: .heartRate, value: Double(bpm))
        case .spo2(let value):
            spo2 = Reading(value: Double(value), date: Date())
            save(kind: .spo2, value: Double(value))
        case .activity(let steps, let meters, let calories):
            self.steps = steps
            self.distanceKm = Double(meters) / 1000.0
            self.activeKcal = calories
        case .battery(let percent, let charging):
            battery = percent
            if charging { log("Anel carregando (\(percent)%).") }
        case .deviceInfo(let id, let firmware, let battery):
            deviceId = id
            self.firmware = firmware
            if let battery { self.battery = battery }
            log("Anel: \(ble.connectedName ?? "Ola88") · firmware \(firmware)")
        case .bodyData(let systolic, let diastolic, let hr, let hrv, let spo2, let temperature):
            log("Pressão: \(systolic)/\(diastolic) · FC \(hr) · HRV \(hrv) · SpO₂ \(spo2)%")
            if hrv > 0 { save(kind: .hrv, value: Double(hrv)) }
            if let temperature, temperature > 30 { save(kind: .temperature, value: temperature) }
        case .measurementStatus(let mode, let ok):
            if !ok { log("O anel recusou iniciar a medição (modo \(mode)).") }
        case .worn(let worn):
            log(worn ? "Anel no pulso." : "Anel retirado.")
        case .unknown:
            break
        }
    }

    private func save(kind: SampleKind, value: Double) {
        let date = Date()
        health.save(kind: kind, value: value, date: date)
        queue(Sample(kind: kind, value: value, date: date))
    }

    private func queue(_ sample: Sample) {
        pending.append(sample)
        if pending.count > 1000 {
            pending.removeFirst(pending.count - 1000)
        }
        pendingCount = pending.count
    }

    private func ingest(_ records: [HistoryRecord]) {
        health.save(records)
        for record in records {
            queue(Sample(kind: record.kind, value: record.value, date: record.date))
        }
    }

    // MARK: Handshake

    private func didBecomeReady() async {
        log("Handshake com o anel...")
        historyStatus = nil

        let profileAge = settings.age > 0 ? settings.age : (health.age() ?? 30)
        let commands: [Data] = [
            RingCommand.setClock(),
            RingCommand.deviceInfo,
            RingCommand.supportFunctions,
            RingCommand.chipScheme,
            RingCommand.deviceName,
            RingCommand.userConfig,
            RingCommand.languagePortuguese,
            RingCommand.unitsMetric,
            RingCommand.monitor(.heartRate, enabled: true),
            RingCommand.monitor(.bloodPressure, enabled: true),
            RingCommand.monitor(.spo2, enabled: true),
            RingCommand.monitor(.hrv, enabled: true),
            RingCommand.userProfile(heightCm: settings.heightCm,
                                    weightKg: settings.weightKg,
                                    male: settings.male,
                                    age: profileAge),
            RingCommand.liveStatusOn
        ]
        for command in commands {
            ble.send(command)
            try? await Task.sleep(nanoseconds: 300_000_000)
        }
        log("Handshake concluído.")

        settings.lastRing = ble.connectedName
        startHistorySync()
        startMeasurements()
    }

    // MARK: Histórico

    private func startHistorySync() {
        historyStatus = "Sincronizando histórico..."
        history.start().forEach { ble.send($0) }
        armHistoryTimeout()
    }

    private func armHistoryTimeout() {
        historyTimeout?.cancel()
        guard history.isBusy else { return }
        historyTimeout = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 8_000_000_000)
            guard let self, self.history.isBusy else { return }
            self.log("Histórico de \(self.history.currentTitle ?? "dados") sem resposta — seguindo.")
            self.history.skipCurrent().forEach { self.ble.send($0) }
            if !self.history.isBusy { self.historyStatus = nil }
        }
    }

    // MARK: Medições

    private func startMeasurements() {
        measurementLoops.forEach { $0.cancel() }
        guard settings.autoMeasure else { return }
        measurementLoops = [
            Task { [weak self] in
                while !Task.isCancelled {
                    await self?.measure(.heartRate)
                    try? await Task.sleep(nanoseconds: 120_000_000_000)
                }
            },
            Task { [weak self] in
                while !Task.isCancelled {
                    await self?.measure(.spo2)
                    try? await Task.sleep(nanoseconds: 900_000_000_000)
                }
            }
        ]
    }

    func measure(_ mode: RingCommand.Measurement) async {
        guard ble.isReady, measuring == nil else { return }
        measuring = mode.title
        let startedAt = Date()
        ble.send(RingCommand.startMeasurement(mode))
        let timeout: TimeInterval = mode == .spo2 ? 60 : 30
        while Date().timeIntervalSince(startedAt) < timeout {
            try? await Task.sleep(nanoseconds: 1_000_000_000)
            if latestDate(for: mode) > startedAt { break }
            if !ble.isReady { break }
        }
        ble.send(RingCommand.stopMeasurement(mode))
        measuring = nil
        if latestDate(for: mode) <= startedAt {
            log("Sem leitura de \(mode.title) nesta tentativa.")
        }
    }

    private func latestDate(for mode: RingCommand.Measurement) -> Date {
        switch mode {
        case .heartRate, .hrv, .bloodPressure:
            return heartRate?.date ?? .distantPast
        case .spo2:
            return spo2?.date ?? .distantPast
        }
    }

    // MARK: Upload

    private func flush() async {
        guard let token = settings.token.nilIfEmpty else {
            uploadStatus = "Cole a chave da ponte (aba Ajustes)"
            return
        }
        let server = settings.server
        let now = Date()
        var samples = pending
        if ble.isConnected {
            samples.append(Sample(kind: .steps, value: Double(steps), date: now))
            samples.append(Sample(kind: .distanceKm, value: distanceKm, date: now))
            samples.append(Sample(kind: .activeKcal, value: Double(activeKcal), date: now))
        }
        guard !samples.isEmpty else {
            uploadStatus = "Sem dados novos"
            return
        }

        let snapshot = pending.count
        do {
            try await uploader.ingest(server: server,
                                      token: token,
                                      battery: battery,
                                      firmware: firmware,
                                      samples: samples)
            if snapshot > 0 {
                pending.removeFirst(min(snapshot, pending.count))
            }
            pendingCount = pending.count
            lastUpload = now
            uploadStatus = "Enviado (\(samples.count) amostras)"
        } catch {
            uploadStatus = error.localizedDescription
        }
    }

    // MARK: Log

    private func log(_ message: String) {
        let entry = LogEntry(date: Date(), message: message)
        log.insert(entry, at: 0)
        if log.count > 300 { log.removeLast(log.count - 300) }
    }
}
