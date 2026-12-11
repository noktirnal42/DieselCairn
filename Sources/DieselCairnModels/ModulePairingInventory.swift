import Foundation

/// A read-side inventory that compares what the ECM and TCM each report about the other
/// module (and about themselves) against the vehicle's actual installed identity, after an
/// engine, transmission, or module swap.
///
/// This type only compares values that were already read from the vehicle (or entered by
/// the operator) and lists where they disagree. It does not read a module, does not write
/// a module, and does not decide how a mismatch should be resolved — the official write
/// path for the parameters this surfaces (transmission-type, gear-count, engine-type,
/// max-torque, retarder config) is through the manufacturer's own authenticated service
/// tool. See `DieselCairnRootView`/`FlashStudioSpec.md` for why DieselCairn does not
/// implement that write itself.
public struct ModulePairingInventory: Codable, Equatable, Sendable {
    public struct ModuleIdentity: Codable, Equatable, Sendable {
        public var partNumber: String = ""
        public var serialNumber: String = ""
        public var calibrationID: String = ""
        /// What this module currently reports the *other* module's type/configuration to be.
        /// For the ECM this is its transmission-type/gear-count parameter; for the TCM this
        /// is its engine-type/max-torque/retarder configuration parameter.
        public var reportedCounterpartConfig: String = ""

        public init() {}
    }

    public var vin: String = ""
    public var engineSerialNumber: String = ""
    public var engineModel: String = ""
    public var transmissionSerialNumber: String = ""
    public var transmissionModel: String = ""

    public var ecm: ModuleIdentity = .init()
    public var tcm: ModuleIdentity = .init()

    /// Set when the engine, transmission, or either module was swapped, so a mismatch is
    /// expected and not itself evidence of a fault.
    public var swapPerformed: Bool = false

    public init() {}

    public struct Mismatch: Equatable, Sendable {
        public enum Field: String, Sendable {
            case ecmReportedTransmission = "ECM-reported transmission type/gear count"
            case tcmReportedEngine = "TCM-reported engine type/max torque/retarder"
            case transmissionSerial = "Transmission serial number"
            case engineSerial = "Engine serial number"
        }
        public let field: Field
        public let expected: String
        public let reported: String
    }

    /// Every place a module's own record disagrees with the vehicle's actual installed
    /// identity. Empty does not prove the pairing is correct — only that nothing checked
    /// here disagrees.
    public var mismatches: [Mismatch] {
        var found: [Mismatch] = []
        func disagree(_ a: String, _ b: String) -> Bool {
            let x = a.trimmingCharacters(in: .whitespacesAndNewlines)
            let y = b.trimmingCharacters(in: .whitespacesAndNewlines)
            return !x.isEmpty && !y.isEmpty && x.caseInsensitiveCompare(y) != .orderedSame
        }
        if disagree(ecm.reportedCounterpartConfig, transmissionModel) {
            found.append(.init(field: .ecmReportedTransmission, expected: transmissionModel, reported: ecm.reportedCounterpartConfig))
        }
        if disagree(tcm.reportedCounterpartConfig, engineModel) {
            found.append(.init(field: .tcmReportedEngine, expected: engineModel, reported: tcm.reportedCounterpartConfig))
        }
        if disagree(tcm.serialNumber, transmissionSerialNumber) {
            found.append(.init(field: .transmissionSerial, expected: transmissionSerialNumber, reported: tcm.serialNumber))
        }
        if disagree(ecm.serialNumber, engineSerialNumber) {
            found.append(.init(field: .engineSerial, expected: engineSerialNumber, reported: ecm.serialNumber))
        }
        return found
    }

    public var isConsistent: Bool { mismatches.isEmpty }

    /// A plain-language summary suitable for a pairing report export. Lists each mismatch
    /// and whether it is expected because a swap was recorded.
    public func summaryLines() -> [String] {
        guard !mismatches.isEmpty else {
            return ["No module-reported mismatches found against the recorded vehicle identity."]
        }
        return mismatches.map { m in
            let note = swapPerformed ? " (expected after the recorded swap; verify the module still needs to be updated)" : " (unexpected — no swap recorded)"
            return "\(m.field.rawValue): module reports \"\(m.reported)\", vehicle record says \"\(m.expected)\"\(note)"
        }
    }
}
