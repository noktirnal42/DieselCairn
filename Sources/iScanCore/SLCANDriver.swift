import Foundation

/// Driver for the ASCII "SLCAN" dialect used by many generic USB-CAN adapters.
///
/// Subset implemented: `Sn` (bitrate), `O` (open normal), `L` (open listen-only), `C` (close),
/// `t`/`T` (receive/transmit standard/extended data frames). RTR (`r`/`R`) frames and adapter
/// status flags are reported as unsupported. Lines end with `\r`.
public final class SLCANDriver: AdapterDriver {
    public private(set) var mode: AdapterMode = .listenOnly
    public let capabilities = AdapterCapabilities(
        dialect: .slcan,
        networks: [.j1939CAN, .obd2CAN],
        canReceive: true,
        canTransmit: true,
        supportsExtendedIdentifiers: true,
        bitrates: [10_000, 20_000, 50_000, 100_000, 125_000, 250_000, 500_000, 800_000, 1_000_000]
    )
    private var buffer: [UInt8] = []
    private var transmitArmed = false

    public init() {}

    /// Explicit host-side arm. A physical interlock (see AdapterProtocol.md) is still preferred where the adapter has one.
    public func armTransmit(_ armed: Bool) {
        transmitArmed = armed
        mode = armed ? .transmitEnabled : .listenOnly
    }

    static func bitrateCode(_ bitrate: Int) -> Character? {
        switch bitrate {
        case 10_000: "0"
        case 20_000: "1"
        case 50_000: "2"
        case 100_000: "3"
        case 125_000: "4"
        case 250_000: "5"
        case 500_000: "6"
        case 800_000: "7"
        case 1_000_000: "8"
        default: nil
        }
    }

    public func openSequence(bitrate: Int) throws -> [[UInt8]] {
        guard let code = Self.bitrateCode(bitrate) else { throw AdapterDriverError.unsupported("bitrate \(bitrate)") }
        return ["C\r", "S\(code)\r", "L\r"].map { Array($0.utf8) }
    }

    public func ingest(_ bytes: [UInt8]) -> [Result<CANFrame, AdapterDriverError>] {
        buffer.append(contentsOf: bytes)
        var output: [Result<CANFrame, AdapterDriverError>] = []
        // CR ends a record. BEL (0x07) is the adapter's error reply and is not followed by CR,
        // so it ends a record by itself; any partial bytes before it are discarded.
        while let end = buffer.firstIndex(where: { $0 == 0x0D || $0 == 0x07 }) {
            let terminator = buffer[end]
            let line = String(decoding: buffer[..<end], as: UTF8.self)
            buffer.removeFirst(end + 1)
            if terminator == 0x07 {
                output.append(.failure(.malformedLine("adapter error reply (BEL)")))
                continue
            }
            if line.isEmpty { continue } // bare CR is an ack and carries no frame
            output.append(Self.parse(line: line))
        }
        if buffer.count > 64 {
            buffer.removeAll(keepingCapacity: true)
            output.append(.failure(.malformedLine("input overflow without line terminator")))
        }
        return output
    }

    public func encodeTransmit(_ frame: CANFrame) throws -> [UInt8] {
        guard transmitArmed else { throw AdapterDriverError.transmitNotAllowed }
        let idDigits = frame.isExtended ? 8 : 3
        var line = frame.isExtended ? "T" : "t"
        line += Self.hex(frame.identifier, digits: idDigits)
        line += String(frame.data.count)
        for byte in frame.data { line += Self.hex(UInt32(byte), digits: 2) }
        line += "\r"
        return Array(line.utf8)
    }

    static func parse(line: String) -> Result<CANFrame, AdapterDriverError> {
        let chars = Array(line)
        guard let kind = chars.first, kind == "t" || kind == "T" else {
            return .failure(.unsupported("SLCAN record '\(line.prefix(1))'"))
        }
        let extended = kind == "T"
        let idDigits = extended ? 8 : 3
        guard chars.count >= 1 + idDigits + 1,
              let identifier = UInt32(String(chars[1..<(1 + idDigits)]), radix: 16),
              let dlc = Int(String(chars[1 + idDigits])), dlc <= 8,
              chars.count == 1 + idDigits + 1 + dlc * 2 else {
            return .failure(.malformedLine(line))
        }
        var data: [UInt8] = []
        var index = 2 + idDigits
        for _ in 0..<dlc {
            guard let byte = UInt8(String(chars[index..<(index + 2)]), radix: 16) else { return .failure(.malformedLine(line)) }
            data.append(byte)
            index += 2
        }
        do { return .success(try CANFrame(identifier: identifier, isExtended: extended, data: data)) }
        catch { return .failure(.invalidFrame) }
    }

    private static func hex(_ value: UInt32, digits: Int) -> String {
        let text = String(value, radix: 16, uppercase: true)
        return String(repeating: "0", count: max(0, digits - text.count)) + text
    }
}
