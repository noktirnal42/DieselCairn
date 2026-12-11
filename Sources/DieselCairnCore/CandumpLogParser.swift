import Foundation
import DieselCairnModels

/// One extended-ID frame read from a Linux `candump` log.
public struct CandumpRecord: Equatable, Sendable {
    public let interface: String
    public let frame: J1939Frame
}

/// Result of parsing a log: what was usable and what was skipped, so nothing is dropped silently.
public struct CandumpParseResult: Equatable, Sendable {
    public var records: [CandumpRecord] = []
    /// Well-formed lines that cannot be J1939 frames here (11-bit IDs, RTR, CAN FD).
    public var skippedNonJ1939 = 0
    /// Lines that did not match any supported format (comments and blank lines are not counted).
    public var malformedLines: [Int] = []
}

/// Parses `candump -L` ("(1436509052.249713) can0 18FEF100#0102030405060708") and the default
/// candump format ("  can0  18FEF100   [8]  01 02 03 04 05 06 07 08") into J1939 frames.
/// Pure text parsing; it never touches hardware and is the entry point for replaying public logs.
public enum CandumpLogParser {
    public static func parse(_ text: String, defaultTimestamp: Date = Date(timeIntervalSince1970: 0)) -> CandumpParseResult {
        var result = CandumpParseResult()
        for (index, rawLine) in text.split(omittingEmptySubsequences: false, whereSeparator: \.isNewline).enumerated() {
            let line = rawLine.trimmingCharacters(in: .whitespaces)
            if line.isEmpty || line.hasPrefix("#") { continue }
            switch parseLine(line, defaultTimestamp: defaultTimestamp) {
            case .record(let record): result.records.append(record)
            case .skipped: result.skippedNonJ1939 += 1
            case .malformed: result.malformedLines.append(index + 1)
            }
        }
        return result
    }

    private enum LineResult { case record(CandumpRecord), skipped, malformed }

    private static func parseLine(_ line: String, defaultTimestamp: Date) -> LineResult {
        if line.hasPrefix("(") { return parseLogFormat(line) }
        return parsePlainFormat(line, defaultTimestamp: defaultTimestamp)
    }

    // (1436509052.249713) vcan0 18FEF100#0102030405060708
    private static func parseLogFormat(_ line: String) -> LineResult {
        let parts = line.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count >= 3, parts[0].hasSuffix(")") else { return .malformed }
        let stamp = parts[0].dropFirst().dropLast()
        guard let seconds = Double(stamp) else { return .malformed }
        let date = Date(timeIntervalSince1970: seconds)
        return build(interface: String(parts[1]), field: String(parts[2]), date: date)
    }

    //   can0  18FEF100   [8]  01 02 03 04 05 06 07 08
    private static func parsePlainFormat(_ line: String, defaultTimestamp: Date) -> LineResult {
        let parts = line.split(separator: " ", omittingEmptySubsequences: true)
        guard parts.count >= 3, parts[2].hasPrefix("["), parts[2].hasSuffix("]"),
              let length = Int(parts[2].dropFirst().dropLast()), (0...8).contains(length),
              parts.count == 3 + length else { return .malformed }
        let idText = String(parts[1])
        guard idText.count == 8 else {
            return idText.count == 3 && UInt32(idText, radix: 16) != nil ? .skipped : .malformed
        }
        guard let identifier = UInt32(idText, radix: 16), identifier <= 0x1FFF_FFFF else { return .malformed }
        var payload: [UInt8] = []
        for byteText in parts.dropFirst(3) {
            guard byteText.count == 2, let byte = UInt8(byteText, radix: 16) else { return .malformed }
            payload.append(byte)
        }
        return .record(CandumpRecord(
            interface: String(parts[0]),
            frame: J1939Frame(identifier: identifier, payload: payload, timestamp: defaultTimestamp)
        ))
    }

    private static func build(interface: String, field: String, date: Date) -> LineResult {
        if field.contains("##") { return .skipped }              // CAN FD
        guard let hash = field.firstIndex(of: "#") else { return .malformed }
        let idText = String(field[..<hash])
        let dataText = String(field[field.index(after: hash)...])
        guard idText.count == 8 else {
            return idText.count == 3 && UInt32(idText, radix: 16) != nil ? .skipped : .malformed
        }
        if dataText.hasPrefix("R") { return .skipped }           // remote frame
        guard let identifier = UInt32(idText, radix: 16), identifier <= 0x1FFF_FFFF,
              dataText.count % 2 == 0, dataText.count <= 16 else { return .malformed }
        var payload: [UInt8] = []
        var cursor = dataText.startIndex
        while cursor < dataText.endIndex {
            let next = dataText.index(cursor, offsetBy: 2)
            guard let byte = UInt8(dataText[cursor..<next], radix: 16) else { return .malformed }
            payload.append(byte)
            cursor = next
        }
        return .record(CandumpRecord(interface: interface, frame: J1939Frame(identifier: identifier, payload: payload, timestamp: date)))
    }
}

/// Summary of replaying a parsed log through the transport layer.
public struct CandumpReplaySummary: Equatable, Sendable {
    public var frameCount = 0
    public var framesPerPGN: [UInt32: Int] = [:]
    public var completedTransfers: [J1939TransportMessage] = []
    public var rejectedTransfers: [String] = []
}

public enum CandumpReplay {
    public static func replay(_ records: [CandumpRecord]) -> CandumpReplaySummary {
        var summary = CandumpReplaySummary()
        var reassembler = J1939BAMReassembler()
        for record in records {
            summary.frameCount += 1
            summary.framesPerPGN[record.frame.pgn, default: 0] += 1
            switch reassembler.consume(record.frame) {
            case .completed(let source, let pgn, let payload):
                summary.completedTransfers.append(J1939TransportMessage(
                    sourceAddress: source, pgn: pgn, payload: payload,
                    timestamp: record.frame.timestamp, source: .replay
                ))
            case .rejected(let reason):
                summary.rejectedTransfers.append(reason)
            default: break
            }
        }
        return summary
    }
}
