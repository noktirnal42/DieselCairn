import CryptoKit
import Foundation

/// Isolated, in-memory flash banks. No adapter, connection or CAN routing.
public struct FlashBench {
    public enum Target: String, CaseIterable, Sendable {
        case engine = "Engine ECM"
        case transmission = "Transmission TCM"
    }

    public enum Failure: Error, LocalizedError {
        case invalidImage, interrupted, readbackMismatch

        public var errorDescription: String? {
            switch self {
            case .invalidImage: return "Check the image size and SHA-256 before simulation."
            case .interrupted: return "Simulated transfer interrupted. Original bank retained."
            case .readbackMismatch: return "Simulated readback failed. Original bank retained."
            }
        }
    }

    public struct Receipt: Sendable {
        public let operationID = UUID()
        public let target: Target
        public let byteCount: Int
        public let readbackSHA256: String
    }

    private var active: [Target: Data] = [:]
    private var backup: [Target: Data] = [:]

    public init() {}

    public func read(_ target: Target) -> Data {
        active[target] ?? Data("SIMULATOR: \(target.rawValue) factory".utf8)
    }

    public mutating func restore(_ target: Target) -> Bool {
        guard let previous = backup.removeValue(forKey: target) else { return false }
        active[target] = previous
        return true
    }

    public mutating func program(_ target: Target, payload: Data, expectedSHA256: String) throws -> Receipt {
        try transfer(target, payload: payload, expectedSHA256: expectedSHA256) { _ in }
    }

    // Internal fault injection for testing interrupted writes and corrupted readback.
    mutating func transfer(_ target: Target, payload: Data, expectedSHA256: String,
                           beforeVerify: (inout Data) throws -> Void) throws -> Receipt {
        guard !payload.isEmpty, payload.count <= 64 * 1024 * 1024,
              Self.digest(payload) == expectedSHA256.lowercased() else { throw Failure.invalidImage }
        var staging = Data(capacity: payload.count)
        for offset in stride(from: 0, to: payload.count, by: 4096) {
            let start = payload.startIndex + offset
            staging.append(payload[start..<min(start + 4096, payload.endIndex)])
        }
        try beforeVerify(&staging)
        let hash = Self.digest(staging)
        guard staging == payload, hash == expectedSHA256.lowercased() else { throw Failure.readbackMismatch }
        backup[target] = read(target)
        active[target] = staging
        return Receipt(target: target, byteCount: staging.count, readbackSHA256: hash)
    }

    public static func digest(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }
}
