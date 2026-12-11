import Foundation

/// Physical or logical bus a driver can expose. Mirrors `network` in AdapterProtocol.md.
public enum AdapterNetwork: String, Codable, CaseIterable, Sendable {
    case j1939CAN
    case j1587J1708
    case obd2CAN
}

/// How the adapter is reached from the host.
public enum AdapterLinkKind: String, Codable, CaseIterable, Sendable {
    case usbSerial
    case bluetoothLE
    case bluetoothClassic
    case wifiTCP
    case usbVendorLibrary
    case mock
}

/// Wire dialect a driver speaks. Vendor-neutral: dialects, not brands.
public enum AdapterDialect: String, Codable, CaseIterable, Sendable {
    /// DieselCairn framed binary protocol v1 (`AdapterFrameCodec`).
    case dieselCairnV1
    /// ASCII SLCAN / Lawicel-style commands used by many generic USB-CAN adapters.
    case slcan
    /// ELM327-style AT command set (OBD-II and some J1939 modes).
    case elmAT
    /// Pass-through API (SAE J2534 style) supplied by an adapter vendor library.
    case passThrough
    /// Vendor-class USB protocol used by open "candlelight"-style CAN adapters (gs_usb). Needs a USB host library, not a serial port.
    case gsUSB
    /// Heavy-duty vehicle API (RP1210) supplied by an adapter vendor's Windows driver. Reached through a host bridge, not directly.
    case rp1210
    /// Frames relayed over TCP from a separate gateway host (for example a small Linux board running a SocketCAN bridge).
    case networkGateway
}

/// What an adapter says it can do. Features default to off; nothing is assumed.
public struct AdapterCapabilities: Codable, Equatable, Sendable {
    public var dialect: AdapterDialect
    public var networks: Set<AdapterNetwork>
    public var canReceive: Bool
    public var canTransmit: Bool
    public var supportsExtendedIdentifiers: Bool
    public var supportsHardwareTimestamps: Bool
    /// True only when the adapter itself guarantees J1708 timing (idle qualify, priority, echo/collision).
    public var adapterSideJ1708Timing: Bool
    public var bitrates: [Int]

    public init(dialect: AdapterDialect, networks: Set<AdapterNetwork> = [], canReceive: Bool = false, canTransmit: Bool = false, supportsExtendedIdentifiers: Bool = false, supportsHardwareTimestamps: Bool = false, adapterSideJ1708Timing: Bool = false, bitrates: [Int] = []) {
        self.dialect = dialect
        self.networks = networks
        self.canReceive = canReceive
        self.canTransmit = canTransmit
        self.supportsExtendedIdentifiers = supportsExtendedIdentifiers
        self.supportsHardwareTimestamps = supportsHardwareTimestamps
        self.adapterSideJ1708Timing = adapterSideJ1708Timing
        self.bitrates = bitrates
    }
}

/// Adapter operating mode. Drivers must start in `.listenOnly` and never transmit otherwise.
public enum AdapterMode: String, Codable, Sendable {
    case listenOnly
    case transmitEnabled
}

/// One classic CAN frame as seen at the adapter boundary (transport framing only; no J1939 parsing).
public struct CANFrame: Codable, Equatable, Sendable {
    public let identifier: UInt32
    public let isExtended: Bool
    public let data: [UInt8]
    /// Adapter-supplied timestamp in microseconds when available.
    public let adapterTimestampMicros: UInt32?

    public init(identifier: UInt32, isExtended: Bool, data: [UInt8], adapterTimestampMicros: UInt32? = nil) throws {
        guard data.count <= 8 else { throw AdapterDriverError.invalidFrame }
        guard isExtended ? identifier <= 0x1FFF_FFFF : identifier <= 0x7FF else { throw AdapterDriverError.invalidFrame }
        self.identifier = identifier
        self.isExtended = isExtended
        self.data = data
        self.adapterTimestampMicros = adapterTimestampMicros
    }
}

public enum AdapterDriverError: Error, LocalizedError, Equatable {
    case invalidFrame
    case malformedLine(String)
    case unsupported(String)
    case transmitNotAllowed

    public var errorDescription: String? {
        switch self {
        case .invalidFrame: "CAN frame has an out-of-range identifier or more than 8 data bytes."
        case .malformedLine(let line): "Adapter line could not be parsed: \(line)"
        case .unsupported(let what): "Adapter does not support: \(what)"
        case .transmitNotAllowed: "Transmit is not allowed while the adapter is in listen-only mode."
        }
    }
}

/// Byte-oriented host link (serial port, BLE characteristic, TCP socket, or mock).
/// Implementations live outside this scaffold; tests use an in-memory mock.
public protocol AdapterTransport: AnyObject, Sendable {
    var kind: AdapterLinkKind { get }
    func open() async throws
    func close() async
    func write(_ bytes: [UInt8]) async throws
    /// Bytes read from the device, in arrival order.
    var incoming: AsyncStream<[UInt8]> { get }
}

/// Dialect driver: turns transport bytes into frames and frames into commands.
/// Drivers stay vendor-neutral; model-specific quirks belong in a profile that selects a dialect.
public protocol AdapterDriver: AnyObject {
    var capabilities: AdapterCapabilities { get }
    var mode: AdapterMode { get }
    /// Commands to bring the adapter up in listen-only mode at the given bitrate.
    func openSequence(bitrate: Int) throws -> [[UInt8]]
    /// Feed received bytes; returns completed frames.
    func ingest(_ bytes: [UInt8]) -> [Result<CANFrame, AdapterDriverError>]
    /// Encode a frame for transmit. Throws `.transmitNotAllowed` unless explicitly armed.
    func encodeTransmit(_ frame: CANFrame) throws -> [UInt8]
}
