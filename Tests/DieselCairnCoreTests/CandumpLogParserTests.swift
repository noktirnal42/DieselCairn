import XCTest
import DieselCairnModels
@testable import DieselCairnCore

/// Synthetic logs in the same text format that public J1939 captures use. No third-party data is embedded.
final class CandumpLogParserTests: XCTestCase {
    private let log = """
    # comment lines and blank lines are ignored

    (1700000000.000100) can0 0CF00400#F87D7D00000000FF
    (1700000000.010200) can0 1CECFF00#200A0002FFCAFE00
    (1700000000.011300) can0 1CEBFF00#0100FF0000C100FF
    (1700000000.012400) can0 1CEBFF00#02FFFFFFFFFFFFFF
    (1700000000.020000) can0 123#DEADBEEF
    (1700000000.021000) can0 18FEF100#R
    (1700000000.022000) can0 18FEF100##1AABBCC
    (1700000000.023000) can0 18FEF100#ZZ
    (not a frame)
    """

    func testLogFormatParsesExtendedFramesAndAccountsForEveryLine() {
        let result = CandumpLogParser.parse(log)
        XCTAssertEqual(result.records.count, 4)
        XCTAssertEqual(result.skippedNonJ1939, 3)          // 11-bit, RTR, CAN FD
        XCTAssertEqual(result.malformedLines, [10, 11])    // line numbers, 1-based
        let first = result.records[0]
        XCTAssertEqual(first.interface, "can0")
        XCTAssertEqual(first.frame.identifier, 0x0CF00400)
        XCTAssertEqual(first.frame.pgn, 0xF004)
        XCTAssertEqual(first.frame.payload, [0xF8, 0x7D, 0x7D, 0, 0, 0, 0, 0xFF])
        XCTAssertEqual(first.frame.timestamp.timeIntervalSince1970, 1_700_000_000.0001, accuracy: 0.00001)
    }

    func testPlainCandumpFormat() {
        let text = """
          can0  18FEF100   [8]  01 02 03 04 05 06 07 08
          can0  123   [2]  AA BB
          can0  18FEF100   [3]  01 02
        """
        let result = CandumpLogParser.parse(text)
        XCTAssertEqual(result.records.count, 1)
        XCTAssertEqual(result.records[0].frame.payload, [1, 2, 3, 4, 5, 6, 7, 8])
        XCTAssertEqual(result.skippedNonJ1939, 1)
        XCTAssertEqual(result.malformedLines, [3])
    }

    func testOversizedIdentifierAndPayloadAreMalformedNotTruncated() {
        let result = CandumpLogParser.parse("(1.0) can0 FFFFFFFF#00\n(1.0) can0 18FEF100#000102030405060708")
        XCTAssertTrue(result.records.isEmpty)
        XCTAssertEqual(result.malformedLines, [1, 2])
    }

    func testReplayCompletesBAMTransferAndCountsPGNs() {
        let summary = CandumpReplay.replay(CandumpLogParser.parse(log).records)
        XCTAssertEqual(summary.frameCount, 4)
        XCTAssertEqual(summary.framesPerPGN[0xF004], 1)
        XCTAssertEqual(summary.framesPerPGN[0xEB00], 2)
        XCTAssertEqual(summary.completedTransfers.count, 1)
        let message = summary.completedTransfers[0]
        XCTAssertEqual(message.pgn, 0xFECA)                // DM1
        XCTAssertEqual(message.payload.count, 10)
        XCTAssertEqual(message.payload.prefix(2), [0x00, 0xFF])
        XCTAssertTrue(summary.rejectedTransfers.isEmpty)
    }
}
