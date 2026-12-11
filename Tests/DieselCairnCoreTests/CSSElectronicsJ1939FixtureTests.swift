import XCTest
import DieselCairnModels
@testable import DieselCairnCore

/// Real heavy-duty bus traffic (2013 Freightliner 108SD, Cummins 8.3L) from the CSS Electronics J1939 Data Pack,
/// used with their permission. See Fixtures/csse-j1939/README.md for source and terms.
final class CSSElectronicsJ1939FixtureTests: XCTestCase {
    private func loadFixture() throws -> String {
        let url = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .appendingPathComponent("Fixtures/csse-j1939/freightliner-108sd-first30s.candump")
        return try String(contentsOf: url, encoding: .utf8)
    }

    func testRealLogParsesWithoutMalformedLines() throws {
        let result = CandumpLogParser.parse(try loadFixture())
        XCTAssertEqual(result.malformedLines, [])
        XCTAssertEqual(result.records.count, 2013)
        XCTAssertEqual(result.skippedNonJ1939, 0)
    }

    func testRealLogContainsAddressClaimsFromMultipleModules() throws {
        let records = CandumpLogParser.parse(try loadFixture()).records
        let claimSources = Set(records.filter { $0.frame.pgn == 0xEE00 }.map { $0.frame.identifier & 0xFF })
        XCTAssertEqual(claimSources, [0x00, 0x05, 0x21, 0x29, 0x47])
    }

    /// This logger sample has dropped transport data frames (a BAM announces 2 packets but only 1 is logged),
    /// so completed transfers are not guaranteed. What must hold: short frames on ordinary PGNs are never
    /// reported as transport errors, and incomplete transfers are rejected, not fabricated into payloads.
    func testRealLogReplayDoesNotMisreportShortFramesAndNeverInventsPayloads() throws {
        let summary = CandumpReplay.replay(CandumpLogParser.parse(try loadFixture()).records)
        XCTAssertEqual(summary.frameCount, 2013)
        XCTAssertFalse(summary.rejectedTransfers.contains { $0.contains("must contain 8 bytes") })
        XCTAssertTrue(summary.rejectedTransfers.contains { $0.contains("sequence mismatch") },
                      "the sample has gaps in its BAM data frames")
        for message in summary.completedTransfers {
            XCTAssertGreaterThanOrEqual(message.payload.count, 9)
        }
    }
}
