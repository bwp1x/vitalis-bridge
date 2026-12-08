import Foundation

enum SampleKind: String, Codable {
    case heartRate
    case spo2
    case steps
    case distanceKm
    case activeKcal
    case hrv
    case temperature
}

struct HistoryRecord {
    let kind: SampleKind
    let value: Double
    let date: Date
}

enum HistoryType: UInt8, CaseIterable {
    case sport = 0x02
    case heartRate = 0x06
    case spo2 = 0x1A

    /// A chave de consulta e a chave dos dados são diferentes.
    var dataKey: UInt8 {
        switch self {
        case .sport: return 0x11
        case .heartRate: return 0x15
        case .spo2: return 0x22
        }
    }

    var stride: Int {
        switch self {
        case .sport: return 14
        case .heartRate: return 6
        case .spo2: return 6
        }
    }

    var title: String {
        switch self {
        case .sport: return "atividade"
        case .heartRate: return "frequência cardíaca"
        case .spo2: return "oxigênio"
        }
    }
}

/// Transferência sequencial do histórico (grupo 0x05).
/// O anel só libera o próximo tipo depois do ACK do terminal 05 80.
final class HistorySync {
    private var current: HistoryType?
    private var queue: [HistoryType] = []
    private var buffer: [UInt8] = []
    private var totalBytes = 0
    private var retried = false

    var isBusy: Bool { current != nil }
    var currentTitle: String? { current?.title }

    func start(types: [HistoryType] = HistoryType.allCases) -> [Data] {
        guard current == nil else { return [] }
        queue = types
        return nextQuery()
    }

    /// Usado quando o anel não responde dentro do tempo limite.
    func skipCurrent() -> [Data] {
        nextQuery()
    }

    private func nextQuery() -> [Data] {
        guard !queue.isEmpty else {
            current = nil
            buffer = []
            return []
        }
        let type = queue.removeFirst()
        current = type
        buffer = []
        totalBytes = 0
        retried = false
        return [RingCommand.historyQuery(type.rawValue)]
    }

    func handle(_ frame: RingFrame) -> (writes: [Data], records: [HistoryRecord]) {
        guard let type = current, frame.type == 0x05 else { return ([], []) }

        // Cabeçalho — payload <= 9 bytes significa "nada armazenado".
        if frame.cmd == type.rawValue {
            if frame.payload.count <= 9 {
                return (nextQuery(), [])
            }
            totalBytes = Int(frame.payload.u32(6))
            buffer = []
            return ([], [])
        }

        // Dados — os payloads concatenam num único buffer.
        if frame.cmd == type.dataKey {
            buffer.append(contentsOf: frame.payload)
            return ([], [])
        }

        // Terminal — ACK é obrigatório e vem primeiro.
        if frame.cmd == 0x80 {
            let expectedCRC = frame.payload.count >= 6 ? frame.payload.u16(4) : 0
            let actualCRC = CRC16.ccittFalse(buffer)
            let expectedBytes = frame.payload.count >= 4 ? Int(frame.payload.u16(2)) : totalBytes
            let crcOk = expectedCRC == actualCRC && buffer.count >= expectedBytes

            if !crcOk {
                if retried {
                    let writes = [RingCommand.historyAck(ok: false)] + nextQuery()
                    return (writes, [])
                }
                retried = true
                buffer = []
                let writes = [RingCommand.historyAck(ok: false), RingCommand.historyQuery(type.rawValue)]
                return (writes, [])
            }

            let records = parse(type: type, bytes: buffer)
            let writes = [RingCommand.historyAck(ok: true)] + nextQuery()
            return (writes, records)
        }

        return ([], [])
    }

    private func parse(type: HistoryType, bytes: [UInt8]) -> [HistoryRecord] {
        let stride = type.stride
        guard stride > 0, bytes.count >= stride else { return [] }
        var records: [HistoryRecord] = []
        var offset = 0
        while offset + stride <= bytes.count {
            let chunk = Array(bytes[offset..<(offset + stride)])
            let timestamp = chunk.u32(0)
            guard timestamp > 0 else { offset += stride; continue }
            let date = RingCommand.date(fromRingTimestamp: timestamp)
            switch type {
            case .sport:
                let steps = Double(chunk.u16(8))
                let meters = Double(chunk.u16(10))
                let calories = Double(chunk.u16(12))
                if steps > 0 { records.append(HistoryRecord(kind: .steps, value: steps, date: date)) }
                if meters > 0 { records.append(HistoryRecord(kind: .distanceKm, value: meters / 1000.0, date: date)) }
                if calories > 0 { records.append(HistoryRecord(kind: .activeKcal, value: calories, date: date)) }
            case .heartRate:
                let bpm = Double(chunk.u8(4))
                if bpm >= 30 && bpm <= 220 { records.append(HistoryRecord(kind: .heartRate, value: bpm, date: date)) }
            case .spo2:
                let value = Double(chunk.u8(4))
                if value >= 50 && value <= 100 { records.append(HistoryRecord(kind: .spo2, value: value, date: date)) }
            }
            offset += stride
        }
        return records
    }
}
