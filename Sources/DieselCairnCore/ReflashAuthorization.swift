import Foundation
import CryptoKit
import DieselCairnModels

/// The controller family targeted by a reflash operation.
public enum ReflashModuleKind: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case engineECM
    case transmissionTCM

    public var displayName: String {
        switch self {
        case .engineECM: "Engine ECM"
        case .transmissionTCM: "Transmission TCM"
        }
    }
}

/// Exact, non-secret identity for one vehicle/controller programming target.
///
/// The VIN is represented only by a locally computed SHA-256 digest. A target is not
/// interchangeable with another controller having a similar description.
public struct ReflashTargetIdentity: Codable, Equatable, Hashable, Sendable, CustomStringConvertible {
    public let vehicleVINDigest: ArtifactDigest
    public let modelYear: Int
    public let make: String
    public let model: String
    public let module: ReflashModuleKind
    public let moduleSerial: String
    public let calibrationID: String
    public let transmissionSerial: String?

    public init(
        vehicleVINDigest: ArtifactDigest,
        modelYear: Int,
        make: String,
        model: String,
        module: ReflashModuleKind,
        moduleSerial: String,
        calibrationID: String,
        transmissionSerial: String? = nil
    ) {
        self.vehicleVINDigest = vehicleVINDigest
        self.modelYear = modelYear
        self.make = make
        self.model = model
        self.module = module
        self.moduleSerial = moduleSerial
        self.calibrationID = calibrationID
        self.transmissionSerial = transmissionSerial
    }

    /// Stable identifier used to bind administrative evidence to this exact target.
    ///
    /// A TCM identifier also includes the transmission serial so controller identity
    /// and transmission identity cannot be silently interchanged.
    public var identifier: String {
        var components = [
            "reflash",
            "v2",
            Self.encodeIdentifierComponent(module.rawValue),
            String(modelYear),
            Self.encodeIdentifierComponent(make.trimmingCharacters(in: .whitespacesAndNewlines)),
            Self.encodeIdentifierComponent(model.trimmingCharacters(in: .whitespacesAndNewlines)),
            Self.encodeIdentifierComponent(moduleSerial.trimmingCharacters(in: .whitespacesAndNewlines)),
            Self.encodeIdentifierComponent(calibrationID.trimmingCharacters(in: .whitespacesAndNewlines)),
            Self.encodeIdentifierComponent(vehicleVINDigest.hexadecimalValue)
        ]
        if module == .transmissionTCM, let transmissionSerial {
            components.append(Self.encodeIdentifierComponent(transmissionSerial.trimmingCharacters(in: .whitespacesAndNewlines)))
        }
        return components.joined(separator: ":")
    }

    private static func encodeIdentifierComponent(_ value: String) -> String {
        let unreserved = CharacterSet(charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")
        return value.addingPercentEncoding(withAllowedCharacters: unreserved) ?? ""
    }

    public var description: String { identifier }

    public var pluginTargetIdentity: PluginTargetIdentity {
        PluginTargetIdentity(
            scope: .module,
            identifier: identifier,
            manufacturerIdentifier: make,
            modelIdentifier: model,
            modelYears: [modelYear]
        )
    }

    /// Returns every unresolved or malformed identity field. Missing values are never treated as zero.
    public func validationIssues() -> [String] {
        var issues: [String] = []
        if vehicleVINDigest.algorithm != .sha256 || !ReflashDigest.isValidSHA256(vehicleVINDigest.hexadecimalValue) {
            issues.append("vehicleVINDigest must be a lowercase SHA-256 digest")
        }
        if modelYear <= 0 { issues.append("modelYear must be resolved") }
        if make.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { issues.append("make must be recorded") }
        if model.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { issues.append("model must be recorded") }
        if moduleSerial.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { issues.append("moduleSerial must be recorded") }
        if calibrationID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { issues.append("calibrationID must be recorded") }
        if module == .transmissionTCM,
           (transmissionSerial ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.append("transmissionSerial must be recorded for a TCM target")
        }
        if module == .engineECM,
           !(transmissionSerial ?? "").trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            issues.append("transmissionSerial must not be set for an Engine ECM target")
        }
        return issues
    }
}

public enum ReflashTargetIdentityError: Error, Equatable, Hashable, Sendable, LocalizedError {
    case unresolvedFields([String])

    public var errorDescription: String? {
        switch self {
        case .unresolvedFields(let fields):
            return "The reflash target identity is incomplete: \(fields.joined(separator: ", "))."
        }
    }
}

/// Builds an exact target from the persisted vehicle record without retaining a plaintext VIN.
public enum ReflashTargetIdentityBuilder {
    public static func build(vehicle: VehicleProfile, module: ReflashModuleKind) throws -> ReflashTargetIdentity {
        guard let vin = try? VINDecoder.validatedVIN(vehicle.vin) else {
            throw ReflashTargetIdentityError.unresolvedFields(["vin"])
        }
        guard let modelYear = Int(vehicle.year.trimmingCharacters(in: .whitespacesAndNewlines)), modelYear > 0 else {
            throw ReflashTargetIdentityError.unresolvedFields(["modelYear"])
        }

        let digest = ArtifactDigest(
            algorithm: .sha256,
            hexadecimalValue: SHA256.hash(data: Data(vin.utf8)).map { String(format: "%02x", $0) }.joined()
        )
        let target = ReflashTargetIdentity(
            vehicleVINDigest: digest,
            modelYear: modelYear,
            make: vehicle.make.trimmingCharacters(in: .whitespacesAndNewlines),
            model: vehicle.model.trimmingCharacters(in: .whitespacesAndNewlines),
            module: module,
            moduleSerial: module == .engineECM
                ? vehicle.engineECMSerial.trimmingCharacters(in: .whitespacesAndNewlines)
                : vehicle.tcmSerial.trimmingCharacters(in: .whitespacesAndNewlines),
            calibrationID: module == .engineECM
                ? vehicle.engineCalibrationID.trimmingCharacters(in: .whitespacesAndNewlines)
                : vehicle.transmissionCalibrationID.trimmingCharacters(in: .whitespacesAndNewlines),
            transmissionSerial: module == .transmissionTCM
                ? vehicle.transmissionSerial.trimmingCharacters(in: .whitespacesAndNewlines)
                : nil
        )

        let issues = target.validationIssues()
        guard issues.isEmpty else { throw ReflashTargetIdentityError.unresolvedFields(issues) }
        return target
    }
}

/// Administrative evidence policy. It does not describe or perform protocol authentication.
public struct ReflashAuthorizationPolicy: Codable, Equatable, Hashable, Sendable {
    public let identifier: String
    public let requiredEvidenceKinds: [AuthorizationEvidenceKind]

    public init(identifier: String, requiredEvidenceKinds: [AuthorizationEvidenceKind]) {
        self.identifier = identifier
        self.requiredEvidenceKinds = requiredEvidenceKinds
    }

    /// A synthetic policy used only by the in-process simulator and UI dry-run workflow.
    public static let simulatorAdministrative = ReflashAuthorizationPolicy(
        identifier: "simulator.admin.v1",
        requiredEvidenceKinds: [.complianceReview, .customerAuthorization]
    )
}

public enum ReflashAuthorizationDecision: String, Codable, Equatable, Hashable, Sendable {
    case approved
    case rejected
    case blocked
}

/// Protocol authentication is deliberately separate from administrative authorization.
public enum ReflashProtocolAuthenticationStatus: String, Codable, Equatable, Hashable, Sendable {
    case notAttempted
    case unavailable
}

/// A validated administrative approval record for one exact target.
public struct ReflashAuthorizationRecord: Codable, Equatable, Hashable, Sendable {
    public let authorizationID: UUID
    public let target: ReflashTargetIdentity
    public let policyIdentifier: String
    public let evidence: [AuthorizationApprovalEvidence]
    public let authorizedAt: Date
    public let protocolAuthenticationStatus: ReflashProtocolAuthenticationStatus
    public let protocolAuthenticationSummary: String

    public init(
        authorizationID: UUID = UUID(),
        target: ReflashTargetIdentity,
        policyIdentifier: String,
        evidence: [AuthorizationApprovalEvidence],
        authorizedAt: Date = .now,
        protocolAuthenticationStatus: ReflashProtocolAuthenticationStatus = .notAttempted,
        protocolAuthenticationSummary: String = "No seed/key challenge, protocol authentication, or live vendor session was performed."
    ) {
        self.authorizationID = authorizationID
        self.target = target
        self.policyIdentifier = policyIdentifier
        self.evidence = evidence
        self.authorizedAt = authorizedAt
        self.protocolAuthenticationStatus = protocolAuthenticationStatus
        self.protocolAuthenticationSummary = protocolAuthenticationSummary
    }
}

public struct ReflashAuthorizationEvidenceAudit: Codable, Equatable, Hashable, Sendable {
    public let identifierDigest: ArtifactDigest
    public let kind: AuthorizationEvidenceKind
    public let status: AuthorizationEvidenceStatus
    public let scope: String
    public let targetIdentifier: String
    public let issuerDigest: ArtifactDigest
    public let issuedAt: Date
    public let expiresAt: Date?
    public let documentDigest: ArtifactDigest?

    public init(
        identifierDigest: ArtifactDigest,
        kind: AuthorizationEvidenceKind,
        status: AuthorizationEvidenceStatus,
        scope: String,
        targetIdentifier: String,
        issuerDigest: ArtifactDigest,
        issuedAt: Date,
        expiresAt: Date?,
        documentDigest: ArtifactDigest?
    ) {
        self.identifierDigest = identifierDigest
        self.kind = kind
        self.status = status
        self.scope = scope
        self.targetIdentifier = targetIdentifier
        self.issuerDigest = issuerDigest
        self.issuedAt = issuedAt
        self.expiresAt = expiresAt
        self.documentDigest = documentDigest
    }
}

public struct ReflashAuthorizationAuditRecord: Codable, Equatable, Hashable, Sendable {
    public let authorizationID: UUID
    public let policyIdentifier: String
    public let evidence: [ReflashAuthorizationEvidenceAudit]
    public let authorizedAt: Date
    public let protocolAuthenticationStatus: ReflashProtocolAuthenticationStatus
    public let protocolAuthenticationSummary: String

    public init(
        authorizationID: UUID,
        policyIdentifier: String,
        evidence: [ReflashAuthorizationEvidenceAudit],
        authorizedAt: Date,
        protocolAuthenticationStatus: ReflashProtocolAuthenticationStatus,
        protocolAuthenticationSummary: String
    ) {
        self.authorizationID = authorizationID
        self.policyIdentifier = policyIdentifier
        self.evidence = evidence
        self.authorizedAt = authorizedAt
        self.protocolAuthenticationStatus = protocolAuthenticationStatus
        self.protocolAuthenticationSummary = protocolAuthenticationSummary
    }

    public init(record: ReflashAuthorizationRecord) {
        self.init(
            authorizationID: record.authorizationID,
            policyIdentifier: record.policyIdentifier,
            evidence: record.evidence.map { evidence in
                ReflashAuthorizationEvidenceAudit(
                    identifierDigest: ReflashDigest.sha256(Data(evidence.identifier.utf8)),
                    kind: evidence.kind,
                    status: evidence.status,
                    scope: evidence.scope,
                    targetIdentifier: evidence.targetIdentifier ?? "",
                    issuerDigest: ReflashDigest.sha256(Data(evidence.issuer.utf8)),
                    issuedAt: evidence.issuedAt,
                    expiresAt: evidence.expiresAt,
                    documentDigest: evidence.documentDigest
                )
            },
            authorizedAt: record.authorizedAt,
            protocolAuthenticationStatus: record.protocolAuthenticationStatus,
            protocolAuthenticationSummary: record.protocolAuthenticationSummary
        )
    }
}

public struct ReflashAuthorizationResult: Codable, Equatable, Hashable, Sendable {
    public let decision: ReflashAuthorizationDecision
    public let record: ReflashAuthorizationRecord?
    public let blockers: [String]

    public init(
        decision: ReflashAuthorizationDecision,
        record: ReflashAuthorizationRecord? = nil,
        blockers: [String] = []
    ) {
        self.decision = decision
        self.record = record
        self.blockers = blockers
    }
}

/// Validates administrative approval evidence without claiming that a controller accepted it.
public enum ReflashAuthorizer {
    public static func authorize(
        target: ReflashTargetIdentity,
        evidence: [AuthorizationApprovalEvidence],
        policy: ReflashAuthorizationPolicy = .simulatorAdministrative,
        now: Date = .now
    ) -> ReflashAuthorizationResult {
        let targetIssues = target.validationIssues()
        guard targetIssues.isEmpty else {
            return ReflashAuthorizationResult(
                decision: .blocked,
                blockers: targetIssues.map { "Target identity: \($0)." }
            )
        }

        var blockers: [String] = []
        if policy.identifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            blockers.append("The administrative authorization policy identifier must not be empty.")
        }
        if policy.requiredEvidenceKinds.isEmpty {
            blockers.append("The administrative authorization policy must require at least one evidence kind.")
        }
        if Set(policy.requiredEvidenceKinds).count != policy.requiredEvidenceKinds.count {
            blockers.append("The administrative authorization policy contains duplicate evidence kinds.")
        }

        var identifiers = Set<String>()
        var acceptedEvidence: [AuthorizationApprovalEvidence] = []
        for candidate in evidence {
            let candidateBlockers = validationBlockers(
                for: candidate,
                target: target,
                now: now
            )
            blockers.append(contentsOf: candidateBlockers)
            if !candidate.identifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if !identifiers.insert(candidate.identifier).inserted {
                    blockers.append("Authorization evidence identifier '\(candidate.identifier)' is duplicated.")
                }
            }
            if candidateBlockers.isEmpty {
                acceptedEvidence.append(candidate)
            }
        }

        for requiredKind in policy.requiredEvidenceKinds {
            let hasValidCandidate = acceptedEvidence.contains { $0.kind == requiredKind }
            if !hasValidCandidate {
                blockers.append("Missing required administrative evidence kind '\(requiredKind.rawValue)'.")
            }
        }

        guard blockers.isEmpty else {
            return ReflashAuthorizationResult(decision: .rejected, blockers: blockers)
        }

        let record = ReflashAuthorizationRecord(
            target: target,
            policyIdentifier: policy.identifier,
            evidence: acceptedEvidence,
            authorizedAt: now
        )
        return ReflashAuthorizationResult(decision: .approved, record: record, blockers: [])
    }

    /// Revalidates a stored authorization record at the point of use.
    ///
    /// The authorization record has a public initializer, so the write engine must
    /// not trust its presence or shape without repeating the administrative checks.
    public static func validationBlockers(
        for authorization: ReflashAuthorizationRecord,
        target: ReflashTargetIdentity,
        policy: ReflashAuthorizationPolicy = .simulatorAdministrative,
        now: Date = .now
    ) -> [String] {
        var blockers: [String] = []
        if authorization.target != target {
            blockers.append("Administrative authorization is scoped to a different exact target.")
        }
        if authorization.policyIdentifier != policy.identifier {
            blockers.append("Administrative authorization uses unsupported policy '\(authorization.policyIdentifier)'.")
        }
        if authorization.authorizedAt > now {
            blockers.append("Administrative authorization is dated in the future.")
        }
        if authorization.evidence.isEmpty {
            blockers.append("Administrative authorization contains no evidence records.")
        }

        var identifiers = Set<String>()
        for evidence in authorization.evidence {
            blockers.append(contentsOf: validationBlockers(for: evidence, target: target, now: now))
            if !evidence.identifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if !identifiers.insert(evidence.identifier).inserted {
                    blockers.append("Authorization evidence identifier '\(evidence.identifier)' is duplicated.")
                }
            }
            if evidence.issuedAt > authorization.authorizedAt {
                blockers.append("Authorization evidence '\(evidence.identifier)' was issued after the authorization record.")
            }
        }

        for requiredKind in policy.requiredEvidenceKinds {
            let hasValidCandidate = authorization.evidence.contains { evidence in
                evidence.kind == requiredKind
                    && validationBlockers(for: evidence, target: target, now: now).isEmpty
            }
            if !hasValidCandidate {
                blockers.append("Administrative authorization is missing valid '\(requiredKind.rawValue)' evidence.")
            }
        }
        return blockers
    }

    private static func validationBlockers(
        for evidence: AuthorizationApprovalEvidence,
        target: ReflashTargetIdentity,
        now: Date
    ) -> [String] {
        var blockers: [String] = []
        if evidence.identifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            blockers.append("Authorization evidence identifier must not be empty.")
        }
        if evidence.issuer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            blockers.append("Authorization evidence issuer must not be empty.")
        }
        if evidence.scope != "programming" {
            blockers.append("Authorization evidence '\(evidence.identifier)' has scope '\(evidence.scope)'; expected 'programming'.")
        }
        if evidence.targetIdentifier != target.identifier {
            blockers.append("Authorization evidence '\(evidence.identifier)' is not scoped to target '\(target.identifier)'.")
        }
        if evidence.status != .approved {
            blockers.append("Authorization evidence '\(evidence.identifier)' is not approved.")
        }
        if evidence.issuedAt > now {
            blockers.append("Authorization evidence '\(evidence.identifier)' is dated in the future.")
        }
        if let expiresAt = evidence.expiresAt {
            if expiresAt <= evidence.issuedAt {
                blockers.append("Authorization evidence '\(evidence.identifier)' expires before it was issued.")
            }
            if expiresAt <= now {
                blockers.append("Authorization evidence '\(evidence.identifier)' has expired.")
            }
        }
        if let documentDigest = evidence.documentDigest,
           documentDigest.algorithm != .sha256 || !ReflashDigest.isValidSHA256(documentDigest.hexadecimalValue) {
            blockers.append("Authorization evidence '\(evidence.identifier)' has an invalid SHA-256 document digest.")
        }
        return blockers
    }
}

enum ReflashDigest {
    static func isValidSHA256(_ value: String) -> Bool {
        value.count == 64 && value.allSatisfy { "0123456789abcdef".contains($0) }
    }

    static func sha256(_ data: Data) -> ArtifactDigest {
        ArtifactDigest(
            algorithm: .sha256,
            hexadecimalValue: SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
        )
    }
}
