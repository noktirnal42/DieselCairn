import XCTest
@testable import iScanCore

final class ISOTPTransportTests: XCTestCase {
    func testSingleFrameRoundTrip() throws {
        var receiver = ISOTPReceiver()
        let (event, flowControl) = try receiver.consume([0x04, 0x27, 0x01, 0xAA, 0xBB, 0, 0, 0])
        XCTAssertEqual(event, .completed(payload: [0x27, 0x01, 0xAA, 0xBB]))
        XCTAssertNil(flowControl)
    }

    func testZeroLengthSingleFrameIsNotACrash() throws {
        var receiver = ISOTPReceiver()
        let (event, flowControl) = try receiver.consume([0x00, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(event, .completed(payload: []))
        XCTAssertNil(flowControl)
    }

    func testMultiFrameRequestSegmentsAndReassembles() throws {
        let payload = Array(UInt8(1)...UInt8(10))
        var sender = ISOTPSender()
        let firstFrame = try sender.start(payload: payload)
        XCTAssertEqual(firstFrame[0] & 0xF0, 0x10)
        XCTAssertEqual(firstFrame[1], 10)
        XCTAssertTrue(sender.hasPending)

        var receiver = ISOTPReceiver()
        let (firstEvent, flowControl) = try receiver.consume(firstFrame)
        XCTAssertEqual(firstEvent, .inProgress)
        let fc = try XCTUnwrap(flowControl)
        XCTAssertEqual(fc.status, .continueToSend)

        let consecutiveFrames = try sender.resume(flowControl: fc)
        XCTAssertEqual(consecutiveFrames.count, 1)
        XCTAssertFalse(sender.hasPending)

        let (secondEvent, secondFlowControl) = try receiver.consume(consecutiveFrames[0])
        XCTAssertEqual(secondEvent, .completed(payload: payload))
        XCTAssertNil(secondFlowControl)
    }

    func testSenderHonorsBlockSize() throws {
        let payload = Array(repeating: UInt8(0x5A), count: 30)
        var sender = ISOTPSender()
        _ = try sender.start(payload: payload)

        let firstBlock = try sender.resume(flowControl: ISOTPFlowControl(status: .continueToSend, blockSize: 2))
        XCTAssertEqual(firstBlock.count, 2)
        XCTAssertTrue(sender.hasPending)

        let secondBlock = try sender.resume(flowControl: ISOTPFlowControl(status: .continueToSend, blockSize: 2))
        XCTAssertEqual(secondBlock.count, 2)
        XCTAssertFalse(sender.hasPending)
    }

    func testSequenceMismatchDropsTheTransfer() throws {
        var receiver = ISOTPReceiver()
        let firstFrame: [UInt8] = [0x10, 0x0A, 1, 2, 3, 4, 5, 6]
        _ = try receiver.consume(firstFrame)
        XCTAssertThrowsError(try receiver.consume([0x22, 7, 8, 9, 10, 0, 0, 0])) { error in
            XCTAssertEqual(error as? ISOTPError, .sequenceMismatch(expected: 1, received: 2))
        }
    }

    func testFlowControlOverflowAbortsSender() throws {
        var sender = ISOTPSender()
        _ = try sender.start(payload: Array(repeating: 0x11, count: 20))
        XCTAssertThrowsError(try sender.resume(flowControl: ISOTPFlowControl(status: .overflow))) { error in
            XCTAssertEqual(error as? ISOTPError, .overflow)
        }
        XCTAssertFalse(sender.hasPending)
    }
}
