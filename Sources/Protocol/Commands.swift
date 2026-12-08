import Foundation

enum RingCommand {
    /// O relógio do anel usa segundos desde 2000-01-01 (hora local).
    static let year2000Epoch: TimeInterval = 946_684_800

    static func date(fromRingTimestamp timestamp: UInt32) -> Date {
        Date(timeIntervalSince1970: year2000Epoch + TimeInterval(timestamp))
    }

    // MARK: Handshake

    static func setClock(_ date: Date = Date()) -> Data {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = .current
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second, .weekday], from: date)
        let year = UInt16(parts.year ?? 2026)
        // Calendar: domingo = 1 ... sábado = 7. Anel: segunda = 0 ... domingo = 6.
        let weekday = UInt8(((parts.weekday ?? 1) + 5) % 7)
        let payload: [UInt8] = [
            UInt8(year & 0xFF), UInt8(year >> 8),
            UInt8(parts.month ?? 1),
            UInt8(parts.day ?? 1),
            UInt8(parts.hour ?? 0),
            UInt8(parts.minute ?? 0),
            UInt8(parts.second ?? 0),
            weekday
        ]
        return FrameCodec.encode(type: 0x01, cmd: 0x00, payload: payload)
    }

    static let deviceInfo = FrameCodec.encode(type: 0x02, cmd: 0x00, payload: [0x47, 0x43])
    static let supportFunctions = FrameCodec.encode(type: 0x02, cmd: 0x01, payload: [0x47, 0x46])
    static let chipScheme = FrameCodec.encode(type: 0x02, cmd: 0x1B)
    static let deviceName = FrameCodec.encode(type: 0x02, cmd: 0x03, payload: [0x47, 0x50])
    static let userConfig = FrameCodec.encode(type: 0x02, cmd: 0x07, payload: [0x43, 0x46])
    static let languagePortuguese = FrameCodec.encode(type: 0x01, cmd: 0x12, payload: [0x00])
    static let unitsMetric = FrameCodec.encode(type: 0x01, cmd: 0x04, payload: [0, 0, 0, 0, 0, 0])
    static let liveStatusOn = FrameCodec.encode(type: 0x03, cmd: 0x09, payload: [0x01, 0x00, 0x02])

    // MARK: Monitoramento automático

    enum Monitor: UInt8 {
        case heartRate = 0x0C
        case bloodPressure = 0x1C
        case temperature = 0x20
        case spo2 = 0x26
        case hrv = 0x45
    }

    /// Intervalo mínimo aceito pelo anel: 30 minutos.
    static func monitor(_ monitor: Monitor, enabled: Bool, intervalMinutes: UInt8 = 30) -> Data {
        FrameCodec.encode(type: 0x01, cmd: monitor.rawValue, payload: [enabled ? 1 : 0, intervalMinutes])
    }

    static func userProfile(heightCm: Int, weightKg: Int, male: Bool, age: Int) -> Data {
        let height = UInt8(max(0, min(255, heightCm)))
        let weight = UInt8(max(0, min(255, weightKg)))
        let years = UInt8(max(0, min(255, age)))
        return FrameCodec.encode(type: 0x01, cmd: 0x03, payload: [height, weight, male ? 1 : 2, years])
    }

    // MARK: Medição ao vivo

    enum Measurement: UInt8 {
        case heartRate = 0
        case bloodPressure = 1
        case spo2 = 2
        case hrv = 0x0A

        var title: String {
            switch self {
            case .heartRate: return "Frequência cardíaca"
            case .bloodPressure: return "Pressão arterial"
            case .spo2: return "Oxigênio (SpO₂)"
            case .hrv: return "HRV"
            }
        }
    }

    static func startMeasurement(_ mode: Measurement) -> Data {
        FrameCodec.encode(type: 0x03, cmd: 0x2F, payload: [0x01, mode.rawValue])
    }

    static func stopMeasurement(_ mode: Measurement) -> Data {
        FrameCodec.encode(type: 0x03, cmd: 0x2F, payload: [0x00, mode.rawValue])
    }

    // MARK: ACK / diversos

    static func ack(_ frame: RingFrame) -> Data {
        FrameCodec.encode(type: frame.type, cmd: frame.cmd, payload: [0x00])
    }

    static let findDevice = FrameCodec.encode(type: 0x03, cmd: 0x00, payload: [0x09, 0x00, 0x01, 0x05, 0x02])

    // MARK: Histórico (grupo 0x05)

    static func historyQuery(_ query: UInt8) -> Data {
        FrameCodec.encode(type: 0x05, cmd: query)
    }

    static func historyAck(ok: Bool) -> Data {
        FrameCodec.encode(type: 0x05, cmd: 0x80, payload: [ok ? 0x00 : 0x04])
    }
}
