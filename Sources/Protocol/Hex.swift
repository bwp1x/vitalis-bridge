import Foundation

extension Array where Element == UInt8 {
    var hex: String {
        map { String(format: "%02X", $0) }.joined(separator: " ")
    }

    func u8(_ index: Int) -> UInt8 {
        index >= 0 && index < count ? self[index] : 0
    }

    func u16(_ index: Int) -> UInt16 {
        UInt16(u8(index)) | (UInt16(u8(index + 1)) << 8)
    }

    func u24(_ index: Int) -> UInt32 {
        UInt32(u8(index)) | (UInt32(u8(index + 1)) << 8) | (UInt32(u8(index + 2)) << 16)
    }

    func u32(_ index: Int) -> UInt32 {
        UInt32(u16(index)) | (UInt32(u16(index + 2)) << 16)
    }
}

extension Data {
    var bytes: [UInt8] { Array(self) }
    var hex: String { bytes.hex }
}

extension String {
    var nilIfEmpty: String? {
        trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? nil : trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
