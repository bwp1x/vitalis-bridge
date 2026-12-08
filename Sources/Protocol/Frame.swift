import Foundation

/// Frame YCBT: [TYPE][CMD][LEN u16 LE = payload + 6][payload][CRC16 LE]
struct RingFrame: Equatable {
    let type: UInt8
    let cmd: UInt8
    let payload: [UInt8]

    var hex: String {
        let length = UInt16(payload.count + 6)
        var bytes: [UInt8] = [type, cmd, UInt8(length & 0xFF), UInt8(length >> 8)]
        bytes.append(contentsOf: payload)
        let crc = CRC16.ccittFalse(bytes)
        bytes.append(UInt8(crc & 0xFF))
        bytes.append(UInt8(crc >> 8))
        return bytes.hex
    }
}

enum FrameCodec {
    static let minLength = 6
    static let maxLength = 1024

    static func encode(type: UInt8, cmd: UInt8, payload: [UInt8] = []) -> Data {
        let length = UInt16(payload.count + 6)
        var bytes: [UInt8] = [type, cmd, UInt8(length & 0xFF), UInt8(length >> 8)]
        bytes.append(contentsOf: payload)
        let crc = CRC16.ccittFalse(bytes)
        bytes.append(UInt8(crc & 0xFF))
        bytes.append(UInt8(crc >> 8))
        return Data(bytes)
    }

    /// Extrai todos os frames completos e válidos do buffer.
    /// A montagem é feita pelo campo LEN — nunca por notificação individual.
    static func decode(from buffer: inout [UInt8]) -> [RingFrame] {
        var frames: [RingFrame] = []
        while buffer.count >= 4 {
            let length = Int(buffer.u16(2))
            guard length >= minLength, length <= maxLength else {
                buffer.removeFirst()
                continue
            }
            guard buffer.count >= length else { break }
            let candidate = Array(buffer[0..<length])
            let expected = CRC16.ccittFalse(Array(candidate[0..<(length - 2)]))
            let actual = candidate.u16(length - 2)
            if expected == actual {
                let payload = Array(candidate[4..<(length - 2)])
                frames.append(RingFrame(type: candidate[0], cmd: candidate[1], payload: payload))
                buffer.removeFirst(length)
            } else {
                buffer.removeFirst()
            }
        }
        return frames
    }
}
