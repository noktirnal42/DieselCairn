import Foundation

// MARK: - Plugin identity and integrity

/// A semantic plugin version. The contract intentionally does not contain build or signing credentials.
public struct PluginVersion: Codable, Equatable, Hashable, Sendable, CustomStringConvertible {
    public let major: Int
    public let minor: Int
    public let patch: Int
    public let prerelease: String?
    public let build: String?

    public init(major: Int, minor: Int, patch: Int, prerelease: String? = nil, build: String? = nil) {
        self.major = major
        self.minor = minor
        self.patch = patch
        self.prerelease = prerelease
        self.build = build
    }

    public var description: String {
        var value = "\(major).\(minor).\(patch)"
        if let prerelease, !prerelease.isEmpty { value += "-\(prerelease)" }
        if let build, !build.isEmpty { value += "+\(build)" }
        return value
    }
}

/// Stable, vendor-independent identity for a plugin package.
public struct PluginIdentity: Codable, Equatable, Hashable, Sendable {
    public let identifier: String
    public let displayName: String
    public let publisherIdentifier: String
    public let version: PluginVersion

    public init(identifier: String, displayName: String, publisherIdentifier: String, version: PluginVersion) {
        self.identifier = identifier
        self.displayName = displayName
        self.publisherIdentifier = publisherIdentifier
        self.version = version
    }
}

/// A textual digest descriptor. Binary payloads and private key material never belong in a plugin contract.
public struct ArtifactDigest: Codable, Equatable, Hashable, Sendable {
    public enum Algorithm: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
        case sha256
        case sha384
        case sha512
    }

    public let algorithm: Algorithm
    public let hexadecimalValue: String

    public init(algorithm: Algorithm, hexadecimalValue: String) {
        self.algorithm = algorithm
        self.hexadecimalValue = hexadecimalValue
    }

    var expectedCharacterCount: Int {
        switch algorithm {
        case .sha256: return 64
        case .sha384: return 96
        case .sha512: return 128
        }
    }
}

/// Signing metadata carried by a plugin contract.
///
/// This type records a signature; it deliberately does not claim to perform cryptographic verification.
/// The host that loads the plugin is responsible for verifying the signature with its trusted keys.
public struct PluginSignature: Codable, Equatable, Hashable, Sendable {
    public enum Algorithm: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
        case sha256
        case ecdsaP256
        case ed25519
    }

    public let algorithm: Algorithm
    public let keyIdentifier: String
    public let signatureValue: String
    public let signedContentDigest: ArtifactDigest

    public init(algorithm: Algorithm, keyIdentifier: String, signatureValue: String, signedContentDigest: ArtifactDigest) {
        self.algorithm = algorithm
        self.keyIdentifier = keyIdentifier
        self.signatureValue = signatureValue
        self.signedContentDigest = signedContentDigest
    }
}

/// Exact identity of a vehicle, OEM, module, controller, or programming project target.
public struct PluginTargetIdentity: Codable, Equatable, Hashable, Sendable, CustomStringConvertible {
    public enum Scope: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
        case vehicle
        case oem
        case module
        case controller
        case project
    }

    public let scope: Scope
    public let identifier: String
    public let manufacturerIdentifier: String?
    public let modelIdentifier: String?
    public let modelYears: [Int]

    public init(
        scope: Scope,
        identifier: String,
        manufacturerIdentifier: String? = nil,
        modelIdentifier: String? = nil,
        modelYears: [Int] = []
    ) {
        self.scope = scope
        self.identifier = identifier
        self.manufacturerIdentifier = manufacturerIdentifier
        self.modelIdentifier = modelIdentifier
        self.modelYears = modelYears
    }

    public var description: String { "\(scope.rawValue):\(identifier)" }
}

/// Identity of an artifact referenced by a contract. No artifact bytes are embedded here.
public struct PluginFileIdentity: Codable, Equatable, Hashable, Sendable {
    public let identifier: String
    public let target: PluginTargetIdentity
    public let fileName: String
    public let mediaType: String
    public let digest: ArtifactDigest?
    public let byteCount: Int?

    public init(
        identifier: String,
        target: PluginTargetIdentity,
        fileName: String,
        mediaType: String,
        digest: ArtifactDigest? = nil,
        byteCount: Int? = nil
    ) {
        self.identifier = identifier
        self.target = target
        self.fileName = fileName
        self.mediaType = mediaType
        self.digest = digest
        self.byteCount = byteCount
    }
}

// MARK: - Capability declarations

public enum PluginCapabilityKind: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case transport
    case vehicleProfile
    case protocolModule
    case diagnostics
    case liveData
    case diagnosticTroubleCodes
    case serviceTest
    case configurationImport
    case configurationExport
    case moduleDump
    case moduleBackup
    case pairing
    case calibrationImport
    case calibrationVerification
    case programming
    case projectManagement
}

/// A capability is declarative. Supported targets are exact identities rather than wildcard patterns.
public struct PluginCapability: Codable, Equatable, Hashable, Sendable {
    public let identifier: String
    public let kind: PluginCapabilityKind
    public let summary: String
    public let supportedTargets: [PluginTargetIdentity]
    public let requiresVehicleConnection: Bool

    public init(
        identifier: String,
        kind: PluginCapabilityKind,
        summary: String = "",
        supportedTargets: [PluginTargetIdentity] = [],
        requiresVehicleConnection: Bool = false
    ) {
        self.identifier = identifier
        self.kind = kind
        self.summary = summary
        self.supportedTargets = supportedTargets
        self.requiresVehicleConnection = requiresVehicleConnection
    }
}

// MARK: - Plugin type contracts

public enum VehicleProtocolFamily: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case j1939
    case j1587
    case j1708
    case kwp2000
    case uds
    case doip
    case can
}

/// Describes a transport plugin without providing a transport implementation.
public struct TransportPluginContract: Codable, Equatable, Hashable, Sendable {
    public let identifier: String
    public let protocolFamily: VehicleProtocolFamily
    public let protocolVersions: [String]
    public let adapterFamilyIdentifiers: [String]
    public let pairingRequired: Bool
    public let requiredCapabilityIdentifier: String

    public init(
        identifier: String,
        protocolFamily: VehicleProtocolFamily,
        protocolVersions: [String],
        adapterFamilyIdentifiers: [String],
        pairingRequired: Bool,
        requiredCapabilityIdentifier: String
    ) {
        self.identifier = identifier
        self.protocolFamily = protocolFamily
        self.protocolVersions = protocolVersions
        self.adapterFamilyIdentifiers = adapterFamilyIdentifiers
        self.pairingRequired = pairingRequired
        self.requiredCapabilityIdentifier = requiredCapabilityIdentifier
    }
}

/// Describes an OEM or vehicle-profile plugin using exact target identities.
public struct OEMVehicleProfileContract: Codable, Equatable, Hashable, Sendable {
    public let identifier: String
    public let oemIdentifier: String
    public let vehicleModelIdentifiers: [String]
    public let supportedTargets: [PluginTargetIdentity]
    public let moduleIdentifiers: [String]
    public let requiredCapabilityIdentifier: String

    public init(
        identifier: String,
        oemIdentifier: String,
        vehicleModelIdentifiers: [String],
        supportedTargets: [PluginTargetIdentity],
        moduleIdentifiers: [String],
        requiredCapabilityIdentifier: String
    ) {
        self.identifier = identifier
        self.oemIdentifier = oemIdentifier
        self.vehicleModelIdentifiers = vehicleModelIdentifiers
        self.supportedTargets = supportedTargets
        self.moduleIdentifiers = moduleIdentifiers
        self.requiredCapabilityIdentifier = requiredCapabilityIdentifier
    }
}

/// Describes a protocol module and the exact targets on which it may be declared.
public struct ProtocolModuleContract: Codable, Equatable, Hashable, Sendable {
    public let identifier: String
    public let protocolFamily: VehicleProtocolFamily
    public let protocolVersion: String
    public let supportedTargets: [PluginTargetIdentity]
    public let requiredCapabilityIdentifier: String

    public init(
        identifier: String,
        protocolFamily: VehicleProtocolFamily,
        protocolVersion: String,
        supportedTargets: [PluginTargetIdentity],
        requiredCapabilityIdentifier: String
    ) {
        self.identifier = identifier
        self.protocolFamily = protocolFamily
        self.protocolVersion = protocolVersion
        self.supportedTargets = supportedTargets
        self.requiredCapabilityIdentifier = requiredCapabilityIdentifier
    }
}

public enum LocalDiagnosticInterfaceKind: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case diagnostics
    case liveData
    case diagnosticTroubleCodes
    case serviceTest
}

/// The only execution boundary exposed by a local diagnostic interface contract.
public enum LocalPluginExecutionBoundary: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case localOnly
}

public enum LocalDiagnosticSideEffectPolicy: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case readOnly
    case sessionScoped
    case vehicleStateChangeRequiresApproval
}

/// A local-only interface declaration for diagnostics, live data, DTCs, or service tests.
///
/// The contract contains operation and schema identifiers only. It does not execute diagnostics or writes.
public struct LocalDiagnosticInterface: Codable, Equatable, Hashable, Sendable {
    public let identifier: String
    public let kind: LocalDiagnosticInterfaceKind
    public let executionBoundary: LocalPluginExecutionBoundary
    public let operationIdentifiers: [String]
    public let dataSchemaIdentifiers: [String]
    public let supportedTargets: [PluginTargetIdentity]
    public let requiresVehicleConnection: Bool
    public let sideEffectPolicy: LocalDiagnosticSideEffectPolicy
    public let requiredCapabilityIdentifier: String

    public init(
        identifier: String,
        kind: LocalDiagnosticInterfaceKind,
        operationIdentifiers: [String],
        dataSchemaIdentifiers: [String],
        supportedTargets: [PluginTargetIdentity],
        requiresVehicleConnection: Bool,
        sideEffectPolicy: LocalDiagnosticSideEffectPolicy,
        requiredCapabilityIdentifier: String
    ) {
        self.identifier = identifier
        self.kind = kind
        self.executionBoundary = .localOnly
        self.operationIdentifiers = operationIdentifiers
        self.dataSchemaIdentifiers = dataSchemaIdentifiers
        self.supportedTargets = supportedTargets
        self.requiresVehicleConnection = requiresVehicleConnection
        self.sideEffectPolicy = sideEffectPolicy
        self.requiredCapabilityIdentifier = requiredCapabilityIdentifier
    }
}

// MARK: - Configuration, dump, pairing, and calibration metadata

public enum ConfigurationOperation: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case importConfiguration
    case exportConfiguration
}

/// Declarative import/export manifest. It does not read, import, export, or overwrite a file.
public struct ConfigurationImportExportManifest: Codable, Equatable, Hashable, Sendable {
    public let identifier: String
    public let operation: ConfigurationOperation
    public let target: PluginTargetIdentity
    public let file: PluginFileIdentity
    public let supportedMediaTypes: [String]
    public let allowsOverwrite: Bool
    public let requiredCapabilityIdentifier: String
    public let authorizationEvidenceIdentifier: String?

    public init(
        identifier: String,
        operation: ConfigurationOperation,
        target: PluginTargetIdentity,
        file: PluginFileIdentity,
        supportedMediaTypes: [String],
        allowsOverwrite: Bool = false,
        requiredCapabilityIdentifier: String,
        authorizationEvidenceIdentifier: String? = nil
    ) {
        self.identifier = identifier
        self.operation = operation
        self.target = target
        self.file = file
        self.supportedMediaTypes = supportedMediaTypes
        self.allowsOverwrite = allowsOverwrite
        self.requiredCapabilityIdentifier = requiredCapabilityIdentifier
        self.authorizationEvidenceIdentifier = authorizationEvidenceIdentifier
    }
}

public enum ModuleDumpBackupKind: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case dump
    case backup
}

/// Metadata for a module dump or backup. The dump or backup bytes remain outside this contract.
public struct ModuleDumpBackupRecord: Codable, Equatable, Hashable, Sendable {
    public let identifier: String
    public let kind: ModuleDumpBackupKind
    public let target: PluginTargetIdentity
    public let file: PluginFileIdentity
    public let sourceAdapterIdentifier: String
    public let capturedAt: Date
    public let requiredCapabilityIdentifier: String

    public init(
        identifier: String,
        kind: ModuleDumpBackupKind,
        target: PluginTargetIdentity,
        file: PluginFileIdentity,
        sourceAdapterIdentifier: String,
        capturedAt: Date,
        requiredCapabilityIdentifier: String
    ) {
        self.identifier = identifier
        self.kind = kind
        self.target = target
        self.file = file
        self.sourceAdapterIdentifier = sourceAdapterIdentifier
        self.capturedAt = capturedAt
        self.requiredCapabilityIdentifier = requiredCapabilityIdentifier
    }
}

/// Non-secret pairing metadata for a transport and adapter.
public struct PairingMetadata: Codable, Equatable, Hashable, Sendable {
    public let identifier: String
    public let transportPluginIdentifier: String
    public let protocolFamily: VehicleProtocolFamily
    public let adapterIdentifier: String
    public let pairedAt: Date
    public let expiresAt: Date?
    public let keyIdentifier: String
    public let publicKeyFingerprint: String?
    public let requiredCapabilityIdentifier: String

    public init(
        identifier: String,
        transportPluginIdentifier: String,
        protocolFamily: VehicleProtocolFamily,
        adapterIdentifier: String,
        pairedAt: Date,
        expiresAt: Date? = nil,
        keyIdentifier: String,
        publicKeyFingerprint: String? = nil,
        requiredCapabilityIdentifier: String
    ) {
        self.identifier = identifier
        self.transportPluginIdentifier = transportPluginIdentifier
        self.protocolFamily = protocolFamily
        self.adapterIdentifier = adapterIdentifier
        self.pairedAt = pairedAt
        self.expiresAt = expiresAt
        self.keyIdentifier = keyIdentifier
        self.publicKeyFingerprint = publicKeyFingerprint
        self.requiredCapabilityIdentifier = requiredCapabilityIdentifier
    }
}

public enum CalibrationVerificationStatus: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case pending
    case verified
    case failed
}

public struct CalibrationVerificationCheck: Codable, Equatable, Hashable, Sendable {
    public let identifier: String
    public let summary: String
    public let passed: Bool
    public let evidenceReference: String?

    public init(identifier: String, summary: String, passed: Bool, evidenceReference: String? = nil) {
        self.identifier = identifier
        self.summary = summary
        self.passed = passed
        self.evidenceReference = evidenceReference
    }
}

/// Metadata for a calibration import and its later verification. No calibration payload is embedded.
public struct CalibrationImportVerificationMetadata: Codable, Equatable, Hashable, Sendable {
    public let identifier: String
    public let target: PluginTargetIdentity
    public let file: PluginFileIdentity
    public let importedAt: Date
    public let importCapabilityIdentifier: String
    public let verificationCapabilityIdentifier: String
    public let verificationStatus: CalibrationVerificationStatus
    public let verifiedAt: Date?
    public let checks: [CalibrationVerificationCheck]
    public let authorizationEvidenceIdentifier: String?

    public init(
        identifier: String,
        target: PluginTargetIdentity,
        file: PluginFileIdentity,
        importedAt: Date,
        importCapabilityIdentifier: String,
        verificationCapabilityIdentifier: String,
        verificationStatus: CalibrationVerificationStatus,
        verifiedAt: Date? = nil,
        checks: [CalibrationVerificationCheck] = [],
        authorizationEvidenceIdentifier: String? = nil
    ) {
        self.identifier = identifier
        self.target = target
        self.file = file
        self.importedAt = importedAt
        self.importCapabilityIdentifier = importCapabilityIdentifier
        self.verificationCapabilityIdentifier = verificationCapabilityIdentifier
        self.verificationStatus = verificationStatus
        self.verifiedAt = verifiedAt
        self.checks = checks
        self.authorizationEvidenceIdentifier = authorizationEvidenceIdentifier
    }
}

// MARK: - Programming projects and safety

public enum ProgrammingOperation: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case readModuleIdentity
    case download
    case upload
    case program
    case applyCalibration
    case rollback
    case eraseMemory
}

/// A programming module and its exact artifact identity. This descriptor never performs the operation.
public struct ProgrammingModuleDescriptor: Codable, Equatable, Hashable, Sendable {
    public let identifier: String
    public let target: PluginTargetIdentity
    public let file: PluginFileIdentity
    public let operation: ProgrammingOperation

    public init(identifier: String, target: PluginTargetIdentity, file: PluginFileIdentity, operation: ProgrammingOperation) {
        self.identifier = identifier
        self.target = target
        self.file = file
        self.operation = operation
    }
}

/// A supported programming project and the capabilities and approvals it requires.
public struct SupportedProgrammingProject: Codable, Equatable, Hashable, Sendable {
    public let identifier: String
    public let projectIdentifier: String
    public let target: PluginTargetIdentity
    public let modules: [ProgrammingModuleDescriptor]
    public let supportedOperations: [ProgrammingOperation]
    public let requiredCapabilityIdentifiers: [String]
    public let requiredAuthorizationEvidenceIdentifiers: [String]

    public init(
        identifier: String,
        projectIdentifier: String,
        target: PluginTargetIdentity,
        modules: [ProgrammingModuleDescriptor],
        supportedOperations: [ProgrammingOperation],
        requiredCapabilityIdentifiers: [String],
        requiredAuthorizationEvidenceIdentifiers: [String]
    ) {
        self.identifier = identifier
        self.projectIdentifier = projectIdentifier
        self.target = target
        self.modules = modules
        self.supportedOperations = supportedOperations
        self.requiredCapabilityIdentifiers = requiredCapabilityIdentifiers
        self.requiredAuthorizationEvidenceIdentifiers = requiredAuthorizationEvidenceIdentifiers
    }
}

public enum ProgrammingSafetyGateKind: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case stablePower
    case backup
    case recovery
    case benchValidation
    case postWriteVerification
}

public enum SafetyGateStatus: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case pending
    case satisfied
    case waived
}

/// A safety gate that must be explicitly satisfied for a programming project.
public struct SafetyGate: Codable, Equatable, Hashable, Sendable {
    public let identifier: String
    public let kind: ProgrammingSafetyGateKind
    public let status: SafetyGateStatus
    public let evidenceIdentifier: String
    public let summary: String

    public init(
        identifier: String,
        kind: ProgrammingSafetyGateKind,
        status: SafetyGateStatus,
        evidenceIdentifier: String,
        summary: String = ""
    ) {
        self.identifier = identifier
        self.kind = kind
        self.status = status
        self.evidenceIdentifier = evidenceIdentifier
        self.summary = summary
    }
}

public struct StablePowerRequirement: Codable, Equatable, Hashable, Sendable {
    public let minimumVoltage: Double
    public let maximumVoltage: Double
    public let maximumInterruptionMilliseconds: Int

    public init(minimumVoltage: Double, maximumVoltage: Double, maximumInterruptionMilliseconds: Int) {
        self.minimumVoltage = minimumVoltage
        self.maximumVoltage = maximumVoltage
        self.maximumInterruptionMilliseconds = maximumInterruptionMilliseconds
    }
}

public struct BackupRequirement: Codable, Equatable, Hashable, Sendable {
    public let backupRecordIdentifier: String
    public let requiresVerifiedDigest: Bool

    public init(backupRecordIdentifier: String, requiresVerifiedDigest: Bool = true) {
        self.backupRecordIdentifier = backupRecordIdentifier
        self.requiresVerifiedDigest = requiresVerifiedDigest
    }
}

public struct RecoveryRequirement: Codable, Equatable, Hashable, Sendable {
    public let procedureIdentifier: String
    public let rollbackArtifactIdentifier: String?

    public init(procedureIdentifier: String, rollbackArtifactIdentifier: String? = nil) {
        self.procedureIdentifier = procedureIdentifier
        self.rollbackArtifactIdentifier = rollbackArtifactIdentifier
    }
}

public struct BenchValidationRequirement: Codable, Equatable, Hashable, Sendable {
    public let validationEvidenceIdentifier: String
    public let acceptedFixtureIdentifiers: [String]

    public init(validationEvidenceIdentifier: String, acceptedFixtureIdentifiers: [String]) {
        self.validationEvidenceIdentifier = validationEvidenceIdentifier
        self.acceptedFixtureIdentifiers = acceptedFixtureIdentifiers
    }
}

public struct PostWriteVerificationRequirement: Codable, Equatable, Hashable, Sendable {
    public let verificationEvidenceIdentifier: String
    public let verificationSteps: [String]
    public let requiresReadbackDigest: Bool

    public init(
        verificationEvidenceIdentifier: String,
        verificationSteps: [String],
        requiresReadbackDigest: Bool = true
    ) {
        self.verificationEvidenceIdentifier = verificationEvidenceIdentifier
        self.verificationSteps = verificationSteps
        self.requiresReadbackDigest = requiresReadbackDigest
    }
}

/// All mandatory programming safety gates and their concrete requirements.
public struct ProgrammingSafetyRequirements: Codable, Equatable, Hashable, Sendable {
    public let stablePower: SafetyGate?
    public let backup: SafetyGate?
    public let recovery: SafetyGate?
    public let benchValidation: SafetyGate?
    public let postWriteVerification: SafetyGate?
    public let stablePowerRequirement: StablePowerRequirement?
    public let backupRequirement: BackupRequirement?
    public let recoveryRequirement: RecoveryRequirement?
    public let benchValidationRequirement: BenchValidationRequirement?
    public let postWriteVerificationRequirement: PostWriteVerificationRequirement?
    public let additionalGates: [SafetyGate]

    public init(
        stablePower: SafetyGate? = nil,
        backup: SafetyGate? = nil,
        recovery: SafetyGate? = nil,
        benchValidation: SafetyGate? = nil,
        postWriteVerification: SafetyGate? = nil,
        stablePowerRequirement: StablePowerRequirement? = nil,
        backupRequirement: BackupRequirement? = nil,
        recoveryRequirement: RecoveryRequirement? = nil,
        benchValidationRequirement: BenchValidationRequirement? = nil,
        postWriteVerificationRequirement: PostWriteVerificationRequirement? = nil,
        additionalGates: [SafetyGate] = []
    ) {
        self.stablePower = stablePower
        self.backup = backup
        self.recovery = recovery
        self.benchValidation = benchValidation
        self.postWriteVerification = postWriteVerification
        self.stablePowerRequirement = stablePowerRequirement
        self.backupRequirement = backupRequirement
        self.recoveryRequirement = recoveryRequirement
        self.benchValidationRequirement = benchValidationRequirement
        self.postWriteVerificationRequirement = postWriteVerificationRequirement
        self.additionalGates = additionalGates
    }

    public func gate(for kind: ProgrammingSafetyGateKind) -> SafetyGate? {
        switch kind {
        case .stablePower: return stablePower
        case .backup: return backup
        case .recovery: return recovery
        case .benchValidation: return benchValidation
        case .postWriteVerification: return postWriteVerification
        }
    }
}

public enum AuthorizationEvidenceKind: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case customerAuthorization
    case serviceOrder
    case technicianApproval
    case complianceReview
    case oemApproval
    case ownerRelease
    case entitlementApproval
    case trainingCompletion
    case rollbackApproval
    case benchValidation
    case powerValidation
    case postWriteValidation
}

public enum AuthorizationEvidenceStatus: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case pending
    case approved
    case rejected
    case revoked
    case expired
}

/// Authorization or approval evidence. The contract stores references and digests, never approval documents.
public struct AuthorizationApprovalEvidence: Codable, Equatable, Hashable, Sendable {
    public let identifier: String
    public let kind: AuthorizationEvidenceKind
    public let status: AuthorizationEvidenceStatus
    public let scope: String
    public let targetIdentifier: String?
    public let issuer: String
    public let issuedAt: Date
    public let expiresAt: Date?
    public let documentDigest: ArtifactDigest?

    public init(
        identifier: String,
        kind: AuthorizationEvidenceKind,
        status: AuthorizationEvidenceStatus,
        scope: String,
        targetIdentifier: String? = nil,
        issuer: String,
        issuedAt: Date,
        expiresAt: Date? = nil,
        documentDigest: ArtifactDigest? = nil
    ) {
        self.identifier = identifier
        self.kind = kind
        self.status = status
        self.scope = scope
        self.targetIdentifier = targetIdentifier
        self.issuer = issuer
        self.issuedAt = issuedAt
        self.expiresAt = expiresAt
        self.documentDigest = documentDigest
    }
}

// MARK: - Contract and validation errors

/// A deterministic validation error. Validation never causes a write or side effect.
public enum OEMPluginValidationError: Error, Equatable, Hashable, Sendable {
    case emptyField(String)
    case invalidVersion(String)
    case missingPluginSignature
    case invalidPluginSignature
    case duplicateIdentifier(kind: String, identifier: String)
    case missingCapability(String)
    case capabilityKindMismatch(expected: PluginCapabilityKind, actual: PluginCapabilityKind, identifier: String)
    case unsupportedTarget(target: String, capability: String)
    case targetFileMismatch(target: String, file: String)
    case unsupportedMediaType(expected: [String], actual: String)
    case missingDigest(String)
    case invalidDigest(String)
    case missingSafetyGate(ProgrammingSafetyGateKind)
    case unsatisfiedSafetyGate(ProgrammingSafetyGateKind)
    case unsatisfiedAdditionalSafetyGate(String)
    case missingSafetyGateEvidence(ProgrammingSafetyGateKind)
    case missingSafetyRequirement(ProgrammingSafetyGateKind)
    case invalidSafetyRequirement(ProgrammingSafetyGateKind)
    case safetyGateKindMismatch(expected: ProgrammingSafetyGateKind, actual: ProgrammingSafetyGateKind)
    case missingAuthorizationEvidence(String)
    case unauthorizedEvidence(String)
    case expiredAuthorizationEvidence(String)
    case invalidAuthorizationScope(expected: String, actual: String, evidence: String)
    case invalidAuthorizationDocumentDigest(String)
    case authorizationScopeMismatch(target: String, evidence: String)
    case missingProgrammingAuthorization
    case missingBackupRecord(String)
    case invalidCalibrationVerification(String)
    case unsupportedProgrammingOperation(String)
}

extension OEMPluginValidationError: LocalizedError {
    public var errorDescription: String? {
        switch self {
        case .emptyField(let field):
            return "The plugin contract field '\(field)' must not be empty."
        case .invalidVersion(let version):
            return "The plugin version '\(version)' is invalid."
        case .missingPluginSignature:
            return "The plugin contract is missing required signature metadata."
        case .invalidPluginSignature:
            return "The plugin signature metadata is incomplete or invalid."
        case .duplicateIdentifier(let kind, let identifier):
            return "The plugin contract contains duplicate \(kind) identifier '\(identifier)'."
        case .missingCapability(let identifier):
            return "The plugin contract references missing capability '\(identifier)'."
        case .capabilityKindMismatch(let expected, let actual, let identifier):
            return "Capability '\(identifier)' declares '\(actual.rawValue)' but '\(expected.rawValue)' is required."
        case .unsupportedTarget(let target, let capability):
            return "Target '\(target)' is not supported by capability '\(capability)'."
        case .targetFileMismatch(let target, let file):
            return "File identity '\(file)' does not match target '\(target)'."
        case .unsupportedMediaType(let expected, let actual):
            return "File type '\(actual)' is not allowed; expected one of \(expected.joined(separator: ", "))."
        case .missingDigest(let identifier):
            return "File identity '\(identifier)' is missing a required digest."
        case .invalidDigest(let identifier):
            return "File identity '\(identifier)' has an invalid digest."
        case .missingSafetyGate(let kind):
            return "The required '\(kind.rawValue)' safety gate is missing."
        case .unsatisfiedSafetyGate(let kind):
            return "The required '\(kind.rawValue)' safety gate is not satisfied."
        case .unsatisfiedAdditionalSafetyGate(let identifier):
            return "The additional safety gate '\(identifier)' is not satisfied or has no evidence."
        case .missingSafetyGateEvidence(let kind):
            return "The required '\(kind.rawValue)' safety gate is missing evidence."
        case .missingSafetyRequirement(let kind):
            return "The required '\(kind.rawValue)' safety requirement is missing."
        case .invalidSafetyRequirement(let kind):
            return "The required '\(kind.rawValue)' safety requirement is invalid."
        case .safetyGateKindMismatch(let expected, let actual):
            return "Safety gate '\(expected.rawValue)' contains a '\(actual.rawValue)' gate."
        case .missingAuthorizationEvidence(let identifier):
            return "The plugin contract references missing authorization evidence '\(identifier)'."
        case .unauthorizedEvidence(let identifier):
            return "Authorization evidence '\(identifier)' is not approved."
        case .expiredAuthorizationEvidence(let identifier):
            return "Authorization evidence '\(identifier)' has expired."
        case .invalidAuthorizationScope(let expected, let actual, let evidence):
            return "Authorization evidence '\(evidence)' has scope '\(actual)'; expected '\(expected)'."
        case .invalidAuthorizationDocumentDigest(let identifier):
            return "Authorization evidence '\(identifier)' has an invalid document digest."
        case .authorizationScopeMismatch(let target, let evidence):
            return "Authorization evidence '\(evidence)' is not scoped to target '\(target)'."
        case .missingProgrammingAuthorization:
            return "A programming project must require authorization evidence."
        case .missingBackupRecord(let identifier):
            return "The required backup record '\(identifier)' is missing."
        case .invalidCalibrationVerification(let identifier):
            return "Calibration metadata '\(identifier)' has invalid verification evidence."
        case .unsupportedProgrammingOperation(let operation):
            return "Programming operation '\(operation)' is not supported by this contract."
        }
    }
}

// MARK: - Signed plugin contract

/// A signed, vendor-independent plugin declaration.
///
/// Every member is metadata. Loading, transport access, diagnostics, imports, backups, and programming are
/// host responsibilities; this contract exposes no method that performs those actions.
public struct OEMPluginContract: Codable, Equatable, Sendable {
    public let identity: PluginIdentity
    public let signature: PluginSignature?
    public let capabilities: [PluginCapability]
    public let transportPlugins: [TransportPluginContract]
    public let vehicleProfilePlugins: [OEMVehicleProfileContract]
    public let protocolModules: [ProtocolModuleContract]
    public let diagnosticInterfaces: [LocalDiagnosticInterface]
    public let configurationManifests: [ConfigurationImportExportManifest]
    public let moduleDumpBackupRecords: [ModuleDumpBackupRecord]
    public let pairingMetadata: [PairingMetadata]
    public let calibrationMetadata: [CalibrationImportVerificationMetadata]
    public let programmingProjects: [SupportedProgrammingProject]
    public let safetyRequirements: ProgrammingSafetyRequirements?
    public let authorizationEvidence: [AuthorizationApprovalEvidence]

    public init(
        identity: PluginIdentity,
        signature: PluginSignature? = nil,
        capabilities: [PluginCapability] = [],
        transportPlugins: [TransportPluginContract] = [],
        vehicleProfilePlugins: [OEMVehicleProfileContract] = [],
        protocolModules: [ProtocolModuleContract] = [],
        diagnosticInterfaces: [LocalDiagnosticInterface] = [],
        configurationManifests: [ConfigurationImportExportManifest] = [],
        moduleDumpBackupRecords: [ModuleDumpBackupRecord] = [],
        pairingMetadata: [PairingMetadata] = [],
        calibrationMetadata: [CalibrationImportVerificationMetadata] = [],
        programmingProjects: [SupportedProgrammingProject] = [],
        safetyRequirements: ProgrammingSafetyRequirements? = nil,
        authorizationEvidence: [AuthorizationApprovalEvidence] = []
    ) {
        self.identity = identity
        self.signature = signature
        self.capabilities = capabilities
        self.transportPlugins = transportPlugins
        self.vehicleProfilePlugins = vehicleProfilePlugins
        self.protocolModules = protocolModules
        self.diagnosticInterfaces = diagnosticInterfaces
        self.configurationManifests = configurationManifests
        self.moduleDumpBackupRecords = moduleDumpBackupRecords
        self.pairingMetadata = pairingMetadata
        self.calibrationMetadata = calibrationMetadata
        self.programmingProjects = programmingProjects
        self.safetyRequirements = safetyRequirements
        self.authorizationEvidence = authorizationEvidence
    }

    /// Validates the declaration without loading the plugin or touching a vehicle, transport, or file.
    public func validate() throws {
        try OEMPluginContractValidator.validate(self)
    }
}

/// Alternate manifest-oriented name for hosts that store the contract as a manifest.
public typealias OEMPluginManifest = OEMPluginContract

// MARK: - Validator

private enum OEMPluginContractValidator {
    static func validate(_ contract: OEMPluginContract) throws {
        try validateIdentity(contract.identity)
        try validateSignature(contract.signature)

        guard !contract.capabilities.isEmpty else {
            throw OEMPluginValidationError.emptyField("capabilities")
        }
        try validateUniqueIdentifiers(contract.capabilities.map(\.identifier), kind: "capability")
        for capability in contract.capabilities {
            try validateNonempty(capability.identifier, field: "capability.identifier")
            try validateUniqueIdentifiers(capability.supportedTargets.map(\.identifier), kind: "target")
        }

        let capabilities = Dictionary(contract.capabilities.map { ($0.identifier, $0) }, uniquingKeysWith: { first, _ in first })
        try validateUniqueIdentifiers(contract.transportPlugins.map(\.identifier), kind: "transport plugin")
        try validateUniqueIdentifiers(contract.vehicleProfilePlugins.map(\.identifier), kind: "vehicle profile plugin")
        try validateUniqueIdentifiers(contract.protocolModules.map(\.identifier), kind: "protocol module")
        try validateUniqueIdentifiers(contract.diagnosticInterfaces.map(\.identifier), kind: "diagnostic interface")
        try validateUniqueIdentifiers(contract.configurationManifests.map(\.identifier), kind: "configuration manifest")
        try validateUniqueIdentifiers(contract.moduleDumpBackupRecords.map(\.identifier), kind: "module record")
        try validateUniqueIdentifiers(contract.pairingMetadata.map(\.identifier), kind: "pairing metadata")
        try validateUniqueIdentifiers(contract.calibrationMetadata.map(\.identifier), kind: "calibration metadata")
        try validateUniqueIdentifiers(contract.programmingProjects.map(\.identifier), kind: "programming project")
        try validateUniqueIdentifiers(contract.authorizationEvidence.map(\.identifier), kind: "authorization evidence")

        for transport in contract.transportPlugins {
            try validateNonempty(transport.identifier, field: "transport.identifier")
            guard !transport.protocolVersions.isEmpty else {
                throw OEMPluginValidationError.emptyField("transport.protocolVersions")
            }
            try validateNonempty(transport.requiredCapabilityIdentifier, field: "transport.requiredCapabilityIdentifier")
            _ = try requireCapability(
                transport.requiredCapabilityIdentifier,
                expectedKind: .transport,
                target: nil,
                capabilities: capabilities
            )
        }

        for profile in contract.vehicleProfilePlugins {
            try validateNonempty(profile.identifier, field: "vehicleProfile.identifier")
            try validateNonempty(profile.oemIdentifier, field: "vehicleProfile.oemIdentifier")
            guard !profile.supportedTargets.isEmpty else {
                throw OEMPluginValidationError.emptyField("vehicleProfile.supportedTargets")
            }
            try validateNonempty(profile.requiredCapabilityIdentifier, field: "vehicleProfile.requiredCapabilityIdentifier")
            let capability = try requireCapability(
                profile.requiredCapabilityIdentifier,
                expectedKind: .vehicleProfile,
                target: nil,
                capabilities: capabilities
            )
            for target in profile.supportedTargets {
                try requireCapabilityTarget(capability, target: target)
            }
        }

        for module in contract.protocolModules {
            try validateNonempty(module.identifier, field: "protocolModule.identifier")
            try validateNonempty(module.protocolVersion, field: "protocolModule.protocolVersion")
            guard !module.supportedTargets.isEmpty else {
                throw OEMPluginValidationError.emptyField("protocolModule.supportedTargets")
            }
            try validateNonempty(module.requiredCapabilityIdentifier, field: "protocolModule.requiredCapabilityIdentifier")
            let capability = try requireCapability(
                module.requiredCapabilityIdentifier,
                expectedKind: .protocolModule,
                target: nil,
                capabilities: capabilities
            )
            for target in module.supportedTargets {
                try requireCapabilityTarget(capability, target: target)
            }
        }

        for interface in contract.diagnosticInterfaces {
            try validateNonempty(interface.identifier, field: "diagnosticInterface.identifier")
            guard interface.executionBoundary == .localOnly else {
                throw OEMPluginValidationError.emptyField("diagnosticInterface.executionBoundary")
            }
            guard !interface.operationIdentifiers.isEmpty else {
                throw OEMPluginValidationError.emptyField("diagnosticInterface.operationIdentifiers")
            }
            guard !interface.supportedTargets.isEmpty else {
                throw OEMPluginValidationError.emptyField("diagnosticInterface.supportedTargets")
            }
            let expectedKind: PluginCapabilityKind
            switch interface.kind {
            case .diagnostics: expectedKind = .diagnostics
            case .liveData: expectedKind = .liveData
            case .diagnosticTroubleCodes: expectedKind = .diagnosticTroubleCodes
            case .serviceTest: expectedKind = .serviceTest
            }
            try validateNonempty(interface.requiredCapabilityIdentifier, field: "diagnosticInterface.requiredCapabilityIdentifier")
            let capability = try requireCapability(
                interface.requiredCapabilityIdentifier,
                expectedKind: expectedKind,
                target: nil,
                capabilities: capabilities
            )
            for target in interface.supportedTargets {
                try requireCapabilityTarget(capability, target: target)
            }
        }

        for manifest in contract.configurationManifests {
            try validateNonempty(manifest.identifier, field: "configurationManifest.identifier")
            try validateTargetFile(target: manifest.target, file: manifest.file)
            guard !manifest.supportedMediaTypes.isEmpty else {
                throw OEMPluginValidationError.emptyField("configurationManifest.supportedMediaTypes")
            }
            guard manifest.supportedMediaTypes.contains(where: { $0.caseInsensitiveCompare(manifest.file.mediaType) == .orderedSame }) else {
                throw OEMPluginValidationError.unsupportedMediaType(
                    expected: manifest.supportedMediaTypes.sorted(),
                    actual: manifest.file.mediaType
                )
            }
            if manifest.operation == .importConfiguration {
                try requireDigest(manifest.file)
            }
            let expectedKind: PluginCapabilityKind = manifest.operation == .importConfiguration
                ? .configurationImport
                : .configurationExport
            let capability = try requireCapability(
                manifest.requiredCapabilityIdentifier,
                expectedKind: expectedKind,
                target: manifest.target,
                capabilities: capabilities
            )
            try requireCapabilityTarget(capability, target: manifest.target)
        }

        for record in contract.moduleDumpBackupRecords {
            try validateNonempty(record.identifier, field: "moduleRecord.identifier")
            try validateNonempty(record.sourceAdapterIdentifier, field: "moduleRecord.sourceAdapterIdentifier")
            try validateTargetFile(target: record.target, file: record.file)
            try requireDigest(record.file)
            let expectedKind: PluginCapabilityKind = record.kind == .dump ? .moduleDump : .moduleBackup
            let capability = try requireCapability(
                record.requiredCapabilityIdentifier,
                expectedKind: expectedKind,
                target: record.target,
                capabilities: capabilities
            )
            try requireCapabilityTarget(capability, target: record.target)
        }

        let transportIdentifiers = Set(contract.transportPlugins.map(\.identifier))
        for pairing in contract.pairingMetadata {
            try validateNonempty(pairing.identifier, field: "pairing.identifier")
            try validateNonempty(pairing.adapterIdentifier, field: "pairing.adapterIdentifier")
            try validateNonempty(pairing.keyIdentifier, field: "pairing.keyIdentifier")
            guard transportIdentifiers.contains(pairing.transportPluginIdentifier) else {
                throw OEMPluginValidationError.missingCapability(pairing.transportPluginIdentifier)
            }
            let capability = try requireCapability(
                pairing.requiredCapabilityIdentifier,
                expectedKind: .pairing,
                target: nil,
                capabilities: capabilities
            )
            _ = capability
        }

        for calibration in contract.calibrationMetadata {
            try validateNonempty(calibration.identifier, field: "calibration.identifier")
            try validateTargetFile(target: calibration.target, file: calibration.file)
            try requireDigest(calibration.file)
            let importCapability = try requireCapability(
                calibration.importCapabilityIdentifier,
                expectedKind: .calibrationImport,
                target: calibration.target,
                capabilities: capabilities
            )
            try requireCapabilityTarget(importCapability, target: calibration.target)
            let verificationCapability = try requireCapability(
                calibration.verificationCapabilityIdentifier,
                expectedKind: .calibrationVerification,
                target: calibration.target,
                capabilities: capabilities
            )
            try requireCapabilityTarget(verificationCapability, target: calibration.target)
            if calibration.verificationStatus == .verified {
                guard let verifiedAt = calibration.verifiedAt,
                      verifiedAt >= calibration.importedAt,
                      !calibration.checks.isEmpty,
                      calibration.checks.allSatisfy(\.passed) else {
                    throw OEMPluginValidationError.invalidCalibrationVerification(calibration.identifier)
                }
            }
            if calibration.authorizationEvidenceIdentifier != nil {
                try requireEvidence(
                    calibration.authorizationEvidenceIdentifier!,
                    contract: contract,
                    target: nil,
                    expectedScope: "calibration"
                )
            }
        }

        if let safetyRequirements = contract.safetyRequirements {
            try validateSafetyRequirementStructure(safetyRequirements)
        }

        for project in contract.programmingProjects {
            try validateProgrammingProject(project, contract: contract, capabilities: capabilities)
        }

        if contract.configurationManifests.contains(where: { $0.operation == .importConfiguration && $0.allowsOverwrite }) {
            guard let requirements = contract.safetyRequirements,
                  let backup = requirements.backup,
                  backup.status == .satisfied,
                  let recovery = requirements.recovery,
                  recovery.status == .satisfied else {
                throw OEMPluginValidationError.missingSafetyGate(.backup)
            }
        }
    }

    private static func validateIdentity(_ identity: PluginIdentity) throws {
        try validateNonempty(identity.identifier, field: "identity.identifier")
        try validateNonempty(identity.displayName, field: "identity.displayName")
        try validateNonempty(identity.publisherIdentifier, field: "identity.publisherIdentifier")
        guard identity.version.major >= 0, identity.version.minor >= 0, identity.version.patch >= 0 else {
            throw OEMPluginValidationError.invalidVersion(identity.version.description)
        }
    }

    private static func validateSignature(_ signature: PluginSignature?) throws {
        guard let signature else {
            throw OEMPluginValidationError.missingPluginSignature
        }
        guard !signature.keyIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
              !signature.signatureValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw OEMPluginValidationError.invalidPluginSignature
        }
        guard isValidDigest(signature.signedContentDigest) else {
            throw OEMPluginValidationError.invalidPluginSignature
        }
    }

    private static func validateProgrammingProject(
        _ project: SupportedProgrammingProject,
        contract: OEMPluginContract,
        capabilities: [String: PluginCapability]
    ) throws {
        try validateNonempty(project.identifier, field: "programmingProject.identifier")
        try validateNonempty(project.projectIdentifier, field: "programmingProject.projectIdentifier")
        guard !project.modules.isEmpty else {
            throw OEMPluginValidationError.emptyField("programmingProject.modules")
        }
        guard !project.supportedOperations.isEmpty else {
            throw OEMPluginValidationError.emptyField("programmingProject.supportedOperations")
        }
        guard !project.requiredCapabilityIdentifiers.isEmpty else {
            throw OEMPluginValidationError.emptyField("programmingProject.requiredCapabilityIdentifiers")
        }
        guard !project.requiredAuthorizationEvidenceIdentifiers.isEmpty else {
            throw OEMPluginValidationError.missingProgrammingAuthorization
        }

        for module in project.modules {
            try validateNonempty(module.identifier, field: "programmingModule.identifier")
            guard module.target == project.target else {
                throw OEMPluginValidationError.unsupportedTarget(target: module.target.description, capability: project.identifier)
            }
            guard project.supportedOperations.contains(module.operation) else {
                throw OEMPluginValidationError.unsupportedProgrammingOperation(module.operation.rawValue)
            }
            try validateTargetFile(target: module.target, file: module.file)
            try requireDigest(module.file)
        }

        var hasProgrammingCapability = false
        for identifier in project.requiredCapabilityIdentifiers {
            let capability = try requireCapability(
                identifier,
                expectedKind: nil,
                target: project.target,
                capabilities: capabilities
            )
            try requireCapabilityTarget(capability, target: project.target)
            if capability.kind == .programming {
                hasProgrammingCapability = true
            } else if capability.kind != .projectManagement {
                throw OEMPluginValidationError.capabilityKindMismatch(
                    expected: .programming,
                    actual: capability.kind,
                    identifier: identifier
                )
            }
        }
        guard hasProgrammingCapability else {
            throw OEMPluginValidationError.capabilityKindMismatch(
                expected: .programming,
                actual: .projectManagement,
                identifier: project.requiredCapabilityIdentifiers[0]
            )
        }

        for evidenceIdentifier in project.requiredAuthorizationEvidenceIdentifiers {
            try requireEvidence(
                evidenceIdentifier,
                contract: contract,
                target: project.target,
                expectedScope: "programming"
            )
        }

        guard let requirements = contract.safetyRequirements else {
            throw OEMPluginValidationError.missingSafetyGate(.stablePower)
        }
        for kind in ProgrammingSafetyGateKind.allCases {
            guard let gate = requirements.gate(for: kind) else {
                throw OEMPluginValidationError.missingSafetyGate(kind)
            }
            guard gate.kind == kind else {
                throw OEMPluginValidationError.safetyGateKindMismatch(expected: kind, actual: gate.kind)
            }
            guard gate.status == .satisfied else {
                throw OEMPluginValidationError.unsatisfiedSafetyGate(kind)
            }
            guard !gate.evidenceIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw OEMPluginValidationError.missingSafetyGateEvidence(kind)
            }
            try requireEvidence(
                gate.evidenceIdentifier,
                contract: contract,
                target: nil,
                expectedScope: "safety"
            )
        }

        try requireSafetyDetails(requirements, contract: contract)
    }

    private static func requireSafetyDetails(
        _ requirements: ProgrammingSafetyRequirements,
        contract: OEMPluginContract
    ) throws {
        guard let power = requirements.stablePowerRequirement else {
            throw OEMPluginValidationError.missingSafetyRequirement(.stablePower)
        }
        guard power.minimumVoltage > 0, power.maximumVoltage >= power.minimumVoltage,
              power.maximumInterruptionMilliseconds >= 0 else {
            throw OEMPluginValidationError.invalidSafetyRequirement(.stablePower)
        }

        guard let backup = requirements.backupRequirement else {
            throw OEMPluginValidationError.missingSafetyRequirement(.backup)
        }
        guard !backup.backupRecordIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw OEMPluginValidationError.invalidSafetyRequirement(.backup)
        }
        guard let record = contract.moduleDumpBackupRecords.first(where: { $0.identifier == backup.backupRecordIdentifier }),
              record.kind == .backup else {
            throw OEMPluginValidationError.missingBackupRecord(backup.backupRecordIdentifier)
        }
        if backup.requiresVerifiedDigest, record.file.digest == nil {
            throw OEMPluginValidationError.missingDigest(record.file.identifier)
        }

        guard let recovery = requirements.recoveryRequirement else {
            throw OEMPluginValidationError.missingSafetyRequirement(.recovery)
        }
        guard !recovery.procedureIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw OEMPluginValidationError.invalidSafetyRequirement(.recovery)
        }

        guard let bench = requirements.benchValidationRequirement else {
            throw OEMPluginValidationError.missingSafetyRequirement(.benchValidation)
        }
        guard !bench.validationEvidenceIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw OEMPluginValidationError.invalidSafetyRequirement(.benchValidation)
        }
        try requireEvidence(
            bench.validationEvidenceIdentifier,
            contract: contract,
            target: nil,
            expectedScope: "safety"
        )

        guard let postWrite = requirements.postWriteVerificationRequirement else {
            throw OEMPluginValidationError.missingSafetyRequirement(.postWriteVerification)
        }
        guard !postWrite.verificationSteps.isEmpty,
              !postWrite.verificationEvidenceIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw OEMPluginValidationError.invalidSafetyRequirement(.postWriteVerification)
        }
        // Plugin-declared additional gates are fail-closed too: anything other than
        // `.satisfied` with evidence blocks the write.
        for gate in requirements.additionalGates {
            guard gate.status == .satisfied,
                  !gate.evidenceIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                throw OEMPluginValidationError.unsatisfiedAdditionalSafetyGate(gate.identifier)
            }
            try requireEvidence(
                gate.evidenceIdentifier,
                contract: contract,
                target: nil,
                expectedScope: "safety"
            )
        }
        try requireEvidence(
            postWrite.verificationEvidenceIdentifier,
            contract: contract,
            target: nil,
            expectedScope: "safety"
        )
    }

    private static func validateSafetyRequirementStructure(_ requirements: ProgrammingSafetyRequirements) throws {
        let declared: [(ProgrammingSafetyGateKind, SafetyGate?)] = [
            (.stablePower, requirements.stablePower),
            (.backup, requirements.backup),
            (.recovery, requirements.recovery),
            (.benchValidation, requirements.benchValidation),
            (.postWriteVerification, requirements.postWriteVerification)
        ]
        for (expected, gate) in declared {
            if let gate {
                try validateNonempty(gate.identifier, field: "safetyGate.identifier")
                guard gate.kind == expected else {
                    throw OEMPluginValidationError.safetyGateKindMismatch(expected: expected, actual: gate.kind)
                }
            }
        }
        try validateUniqueIdentifiers(requirements.additionalGates.map(\.identifier), kind: "safety gate")
    }

    private static func requireEvidence(
        _ identifier: String,
        contract: OEMPluginContract,
        target: PluginTargetIdentity?,
        expectedScope: String? = nil,
        now: Date = Date()
    ) throws {
        guard let evidence = contract.authorizationEvidence.first(where: { $0.identifier == identifier }) else {
            throw OEMPluginValidationError.missingAuthorizationEvidence(identifier)
        }
        try validateNonempty(evidence.scope, field: "authorizationEvidence.scope")
        try validateNonempty(evidence.issuer, field: "authorizationEvidence.issuer")
        if let expectedScope {
            guard evidence.scope == expectedScope else {
                throw OEMPluginValidationError.invalidAuthorizationScope(
                    expected: expectedScope,
                    actual: evidence.scope,
                    evidence: evidence.identifier
                )
            }
        }
        guard evidence.status == .approved else {
            throw OEMPluginValidationError.unauthorizedEvidence(identifier)
        }
        if let expiresAt = evidence.expiresAt, expiresAt <= now {
            throw OEMPluginValidationError.expiredAuthorizationEvidence(identifier)
        }
        if let documentDigest = evidence.documentDigest, !isValidDigest(documentDigest) {
            throw OEMPluginValidationError.invalidAuthorizationDocumentDigest(identifier)
        }
        if let target {
            guard evidence.targetIdentifier == target.identifier else {
                throw OEMPluginValidationError.authorizationScopeMismatch(
                    target: target.identifier,
                    evidence: evidence.identifier
                )
            }
        }
    }

    private static func requireCapability(
        _ identifier: String,
        expectedKind: PluginCapabilityKind?,
        target: PluginTargetIdentity?,
        capabilities: [String: PluginCapability]
    ) throws -> PluginCapability {
        guard let capability = capabilities[identifier] else {
            throw OEMPluginValidationError.missingCapability(identifier)
        }
        if let expectedKind, capability.kind != expectedKind {
            throw OEMPluginValidationError.capabilityKindMismatch(
                expected: expectedKind,
                actual: capability.kind,
                identifier: identifier
            )
        }
        if let target {
            try requireCapabilityTarget(capability, target: target)
        }
        return capability
    }

    private static func requireCapabilityTarget(
        _ capability: PluginCapability,
        target: PluginTargetIdentity
    ) throws {
        guard capability.supportedTargets.contains(target) else {
            throw OEMPluginValidationError.unsupportedTarget(
                target: target.description,
                capability: capability.identifier
            )
        }
    }

    private static func validateTargetFile(target: PluginTargetIdentity, file: PluginFileIdentity) throws {
        try validateNonempty(file.identifier, field: "file.identifier")
        try validateNonempty(file.fileName, field: "file.fileName")
        try validateNonempty(file.mediaType, field: "file.mediaType")
        guard file.target == target else {
            throw OEMPluginValidationError.targetFileMismatch(
                target: target.description,
                file: file.identifier
            )
        }
    }

    private static func requireDigest(_ file: PluginFileIdentity) throws {
        guard let digest = file.digest else {
            throw OEMPluginValidationError.missingDigest(file.identifier)
        }
        guard isValidDigest(digest) else {
            throw OEMPluginValidationError.invalidDigest(file.identifier)
        }
    }

    private static func isValidDigest(_ digest: ArtifactDigest) -> Bool {
        guard digest.hexadecimalValue.count == digest.expectedCharacterCount else { return false }
        return digest.hexadecimalValue.allSatisfy { character in
            character.isHexDigit && !character.isUppercase
        }
    }

    private static func validateNonempty(_ value: String, field: String) throws {
        guard !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            throw OEMPluginValidationError.emptyField(field)
        }
    }

    private static func validateUniqueIdentifiers(_ identifiers: [String], kind: String) throws {
        var seen = Set<String>()
        for identifier in identifiers {
            guard seen.insert(identifier).inserted else {
                throw OEMPluginValidationError.duplicateIdentifier(kind: kind, identifier: identifier)
            }
        }
    }
}
