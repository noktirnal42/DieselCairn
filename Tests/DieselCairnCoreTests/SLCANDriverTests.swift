import XCTest
import iScanCore

final class SLCANDriverTests: XCTestCase {
    func testOpenSequenceStartsListenOnly() throws {
        let driver = SLCANDriver()
        let lines = try driver.openSequence(bitrate: 250_000).map { String(decoding: $0, as: UTF8.self) }
        XCTAssertEqual(lines, ["C\r", "S5\r", "L\r"])
        XCTAssertEqual(driver.mode, .listenOnly)
    }

    func testUnsupportedBitrateIsRejected() {
        XCTAssertThrowsError(try SLCANDriver().openSequence(bitrate: 33_333))
    }

    func testParsesExtendedFrameSplitAcrossReads() throws {
        let driver = SLCANDriver()
        XCTAssertTrue(driver.ingest(Array("T0CF00400".utf8)).isEmpty)
        let result = driver.ingest(Array("81122334455667788\r".utf8))
        XCTAssertEqual(result.count, 1)
        let frame = try result[0].get()
        XCTAssertEqual(frame.identifier, 0x0CF00400)
        XCTAssertTrue(frame.isExtended)
        XCTAssertEqual(frame.data, [0x11, 0x22, 0x33, 0x44, 0x55, 0x66, 0x77, 0x88])
    }

    func testMalformedAndUnsupportedLinesAreReportedNotDropped() {
        let driver = SLCANDriver()
        let results = driver.ingest(Array("t1232AA\rr1230\r\r".utf8))
        XCTAssertEqual(results.count, 2)
        guard case .failure = results[0], case .failure = results[1] else { return XCTFail("expected failures") }
    }

    func testOverflowWithoutTerminatorIsReported() {
        let results = SLCANDriver().ingest(Array(repeating: UInt8(ascii: "T"), count: 80))
        XCTAssertEqual(results.count, 1)
        guard case .failure = results[0] else { return XCTFail("expected failure") }
    }

    func testTransmitRequiresExplicitArm() throws {
        let driver = SLCANDriver()
        let frame = try CANFrame(identifier: 0x18EAFF00, isExtended: true, data: [0xEC, 0xFE, 0x00])
        XCTAssertThrowsError(try driver.encodeTransmit(frame)) { XCTAssertEqual($0 as? AdapterDriverError, .transmitNotAllowed) }
        driver.armTransmit(true)
        XCTAssertEqual(String(decoding: try driver.encodeTransmit(frame), as: UTF8.self), "T18EAFF003ECFE00\r")
    }

    func testFrameValidation() {
        XCTAssertThrowsError(try CANFrame(identifier: 0x800, isExtended: false, data: []))
        XCTAssertThrowsError(try CANFrame(identifier: 1, isExtended: true, data: Array(repeating: 0, count: 9)))
    }

    func testBellErrorReplyDoesNotCorruptNextFrame() throws {
        let driver = SLCANDriver()
        let results = driver.ingest(Array("\u{07}t1232AABB\r".utf8))
        XCTAssertEqual(results.count, 2)
        guard case .failure = results[0] else { return XCTFail("BEL should be reported as an error") }
        let frame = try results[1].get()
        XCTAssertEqual(frame.identifier, 0x123)
        XCTAssertEqual(frame.data, [0xAA, 0xBB])
    }
}
