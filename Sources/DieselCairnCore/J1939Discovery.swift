import Foundation
import DieselCairnModels

/// SAE J1939-81 address-claim NAME (64 bits, transmitted little-endian in the Address Claimed PGN 0xEE00).
public struct J1939NAME: Equatable, Hashable, Sendable {
    public let raw: UInt64
    public init(raw: UInt64) { self.raw = raw }
    public init?(payload: [UInt8]) {
        guard payload.count == 8 else { return nil }
        self.raw = payload.enumerated().reduce(UInt64(0)) { $0 | (UInt64($1.element) << (8 * UInt64($1.offset))) }
    }

    public var identityNumber: UInt32 { UInt32(raw & 0x1F_FFFF) }                 // bits 0-20
    public var manufacturerCode: UInt16 { UInt16((raw >> 21) & 0x7FF) }           // bits 21-31
    public var ecuInstance: UInt8 { UInt8((raw >> 32) & 0x7) }                    // bits 32-34
    public var functionInstance: UInt8 { UInt8((raw >> 35) & 0x1F) }              // bits 35-39
    public var function: UInt8 { UInt8((raw >> 40) & 0xFF) }                      // bits 40-47
    public var vehicleSystem: UInt8 { UInt8((raw >> 49) & 0x7F) }                 // bits 49-55 (bit 48 reserved)
    public var vehicleSystemInstance: UInt8 { UInt8((raw >> 56) & 0xF) }          // bits 56-59
    public var industryGroup: UInt8 { UInt8((raw >> 60) & 0x7) }                  // bits 60-62
    public var arbitraryAddressCapable: Bool { (raw >> 63) & 1 == 1 }             // bit 63

    public var payload: [UInt8] { (0..<8).map { UInt8((raw >> (8 * UInt64($0))) & 0xFF) } }

    public init(identityNumber: UInt32, manufacturerCode: UInt16, ecuInstance: UInt8 = 0, functionInstance: UInt8 = 0, function: UInt8,
                vehicleSystem: UInt8 = 0, vehicleSystemInstance: UInt8 = 0, industryGroup: UInt8 = 0, arbitraryAddressCapable: Bool = false) {
        var value: UInt64 = 0
        value |= UInt64(identityNumber & 0x1F_FFFF)
        value |= UInt64(manufacturerCode & 0x7FF) << 21
        value |= UInt64(ecuInstance & 0x7) << 32
        value |= UInt64(functionInstance & 0x1F) << 35
        value |= UInt64(function) << 40
        value |= UInt64(vehicleSystem & 0x7F) << 49
        value |= UInt64(vehicleSystemInstance & 0xF) << 56
        value |= UInt64(industryGroup & 0x7) << 60
        value |= (arbitraryAddressCapable ? 1 : 0) << 63
        self.raw = value
    }

    public var industryGroupName: String {
        switch industryGroup {
        case 0: "Global"
        case 1: "On-highway"
        case 2: "Agricultural and forestry"
        case 3: "Construction"
        case 4: "Marine"
        case 5: "Industrial / process control"
        default: "Reserved"
        }
    }
}

/// Identification text carried by SOFT (PGN 0xFEDA) and ECUID (PGN 0xFDC5): ASCII fields terminated by `*`.
public enum J1939Identification {
    public static let softPGN: UInt32 = 0x00FEDA
    public static let ecuIDPGN: UInt32 = 0x00FDC5
    public static let addressClaimedPGN: UInt32 = 0x00EE00
    public static let requestPGN: UInt32 = 0x00EA00

    /// Splits a reassembled (TP.BAM / TP.CM) multi-packet payload into `*`-terminated ASCII fields.
    public static func asteriskFields(_ payload: [UInt8]) -> [String] {
        var fields: [String] = []
        var current: [UInt8] = []
        for byte in payload {
            if byte == 0x2A { fields.append(String(decoding: current, as: UTF8.self)); current.removeAll() }
            else if byte != 0xFF || !current.isEmpty { current.append(byte) }
        }
        return fields
    }

    /// SOFT: byte 0 = number of software identification fields, then that many `*`-terminated strings.
    public static func parseSoftwareIdentification(_ payload: [UInt8]) -> [String]? {
        guard let count = payload.first, count > 0 else { return nil }
        let fields = asteriskFields(Array(payload.dropFirst()))
        guard fields.count >= Int(count) else { return nil }
        return Array(fields.prefix(Int(count)))
    }

    /// ECUID: part number*serial number*location*type*manufacturer name* (fields beyond the standard five are kept).
    public struct ECUIdentification: Equatable, Sendable {
        public let partNumber: String
        public let serialNumber: String
        public let location: String
        public let type: String
        public let manufacturerName: String?
    }

    public static func parseECUIdentification(_ payload: [UInt8]) -> ECUIdentification? {
        let fields = asteriskFields(payload)
        guard fields.count >= 4 else { return nil }
        return ECUIdentification(partNumber: fields[0], serialNumber: fields[1], location: fields[2], type: fields[3],
                                 manufacturerName: fields.count > 4 ? fields[4] : nil)
    }

    /// Request PGN (0xEA00): destination-specific, three payload bytes holding the requested PGN little-endian.
    public static func requestFrame(for pgn: UInt32, destination: UInt8 = 0xFF, source: UInt8 = 0xF9, priority: UInt8 = 6) -> J1939Frame {
        let payload = [UInt8(pgn & 0xFF), UInt8((pgn >> 8) & 0xFF), UInt8((pgn >> 16) & 0x03)]
        return J1939Frame(identifier: J1939Frame.makeIdentifier(pgn: requestPGN | UInt32(destination), sourceAddress: source, priority: priority), payload: payload)
    }

    /// Request for address claim from every node (global destination).
    public static func addressClaimRequest(source: UInt8 = 0xF9) -> J1939Frame {
        requestFrame(for: addressClaimedPGN, destination: 0xFF, source: source)
    }
}

/// One node found on the bus.
public struct DiscoveredModule: Equatable, Sendable, Identifiable {
    public var id: UInt8 { sourceAddress }
    public let sourceAddress: UInt8
    public let name: J1939NAME
    public var softwareIdentification: [String]?
    public var ecuIdentification: J1939Identification.ECUIdentification?
    public var activeFaultCount: Int?
}

/// Collects address-claim and identification traffic into a module inventory. Pure value logic: the caller supplies frames.
public struct ModuleInventory: Sendable {
    public private(set) var modules: [UInt8: DiscoveredModule] = [:]
    public init() {}

    /// Feeds a received frame; returns true when the inventory changed.
    @discardableResult
    public mutating func ingest(_ frame: J1939Frame) -> Bool {
        guard frame.pgn == J1939Identification.addressClaimedPGN, let name = J1939NAME(payload: frame.payload) else { return false }
        let sa = frame.sourceAddress
        guard sa < 0xFE else { return false }   // 0xFE is the null address (cannot claim); 0xFF is global
        if let existing = modules[sa], existing.name == name { return false }
        modules[sa] = DiscoveredModule(sourceAddress: sa, name: name)
        return true
    }

    public mutating func attachSoftware(_ fields: [String], to address: UInt8) { modules[address]?.softwareIdentification = fields }
    public mutating func attachECUID(_ id: J1939Identification.ECUIdentification, to address: UInt8) { modules[address]?.ecuIdentification = id }
    public var sorted: [DiscoveredModule] { modules.values.sorted { $0.sourceAddress < $1.sourceAddress } }
}
