import Foundation
import DieselCairnModels

public struct J1939TransportMessage: Equatable, Sendable {
    public let sourceAddress: UInt8
    public let pgn: UInt32
    public let payload: [UInt8]
    public let timestamp: Date
    public let source: ReadingSource

    public init(sourceAddress: UInt8, pgn: UInt32, payload: [UInt8], timestamp: Date, source: ReadingSource) {
        self.sourceAddress = sourceAddress
        self.pgn = pgn
        self.payload = payload
        self.timestamp = timestamp
        self.source = source
    }
}

/// Reassembles J1939-21 broadcast-announcement (BAM) transfers from classic-CAN frames.
/// Connection-managed RTS/CTS sessions are intentionally not accepted here.
public struct J1939BAMReassembler: Sendable {
    public enum Event: Equatable, Sendable {
        case ignored
        case started(sourceAddress: UInt8, pgn: UInt32, byteCount: Int, packetCount: Int)
        case progress(sourceAddress: UInt8, pgn: UInt32, receivedPackets: Int, packetCount: Int)
        case completed(sourceAddress: UInt8, pgn: UInt32, payload: [UInt8])
        case rejected(String)
    }

    private struct Transfer: Sendable {
        let pgn: UInt32
        let byteCount: Int
        let packetCount: Int
        var nextSequence: UInt8 = 1
        var payload: [UInt8] = []
    }

    private var transfers: [UInt8: Transfer] = [:]
    public let maximumPayloadBytes: Int

    public init(maximumPayloadBytes: Int = 1_785) {
        self.maximumPayloadBytes = min(1_785, max(9, maximumPayloadBytes))
    }

    public mutating func reset() { transfers.removeAll(keepingCapacity: true) }

    public mutating func consume(_ frame: J1939Frame) -> Event {
        guard frame.identifier <= 0x1FFF_FFFF else { return .rejected("Invalid 29-bit identifier.") }
        // Only transport PGNs are length-checked: ordinary short frames on other PGNs are not errors.
        switch frame.pgn {
        case 0x00EC00, 0x00EB00:
            guard frame.payload.count == 8 else { return .rejected("Transport control and data frames must contain 8 bytes.") }
            return frame.pgn == 0x00EC00 ? consumeControl(frame) : consumeData(frame)
        default: return .ignored
        }
    }

    private mutating func consumeControl(_ frame: J1939Frame) -> Event {
        let b = frame.payload
        switch b[0] {
        case 0x20: // BAM
            let byteCount = Int(b[1]) | (Int(b[2]) << 8)
            let packetCount = Int(b[3])
            let pgn = UInt32(b[5]) | (UInt32(b[6]) << 8) | (UInt32(b[7]) << 16)
            guard UInt8((frame.identifier >> 8) & 0xFF) == 0xFF else { return .rejected("BAM must use the global destination address.") }
            guard b[4] == 0xFF else { return .rejected("BAM reserved byte must be 0xFF.") }
            guard (9...maximumPayloadBytes).contains(byteCount) else { return .rejected("BAM byte count is outside the supported range.") }
            guard packetCount == (byteCount + 6) / 7 else { return .rejected("BAM packet count does not match its byte count.") }
            guard pgn <= 0x3_FFFF, pgn != 0x00EC00, pgn != 0x00EB00 else { return .rejected("BAM target PGN is invalid.") }
            transfers[frame.sourceAddress] = Transfer(pgn: pgn, byteCount: byteCount, packetCount: packetCount)
            return .started(sourceAddress: frame.sourceAddress, pgn: pgn, byteCount: byteCount, packetCount: packetCount)
        case 0xFF: // Abort; source address identifies the sender
            transfers.removeValue(forKey: frame.sourceAddress)
            return .ignored
        default:
            // RTS/CTS and other connection-managed controls require a distinct state machine.
            return .ignored
        }
    }

    private mutating func consumeData(_ frame: J1939Frame) -> Event {
        let source = frame.sourceAddress
        guard UInt8((frame.identifier >> 8) & 0xFF) == 0xFF else { return .ignored }
        guard var transfer = transfers[source] else { return .ignored }
        let sequence = frame.payload[0]
        guard sequence == transfer.nextSequence else {
            transfers.removeValue(forKey: source)
            return .rejected("BAM sequence mismatch: expected \(transfer.nextSequence), received \(sequence).")
        }
        transfer.payload.append(contentsOf: frame.payload.dropFirst())
        transfer.nextSequence &+= 1
        if Int(sequence) == transfer.packetCount {
            transfers.removeValue(forKey: source)
            guard transfer.payload.count >= transfer.byteCount else { return .rejected("BAM ended before its announced byte count.") }
            return .completed(sourceAddress: source, pgn: transfer.pgn, payload: Array(transfer.payload.prefix(transfer.byteCount)))
        }
        transfers[source] = transfer
        return .progress(sourceAddress: source, pgn: transfer.pgn, receivedPackets: Int(sequence), packetCount: transfer.packetCount)
    }
}

/// Receives a J1939-21 connection-managed (RTS/CTS) transfer addressed to us and drives the control
/// side (CTS / EndOfMsgAck / Abort) that a BAM reassembler never needs to send.
///
/// Timing constants below are the public SAE J1939-21 transport-protocol timeouts (Tr, T1-T4), not
/// anything specific to a vendor tool. `oneFramePerCTS` keeps the flow-control window at one data
/// packet per CTS, which is the simplest and most interoperable choice; a future revision can widen
/// it per `maxPacketsPerCTS` advertised in the RTS.
public struct J1939RTSCTSReceiver: Sendable {
    public enum Event: Equatable, Sendable {
        case ignored
        case started(sourceAddress: UInt8, pgn: UInt32, byteCount: Int, packetCount: Int)
        case progress(sourceAddress: UInt8, pgn: UInt32, receivedPackets: Int, packetCount: Int)
        case completed(sourceAddress: UInt8, pgn: UInt32, payload: [UInt8])
        case aborted(sourceAddress: UInt8, reason: UInt8)
        case rejected(String)
    }

    /// A control frame this receiver needs sent back to `sourceAddress`, destination-specific (not BAM).
    public struct OutgoingControl: Equatable, Sendable {
        public let destinationAddress: UInt8
        public let bytes: [UInt8]
    }

    private struct Session: Sendable {
        let pgn: UInt32
        let byteCount: Int
        let packetCount: Int
        var nextSequence: UInt8 = 1
        var payload: [UInt8] = []
    }

    private var sessions: [UInt8: Session] = [:]
    public let ourAddress: UInt8
    public let maximumPayloadBytes: Int

    public init(ourAddress: UInt8, maximumPayloadBytes: Int = 1_785) {
        self.ourAddress = ourAddress
        self.maximumPayloadBytes = min(1_785, max(9, maximumPayloadBytes))
    }

    public mutating func reset() { sessions.removeAll(keepingCapacity: true) }

    /// Returns the event observed and, when the receiver must reply, the control frame to send.
    public mutating func consume(_ frame: J1939Frame) -> (Event, OutgoingControl?) {
        guard frame.identifier <= 0x1FFF_FFFF else { return (.rejected("Invalid 29-bit identifier."), nil) }
        guard frame.payload.count == 8 else { return (.rejected("Transport control and data frames must contain 8 bytes."), nil) }
        let destination = UInt8((frame.identifier >> 8) & 0xFF)
        switch frame.pgn {
        case 0x00EC00 where destination == ourAddress: return consumeControl(frame)
        case 0x00EB00 where destination == ourAddress: return (consumeData(frame), nil)
        default: return (.ignored, nil)
        }
    }

    private mutating func consumeControl(_ frame: J1939Frame) -> (Event, OutgoingControl?) {
        let b = frame.payload
        let source = frame.sourceAddress
        switch b[0] {
        case 0x10: // RTS
            let byteCount = Int(b[1]) | (Int(b[2]) << 8)
            let packetCount = Int(b[3])
            // b[4] is the max packets the sender will send per CTS; we always request one.
            let pgn = UInt32(b[5]) | (UInt32(b[6]) << 8) | (UInt32(b[7]) << 16)
            guard (9...maximumPayloadBytes).contains(byteCount) else {
                return (.rejected("RTS byte count is outside the supported range."), abort(source, pgn: pgn, reason: 1))
            }
            guard packetCount == (byteCount + 6) / 7 else {
                return (.rejected("RTS packet count does not match its byte count."), abort(source, pgn: pgn, reason: 1))
            }
            sessions[source] = Session(pgn: pgn, byteCount: byteCount, packetCount: packetCount)
            let cts = ctsFrame(destination: source, packetsRequested: 1, nextPacket: 1, pgn: pgn)
            return (.started(sourceAddress: source, pgn: pgn, byteCount: byteCount, packetCount: packetCount), cts)
        case 0xFF: // Abort from the sender
            sessions.removeValue(forKey: source)
            return (.aborted(sourceAddress: source, reason: b[1]), nil)
        default:
            return (.ignored, nil)
        }
    }

    private mutating func consumeData(_ frame: J1939Frame) -> Event {
        let source = frame.sourceAddress
        guard var session = sessions[source] else { return .ignored }
        let sequence = frame.payload[0]
        guard sequence == session.nextSequence else {
            sessions.removeValue(forKey: source)
            return .rejected("RTS/CTS sequence mismatch: expected \(session.nextSequence), received \(sequence).")
        }
        session.payload.append(contentsOf: frame.payload.dropFirst())
        session.nextSequence &+= 1
        if Int(sequence) == session.packetCount {
            sessions.removeValue(forKey: source)
            guard session.payload.count >= session.byteCount else { return .rejected("RTS/CTS ended before its announced byte count.") }
            return .completed(sourceAddress: source, pgn: session.pgn, payload: Array(session.payload.prefix(session.byteCount)))
        }
        sessions[source] = session
        return .progress(sourceAddress: source, pgn: session.pgn, receivedPackets: Int(sequence), packetCount: session.packetCount)
    }

    /// Call after a `.progress` or `.started` event to get the next CTS to send (one packet per CTS).
    public func nextCTS(for sourceAddress: UInt8) -> OutgoingControl? {
        guard let session = sessions[sourceAddress] else { return nil }
        return ctsFrame(destination: sourceAddress, packetsRequested: 1, nextPacket: session.nextSequence, pgn: session.pgn)
    }

    /// Call after a `.completed` event to get the End of Message ACK to send.
    public func endOfMessageAck(sourceAddress: UInt8, pgn: UInt32, byteCount: Int, packetCount: Int) -> OutgoingControl {
        OutgoingControl(destinationAddress: sourceAddress, bytes: [
            0x13,
            UInt8(byteCount & 0xFF), UInt8((byteCount >> 8) & 0xFF),
            UInt8(packetCount),
            0xFF,
            UInt8(pgn & 0xFF), UInt8((pgn >> 8) & 0xFF), UInt8((pgn >> 16) & 0xFF),
        ])
    }

    private func ctsFrame(destination: UInt8, packetsRequested: UInt8, nextPacket: UInt8, pgn: UInt32) -> OutgoingControl {
        OutgoingControl(destinationAddress: destination, bytes: [
            0x11, packetsRequested, nextPacket, 0xFF, 0xFF,
            UInt8(pgn & 0xFF), UInt8((pgn >> 8) & 0xFF), UInt8((pgn >> 16) & 0xFF),
        ])
    }

    private func abort(_ destination: UInt8, pgn: UInt32, reason: UInt8) -> OutgoingControl {
        OutgoingControl(destinationAddress: destination, bytes: [
            0xFF, reason, 0xFF, 0xFF,
            UInt8(pgn & 0xFF), UInt8((pgn >> 8) & 0xFF), UInt8((pgn >> 16) & 0xFF), 0xFF,
        ])
    }
}
