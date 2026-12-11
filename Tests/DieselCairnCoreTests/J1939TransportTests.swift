import XCTest
@testable import DieselCairnCore
import DieselCairnModels

final class J1939TransportTests: XCTestCase {
    func testReassemblesBAMAndTrimsFinalPacketPadding() {
        var reassembler = J1939BAMReassembler()
        let source: UInt8 = 0x80
        let payload = Array(UInt8(1)...UInt8(9))
        let control = frame(pgn: 0x00ECFF, source: source, bytes: [0x20, 9, 0, 2, 0xFF, 0xCA, 0xFE, 0])

        XCTAssertEqual(reassembler.consume(control), .started(sourceAddress: source, pgn: 0x00FECA, byteCount: 9, packetCount: 2))
        XCTAssertEqual(reassembler.consume(frame(pgn: 0x00EBFF, source: source, bytes: [1] + Array(payload[0..<7]))),
                       .progress(sourceAddress: source, pgn: 0x00FECA, receivedPackets: 1, packetCount: 2))
        XCTAssertEqual(reassembler.consume(frame(pgn: 0x00EBFF, source: source, bytes: [2, payload[7], payload[8], 0xFF, 0xFF, 0xFF, 0xFF, 0xFF])),
                       .completed(sourceAddress: source, pgn: 0x00FECA, payload: payload))
    }

    func testRejectsSequenceMismatchAndDropsTransfer() {
        var reassembler = J1939BAMReassembler()
        _ = reassembler.consume(frame(pgn: 0x00ECFF, source: 0x80, bytes: [0x20, 9, 0, 2, 0xFF, 0xCA, 0xFE, 0]))
        guard case .rejected(let message) = reassembler.consume(frame(pgn: 0x00EBFF, source: 0x80, bytes: [2, 1, 2, 3, 4, 5, 6, 7])) else {
            return XCTFail("Expected sequence error")
        }
        XCTAssertTrue(message.contains("expected 1"))
        XCTAssertEqual(reassembler.consume(frame(pgn: 0x00EBFF, source: 0x80, bytes: [1, 1, 2, 3, 4, 5, 6, 7])), .ignored)
    }

    func testRejectsInconsistentPacketCountAndNonGlobalBAM() {
        var reassembler = J1939BAMReassembler()
        guard case .rejected = reassembler.consume(frame(pgn: 0x00ECFF, source: 0x80, bytes: [0x20, 9, 0, 1, 0xFF, 0xCA, 0xFE, 0])) else {
            return XCTFail("Expected packet-count rejection")
        }
        guard case .rejected = reassembler.consume(frame(pgn: 0x00EC00, source: 0x80, bytes: [0x20, 9, 0, 2, 0xFF, 0xCA, 0xFE, 0])) else {
            return XCTFail("Expected non-global BAM rejection")
        }
    }

    private func frame(pgn: UInt32, source: UInt8, bytes: [UInt8]) -> J1939Frame {
        // PDU1 transport PGNs carry destination in PS; BAM uses global address FF.
        let identifier = (UInt32(3) << 26) | (pgn << 8) | UInt32(source)
        return J1939Frame(identifier: identifier, payload: bytes)
    }
}

final class J1939RTSCTSReceiverTests: XCTestCase {
    func testRTSStartsSessionAndRequestsOnePacketPerCTS() {
        var receiver = J1939RTSCTSReceiver(ourAddress: 0x00)
        let source: UInt8 = 0x80
        let rts = destFrame(pgn: 0x00EC00, source: source, destination: 0x00, bytes: [0x10, 9, 0, 2, 1, 0xCA, 0xFE, 0])

        let (event, cts) = receiver.consume(rts)
        XCTAssertEqual(event, .started(sourceAddress: source, pgn: 0x00FECA, byteCount: 9, packetCount: 2))
        XCTAssertEqual(cts, J1939RTSCTSReceiver.OutgoingControl(destinationAddress: source, bytes: [0x11, 1, 1, 0xFF, 0xFF, 0xCA, 0xFE, 0]))
    }

    func testReassemblesDataAndProducesEndOfMessageAck() {
        var receiver = J1939RTSCTSReceiver(ourAddress: 0x00)
        let source: UInt8 = 0x80
        let payload = Array(UInt8(1)...UInt8(9))
        _ = receiver.consume(destFrame(pgn: 0x00EC00, source: source, destination: 0x00, bytes: [0x10, 9, 0, 2, 1, 0xCA, 0xFE, 0]))

        let (progress, cts2) = receiver.consume(dataFrame(source: source, destination: 0x00, bytes: [1] + Array(payload[0..<7])))
        XCTAssertEqual(progress, .progress(sourceAddress: source, pgn: 0x00FECA, receivedPackets: 1, packetCount: 2))
        XCTAssertEqual(cts2, nil) // data frames don't carry a reply directly; caller asks nextCTS when it wants one
        XCTAssertEqual(receiver.nextCTS(for: source), J1939RTSCTSReceiver.OutgoingControl(destinationAddress: source, bytes: [0x11, 1, 2, 0xFF, 0xFF, 0xCA, 0xFE, 0]))

        let (completed, _) = receiver.consume(dataFrame(source: source, destination: 0x00, bytes: [2, payload[7], payload[8], 0xFF, 0xFF, 0xFF, 0xFF, 0xFF]))
        XCTAssertEqual(completed, .completed(sourceAddress: source, pgn: 0x00FECA, payload: payload))
        XCTAssertEqual(receiver.endOfMessageAck(sourceAddress: source, pgn: 0x00FECA, byteCount: 9, packetCount: 2),
                       J1939RTSCTSReceiver.OutgoingControl(destinationAddress: source, bytes: [0x13, 9, 0, 2, 0xFF, 0xCA, 0xFE, 0]))
    }

    func testAbortFromSenderEndsSession() {
        var receiver = J1939RTSCTSReceiver(ourAddress: 0x00)
        let source: UInt8 = 0x80
        _ = receiver.consume(destFrame(pgn: 0x00EC00, source: source, destination: 0x00, bytes: [0x10, 9, 0, 2, 1, 0xCA, 0xFE, 0]))
        let (event, _) = receiver.consume(destFrame(pgn: 0x00EC00, source: source, destination: 0x00, bytes: [0xFF, 1, 0xFF, 0xFF, 0xCA, 0xFE, 0, 0]))
        XCTAssertEqual(event, .aborted(sourceAddress: source, reason: 1))
        XCTAssertEqual(receiver.consume(dataFrame(source: source, destination: 0x00, bytes: [1, 1, 2, 3, 4, 5, 6, 7])).0, .ignored)
    }

    func testRejectsInconsistentPacketCountAndSendsAbort() {
        var receiver = J1939RTSCTSReceiver(ourAddress: 0x00)
        let (event, abort) = receiver.consume(destFrame(pgn: 0x00EC00, source: 0x80, destination: 0x00, bytes: [0x10, 9, 0, 1, 1, 0xCA, 0xFE, 0]))
        guard case .rejected = event else { return XCTFail("Expected packet-count rejection") }
        XCTAssertEqual(abort?.bytes.first, 0xFF)
    }

    func testIgnoresTrafficAddressedToAnotherNode() {
        var receiver = J1939RTSCTSReceiver(ourAddress: 0x00)
        let (event, cts) = receiver.consume(destFrame(pgn: 0x00EC00, source: 0x80, destination: 0x17, bytes: [0x10, 9, 0, 2, 1, 0xCA, 0xFE, 0]))
        XCTAssertEqual(event, .ignored)
        XCTAssertNil(cts)
    }

    /// Builds a PDU1 (destination-specific) J1939 identifier: priority 3, the given PDU format byte
    /// (0xEC for TP.CM, 0xEB for TP.DT), the destination in PS, and the source address.
    private func destFrame(pf: UInt8, source: UInt8, destination: UInt8, bytes: [UInt8]) -> J1939Frame {
        let identifier = (UInt32(3) << 26) | (UInt32(pf) << 16) | (UInt32(destination) << 8) | UInt32(source)
        return J1939Frame(identifier: identifier, payload: bytes)
    }

    private func destFrame(pgn: UInt32, source: UInt8, destination: UInt8, bytes: [UInt8]) -> J1939Frame {
        destFrame(pf: 0xEC, source: source, destination: destination, bytes: bytes)
    }

    private func dataFrame(source: UInt8, destination: UInt8, bytes: [UInt8]) -> J1939Frame {
        destFrame(pf: 0xEB, source: source, destination: destination, bytes: bytes)
    }
}
