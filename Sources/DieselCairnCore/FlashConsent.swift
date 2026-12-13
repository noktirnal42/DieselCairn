import Foundation
import Combine

/// Record of the user's informed consent to bypass module access controls under
/// 37 CFR 201.40(b)(13) for diagnosis, repair, or lawful modification of this
/// lawfully acquired vehicle. Consent is vehicle- and module-specific; it does
/// not blanket-authorize any other vehicle or module.
public struct FlashConsentRecord: Codable, Equatable, Sendable {
    public let version: Int
    public let consentGivenAt: Date
    public let exemption: String
    public let lawfulPurpose: LawfulPurpose
    public let vehicleVIN: String
    public let vehicleModel: String
    public let moduleTarget: String        // "ECM" / "TCM"
    public let moduleIdentity: String      // observed ECM/TCM serial + calibration ID
    public let operatorAcknowledged: Bool
    public let acknowledgments: [Acknowledgment: Bool]

    public enum LawfulPurpose: String, Codable, CaseIterable, Sendable {
        case diagnosis = "Diagnosis"
        case repair = "Repair"
        case lawfulModification = "Lawful modification"
    }

    public enum Acknowledgment: String, Codable, CaseIterable, Sendable {
        case notSubscriptionService = "Programs are not accessed through a separate subscription service."
        case notOtherCopyrightedWorks = "Circumvention is not for unauthorized access to other copyrighted works."
        case notDefenseToOtherLaw = "Circumvention is not a defense to EPA/DOT or other applicable law."
        case emissionsLegality = "Each modification's emissions legality is confirmed before execution."
        case noFabricatedCalibration = "No fabricated or unsigned OEM calibration will be written."
        case noToolTokenForgery = "No OEM tool license, tool token, or service-subscription credential will be forged; only vehicle-side seed/key access is performed."
        case privateAlgorithmHandling = "Recovered seed/key algorithms and tables remain private to this repair and are not published, committed, or distributed."
        case ownerAuthorizedVehicle = "I own this vehicle or am authorized by its owner to diagnose and repair it."
    }

    /// Version 2 adds the security-access acknowledgments (no tool-token
    /// forgery, private algorithm handling, owner authorization). Older records
    /// decode but fail `isFullyAcknowledged` until the new items are confirmed.
    public init(
        version: Int = 2,
        consentGivenAt: Date = .now,
        exemption: String = "37 CFR 201.40(b)(13)",
        lawfulPurpose: LawfulPurpose,
        vehicleVIN: String,
        vehicleModel: String,
        moduleTarget: String,
        moduleIdentity: String,
        operatorAcknowledged: Bool,
        acknowledgments: [Acknowledgment: Bool]
    ) {
        self.version = version
        self.consentGivenAt = consentGivenAt
        self.exemption = exemption
        self.lawfulPurpose = lawfulPurpose
        self.vehicleVIN = vehicleVIN
        self.vehicleModel = vehicleModel
        self.moduleTarget = moduleTarget
        self.moduleIdentity = moduleIdentity
        self.operatorAcknowledged = operatorAcknowledged
        self.acknowledgments = acknowledgments
    }

    /// All required acknowledgments must be true and the operator must have acknowledged.
    /// Version 2 records carry the three security-access acknowledgments; version 1
    /// records only pass once those items are confirmed and re-saved.
    public var isFullyAcknowledged: Bool {
        [1, 2].contains(version) && exemption == "37 CFR 201.40(b)(13)" &&
            [vehicleVIN, vehicleModel, moduleTarget].allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } &&
            moduleIdentity.components(separatedBy: "/").count == 2 &&
            moduleIdentity.components(separatedBy: "/").allSatisfy { !$0.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty } &&
            operatorAcknowledged &&
            Acknowledgment.allCases.allSatisfy { acknowledgments[$0] == true }
    }

    /// Consent is valid for this vehicle + module only.
    public func isValid(for vehicleVIN: String, vehicleModel: String, moduleTarget: String, moduleIdentity: String) -> Bool {
        isFullyAcknowledged &&
            self.vehicleVIN == vehicleVIN &&
            self.vehicleModel == vehicleModel &&
            self.moduleTarget == moduleTarget &&
            self.moduleIdentity == moduleIdentity
    }
}

/// Persists and loads flash consent to the app support directory.
public final class FlashConsentManager: ObservableObject {
    @Published public private(set) var consentRecord: FlashConsentRecord?

    private let consentURL: URL

    private enum InvalidRecord: LocalizedError {
        case incomplete
        var errorDescription: String? { "Complete all acknowledgments, VIN, serial and calibration ID." }
    }

    public init(directory: URL = URL.applicationSupportDirectory.appendingPathComponent("DieselCairn")) {
        consentURL = directory.appendingPathComponent("dieselcairn.flash_consent.json")
        _ = loadConsent()
    }

    public func loadConsent() -> FlashConsentRecord? {
        guard let data = try? Data(contentsOf: consentURL) else { consentRecord = nil; return nil }
        let record = (try? JSONDecoder().decode(FlashConsentRecord.self, from: data)).flatMap { $0.isFullyAcknowledged ? $0 : nil }
        consentRecord = record
        return record
    }

    public func saveConsent(_ record: FlashConsentRecord) throws {
        guard record.isFullyAcknowledged else { throw InvalidRecord.incomplete }
        try FileManager.default.createDirectory(at: consentURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        let data = try JSONEncoder().encode(record)
        try data.write(to: consentURL, options: .atomic)
        consentRecord = record
    }

    public func clearConsent() throws {
        do { try FileManager.default.removeItem(at: consentURL) }
        catch CocoaError.fileNoSuchFile {}
        consentRecord = nil
    }

    /// Returns the stored consent if it is fully acknowledged and matches this vehicle + module.
    public func validConsent(for vehicleVIN: String, vehicleModel: String, moduleTarget: String, moduleIdentity: String) -> FlashConsentRecord? {
        guard let record = consentRecord, record.isValid(for: vehicleVIN, vehicleModel: vehicleModel, moduleTarget: moduleTarget, moduleIdentity: moduleIdentity) else {
            return nil
        }
        return record
    }
}
