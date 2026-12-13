import XCTest
@testable import DieselCairnCore

final class ISOTPTransportTests: XCTestCase {
    // MARK: Receiver

    func testSingleFrameCompletesImmediately() throws {
        var receiver = ISOTPReceiver()
        let (event, fc) = try receiver.consume([0x03, 0x22, 0xF1, 0x90, 0, 0, 0, 0])
        XCTAssertEqual(event, .completed(payload: [0x22, 0xF1, 0x90]))
        XCTAssertNil(fc)
    }

    func testZeroLengthSingleFrameIsNotACrash() throws {
        var receiver = ISOTPReceiver()
        let (event, fc) = try receiver.consume([0x00, 0, 0, 0, 0, 0, 0, 0])
        XCTAssertEqual(event, .completed(payload: []))
        XCTAssertNil(fc)
    }

    func testFirstFrameRequestsContinueToSendThenReassemblesConsecutiveFrames() throws {
        var receiver = ISOTPReceiver(blockSize: 0, separationTimeMillis: 10)
        // Total length 16: FF carries 6 bytes, CF1 carries 7, CF2 carries the remaining 3.
        let (started, fc) = try receiver.consume([0x10, 16, 0x62, 0xF1, 0x90, 1, 2, 3])
        XCTAssertEqual(started, .inProgress)
        XCTAssertEqual(fc, ISOTPFlowControl(status: .continueToSend, blockSize: 0, separationTimeMillis: 10))
        XCTAssertEqual(fc?.bytes, [0x30, 0, 10, 0, 0, 0, 0, 0])

        let (progress, fc2) = try receiver.consume([0x21, 4, 5, 6, 7, 8, 9, 10])
        XCTAssertEqual(progress, .inProgress)
        XCTAssertNil(fc2)

        let (done, fc3) = try receiver.consume([0x22, 11, 12, 13, 0, 0, 0, 0])
        XCTAssertEqual(done, .completed(payload: [0x62, 0xF1, 0x90, 1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12, 13]))
        XCTAssertNil(fc3)
    }

    func testConsecutiveFrameSequenceMismatchResetsAndThrows() throws {
        var receiver = ISOTPReceiver()
        _ = try receiver.consume([0x10, 0x0A, 0x62, 0xF1, 0x90, 1, 2, 3])
        XCTAssertThrowsError(try receiver.consume([0x23, 4, 5, 6, 7, 0, 0, 0])) {
            XCTAssertEqual($0 as? ISOTPError, .sequenceMismatch(expected: 1, received: 3))
        }
        // After the mismatch the session is dropped; another consecutive frame is now unexpected.
        XCTAssertThrowsError(try receiver.consume([0x21, 4, 5, 6, 7, 0, 0, 0])) {
            XCTAssertEqual($0 as? ISOTPError, .notInProgress)
        }
    }

    func testConsecutiveFrameWithNoFirstFrameThrows() {
        var receiver = ISOTPReceiver()
        XCTAssertThrowsError(try receiver.consume([0x21, 1, 2, 3, 4, 5, 6, 7])) {
            XCTAssertEqual($0 as? ISOTPError, .notInProgress)
        }
    }

    func testShortFrameThrows() {
        var receiver = ISOTPReceiver()
        XCTAssertThrowsError(try receiver.consume([0x03, 0x22])) {
            XCTAssertEqual($0 as? ISOTPError, .shortFrame)
        }
    }

    func testEscapeSequenceLengthIsRejectedAsUnsupported() {
        var receiver = ISOTPReceiver()
        XCTAssertThrowsError(try receiver.consume([0x10, 0x00, 0, 0, 0, 0, 0, 0])) {
            XCTAssertEqual($0 as? ISOTPError, .unsupportedEscapeSequence)
        }
    }

    // MARK: Sender

    func testStartBuildsSingleFrameWhenPayloadFits() throws {
        var sender = ISOTPSender()
        let frame = try sender.start(payload: [0x22, 0xF1, 0x90])
        XCTAssertEqual(frame, [0x03, 0x22, 0xF1, 0x90, 0, 0, 0, 0])
    }

    func testStartBuildsFirstFrameAndResumeSendsConsecutiveFramesWithinBlockSize() throws {
        var sender = ISOTPSender()
        let payload: [UInt8] = Array(1...12)
        let first = try sender.start(payload: payload)
        XCTAssertEqual(first, [0x10, 12, 1, 2, 3, 4, 5, 6])

        let frames = try sender.resume(flowControl: ISOTPFlowControl(status: .continueToSend, blockSize: 0, separationTimeMillis: 0))
        XCTAssertEqual(frames, [[0x21, 7, 8, 9, 10, 11, 12, 0]])
    }

    func testResumeHonorsBlockSizeAndWaitsForNextFlowControl() throws {
        var sender = ISOTPSender()
        let payload: [UInt8] = Array(1...20)
        _ = try sender.start(payload: payload)

        let firstBatch = try sender.resume(flowControl: ISOTPFlowControl(status: .continueToSend, blockSize: 1, separationTimeMillis: 0))
        XCTAssertEqual(firstBatch, [[0x21, 7, 8, 9, 10, 11, 12, 13]])

        let secondBatch = try sender.resume(flowControl: ISOTPFlowControl(status: .continueToSend, blockSize: 1, separationTimeMillis: 0))
        XCTAssertEqual(secondBatch, [[0x22, 14, 15, 16, 17, 18, 19, 20]])
    }

    func testResumeWaitStatusProducesNoFrames() throws {
        var sender = ISOTPSender()
        _ = try sender.start(payload: Array(1...12))
        let frames = try sender.resume(flowControl: ISOTPFlowControl(status: .wait))
        XCTAssertEqual(frames, [])
    }

    func testResumeOverflowThrowsAndClearsSession() throws {
        var sender = ISOTPSender()
        _ = try sender.start(payload: Array(1...12))
        XCTAssertThrowsError(try sender.resume(flowControl: ISOTPFlowControl(status: .overflow))) {
            XCTAssertEqual($0 as? ISOTPError, .overflow)
        }
        XCTAssertThrowsError(try sender.resume(flowControl: ISOTPFlowControl(status: .continueToSend))) {
            XCTAssertEqual($0 as? ISOTPSender.SendError, .notWaitingForFlowControl)
        }
    }

    func testResumeWithoutStartThrows() {
        var sender = ISOTPSender()
        XCTAssertThrowsError(try sender.resume(flowControl: ISOTPFlowControl(status: .continueToSend))) {
            XCTAssertEqual($0 as? ISOTPSender.SendError, .notWaitingForFlowControl)
        }
    }

    // MARK: UDS response parsing

    func testParsesPositiveResponse() {
        let response = UDSResponse(requestedServiceID: 0x22, payload: [0x62, 0xF1, 0x90, 1, 2])
        XCTAssertEqual(response, .positive(serviceID: 0x22, payload: [0xF1, 0x90, 1, 2]))
    }

    func testParsesNegativeResponseKeepWaiting() {
        let response = UDSResponse(requestedServiceID: 0x22, payload: [0x7F, 0x22, 0x78])
        XCTAssertEqual(response, .negative(serviceID: 0x22, action: .keepWaiting))
    }

    func testParsesNegativeResponseRepeatRequest() {
        let response = UDSResponse(requestedServiceID: 0x2E, payload: [0x7F, 0x2E, 0x21])
        XCTAssertEqual(response, .negative(serviceID: 0x2E, action: .repeatRequest))
    }

    func testParsesNegativeResponseOtherCodeAsFailed() {
        let response = UDSResponse(requestedServiceID: 0x2E, payload: [0x7F, 0x2E, 0x33])
        XCTAssertEqual(response, .negative(serviceID: 0x2E, action: .failed(code: 0x33)))
    }

    func testMismatchedServiceIDOrEmptyPayloadIsMismatch() {
        XCTAssertEqual(UDSResponse(requestedServiceID: 0x22, payload: [0x6A, 1, 2]), .mismatch)
        XCTAssertEqual(UDSResponse(requestedServiceID: 0x22, payload: [0x7F, 0x2E, 0x78]), .mismatch)
        XCTAssertEqual(UDSResponse(requestedServiceID: 0x22, payload: []), .mismatch)
    }

    func testTesterPresentConstants() {
        XCTAssertEqual(udsTesterPresentSuppressResponse, [0x3E, 0x80])
        XCTAssertEqual(udsDefaultResponseTimeoutMillis, 1_000)
        XCTAssertEqual(udsTesterPresentIntervalMillis, 2_000)
    }
}
