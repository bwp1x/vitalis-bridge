import Foundation

/// CRC-16/CCITT-FALSE — poly 0x1021, init 0xFFFF, sem reflexão, sem xorout.
/// "123456789" -> 0x29B1.
enum CRC16 {
    static func ccittFalse(_ bytes: [UInt8]) -> UInt16 {
        var crc: UInt16 = 0xFFFF
        for byte in bytes {
            crc ^= UInt16(byte) << 8
            for _ in 0..<8 {
                if crc & 0x8000 != 0 {
                    crc = (crc << 1) ^ 0x1021
                } else {
                    crc <<= 1
                }
            }
        }
        return crc
    }
}
