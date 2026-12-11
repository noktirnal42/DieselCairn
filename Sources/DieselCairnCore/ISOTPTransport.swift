import Foundation

/// ISO 15765-2 (ISO-TP) segmentation over an 8-byte, zero-padded CAN payload. Carrier-independent:
/// the caller supplies raw CAN data bytes regardless of whether they arrived on an 11-bit CAN
/// identifier or inside a J1939 PGN (0x00DA00, per the RE notes on the vendor UDS-over-J1939 path).
///
/// This is a clean-room implementation of the public ISO 15765-2 standard: PCI framing, flow
/// control (FS/BS/STmin), and the UDS-level retry rules (NRC 0x78 "response pending", NRC 0x21
/// "busy, repeat request") observed in the NED/SDS reverse-engineering notes. No vendor code or
/// vendor-specific constants are copied.
public enum ISOTPError: Error, LocalizedError, Equatable {
    case shortFrame
    case unsupportedEscapeSequence
    case sequenceMismatch(expected: UInt8, received: UInt8)
    case overflow
    case notInProgress

    public var errorDescription: String? {
        switch self {
        case .shortFrame: "ISO-TP frame payload must be exactly 8 bytes."
        case .unsupportedEscapeSequence: "First-frame lengths at or above 4096 bytes (the FF escape sequence) are not yet supported."
        case .sequenceMismatch(let expected, let received): "ISO-TP consecutive-frame sequence mismatch: expected \(expected), received \(received)."
        case .overflow: "ISO-TP flow control reported overflow/abort."
        case .notInProgress: "Received a consecutive or flow-control frame with no first frame in progress."
        }
    }
}

/// What to send back to the sender after processing an incoming frame, when anything is needed.
public struct ISOTPFlowControl: Equatable, Sendable {
    public enum Status: UInt8, Equatable, Sendable { case continueToSend = 0, wait = 1, overflow = 2 }
    public let status: Status
    public let blockSize: UInt8
    public let separationTimeMillis: UInt8

    public init(status: Status, blockSize: UInt8 = 0, separationTimeMillis: UInt8 = 0) {
        self.status = status
        self.blockSize = blockSize
        self.separationTimeMillis = separationTimeMillis
    }

    /// The 8-byte, zero-padded CAN payload for this flow-control frame.
    public var bytes: [UInt8] {
        var out: [UInt8] = [0x30 | status.rawValue, blockSize, separationTimeMillis]
        out.append(contentsOf: repeatElement(0, count: 8 - out.count))
        return out
    }
}

/// Reassembles a single ISO-TP message (single frame, or first frame + consecutive frames).
/// One instance handles one in-flight transfer; keep one per sender if several can be active.
public struct ISOTPReceiver: Sendable {
    public enum Event: Equatable, Sendable {
        case completed(payload: [UInt8])
        case inProgress
    }

    private enum State: Sendable {
        case idle
        case receiving(totalLength: Int, nextSequence: UInt8, payload: [UInt8])
    }

    private var state: State = .idle
    /// Block size to request in the flow-control frame sent after the first frame (0 = send all remaining in one go).
    public let blockSize: UInt8
    public let separationTimeMillis: UInt8

    public init(blockSize: UInt8 = 0, separationTimeMillis: UInt8 = 0) {
        self.blockSize = blockSize
        self.separationTimeMillis = separationTimeMillis
    }

    public mutating func reset() { state = .idle }

    /// Feed one raw 8-byte CAN payload. Returns the event, and the flow-control frame to send back
    /// (only produced right after a first frame).
    public mutating func consume(_ bytes: [UInt8]) throws -> (Event, ISOTPFlowControl?) {
        guard bytes.count == 8 else { throw ISOTPError.shortFrame }
        let pciType = (bytes[0] & 0xF0) >> 4
        switch pciType {
        case 0x0: // Single frame
            let length = Int(bytes[0] & 0x0F)
            state = .idle
            return (.completed(payload: Array(bytes[1...min(length, 7)])), nil)
        case 0x1: // First frame
            let length12 = (Int(bytes[0] & 0x0F) << 8) | Int(bytes[1])
            guard length12 != 0 else { throw ISOTPError.unsupportedEscapeSequence }
            let payload = Array(bytes[2...7])
            state = .receiving(totalLength: length12, nextSequence: 1, payload: payload)
            let fc = ISOTPFlowControl(status: .continueToSend, blockSize: blockSize, separationTimeMillis: separationTimeMillis)
            return (.inProgress, fc)
        case 0x2: // Consecutive frame
            guard case .receiving(let totalLength, let nextSequence, var payload) = state else {
                throw ISOTPError.notInProgress
            }
            let sequence = bytes[0] & 0x0F
            guard sequence == nextSequence else {
                state = .idle
                throw ISOTPError.sequenceMismatch(expected: nextSequence, received: sequence)
            }
            let remaining = totalLength - payload.count
            payload.append(contentsOf: bytes[1...].prefix(remaining))
            if payload.count >= totalLength {
                state = .idle
                return (.completed(payload: Array(payload.prefix(totalLength))), nil)
            }
            state = .receiving(totalLength: totalLength, nextSequence: (nextSequence + 1) & 0x0F, payload: payload)
            return (.inProgress, nil)
        case 0x3: // Flow control received where we expected to be the receiver: not applicable here.
            throw ISOTPError.notInProgress
        default:
            throw ISOTPError.notInProgress
        }
    }
}

/// Segments an outgoing payload into ISO-TP frames (single frame, or first frame + consecutive
/// frames), honoring flow control received from the peer. Most UDS *requests* are short enough to
/// be a single frame; this also supports the longer ones (e.g. a routine-control payload).
public struct ISOTPSender: Sendable {
    public enum SendError: Error, LocalizedError, Equatable {
        case tooLargeForSupportedEscape
        case notWaitingForFlowControl

        public var errorDescription: String? {
            switch self {
            case .tooLargeForSupportedEscape: "Payloads of 4096 bytes or more need the ISO-TP escape sequence, which is not yet supported."
            case .notWaitingForFlowControl: "No consecutive frames are pending; there is nothing to resume."
            }
        }
    }

    private struct Pending: Sendable {
        let remaining: ArraySlice<UInt8>
        var nextSequence: UInt8
        var blockSize: UInt8
        var sentSinceFlowControl: UInt8 = 0
    }

    private var pending: Pending?

    public init() {}

    /// Builds the first frame(s) to send for `payload`. Returns just the single frame if it fits in
    /// 7 bytes, or the first frame plus every consecutive frame allowed before the next flow
    /// control is needed (callers without a prior flow-control exchange should send only the first
    /// frame and wait for `.continueToSend` before calling `resume`).
    public mutating func start(payload: [UInt8]) throws -> [UInt8] {
        if payload.count <= 7 {
            pending = nil
            var frame: [UInt8] = [UInt8(payload.count)]
            frame.append(contentsOf: payload)
            frame.append(contentsOf: repeatElement(0, count: 8 - frame.count))
            return frame
        }
        guard payload.count < 4096 else { throw SendError.tooLargeForSupportedEscape }
        var frame: [UInt8] = [0x10 | UInt8((payload.count >> 8) & 0x0F), UInt8(payload.count & 0xFF)]
        frame.append(contentsOf: payload.prefix(6))
        pending = Pending(remaining: payload.dropFirst(6), nextSequence: 1, blockSize: 0)
        return frame
    }

    /// Call when a flow-control frame is received, to get the consecutive frames to send next
    /// (up to the block size the peer requested; 0 means send everything remaining).
    public mutating func resume(flowControl: ISOTPFlowControl) throws -> [[UInt8]] {
        guard var state = pending else { throw SendError.notWaitingForFlowControl }
        if flowControl.status == .overflow { pending = nil; throw ISOTPError.overflow }
        if flowControl.status == .wait { return [] }
        var frames: [[UInt8]] = []
        var sent: UInt8 = 0
        var remaining = state.remaining
        while !remaining.isEmpty, flowControl.blockSize == 0 || sent < flowControl.blockSize {
            var frame: [UInt8] = [0x20 | (state.nextSequence & 0x0F)]
            frame.append(contentsOf: remaining.prefix(7))
            remaining = remaining.dropFirst(min(7, remaining.count))
            frame.append(contentsOf: repeatElement(0, count: 8 - frame.count))
            frames.append(frame)
            state.nextSequence = (state.nextSequence + 1) & 0x0F
            sent += 1
        }
        if remaining.isEmpty {
            pending = nil
        } else {
            state = Pending(remaining: remaining, nextSequence: state.nextSequence, blockSize: flowControl.blockSize)
            pending = state
        }
        return frames
    }
}

/// UDS-level negative response code handling, as observed in the NED/SDS notes: 0x78 means the
/// server is still working and the client should keep waiting (reset its timeout), 0x21 means the
/// server is busy and the client should repeat the request. These are standard ISO 14229 NRCs, not
/// vendor-specific.
public enum UDSNegativeResponseAction: Equatable, Sendable {
    case keepWaiting
    case repeatRequest
    case failed(code: UInt8)

    public init(negativeResponseCode: UInt8) {
        switch negativeResponseCode {
        case 0x78: self = .keepWaiting
        case 0x21: self = .repeatRequest
        default: self = .failed(code: negativeResponseCode)
        }
    }
}

/// A parsed UDS response, positive or negative, matched against the service ID that was requested.
public enum UDSResponse: Equatable, Sendable {
    case positive(serviceID: UInt8, payload: [UInt8])
    case negative(serviceID: UInt8, action: UDSNegativeResponseAction)
    case mismatch

    /// `payload` is the UDS payload after ISO-TP reassembly (first byte is the response SID or 0x7F).
    public init(requestedServiceID: UInt8, payload: [UInt8]) {
        guard let first = payload.first else { self = .mismatch; return }
        if first == 0x7F {
            guard payload.count >= 3, payload[1] == requestedServiceID else { self = .mismatch; return }
            self = .negative(serviceID: requestedServiceID, action: UDSNegativeResponseAction(negativeResponseCode: payload[2]))
        } else if first == requestedServiceID + 0x40 {
            self = .positive(serviceID: requestedServiceID, payload: Array(payload.dropFirst()))
        } else {
            self = .mismatch
        }
    }
}

/// The TesterPresent keep-alive (`3E 80`, suppress-positive-response bit set), sent on an idle UDS
/// session roughly every 2 seconds per the vendor's observed cadence, to prevent the ECU's session
/// timeout from closing a diagnostic session mid-sequence.
public let udsTesterPresentSuppressResponse: [UInt8] = [0x3E, 0x80]
public let udsDefaultResponseTimeoutMillis: Int = 1_000
public let udsTesterPresentIntervalMillis: Int = 2_000
