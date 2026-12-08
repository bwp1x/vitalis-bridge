import Foundation

enum RingEvent {
    case heartRate(Int)
    case spo2(Int)
    case activity(steps: Int, distanceMeters: Int, calories: Int)
    case battery(percent: Int, charging: Bool)
    case deviceInfo(deviceId: UInt16, firmware: String, battery: Int?)
    case bodyData(systolic: Int, diastolic: Int, heartRate: Int, hrv: Int, spo2: Int, temperature: Double?)
    case measurementStatus(mode: UInt8, ok: Bool)
    case worn(Bool)
    case unknown(RingFrame)
}

enum RingDecoder {
    static func decode(_ frame: RingFrame) -> [RingEvent] {
        switch frame.type {
        case 0x06:
            return decodeStream(frame)
        case 0x02:
            return decodeSystem(frame)
        case 0x03:
            if frame.cmd == 0x2F {
                let ok = frame.payload.first.map { $0 == 0 } ?? false
                let mode = frame.payload.count >= 2 ? frame.payload[1] : UInt8(0xFF)
                return [.measurementStatus(mode: mode, ok: ok)]
            }
            return [.unknown(frame)]
        default:
            return [.unknown(frame)]
        }
    }

    private static func decodeStream(_ frame: RingFrame) -> [RingEvent] {
        let p = frame.payload
        switch frame.cmd {
        case 0x00:
            // [steps u16][distance u16][kcal u16] — totais do dia
            return [.activity(steps: Int(p.u16(0)), distanceMeters: Int(p.u16(2)), calories: Int(p.u16(4)))]
        case 0x01:
            let bpm = Int(p.u8(0))
            return bpm > 0 ? [.heartRate(bpm)] : []
        case 0x02:
            let spo2 = Int(p.u8(0))
            return spo2 > 0 ? [.spo2(spo2)] : []
        case 0x03:
            // [SBP][DBP][HR][HRV][SpO2][tempInt][tempFrac]
            let systolic = Int(p.u8(0))
            let diastolic = Int(p.u8(1))
            let heartRate = Int(p.u8(2))
            let hrv = Int(p.u8(3))
            let spo2 = Int(p.u8(4))
            var temperature: Double?
            if p.count >= 7 {
                temperature = Double(Int8(bitPattern: p.u8(5))) + Double(p.u8(6)) / 100.0
            }
            var events: [RingEvent] = []
            if systolic > 0 || diastolic > 0 || heartRate > 0 {
                events.append(.bodyData(systolic: systolic, diastolic: diastolic, heartRate: heartRate,
                                        hrv: hrv, spo2: spo2, temperature: temperature))
            }
            if heartRate > 0 { events.append(.heartRate(heartRate)) }
            if spo2 > 0 { events.append(.spo2(spo2)) }
            return events
        case 0x13:
            return [.worn(p.u8(4) == 1)]
        case 0x15:
            // [charging][battery %]
            return [.battery(percent: Int(p.u8(1)), charging: p.u8(0) == 1)]
        default:
            return [.unknown(frame)]
        }
    }

    private static func decodeSystem(_ frame: RingFrame) -> [RingEvent] {
        guard frame.cmd == 0x00, frame.payload.count >= 8 else { return [.unknown(frame)] }
        let p = frame.payload
        let major = Int(p.u8(3))
        let minor = Int(p.u8(2))
        let firmware = String(format: "%d.%02d", major, minor)
        let battery = Int(p.u8(5))
        return [.deviceInfo(deviceId: p.u16(0), firmware: firmware, battery: battery > 0 ? battery : nil)]
    }
}
