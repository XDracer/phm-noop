import Foundation

// MARK: - Minimal zip reader with traditional (ZipCrypto) password support
//
// The Zepp app's "Export data" zip is protected with a password the app shows on screen. That is
// the classic PKWARE "ZipCrypto" scheme (APPNOTE 6.1), which ZIPFoundation does not read. This
// reader walks the central directory itself, decrypts ZipCrypto entries with the password, and
// inflates them, so the wearer can pick the zip as Zepp sent it instead of unzipping it on a PC.
//
// Scope, on purpose: stored (0) and deflate (8) entries, ZipCrypto or no encryption. AES (method
// 99) and zip64 are reported as unsupported rather than guessed at.

public enum ZipCryptoError: Error, Equatable {
    case notAZip
    case passwordRequired
    case wrongPassword
    case unsupported(String)
    case corrupt
}

public struct ZipCryptoEntry: Sendable, Equatable {
    public var path: String
    public var method: UInt16
    public var flags: UInt16
    public var modTime: UInt16
    public var crc32: UInt32
    public var compressedSize: Int
    public var uncompressedSize: Int
    public var localHeaderOffset: Int
    public var isEncrypted: Bool { flags & 1 != 0 }
    public var isDirectory: Bool { path.hasSuffix("/") }
}

public struct ZipCryptoReader {
    public let data: Data
    public let entries: [ZipCryptoEntry]

    public init(url: URL) throws {
        try self.init(data: Data(contentsOf: url, options: .mappedIfSafe))
    }

    public init(data: Data) throws {
        self.data = data
        self.entries = try Self.readCentralDirectory(data)
    }

    public var isEncrypted: Bool { entries.contains { $0.isEncrypted } }

    /// The bytes of one entry, decrypted with `password` when the entry is encrypted.
    public func contents(of entry: ZipCryptoEntry, password: String?) throws -> Data {
        let base = data.startIndex
        let lh = entry.localHeaderOffset
        guard lh + 30 <= data.count, Self.u32(data, lh) == 0x04034b50 else { throw ZipCryptoError.corrupt }
        let nameLen = Int(Self.u16(data, lh + 26)), extraLen = Int(Self.u16(data, lh + 28))
        let start = lh + 30 + nameLen + extraLen
        guard start + entry.compressedSize <= data.count else { throw ZipCryptoError.corrupt }
        var payload = data.subdata(in: (base + start)..<(base + start + entry.compressedSize))

        if entry.method == 99 { throw ZipCryptoError.unsupported("AES") }
        if entry.isEncrypted {
            guard let password, !password.isEmpty else { throw ZipCryptoError.passwordRequired }
            payload = try Self.decrypt(payload, password: password, entry: entry)
        }
        let out: Data
        switch entry.method {
        case 0: out = payload
        case 8: out = try Self.inflate(payload, expected: entry.uncompressedSize)
        default: throw ZipCryptoError.unsupported("method \(entry.method)")
        }
        if Self.crc32(out) != entry.crc32 {
            // A wrong password passes the 1-byte header check 1 time in 256; the CRC catches it.
            throw entry.isEncrypted ? ZipCryptoError.wrongPassword : ZipCryptoError.corrupt
        }
        return out
    }

    // MARK: Central directory

    static func readCentralDirectory(_ d: Data) throws -> [ZipCryptoEntry] {
        guard d.count >= 22 else { throw ZipCryptoError.notAZip }
        var eocd = -1
        var i = d.count - 22
        let floor = max(0, d.count - 22 - 65_535)
        while i >= floor {
            if u32(d, i) == 0x06054b50 { eocd = i; break }
            i -= 1
        }
        guard eocd >= 0 else { throw ZipCryptoError.notAZip }
        let count = Int(u16(d, eocd + 10))
        let cdOffset = Int(u32(d, eocd + 16))
        if cdOffset == 0xFFFF_FFFF || count == 0xFFFF { throw ZipCryptoError.unsupported("zip64") }
        var p = cdOffset
        var out: [ZipCryptoEntry] = []
        out.reserveCapacity(count)
        for _ in 0..<count {
            guard p + 46 <= d.count, u32(d, p) == 0x02014b50 else { throw ZipCryptoError.corrupt }
            let nameLen = Int(u16(d, p + 28)), extraLen = Int(u16(d, p + 30)), commentLen = Int(u16(d, p + 32))
            guard p + 46 + nameLen <= d.count else { throw ZipCryptoError.corrupt }
            let nameData = d.subdata(in: (d.startIndex + p + 46)..<(d.startIndex + p + 46 + nameLen))
            let name = String(data: nameData, encoding: .utf8) ?? String(decoding: nameData, as: UTF8.self)
            out.append(ZipCryptoEntry(path: name, method: u16(d, p + 10), flags: u16(d, p + 8),
                                      modTime: u16(d, p + 12), crc32: u32(d, p + 16),
                                      compressedSize: Int(u32(d, p + 20)), uncompressedSize: Int(u32(d, p + 24)),
                                      localHeaderOffset: Int(u32(d, p + 42))))
            p += 46 + nameLen + extraLen + commentLen
        }
        return out
    }

    // MARK: ZipCrypto (APPNOTE 6.1)

    static func decrypt(_ payload: Data, password: String, entry: ZipCryptoEntry) throws -> Data {
        guard payload.count >= 12 else { throw ZipCryptoError.corrupt }
        var k0: UInt32 = 0x1234_5678, k1: UInt32 = 0x2345_6789, k2: UInt32 = 0x3456_7890
        func update(_ c: UInt8) {
            k0 = crcTable[Int((k0 ^ UInt32(c)) & 0xFF)] ^ (k0 >> 8)
            k1 = (k1 &+ (k0 & 0xFF)) &* 134_775_813 &+ 1
            k2 = crcTable[Int((k2 ^ (k1 >> 24)) & 0xFF)] ^ (k2 >> 8)
        }
        for b in Array(password.utf8) { update(b) }
        var out = [UInt8](repeating: 0, count: payload.count)
        var idx = 0
        for c in payload {
            let t = UInt16(truncatingIfNeeded: k2 | 2)
            let p = c ^ UInt8(truncatingIfNeeded: (UInt32(t) &* UInt32(t ^ 1)) >> 8)
            update(p)
            out[idx] = p
            idx += 1
        }
        // Byte 11 of the decrypted header is the CRC's high byte (or the DOS time's, when sizes
        // follow in a data descriptor).
        let check = entry.flags & 0x8 != 0 ? UInt8(entry.modTime >> 8) : UInt8(entry.crc32 >> 24)
        guard out[11] == check else { throw ZipCryptoError.wrongPassword }
        return Data(out[12...])
    }

    // MARK: Inflate

    static func inflate(_ raw: Data, expected: Int) throws -> Data {
        #if canImport(Darwin)
        // Apple's `.zlib` algorithm is raw DEFLATE (RFC 1951), which is what a zip entry holds.
        guard let out = try? (raw as NSData).decompressed(using: .zlib) as Data else { throw ZipCryptoError.corrupt }
        return out
        #else
        throw ZipCryptoError.unsupported("deflate on this platform")
        #endif
    }

    // MARK: Bytes

    static func u16(_ d: Data, _ o: Int) -> UInt16 {
        let b = d.startIndex + o
        return UInt16(d[b]) | UInt16(d[b + 1]) << 8
    }

    static func u32(_ d: Data, _ o: Int) -> UInt32 {
        let b = d.startIndex + o
        return UInt32(d[b]) | UInt32(d[b + 1]) << 8 | UInt32(d[b + 2]) << 16 | UInt32(d[b + 3]) << 24
    }

    static let crcTable: [UInt32] = (0..<256).map { n -> UInt32 in
        var c = UInt32(n)
        for _ in 0..<8 { c = c & 1 != 0 ? 0xEDB8_8320 ^ (c >> 1) : c >> 1 }
        return c
    }

    static func crc32(_ d: Data) -> UInt32 {
        var c: UInt32 = 0xFFFF_FFFF
        for b in d { c = crcTable[Int((c ^ UInt32(b)) & 0xFF)] ^ (c >> 8) }
        return c ^ 0xFFFF_FFFF
    }
}
