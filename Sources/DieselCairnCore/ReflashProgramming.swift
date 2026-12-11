import Foundation
import CryptoKit
import DieselCairnModels

private func reflashSHA256Digest<Content: Encodable>(_ content: Content) -> String? {
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.sortedKeys]
    encoder.dateEncodingStrategy = .iso8601
    guard let data = try? encoder.encode(content) else { return nil }
    return SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
}

// MARK: - Adapter boundaries

public enum AdapterTransportKind: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case rp1210
    case j2534
    case nativeCAN
    case nativeSerial
}

public struct ProgrammingAdapterCapabilities: Codable, Equatable, Hashable, Sendable {
    public let classicJ1939: Bool
    public let j1939TransportProtocol: Bool
    public let j1587OverJ1708: Bool
    public let passThru: Bool
    public let maximumBaud: UInt32

    public init(
        classicJ1939: Bool,
        j1939TransportProtocol: Bool,
        j1587OverJ1708: Bool,
        passThru: Bool,
        maximumBaud: UInt32
    ) {
        self.classicJ1939 = classicJ1939
        self.j1939TransportProtocol = j1939TransportProtocol
        self.j1587OverJ1708 = j1587OverJ1708
        self.passThru = passThru
        self.maximumBaud = maximumBaud
    }
}

public struct ProgrammingAdapterDescription: Codable, Equatable, Hashable, Sendable {
    public let identifier: String
    public let displayName: String
    public let transport: AdapterTransportKind
    public let capabilities: ProgrammingAdapterCapabilities

    public init(identifier: String, displayName: String, transport: AdapterTransportKind, capabilities: ProgrammingAdapterCapabilities) {
        self.identifier = identifier
        self.displayName = displayName
        self.transport = transport
        self.capabilities = capabilities
    }
}

/// Opaque adapter control. The safe-write framework never interprets vendor command bytes.
public struct AdapterControlCommand: Codable, Equatable, Hashable, Sendable {
    public let identifier: String
    public let payload: Data

    public init(identifier: String, payload: Data = Data()) {
        self.identifier = identifier
        self.payload = payload
    }
}

/// The narrow transport seam used by a future verified live adapter.
public protocol VehicleAdapterSession: Sendable {
    var sessionID: UUID { get }
    var adapterDescription: ProgrammingAdapterDescription { get }

    func send(frame: J1939Frame) async throws
    func receive(timeout: TimeInterval) async throws -> J1939Frame
    func receiveReassembled(timeout: TimeInterval) async throws -> J1939TransportMessage
    func control(_ command: AdapterControlCommand) async throws -> Data
    func close() async throws
}

public enum ReflashExecutionBoundary: String, Codable, Equatable, Hashable, Sendable {
    case simulatorOnly
    case verifiedLiveProfile
}

public enum ReflashExecutionMode: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case simulator
    case live
}

public struct ProgrammingStep: Codable, Equatable, Hashable, Sendable {
    public let identifier: String
    public let summary: String

    public init(identifier: String, summary: String) {
        self.identifier = identifier
        self.summary = summary
    }
}

public struct ReflashProgramPlan: Codable, Equatable, Hashable, Sendable {
    public let targetIdentifier: String
    public let payloadDigest: ArtifactDigest
    public let steps: [ProgrammingStep]
    public let risks: [String]
    public let executionBoundary: ReflashExecutionBoundary
    public let digest: String

    public init(
        targetIdentifier: String,
        payloadDigest: ArtifactDigest,
        steps: [ProgrammingStep],
        risks: [String],
        executionBoundary: ReflashExecutionBoundary
    ) {
        self.targetIdentifier = targetIdentifier
        self.payloadDigest = payloadDigest
        self.steps = steps
        self.risks = risks
        self.executionBoundary = executionBoundary
        self.digest = reflashSHA256Digest(
            ReflashProgramPlanDigestContent(
                targetIdentifier: targetIdentifier,
                payloadDigest: payloadDigest,
                steps: steps,
                risks: risks,
                executionBoundary: executionBoundary
            )
        ) ?? ""
    }
}

private struct ReflashProgramPlanDigestContent: Encodable {
    let targetIdentifier: String
    let payloadDigest: ArtifactDigest
    let steps: [ProgrammingStep]
    let risks: [String]
    let executionBoundary: ReflashExecutionBoundary
}

public enum ReflashProgrammingPlanBuilder {
    public static let simulatorSteps = [
        ProgrammingStep(identifier: "simulator.validate", summary: "Validate the exact simulator target and artifact digest."),
        ProgrammingStep(identifier: "simulator.backup", summary: "Capture an immutable in-memory original image."),
        ProgrammingStep(identifier: "simulator.program", summary: "Replace the in-memory simulator image."),
        ProgrammingStep(identifier: "simulator.verify", summary: "Read back and compare the simulator image digest."),
        ProgrammingStep(identifier: "simulator.handshake", summary: "Observe the in-memory simulator state.")
    ]

    public static func simulatorPlan(
        target: ReflashTargetIdentity,
        payload: ReflashPayload,
        steps: [ProgrammingStep]
    ) -> ReflashProgramPlan {
        ReflashProgramPlan(
            targetIdentifier: target.identifier,
            payloadDigest: payload.digest,
            steps: steps,
            risks: simulatorRisks,
            executionBoundary: .simulatorOnly
        )
    }

    public static let simulatorRisks = [
        "SIMULATOR fixture only; no vehicle module can be changed.",
        "Opaque bytes only; no OEM container parser or calibration compatibility check exists.",
        "No seed/key challenge, protocol authentication, entitlement check, or live vendor session occurs.",
        "Automatic rollback is available only while this operation is active; no retained restore artifact survives the call."
    ]
}

public struct ProgrammingTargetDescriptor: Codable, Equatable, Hashable, Sendable {
    public let target: ReflashTargetIdentity
    public let observedAt: Date
    public let source: String

    public init(target: ReflashTargetIdentity, observedAt: Date = .now, source: String) {
        self.target = target
        self.observedAt = observedAt
        self.source = source
    }
}

public enum ProgrammingArtifactPurpose: String, Codable, Equatable, Hashable, Sendable {
    case sourceBackup
    case target
    case rollback
}

public struct CalibrationArtifact: Codable, Equatable, Hashable, Sendable {
    public let target: ReflashTargetIdentity
    public let bytes: Data
    public let digest: ArtifactDigest
    public let purpose: ProgrammingArtifactPurpose

    public init(
        target: ReflashTargetIdentity,
        bytes: Data,
        digest: ArtifactDigest? = nil,
        purpose: ProgrammingArtifactPurpose = .target
    ) {
        self.target = target
        self.bytes = bytes
        self.digest = digest ?? ReflashDigest.sha256(bytes)
        self.purpose = purpose
    }
}

public enum ProgrammingModuleState: String, Codable, Equatable, Hashable, Sendable {
    case knownGood
    case indeterminate
    case partiallyWritten
}

public enum ProgrammingWriteOutcome: String, Codable, Equatable, Hashable, Sendable {
    case success
    case failure
}

public struct ProgrammingWriteResult: Codable, Equatable, Hashable, Sendable {
    public let outcome: ProgrammingWriteOutcome
    public let moduleState: ProgrammingModuleState
    public let summary: String
    public let conditionSamples: [ProgrammingConditionSample]

    public init(
        outcome: ProgrammingWriteOutcome,
        moduleState: ProgrammingModuleState,
        summary: String,
        conditionSamples: [ProgrammingConditionSample] = []
    ) {
        self.outcome = outcome
        self.moduleState = moduleState
        self.summary = summary
        self.conditionSamples = conditionSamples
    }
}

public struct ProgrammingVerification: Codable, Equatable, Hashable, Sendable {
    public let passed: Bool
    public let identityMatches: Bool
    public let readbackDigest: ArtifactDigest?
    public let moduleState: ProgrammingModuleState
    public let completedSteps: [String]
    public let faultsBefore: [String]
    public let faultsAfter: [String]
    public let summary: String

    public init(
        passed: Bool,
        identityMatches: Bool,
        readbackDigest: ArtifactDigest?,
        moduleState: ProgrammingModuleState,
        completedSteps: [String] = [],
        faultsBefore: [String] = [],
        faultsAfter: [String] = [],
        summary: String
    ) {
        self.passed = passed
        self.identityMatches = identityMatches
        self.readbackDigest = readbackDigest
        self.moduleState = moduleState
        self.completedSteps = completedSteps
        self.faultsBefore = faultsBefore
        self.faultsAfter = faultsAfter
        self.summary = summary
    }
}

public enum ProgrammingFaultSeverity: String, Codable, Equatable, Hashable, Sendable {
    case informational
    case warning
    case critical
}

public struct ProgrammingFaultObservation: Codable, Equatable, Hashable, Sendable {
    public let source: String
    public let code: String
    public let severity: ProgrammingFaultSeverity
    public let summary: String

    public init(
        source: String,
        code: String,
        severity: ProgrammingFaultSeverity,
        summary: String = ""
    ) {
        self.source = source
        self.code = code
        self.severity = severity
        self.summary = summary
    }

    public var identity: String {
        "\(source.trimmingCharacters(in: .whitespacesAndNewlines)):\(code.trimmingCharacters(in: .whitespacesAndNewlines))"
    }
}

public struct ProgrammingConditionSample: Codable, Equatable, Hashable, Sendable {
    public let timestamp: Date
    public let supplyVoltage: Double
    public let maximumPowerInterruptionMilliseconds: Int
    public let adapterLinkAlive: Bool
    public let adapterHeartbeatAlive: Bool

    public init(
        timestamp: Date = .now,
        supplyVoltage: Double,
        maximumPowerInterruptionMilliseconds: Int,
        adapterLinkAlive: Bool,
        adapterHeartbeatAlive: Bool
    ) {
        self.timestamp = timestamp
        self.supplyVoltage = supplyVoltage
        self.maximumPowerInterruptionMilliseconds = maximumPowerInterruptionMilliseconds
        self.adapterLinkAlive = adapterLinkAlive
        self.adapterHeartbeatAlive = adapterHeartbeatAlive
    }
}

public enum ReflashIgnitionState: String, Codable, Equatable, Hashable, Sendable {
    case off
    case accessory
    case run
    case start
    case unknown
}

public enum ProgrammingCompatibilityDecision: String, Codable, Equatable, Hashable, Sendable {
    case notEvaluated
    case simulatorFixtureAccepted
    case rejected
}

public struct ProgrammingHandshakeResult: Codable, Equatable, Hashable, Sendable {
    public let passed: Bool
    public let moduleState: ProgrammingModuleState
    public let summary: String

    public init(passed: Bool, moduleState: ProgrammingModuleState, summary: String) {
        self.passed = passed
        self.moduleState = moduleState
        self.summary = summary
    }
}

/// Vendor-neutral protocol seam. Vendor command grammar belongs only in a verified implementation.
public protocol ProgrammingProtocolAdapter: Sendable {
    var targetIdentity: ReflashTargetIdentity { get }
    var executionBoundary: ReflashExecutionBoundary { get }

    func plannedSteps(for operation: ProgrammingOperation) async throws -> [ProgrammingStep]
    func readIdentity() async throws -> ProgrammingTargetDescriptor
    func readCalibration() async throws -> CalibrationArtifact
    func validateRollbackReadiness() async throws -> ProgrammingHandshakeResult
    func readFaults() async throws -> [ProgrammingFaultObservation]
    func writeCalibration(_ artifact: CalibrationArtifact) async throws -> ProgrammingWriteResult
    func verifyReadback(expected: CalibrationArtifact) async throws -> ProgrammingVerification
    func observePostWriteState() async throws -> ProgrammingHandshakeResult
}

// MARK: - Target profile and simulator fixture

public enum ReflashPowerThresholdSource: Codable, Equatable, Hashable, Sendable {
    case simulatorFixture(identifier: String)
    case verifiedTargetProfile(identifier: String)
}

public struct ReflashTargetProfile: Codable, Equatable, Hashable, Sendable {
    public let identifier: String
    public let target: ReflashTargetIdentity
    public let safetyRequirements: ProgrammingSafetyRequirements
    public let powerThresholdSource: ReflashPowerThresholdSource
    public let executionBoundary: ReflashExecutionBoundary

    public init(
        identifier: String,
        target: ReflashTargetIdentity,
        safetyRequirements: ProgrammingSafetyRequirements,
        powerThresholdSource: ReflashPowerThresholdSource,
        executionBoundary: ReflashExecutionBoundary
    ) {
        self.identifier = identifier
        self.target = target
        self.safetyRequirements = safetyRequirements
        self.powerThresholdSource = powerThresholdSource
        self.executionBoundary = executionBoundary
    }

    /// Creates a profile whose numeric power values are explicitly simulator fixture parameters.
    public static func simulator(
        target: ReflashTargetIdentity,
        fixtureIdentifier: String = "diagnostic-simulator.default"
    ) -> ReflashTargetProfile {
        let requirements = ProgrammingSafetyRequirements(
            stablePower: SafetyGate(
                identifier: "gate.simulator.stable-power",
                kind: .stablePower,
                status: .satisfied,
                evidenceIdentifier: "simulator.fixture.stable-power",
                summary: "Simulator fixture power measurement; not a vehicle requirement."
            ),
            backup: SafetyGate(
                identifier: "gate.simulator.backup",
                kind: .backup,
                status: .satisfied,
                evidenceIdentifier: "simulator.fixture.backup-policy",
                summary: "The simulator adapter exposes a verified immutable in-memory backup capability; runtime capture occurs in the BACKUP phase."
            ),
            recovery: SafetyGate(
                identifier: "gate.simulator.recovery",
                kind: .recovery,
                status: .satisfied,
                evidenceIdentifier: "simulator.fixture.recovery",
                summary: "The simulator adapter exposes an in-memory restore path."
            ),
            benchValidation: SafetyGate(
                identifier: "gate.simulator.bench-validation",
                kind: .benchValidation,
                status: .satisfied,
                evidenceIdentifier: "simulator.fixture.bench-validation",
                summary: "The isolated diagnostic simulator fixture is accepted for this dry run."
            ),
            postWriteVerification: SafetyGate(
                identifier: "gate.simulator.post-write-verification",
                kind: .postWriteVerification,
                status: .satisfied,
                evidenceIdentifier: "simulator.fixture.post-write-verification",
                summary: "The simulator adapter performs an in-memory readback digest comparison."
            ),
            stablePowerRequirement: StablePowerRequirement(
                minimumVoltage: 12.0,
                maximumVoltage: 16.0,
                maximumInterruptionMilliseconds: 100
            ),
            backupRequirement: BackupRequirement(backupRecordIdentifier: "simulator.backup"),
            recoveryRequirement: RecoveryRequirement(
                procedureIdentifier: "simulator.recovery.in-memory-restore",
                rollbackArtifactIdentifier: "simulator.backup"
            ),
            benchValidationRequirement: BenchValidationRequirement(
                validationEvidenceIdentifier: "simulator.fixture.bench-validation",
                acceptedFixtureIdentifiers: [fixtureIdentifier]
            ),
            postWriteVerificationRequirement: PostWriteVerificationRequirement(
                verificationEvidenceIdentifier: "simulator.fixture.post-write-verification",
                verificationSteps: [
                    "Read the simulated module identity.",
                    "Read back the simulated calibration bytes.",
                    "Compare the readback SHA-256 with the target payload digest."
                ]
            )
        )

        return ReflashTargetProfile(
            identifier: "profile.simulator.\(fixtureIdentifier)",
            target: target,
            safetyRequirements: requirements,
            powerThresholdSource: .simulatorFixture(identifier: fixtureIdentifier),
            executionBoundary: .simulatorOnly
        )
    }
}

/// Snapshot of the isolated bench. Its values are fixture inputs, not vehicle measurements.
public struct ReflashSimulatorSnapshot: Codable, Equatable, Hashable, Sendable {
    public let isSessionRunning: Bool
    public let virtualAdapterConnected: Bool
    public let adapterHardwareHealthy: Bool
    public let adapterHeartbeatAlive: Bool
    public let adapterAndBusBitratesMatch: Bool
    public let moduleNodeOnline: Bool
    public let ignitionState: ReflashIgnitionState
    public let supplyVoltage: Double
    public let maximumPowerInterruptionMilliseconds: Int
    public let fixtureIdentifier: String

    public init(
        isSessionRunning: Bool,
        virtualAdapterConnected: Bool,
        adapterHardwareHealthy: Bool,
        adapterHeartbeatAlive: Bool,
        adapterAndBusBitratesMatch: Bool,
        moduleNodeOnline: Bool,
        ignitionState: ReflashIgnitionState,
        supplyVoltage: Double,
        maximumPowerInterruptionMilliseconds: Int = 0,
        fixtureIdentifier: String = "diagnostic-simulator.default"
    ) {
        self.isSessionRunning = isSessionRunning
        self.virtualAdapterConnected = virtualAdapterConnected
        self.adapterHardwareHealthy = adapterHardwareHealthy
        self.adapterHeartbeatAlive = adapterHeartbeatAlive
        self.adapterAndBusBitratesMatch = adapterAndBusBitratesMatch
        self.moduleNodeOnline = moduleNodeOnline
        self.ignitionState = ignitionState
        self.supplyVoltage = supplyVoltage
        self.maximumPowerInterruptionMilliseconds = maximumPowerInterruptionMilliseconds
        self.fixtureIdentifier = fixtureIdentifier
    }
}

// MARK: - Request, preflight, and result models

public struct ReflashPayload: Codable, Equatable, Hashable, Sendable {
    public static let maximumByteCount = 64 * 1024 * 1024

    public let fileName: String
    public let bytes: Data
    public let digest: ArtifactDigest

    public init(fileName: String, bytes: Data) {
        self.fileName = fileName
        self.bytes = bytes
        self.digest = ReflashDigest.sha256(bytes)
    }
}

public struct ReflashWriteRequest: Codable, Equatable, Hashable, Sendable {
    public let operationID: UUID
    public let mode: ReflashExecutionMode
    public let target: ReflashTargetIdentity
    public let payload: ReflashPayload
    public let operatorIdentifier: String
    public let operatorConsent: Bool
    public let approvedPlanDigest: String
    public let simulatorSnapshot: ReflashSimulatorSnapshot

    public init(
        operationID: UUID = UUID(),
        mode: ReflashExecutionMode = .simulator,
        target: ReflashTargetIdentity,
        payload: ReflashPayload,
        operatorIdentifier: String,
        operatorConsent: Bool,
        approvedPlanDigest: String,
        simulatorSnapshot: ReflashSimulatorSnapshot
    ) {
        self.operationID = operationID
        self.mode = mode
        self.target = target
        self.payload = payload
        self.operatorIdentifier = operatorIdentifier
        self.operatorConsent = operatorConsent
        self.approvedPlanDigest = approvedPlanDigest
        self.simulatorSnapshot = simulatorSnapshot
    }
}

public enum ReflashPreflightCheckKind: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case executionBoundary
    case exactTarget
    case observedTarget
    case payloadIntegrity
    case payloadFormat
    case compatibilityDecision
    case administrativeAuthorization
    case operatorConsent
    case planApproval
    case simulatorSession
    case adapterHealth
    case adapterHeartbeat
    case bitrateMatch
    case ignitionState
    case moduleAvailability
    case rollbackDryRun
    case faultBaseline
}

public struct ReflashPreflightCheck: Codable, Equatable, Hashable, Sendable {
    public let kind: ReflashPreflightCheckKind
    public let passed: Bool
    public let summary: String
    public let blockers: [String]

    public init(kind: ReflashPreflightCheckKind, passed: Bool, summary: String, blockers: [String] = []) {
        self.kind = kind
        self.passed = passed
        self.summary = summary
        self.blockers = blockers
    }
}

public struct ReflashSafetyGateReport: Codable, Equatable, Hashable, Sendable {
    public let kind: ProgrammingSafetyGateKind
    public let gate: SafetyGate
    public let passed: Bool
    public let blockers: [String]

    public init(kind: ProgrammingSafetyGateKind, gate: SafetyGate, passed: Bool, blockers: [String] = []) {
        self.kind = kind
        self.gate = gate
        self.passed = passed
        self.blockers = blockers
    }
}

public struct ReflashPreflightReport: Codable, Equatable, Hashable, Sendable {
    public let passed: Bool
    public let checks: [ReflashPreflightCheck]
    public let safetyGates: [ReflashSafetyGateReport]
    public let additionalSafetyGates: [SafetyGate]
    public let blockers: [String]

    public init(
        passed: Bool,
        checks: [ReflashPreflightCheck],
        safetyGates: [ReflashSafetyGateReport],
        additionalSafetyGates: [SafetyGate] = [],
        blockers: [String]
    ) {
        self.passed = passed
        self.checks = checks
        self.safetyGates = safetyGates
        self.additionalSafetyGates = additionalSafetyGates
        self.blockers = blockers
    }
}

public enum ReflashWriteState: String, Codable, Equatable, Hashable, Sendable {
    case completed
    case aborted
    case blocked
}

// MARK: - Operation journal

public enum ReflashPhase: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case validate
    case backup
    case prepare
    case confirm
    case program
    case verify
    case handshake
    case complete
    case rollback
    case abort
}

public enum ReflashEventOutcome: String, Codable, Equatable, Hashable, Sendable {
    case info
    case success
    case failure
}

public struct ReflashOperationEvent: Codable, Equatable, Hashable, Sendable {
    public let timestamp: Date
    public let phase: ReflashPhase
    public let outcome: ReflashEventOutcome
    public let message: String
    public let detail: [String: String]

    public init(
        timestamp: Date = .now,
        phase: ReflashPhase,
        outcome: ReflashEventOutcome,
        message: String,
        detail: [String: String] = [:]
    ) {
        self.timestamp = timestamp
        self.phase = phase
        self.outcome = outcome
        self.message = message
        self.detail = detail
    }
}

public struct ReflashArtifactReference: Codable, Equatable, Hashable, Sendable {
    public let identifier: String
    public let sha256: ArtifactDigest
    public let byteCount: Int
    public let mediaType: String

    public init(identifier: String, sha256: ArtifactDigest, byteCount: Int, mediaType: String = "application/octet-stream") {
        self.identifier = identifier
        self.sha256 = sha256
        self.byteCount = byteCount
        self.mediaType = mediaType
    }
}

public enum ReflashRollbackAvailability: String, Codable, Equatable, Hashable, Sendable {
    case notNeeded
    case ready
    case offered
    case restored
    case unavailable
    case terminalRecoveryRequired
}

public struct ReflashOperationLog: Codable, Equatable, Hashable, Sendable {
    public let operationID: UUID
    public let startedAt: Date
    public let completedAt: Date?
    public let operatorIdentifier: String
    public let target: ReflashTargetIdentity
    public let sourceArtifact: ReflashArtifactReference?
    public let targetArtifact: ReflashArtifactReference
    public let authorizationAudit: ReflashAuthorizationAuditRecord?
    public let compatibilityDecision: ProgrammingCompatibilityDecision
    public let programPlan: ReflashProgramPlan?
    public let preflightChecks: [ReflashPreflightCheck]
    public let safetyGates: [SafetyGate]
    public let additionalSafetyGates: [SafetyGate]
    public let simulatorSnapshot: ReflashSimulatorSnapshot?
    public let conditionSamples: [ProgrammingConditionSample]
    public let faultsBefore: [ProgrammingFaultObservation]
    public let faultsAfter: [ProgrammingFaultObservation]
    public let events: [ReflashOperationEvent]
    public let verificationResult: ProgrammingVerification?
    public let finalState: ReflashWriteState
    public let rollbackAvailability: ReflashRollbackAvailability
    public let protocolAuthenticationStatus: ReflashProtocolAuthenticationStatus
    public let protocolAuthenticationSummary: String
    public let logDigest: String
}

private struct ReflashOperationLogDigestContent: Encodable {
    let operationID: UUID
    let startedAt: Date
    let completedAt: Date?
    let operatorIdentifier: String
    let target: ReflashTargetIdentity
    let sourceArtifact: ReflashArtifactReference?
    let targetArtifact: ReflashArtifactReference
    let authorizationAudit: ReflashAuthorizationAuditRecord?
    let compatibilityDecision: ProgrammingCompatibilityDecision
    let programPlan: ReflashProgramPlan?
    let preflightChecks: [ReflashPreflightCheck]
    let safetyGates: [SafetyGate]
    let additionalSafetyGates: [SafetyGate]
    let simulatorSnapshot: ReflashSimulatorSnapshot?
    let conditionSamples: [ProgrammingConditionSample]
    let faultsBefore: [ProgrammingFaultObservation]
    let faultsAfter: [ProgrammingFaultObservation]
    let events: [ReflashOperationEvent]
    let verificationResult: ProgrammingVerification?
    let finalState: ReflashWriteState
    let rollbackAvailability: ReflashRollbackAvailability
    let protocolAuthenticationStatus: ReflashProtocolAuthenticationStatus
    let protocolAuthenticationSummary: String
}

private extension ReflashOperationLog {
    var digestContent: ReflashOperationLogDigestContent {
        ReflashOperationLogDigestContent(
            operationID: operationID,
            startedAt: startedAt,
            completedAt: completedAt,
            operatorIdentifier: operatorIdentifier,
            target: target,
            sourceArtifact: sourceArtifact,
            targetArtifact: targetArtifact,
            authorizationAudit: authorizationAudit,
            compatibilityDecision: compatibilityDecision,
            programPlan: programPlan,
            preflightChecks: preflightChecks,
            safetyGates: safetyGates,
            additionalSafetyGates: additionalSafetyGates,
            simulatorSnapshot: simulatorSnapshot,
            conditionSamples: conditionSamples,
            faultsBefore: faultsBefore,
            faultsAfter: faultsAfter,
            events: events,
            verificationResult: verificationResult,
            finalState: finalState,
            rollbackAvailability: rollbackAvailability,
            protocolAuthenticationStatus: protocolAuthenticationStatus,
            protocolAuthenticationSummary: protocolAuthenticationSummary
        )
    }
}

public extension ReflashOperationLog {
    /// Recomputes the digest over the canonical journal content.
    var hasValidDigest: Bool {
        guard let computedDigest = reflashSHA256Digest(digestContent) else { return false }
        return computedDigest == logDigest
    }
}

public final class ReflashOperationJournal {
    private let operationID: UUID
    private let startedAt: Date
    private let operatorIdentifier: String
    private let target: ReflashTargetIdentity
    private let targetArtifact: ReflashArtifactReference
    private let authorizationAudit: ReflashAuthorizationAuditRecord?
    private let additionalSafetyGates: [SafetyGate]
    private let simulatorSnapshot: ReflashSimulatorSnapshot?
    private var compatibilityDecision: ProgrammingCompatibilityDecision = .notEvaluated
    private var programPlan: ReflashProgramPlan?
    private var checks: [ReflashPreflightCheck] = []
    private var events: [ReflashOperationEvent] = []
    private var gates: [SafetyGate] = []
    private var conditionSamples: [ProgrammingConditionSample] = []
    private var faultsBefore: [ProgrammingFaultObservation] = []
    private var faultsAfter: [ProgrammingFaultObservation] = []

    public init(
        operationID: UUID,
        startedAt: Date,
        operatorIdentifier: String,
        target: ReflashTargetIdentity,
        targetArtifact: ReflashArtifactReference,
        authorization: ReflashAuthorizationRecord?,
        additionalSafetyGates: [SafetyGate] = [],
        simulatorSnapshot: ReflashSimulatorSnapshot? = nil
    ) {
        self.operationID = operationID
        self.startedAt = startedAt
        self.operatorIdentifier = operatorIdentifier
        self.target = target
        self.targetArtifact = targetArtifact
        self.authorizationAudit = authorization.map(ReflashAuthorizationAuditRecord.init)
        self.additionalSafetyGates = additionalSafetyGates
        self.simulatorSnapshot = simulatorSnapshot
    }

    public func append(
        _ phase: ReflashPhase,
        _ outcome: ReflashEventOutcome,
        _ message: String,
        detail: [String: String] = [:]
    ) {
        events.append(ReflashOperationEvent(phase: phase, outcome: outcome, message: message, detail: detail))
    }

    public func record(check: ReflashPreflightCheck) {
        checks.removeAll { $0.kind == check.kind }
        checks.append(check)
    }

    public func record(gate: SafetyGate) {
        gates.removeAll { $0.kind == gate.kind }
        gates.append(gate)
    }

    public func record(compatibilityDecision: ProgrammingCompatibilityDecision) {
        self.compatibilityDecision = compatibilityDecision
    }

    public func record(plan: ReflashProgramPlan) {
        programPlan = plan
    }

    public func record(conditionSamples: [ProgrammingConditionSample]) {
        self.conditionSamples.append(contentsOf: conditionSamples)
    }

    public func record(faultsBefore: [ProgrammingFaultObservation]) {
        self.faultsBefore = faultsBefore
    }

    public func record(faultsAfter: [ProgrammingFaultObservation]) {
        self.faultsAfter = faultsAfter
    }

    public func snapshot(
        sourceArtifact: ReflashArtifactReference?,
        verificationResult: ProgrammingVerification?,
        finalState: ReflashWriteState,
        rollbackAvailability: ReflashRollbackAvailability,
        completedAt: Date = .now
    ) -> ReflashOperationLog {
        let content = ReflashOperationLogDigestContent(
            operationID: operationID,
            startedAt: startedAt,
            completedAt: completedAt,
            operatorIdentifier: operatorIdentifier,
            target: target,
            sourceArtifact: sourceArtifact,
            targetArtifact: targetArtifact,
            authorizationAudit: authorizationAudit,
            compatibilityDecision: compatibilityDecision,
            programPlan: programPlan,
            preflightChecks: checks.sorted { $0.kind.rawValue < $1.kind.rawValue },
            safetyGates: gates.sorted { $0.kind.rawValue < $1.kind.rawValue },
            additionalSafetyGates: additionalSafetyGates.sorted { $0.identifier < $1.identifier },
            simulatorSnapshot: simulatorSnapshot,
            conditionSamples: conditionSamples,
            faultsBefore: faultsBefore,
            faultsAfter: faultsAfter,
            events: events,
            verificationResult: verificationResult,
            finalState: finalState,
            rollbackAvailability: rollbackAvailability,
            protocolAuthenticationStatus: .notAttempted,
            protocolAuthenticationSummary: "No seed/key challenge, protocol authentication, or live vendor session was performed."
        )
        let digest = reflashSHA256Digest(content) ?? ""

        return ReflashOperationLog(
            operationID: operationID,
            startedAt: startedAt,
            completedAt: completedAt,
            operatorIdentifier: operatorIdentifier,
            target: target,
            sourceArtifact: sourceArtifact,
            targetArtifact: targetArtifact,
            authorizationAudit: authorizationAudit,
            compatibilityDecision: content.compatibilityDecision,
            programPlan: content.programPlan,
            preflightChecks: content.preflightChecks,
            safetyGates: content.safetyGates,
            additionalSafetyGates: content.additionalSafetyGates,
            simulatorSnapshot: simulatorSnapshot,
            conditionSamples: content.conditionSamples,
            faultsBefore: content.faultsBefore,
            faultsAfter: content.faultsAfter,
            events: events,
            verificationResult: verificationResult,
            finalState: finalState,
            rollbackAvailability: rollbackAvailability,
            protocolAuthenticationStatus: content.protocolAuthenticationStatus,
            protocolAuthenticationSummary: content.protocolAuthenticationSummary,
            logDigest: digest
        )
    }
}

public struct ReflashWriteOutcome: Codable, Equatable, Hashable, Sendable {
    public let state: ReflashWriteState
    public let phase: ReflashPhase
    public let message: String
    public let preflight: ReflashPreflightReport
    public let operationLog: ReflashOperationLog

    public init(
        state: ReflashWriteState,
        phase: ReflashPhase,
        message: String,
        preflight: ReflashPreflightReport,
        operationLog: ReflashOperationLog
    ) {
        self.state = state
        self.phase = phase
        self.message = message
        self.preflight = preflight
        self.operationLog = operationLog
    }
}

// MARK: - Vendor-neutral safe-write engine

/// Executes the simulator-only safe-write workflow. No method in this type sends a vehicle command.
public struct ReflashProgrammingEngine {
    public init() {}

    public func execute(
        request: ReflashWriteRequest,
        authorization: ReflashAuthorizationRecord?,
        profile: ReflashTargetProfile,
        adapter: any ProgrammingProtocolAdapter
    ) async -> ReflashWriteOutcome {
        let startedAt = Date.now
        let targetArtifact = ReflashArtifactReference(
            identifier: "calibration-payload-\(request.payload.digest.hexadecimalValue.prefix(12)).bin",
            sha256: request.payload.digest,
            byteCount: request.payload.bytes.count
        )
        let journal = ReflashOperationJournal(
            operationID: request.operationID,
            startedAt: startedAt,
            operatorIdentifier: request.operatorIdentifier,
            target: request.target,
            targetArtifact: targetArtifact,
            authorization: authorization,
            additionalSafetyGates: profile.safetyRequirements.additionalGates,
            simulatorSnapshot: request.simulatorSnapshot
        )
        journal.append(.validate, .info, "Validation started.")

        var checks: [ReflashPreflightCheck] = []
        var safetyReports: [ReflashSafetyGateReport] = []
        var compatibilityDecision: ProgrammingCompatibilityDecision = .notEvaluated
        var faultsBefore: [ProgrammingFaultObservation] = []
        let additionalGates = profile.safetyRequirements.additionalGates

        func addCheck(_ kind: ReflashPreflightCheckKind, _ passed: Bool, _ summary: String, blockers: [String] = []) {
            let check = ReflashPreflightCheck(kind: kind, passed: passed, summary: summary, blockers: blockers)
            checks.removeAll { $0.kind == kind }
            checks.append(check)
            journal.record(check: check)
        }

        func addGate(_ kind: ProgrammingSafetyGateKind, _ passed: Bool, _ summary: String, blockers: [String] = []) {
            let declared = profile.safetyRequirements.gate(for: kind)
            let gate = SafetyGate(
                identifier: declared?.identifier ?? "gate.\(kind.rawValue)",
                kind: kind,
                status: passed ? .satisfied : .pending,
                evidenceIdentifier: declared?.evidenceIdentifier ?? "",
                summary: summary
            )
            safetyReports.removeAll { $0.kind == kind }
            safetyReports.append(ReflashSafetyGateReport(kind: kind, gate: gate, passed: passed, blockers: blockers))
            journal.record(gate: gate)
        }

        let executionBoundaryAccepted = request.mode == .simulator
            && profile.executionBoundary == .simulatorOnly
            && adapter.executionBoundary == .simulatorOnly
        addCheck(
            .executionBoundary,
            executionBoundaryAccepted,
            request.mode == .simulator
                ? "SIMULATOR execution boundary; no live transport is available."
                : "Live reflash execution is not implemented.",
            blockers: request.mode == .simulator
                ? (executionBoundaryAccepted ? [] : ["Only a simulator-only profile and adapter may execute this workflow."])
                : ["Live reflash execution is blocked until an exact target protocol profile is verified."]
        )

        let targetIssues = request.target.validationIssues()
        let profileTargetMatches = profile.target == request.target
        let authorizationTargetMatches = authorization?.target == request.target
        addCheck(
            .exactTarget,
            targetIssues.isEmpty && profileTargetMatches && authorizationTargetMatches,
            targetIssues.isEmpty && profileTargetMatches && authorizationTargetMatches
                ? "Exact target identity is resolved and matches the authorization/profile."
                : "Exact target identity is unresolved or does not match the authorization/profile.",
            blockers: targetIssues
                + (profileTargetMatches ? [] : ["The target profile does not match the requested target."])
                + (authorizationTargetMatches ? [] : ["The authorization does not match the requested target."])
        )

        if executionBoundaryAccepted {
            do {
                let observed = try await adapter.readIdentity()
                addCheck(
                    .observedTarget,
                    observed.target == request.target,
                    observed.target == request.target
                        ? "Observed simulator module identity matches the requested target."
                        : "Observed simulator module identity does not match the requested target.",
                    blockers: observed.target == request.target ? [] : ["Observed target '\(observed.target.identifier)' does not match requested target '\(request.target.identifier)'."]
                )
            } catch {
                addCheck(.observedTarget, false, "The simulator module identity could not be read.", blockers: [error.localizedDescription])
            }
        } else {
            addCheck(
                .observedTarget,
                false,
                "The adapter was not queried because the execution boundary failed.",
                blockers: ["No adapter method is called until the simulator-only execution boundary passes."]
            )
        }

        let payloadAccepted = !request.payload.bytes.isEmpty
            && request.payload.bytes.count <= ReflashPayload.maximumByteCount
            && request.payload.digest == ReflashDigest.sha256(request.payload.bytes)
        addCheck(
            .payloadIntegrity,
            payloadAccepted,
            payloadAccepted ? "Payload SHA-256 and size were verified." : "Payload is empty, oversized, or failed digest verification.",
            blockers: payloadAccepted ? [] : ["The payload must contain 1...\(ReflashPayload.maximumByteCount) bytes and match its computed SHA-256."]
        )
        let payloadFormatAccepted = executionBoundaryAccepted
        addCheck(
            .payloadFormat,
            payloadFormatAccepted,
            payloadFormatAccepted
                ? "SIMULATOR opaque payload format accepted as fixture bytes only; no OEM container parser exists."
                : "No payload-format parser is available outside the simulator-only boundary.",
            blockers: payloadFormatAccepted ? [] : ["The simulator workflow requires an execution boundary that passes before opaque payload bytes are accepted."]
        )
        compatibilityDecision = executionBoundaryAccepted && payloadAccepted && payloadFormatAccepted
            ? .simulatorFixtureAccepted
            : .rejected
        journal.record(compatibilityDecision: compatibilityDecision)
        addCheck(
            .compatibilityDecision,
            compatibilityDecision == .simulatorFixtureAccepted,
            compatibilityDecision == .simulatorFixtureAccepted
                ? "SIMULATOR fixture compatibility decision accepted; no OEM calibration compatibility was evaluated."
                : "The simulator fixture compatibility decision was rejected.",
            blockers: compatibilityDecision == .simulatorFixtureAccepted
                ? []
                : ["The payload must pass simulator format and integrity checks before the fixture compatibility decision can be accepted."]
        )

        let authorizationBlockers = administrativeAuthorizationBlockers(
            authorization,
            target: request.target,
            now: startedAt
        )
        addCheck(
            .administrativeAuthorization,
            authorizationBlockers.isEmpty,
            authorizationBlockers.isEmpty
                ? "Administrative evidence is approved for the exact target; protocol authentication was not attempted."
                : "Administrative authorization evidence is not valid for this target.",
            blockers: authorizationBlockers
        )

        let operatorAccepted = !request.operatorIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            && request.operatorConsent
        addCheck(
            .operatorConsent,
            operatorAccepted,
            operatorAccepted ? "Operator identity and explicit consent were recorded." : "Operator identity and explicit consent are required.",
            blockers: operatorAccepted ? [] : ["Record a non-empty operator identifier and explicit operator consent."]
        )

        let snapshot = request.simulatorSnapshot
        addCheck(
            .simulatorSession,
            snapshot.isSessionRunning && snapshot.virtualAdapterConnected,
            snapshot.isSessionRunning && snapshot.virtualAdapterConnected
                ? "The isolated simulator session is running."
                : "The isolated simulator session is not connected.",
            blockers: snapshot.isSessionRunning && snapshot.virtualAdapterConnected ? [] : ["Start the isolated virtual bench before a simulator dry run."]
        )
        addCheck(
            .adapterHealth,
            snapshot.adapterHardwareHealthy,
            snapshot.adapterHardwareHealthy ? "Simulator adapter stages are healthy." : "A simulator adapter stage is unhealthy.",
            blockers: snapshot.adapterHardwareHealthy ? [] : ["The simulator adapter MCU, controller, transceiver, and firmware stages must all be healthy."]
        )
        addCheck(
            .adapterHeartbeat,
            snapshot.adapterHeartbeatAlive,
            snapshot.adapterHeartbeatAlive ? "Simulator adapter heartbeat is alive." : "Simulator adapter heartbeat is not alive.",
            blockers: snapshot.adapterHeartbeatAlive ? [] : ["The simulator adapter heartbeat must be alive."]
        )
        addCheck(
            .bitrateMatch,
            snapshot.adapterAndBusBitratesMatch,
            snapshot.adapterAndBusBitratesMatch ? "Simulator adapter and bus bitrates match." : "Simulator adapter and bus bitrates differ.",
            blockers: snapshot.adapterAndBusBitratesMatch ? [] : ["The simulator adapter and bus bitrates must match."]
        )
        addCheck(
            .ignitionState,
            snapshot.ignitionState == .run,
            snapshot.ignitionState == .run
                ? "SIMULATOR fixture ignition state is run."
                : "SIMULATOR fixture ignition state is not run.",
            blockers: snapshot.ignitionState == .run
                ? []
                : ["The simulator fixture ignition state must be 'run' before programming."]
        )
        addCheck(
            .moduleAvailability,
            snapshot.moduleNodeOnline,
            snapshot.moduleNodeOnline ? "The selected simulator module node is online." : "The selected simulator module node is offline.",
            blockers: snapshot.moduleNodeOnline ? [] : ["The selected simulator module node must be online."]
        )

        if executionBoundaryAccepted {
            do {
                let readiness = try await adapter.validateRollbackReadiness()
                let readinessPassed = readiness.passed && readiness.moduleState == .knownGood
                addCheck(
                    .rollbackDryRun,
                    readinessPassed,
                    readinessPassed
                        ? "SIMULATOR rollback capability self-check passed."
                        : "SIMULATOR rollback capability self-check failed.",
                    blockers: readinessPassed ? [] : [readiness.summary]
                )
            } catch {
                addCheck(.rollbackDryRun, false, "The simulator rollback capability could not be checked.", blockers: [error.localizedDescription])
            }

            do {
                faultsBefore = try await adapter.readFaults()
                journal.record(faultsBefore: faultsBefore)
                let criticalBaseline = faultsBefore.filter { $0.severity == .critical }
                addCheck(
                    .faultBaseline,
                    criticalBaseline.isEmpty,
                    criticalBaseline.isEmpty
                        ? "SIMULATOR DM1/DM2 baseline contains no critical fault."
                        : "SIMULATOR DM1/DM2 baseline contains a critical fault.",
                    blockers: criticalBaseline.map { "Critical baseline fault \($0.identity): \($0.summary)" }
                )
            } catch {
                addCheck(.faultBaseline, false, "The simulator DM1/DM2 baseline could not be read.", blockers: [error.localizedDescription])
            }
        } else {
            addCheck(
                .rollbackDryRun,
                false,
                "The adapter was not queried because the execution boundary failed.",
                blockers: ["No adapter method is called until the simulator-only execution boundary passes."]
            )
            addCheck(
                .faultBaseline,
                false,
                "The adapter was not queried because the execution boundary failed.",
                blockers: ["No adapter method is called until the simulator-only execution boundary passes."]
            )
        }

        evaluatePowerGate(profile: profile, snapshot: snapshot, addGate: addGate)
        evaluateDeclaredGate(.recovery, profile: profile, addGate: addGate)
        evaluateDeclaredGate(.benchValidation, profile: profile, snapshot: snapshot, addGate: addGate)
        evaluateDeclaredGate(.postWriteVerification, profile: profile, addGate: addGate)
        evaluateBackupPolicy(profile: profile, addGate: addGate)

        let additionalBlockers = additionalGates.compactMap { gate -> String? in
            guard gate.status == .satisfied, !gate.evidenceIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return "Additional safety gate '\(gate.identifier)' is not satisfied with evidence."
            }
            return nil
        }
        let validationBlockers = checks.flatMap(\.blockers)
            + safetyReports.flatMap(\.blockers)
            + additionalBlockers

        if !validationBlockers.isEmpty {
            journal.append(.abort, .failure, "Validation blocked the operation.", detail: ["blockerCount": String(validationBlockers.count)])
            let report = makeReport(checks: checks, safetyReports: safetyReports, additionalGates: additionalGates, blockers: validationBlockers)
            let log = journal.snapshot(
                sourceArtifact: nil,
                verificationResult: nil,
                finalState: .blocked,
                rollbackAvailability: .notNeeded
            )
            return ReflashWriteOutcome(
                state: .blocked,
                phase: .validate,
                message: "Reflash was blocked before any simulated programming action.",
                preflight: report,
                operationLog: log
            )
        }

        journal.append(.validate, .success, "All validation gates passed.")

        // BACKUP
        journal.append(.backup, .info, "Capturing the simulator module backup.")
        let backup: CalibrationArtifact
        do {
            backup = try await adapter.readCalibration()
        } catch {
            journal.append(.abort, .failure, "The simulator backup could not be captured.", detail: ["error": error.localizedDescription])
            let blocker = "The simulator backup could not be captured: \(error.localizedDescription)"
            let report = makeReport(checks: checks, safetyReports: safetyReports, additionalGates: additionalGates, blockers: [blocker])
            let log = journal.snapshot(sourceArtifact: nil, verificationResult: nil, finalState: .aborted, rollbackAvailability: .notNeeded)
            return ReflashWriteOutcome(state: .aborted, phase: .backup, message: blocker, preflight: report, operationLog: log)
        }

        let backupDigestVerified = backup.digest == ReflashDigest.sha256(backup.bytes)
        let backupTargetVerified = backup.target == request.target
        if !backupDigestVerified || !backupTargetVerified || backup.bytes.isEmpty {
            let blockers = [
                backupDigestVerified ? "" : "The simulator backup digest did not verify.",
                backupTargetVerified ? "" : "The simulator backup target did not match the requested target.",
                backup.bytes.isEmpty ? "The simulator backup was empty." : ""
            ].filter { !$0.isEmpty }
            addGate(.backup, false, "The simulator backup failed integrity or target verification.", blockers: blockers)
            journal.append(.abort, .failure, "The simulator backup failed verification.")
            let report = makeReport(checks: checks, safetyReports: safetyReports, additionalGates: additionalGates, blockers: blockers)
            let log = journal.snapshot(sourceArtifact: nil, verificationResult: nil, finalState: .aborted, rollbackAvailability: .notNeeded)
            return ReflashWriteOutcome(state: .aborted, phase: .backup, message: blockers.joined(separator: " "), preflight: report, operationLog: log)
        }

        let backupRequirement = profile.safetyRequirements.backupRequirement
        addGate(
            .backup,
            true,
            "Simulator backup bytes and SHA-256 were captured before programming."
        )
        guard let backupRequirement else {
            let blocker = "The target profile has no backup requirement; the simulator backup cannot be retained as an authorized artifact."
            addGate(.backup, false, "The simulator backup policy is missing.", blockers: [blocker])
            journal.append(.abort, .failure, blocker)
            let report = makeReport(checks: checks, safetyReports: safetyReports, additionalGates: additionalGates, blockers: [blocker])
            let log = journal.snapshot(sourceArtifact: nil, verificationResult: nil, finalState: .blocked, rollbackAvailability: .notNeeded)
            return ReflashWriteOutcome(state: .blocked, phase: .backup, message: blocker, preflight: report, operationLog: log)
        }
        let sourceArtifact = ReflashArtifactReference(
            identifier: backupRequirement.backupRecordIdentifier,
            sha256: backup.digest,
            byteCount: backup.bytes.count
        )
        journal.append(.backup, .success, "The simulator backup was captured and verified.")

        // PREPARE
        journal.append(.prepare, .info, "Preparing the simulator target artifact and operation plan.")
        let targetCalibration = CalibrationArtifact(target: request.target, bytes: request.payload.bytes, digest: request.payload.digest)
        journal.append(.prepare, .success, "The simulator target artifact digest was verified.")

        let plannedSteps: [ProgrammingStep]
        do {
            plannedSteps = try await adapter.plannedSteps(for: .applyCalibration)
        } catch {
            let blocker = "The simulator operation plan could not be created: \(error.localizedDescription)"
            addCheck(.planApproval, false, "The simulator operation plan could not be created.", blockers: [blocker])
            journal.append(.prepare, .failure, blocker)
            let report = makeReport(checks: checks, safetyReports: safetyReports, additionalGates: additionalGates, blockers: [blocker])
            let log = journal.snapshot(sourceArtifact: sourceArtifact, verificationResult: nil, finalState: .blocked, rollbackAvailability: .unavailable)
            return ReflashWriteOutcome(state: .blocked, phase: .prepare, message: blocker, preflight: report, operationLog: log)
        }
        let planBlockers = programmingPlanBlockers(steps: plannedSteps)
        let plan = ReflashProgrammingPlanBuilder.simulatorPlan(
            target: request.target,
            payload: request.payload,
            steps: plannedSteps
        )
        journal.record(plan: plan)
        let planApproved = planBlockers.isEmpty && request.approvedPlanDigest == plan.digest
        addCheck(
            .planApproval,
            planApproved,
            planApproved
                ? "The operator-approved plan digest matches the generated simulator plan."
                : "The operator-approved plan digest does not match the generated simulator plan.",
            blockers: planBlockers + (request.approvedPlanDigest == plan.digest ? [] : ["The approved plan digest must match the generated plan for this exact target and payload digest."])
        )
        guard planApproved else {
            journal.append(.prepare, .failure, "The simulator operation plan was not approved.")
            let report = makeReport(checks: checks, safetyReports: safetyReports, additionalGates: additionalGates, blockers: planBlockers)
            let log = journal.snapshot(sourceArtifact: sourceArtifact, verificationResult: nil, finalState: .blocked, rollbackAvailability: .unavailable)
            return ReflashWriteOutcome(state: .blocked, phase: .prepare, message: "The simulator operation plan was not approved; no programming action occurred.", preflight: report, operationLog: log)
        }
        journal.append(.prepare, .success, "The simulator operation plan was generated and its digest was approved.")

        // CONFIRM
        journal.append(.confirm, .success, "The operator approved the displayed simulator plan, target, payload digest, risks, and explicit consent.")

        // PROGRAM
        journal.append(.program, .info, "Starting the simulated programming operation.")
        let writeResult: ProgrammingWriteResult
        do {
            writeResult = try await adapter.writeCalibration(targetCalibration)
        } catch {
            let rollback = await performRollback(
                adapter: adapter,
                backup: backup,
                journal: journal,
                profile: profile,
                baselineFaults: faultsBefore
            )
            let report = makeReport(checks: checks, safetyReports: safetyReports, additionalGates: additionalGates, blockers: [])
            let log = journal.snapshot(
                sourceArtifact: sourceArtifact,
                verificationResult: nil,
                finalState: .aborted,
                rollbackAvailability: rollback.availability
            )
            return ReflashWriteOutcome(
                state: .aborted,
                phase: .program,
                message: "The simulated programming operation failed: \(error.localizedDescription). \(rollback.message)",
                preflight: report,
                operationLog: log
            )
        }

        journal.record(conditionSamples: writeResult.conditionSamples)
        let supervisionBlockers = programmingConditionBlockers(
            samples: writeResult.conditionSamples,
            profile: profile
        )
        if !supervisionBlockers.isEmpty {
            journal.append(.program, .failure, "Simulator write supervision detected an unsafe condition.", detail: ["blockerCount": String(supervisionBlockers.count)])
        }

        guard writeResult.outcome == .success, supervisionBlockers.isEmpty else {
            let shouldRollback = writeResult.moduleState != .knownGood || !supervisionBlockers.isEmpty
            let rollback: (availability: ReflashRollbackAvailability, message: String)
            if shouldRollback {
                rollback = await performRollback(
                    adapter: adapter,
                    backup: backup,
                    journal: journal,
                    profile: profile,
                    baselineFaults: faultsBefore
                )
            } else {
                journal.append(.abort, .failure, writeResult.summary)
                rollback = (.unavailable, "The module is known-good; automatic rollback was not forced, and no retained restore artifact exists after this call.")
            }
            let report = makeReport(checks: checks, safetyReports: safetyReports, additionalGates: additionalGates, blockers: supervisionBlockers)
            let log = journal.snapshot(
                sourceArtifact: sourceArtifact,
                verificationResult: nil,
                finalState: .aborted,
                rollbackAvailability: rollback.availability
            )
            return ReflashWriteOutcome(
                state: .aborted,
                phase: .program,
                message: "\(writeResult.summary) \(supervisionBlockers.joined(separator: " ")) \(rollback.message)",
                preflight: report,
                operationLog: log
            )
        }
        journal.append(.program, .success, "The simulated programming operation completed with valid write-supervision samples.")

        // VERIFY
        journal.append(.verify, .info, "Verifying the simulated module by readback.")
        let verification: ProgrammingVerification
        do {
            verification = try await adapter.verifyReadback(expected: targetCalibration)
        } catch {
            let rollback = await performRollback(
                adapter: adapter,
                backup: backup,
                journal: journal,
                profile: profile,
                baselineFaults: faultsBefore
            )
            let report = makeReport(checks: checks, safetyReports: safetyReports, additionalGates: additionalGates, blockers: [])
            let log = journal.snapshot(
                sourceArtifact: sourceArtifact,
                verificationResult: nil,
                finalState: .aborted,
                rollbackAvailability: rollback.availability
            )
            return ReflashWriteOutcome(
                state: .aborted,
                phase: .verify,
                message: "Simulator readback verification failed: \(error.localizedDescription). \(rollback.message)",
                preflight: report,
                operationLog: log
            )
        }

        var faultScanBlockers: [String] = []
        do {
            let observedFaultsAfter = try await adapter.readFaults()
            journal.record(faultsAfter: observedFaultsAfter)
            let baselineCritical = Set(faultsBefore.filter { $0.severity == .critical }.map(\.identity))
            let newCriticalFaults = observedFaultsAfter.filter { $0.severity == .critical && !baselineCritical.contains($0.identity) }
            faultScanBlockers = newCriticalFaults.map { "New critical fault \($0.identity): \($0.summary)" }
        } catch {
            faultScanBlockers = ["The simulator DM1/DM2 post-write scan failed: \(error.localizedDescription)"]
        }

        if !verification.passed || !verification.identityMatches || verification.readbackDigest != targetCalibration.digest || !faultScanBlockers.isEmpty {
            let shouldRollback = verification.moduleState != .knownGood || !faultScanBlockers.isEmpty
            let rollback: (availability: ReflashRollbackAvailability, message: String)
            if shouldRollback {
                rollback = await performRollback(
                    adapter: adapter,
                    backup: backup,
                    journal: journal,
                    profile: profile,
                    baselineFaults: faultsBefore
                )
            } else {
                journal.append(.abort, .failure, verification.summary)
                rollback = (.unavailable, "The module is known-good; automatic rollback was not forced, and no retained restore artifact exists after this call.")
            }
            let report = makeReport(checks: checks, safetyReports: safetyReports, additionalGates: additionalGates, blockers: faultScanBlockers)
            let log = journal.snapshot(
                sourceArtifact: sourceArtifact,
                verificationResult: verification,
                finalState: .aborted,
                rollbackAvailability: rollback.availability
            )
            return ReflashWriteOutcome(
                state: .aborted,
                phase: .verify,
                message: "\(verification.summary) \(faultScanBlockers.joined(separator: " ")) \(rollback.message)",
                preflight: report,
                operationLog: log
            )
        }
        journal.append(.verify, .success, "Simulator identity, readback digest, and the post-write critical-fault comparison passed.")

        // HANDSHAKE
        journal.append(.handshake, .info, "Observing the simulated post-write state.")
        let handshake: ProgrammingHandshakeResult
        do {
            handshake = try await adapter.observePostWriteState()
        } catch {
            let rollback = await performRollback(
                adapter: adapter,
                backup: backup,
                journal: journal,
                profile: profile,
                baselineFaults: faultsBefore
            )
            let report = makeReport(checks: checks, safetyReports: safetyReports, additionalGates: additionalGates, blockers: [])
            let log = journal.snapshot(
                sourceArtifact: sourceArtifact,
                verificationResult: verification,
                finalState: .aborted,
                rollbackAvailability: rollback.availability
            )
            return ReflashWriteOutcome(
                state: .aborted,
                phase: .handshake,
                message: "The simulator post-write handshake failed: \(error.localizedDescription). \(rollback.message)",
                preflight: report,
                operationLog: log
            )
        }

        guard handshake.passed, handshake.moduleState == .knownGood else {
            let shouldRollback = handshake.moduleState != .knownGood
            let rollback: (availability: ReflashRollbackAvailability, message: String)
            if shouldRollback {
                rollback = await performRollback(
                    adapter: adapter,
                    backup: backup,
                    journal: journal,
                    profile: profile,
                    baselineFaults: faultsBefore
                )
            } else {
                journal.append(.abort, .failure, handshake.summary)
                rollback = (.unavailable, "The module is known-good; automatic rollback was not forced, and no retained restore artifact exists after this call.")
            }
            let report = makeReport(checks: checks, safetyReports: safetyReports, additionalGates: additionalGates, blockers: [])
            let log = journal.snapshot(
                sourceArtifact: sourceArtifact,
                verificationResult: verification,
                finalState: .aborted,
                rollbackAvailability: rollback.availability
            )
            return ReflashWriteOutcome(
                state: .aborted,
                phase: .handshake,
                message: "\(handshake.summary) \(rollback.message)",
                preflight: report,
                operationLog: log
            )
        }

        journal.append(.handshake, .success, "The simulator post-write state was observed.")
        journal.append(.complete, .success, "The simulator dry run completed successfully.")
        let report = makeReport(checks: checks, safetyReports: safetyReports, additionalGates: additionalGates, blockers: [])
        let log = journal.snapshot(
            sourceArtifact: sourceArtifact,
            verificationResult: verification,
            finalState: .completed,
            rollbackAvailability: .unavailable
        )
        return ReflashWriteOutcome(
            state: .completed,
            phase: .complete,
            message: "SIMULATOR dry run completed; no vehicle write occurred. The in-memory backup was not retained after this call.",
            preflight: report,
            operationLog: log
        )
    }

    private func administrativeAuthorizationBlockers(
        _ authorization: ReflashAuthorizationRecord?,
        target: ReflashTargetIdentity,
        now: Date
    ) -> [String] {
        guard let authorization else { return ["Administrative authorization is missing."] }
        return ReflashAuthorizer.validationBlockers(
            for: authorization,
            target: target,
            policy: .simulatorAdministrative,
            now: now
        )
    }

    private func evaluatePowerGate(
        profile: ReflashTargetProfile,
        snapshot: ReflashSimulatorSnapshot,
        addGate: (ProgrammingSafetyGateKind, Bool, String, [String]) -> Void
    ) {
        var blockers: [String] = []
        guard let declaredGate = profile.safetyRequirements.stablePower else {
            addGate(.stablePower, false, "The target profile has no stable-power safety gate.", ["The stable-power safety gate is missing."])
            return
        }
        if declaredGate.status != .satisfied {
            blockers.append("The stable-power safety gate is not satisfied.")
        }
        if declaredGate.evidenceIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            blockers.append("The stable-power safety gate has no evidence identifier.")
        }
        guard let requirement = profile.safetyRequirements.stablePowerRequirement else {
            blockers.append("The stable-power requirement is missing.")
            addGate(.stablePower, false, "The target profile has no stable-power requirement.", blockers)
            return
        }
        if !requirement.minimumVoltage.isFinite
            || !requirement.maximumVoltage.isFinite
            || requirement.minimumVoltage < 0
            || requirement.maximumVoltage < requirement.minimumVoltage {
            blockers.append("The stable-power voltage requirement is invalid.")
        }
        if requirement.maximumInterruptionMilliseconds < 0 {
            blockers.append("The stable-power interruption requirement is invalid.")
        }
        let voltageValid = snapshot.supplyVoltage.isFinite
            && snapshot.supplyVoltage >= requirement.minimumVoltage
            && snapshot.supplyVoltage <= requirement.maximumVoltage
        let interruptionValid = snapshot.maximumPowerInterruptionMilliseconds >= 0
            && snapshot.maximumPowerInterruptionMilliseconds <= requirement.maximumInterruptionMilliseconds
        let source = profile.powerThresholdSource
        let sourceLabel: String
        let measurementLabel: String
        let successSummary: String
        switch source {
        case .simulatorFixture(let identifier):
            sourceLabel = "SIMULATOR fixture '\(identifier)'"
            measurementLabel = "SIMULATOR fixture"
            successSummary = "Power met the \(sourceLabel) limits; these are not vehicle requirements."
        case .verifiedTargetProfile(let identifier):
            sourceLabel = "verified target profile '\(identifier)'"
            measurementLabel = "Observed"
            successSummary = "Power met the \(sourceLabel) limits."
        }
        blockers += voltageValid ? [] : ["\(measurementLabel) supply voltage \(snapshot.supplyVoltage) V is outside the \(sourceLabel) range \(requirement.minimumVoltage)...\(requirement.maximumVoltage) V."]
        blockers += interruptionValid ? [] : ["\(measurementLabel) power interruption \(snapshot.maximumPowerInterruptionMilliseconds) ms exceeds the \(sourceLabel) limit \(requirement.maximumInterruptionMilliseconds) ms."]
        addGate(
            .stablePower,
            blockers.isEmpty,
            blockers.isEmpty
                ? successSummary
                : "Power did not meet the \(sourceLabel) limits.",
            blockers
        )
    }

    private func evaluateDeclaredGate(
        _ kind: ProgrammingSafetyGateKind,
        profile: ReflashTargetProfile,
        snapshot: ReflashSimulatorSnapshot? = nil,
        addGate: (ProgrammingSafetyGateKind, Bool, String, [String]) -> Void
    ) {
        guard let gate = profile.safetyRequirements.gate(for: kind) else {
            addGate(kind, false, "The target profile is missing this safety gate.", ["The '\(kind.rawValue)' safety gate is missing."])
            return
        }
        var blockers: [String] = []
        if gate.status != .satisfied {
            blockers.append("The '\(kind.rawValue)' safety gate is not satisfied.")
        }
        if gate.evidenceIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            blockers.append("The '\(kind.rawValue)' safety gate has no evidence identifier.")
        }

        if kind == .recovery {
            if let requirement = profile.safetyRequirements.recoveryRequirement,
               !requirement.procedureIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                if let rollbackArtifactIdentifier = requirement.rollbackArtifactIdentifier,
                   !rollbackArtifactIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    if let backupIdentifier = profile.safetyRequirements.backupRequirement?.backupRecordIdentifier,
                       backupIdentifier != rollbackArtifactIdentifier {
                        blockers.append("The recovery rollback-artifact identifier does not match the declared backup record identifier.")
                    }
                } else {
                    blockers.append("The recovery rollback-artifact identifier is missing.")
                }
            } else {
                blockers.append("The recovery procedure requirement is missing.")
            }
        } else if kind == .benchValidation {
            if let requirement = profile.safetyRequirements.benchValidationRequirement,
               !requirement.acceptedFixtureIdentifiers.isEmpty {
                if requirement.validationEvidenceIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    blockers.append("The bench-validation evidence identifier is missing.")
                }
                if Set(requirement.acceptedFixtureIdentifiers).count != requirement.acceptedFixtureIdentifiers.count {
                    blockers.append("The bench-validation fixture list contains duplicates.")
                }
                if let snapshot = snapshot,
                   !requirement.acceptedFixtureIdentifiers.contains(snapshot.fixtureIdentifier) {
                    blockers.append("Simulator fixture '\(snapshot.fixtureIdentifier)' is not accepted by the bench-validation requirement.")
                }
            } else {
                blockers.append("The bench-validation fixture requirement is missing.")
            }
        } else if kind == .postWriteVerification {
            if let requirement = profile.safetyRequirements.postWriteVerificationRequirement,
               !requirement.verificationSteps.isEmpty {
                if requirement.verificationEvidenceIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    blockers.append("The post-write verification evidence identifier is missing.")
                }
                if !requirement.requiresReadbackDigest {
                    blockers.append("The post-write verification requirement must require a readback digest.")
                }
            } else {
                blockers.append("The post-write verification requirement is missing.")
            }
        }

        addGate(
            kind,
            blockers.isEmpty,
            blockers.isEmpty ? gate.summary : "The '\(kind.rawValue)' safety gate is not satisfied.",
            blockers
        )
    }

    private func evaluateBackupPolicy(
        profile: ReflashTargetProfile,
        addGate: (ProgrammingSafetyGateKind, Bool, String, [String]) -> Void
    ) {
        var blockers: [String] = []
        guard let declaredGate = profile.safetyRequirements.backup else {
            addGate(.backup, false, "The target profile has no backup safety gate.", ["The backup safety gate is missing."])
            return
        }
        if declaredGate.status != .satisfied {
            blockers.append("The backup safety gate is not satisfied.")
        }
        if declaredGate.evidenceIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            blockers.append("The backup safety gate has no evidence identifier.")
        }
        guard let requirement = profile.safetyRequirements.backupRequirement else {
            blockers.append("The backup requirement is missing.")
            addGate(.backup, false, "The target profile has no backup requirement.", blockers)
            return
        }
        if requirement.backupRecordIdentifier.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            blockers.append("The backup record identifier is missing.")
        }
        if !requirement.requiresVerifiedDigest {
            blockers.append("The backup requirement must require a verified digest.")
        }
        addGate(
            .backup,
            blockers.isEmpty,
            blockers.isEmpty
                ? "The simulator backup policy is declared; runtime capture is pending."
                : "The simulator backup policy is missing or incomplete.",
            blockers
        )
    }

    private func programmingPlanBlockers(steps: [ProgrammingStep]) -> [String] {
        var blockers: [String] = []
        if steps.isEmpty {
            blockers.append("The adapter did not provide any programming steps.")
        }
        var identifiers = Set<String>()
        for step in steps {
            let identifier = step.identifier.trimmingCharacters(in: .whitespacesAndNewlines)
            if identifier.isEmpty {
                blockers.append("A programming step has no identifier.")
            } else if !identifiers.insert(identifier).inserted {
                blockers.append("Programming step identifier '\(identifier)' is duplicated.")
            }
            if step.summary.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                blockers.append("Programming step '\(identifier)' has no summary.")
            }
        }
        return blockers
    }

    private func programmingConditionBlockers(
        samples: [ProgrammingConditionSample],
        profile: ReflashTargetProfile
    ) -> [String] {
        guard !samples.isEmpty else {
            return ["The adapter returned no write-supervision condition samples."]
        }
        guard let requirement = profile.safetyRequirements.stablePowerRequirement else {
            return ["The target profile has no stable-power requirement for write supervision."]
        }
        var blockers: [String] = []
        for sample in samples {
            if !sample.supplyVoltage.isFinite
                || sample.supplyVoltage < requirement.minimumVoltage
                || sample.supplyVoltage > requirement.maximumVoltage {
                blockers.append("Write-supervision supply voltage \(sample.supplyVoltage) V is outside the profile range \(requirement.minimumVoltage)...\(requirement.maximumVoltage) V.")
            }
            if sample.maximumPowerInterruptionMilliseconds < 0
                || sample.maximumPowerInterruptionMilliseconds > requirement.maximumInterruptionMilliseconds {
                blockers.append("Write-supervision power interruption \(sample.maximumPowerInterruptionMilliseconds) ms exceeds the profile limit \(requirement.maximumInterruptionMilliseconds) ms.")
            }
            if !sample.adapterLinkAlive {
                blockers.append("The adapter link was not alive during the simulated write.")
            }
            if !sample.adapterHeartbeatAlive {
                blockers.append("The adapter heartbeat was not alive during the simulated write.")
            }
        }
        return blockers
    }

    private func performRollback(
        adapter: any ProgrammingProtocolAdapter,
        backup: CalibrationArtifact,
        journal: ReflashOperationJournal,
        profile: ReflashTargetProfile,
        baselineFaults: [ProgrammingFaultObservation]
    ) async -> (availability: ReflashRollbackAvailability, message: String) {
        journal.append(.rollback, .info, "Attempting automatic simulator rollback.")
        let procedure = profile.safetyRequirements.recoveryRequirement?.procedureIdentifier ?? "undefined simulator recovery procedure"
        do {
            let rollbackArtifact = CalibrationArtifact(
                target: backup.target,
                bytes: backup.bytes,
                digest: backup.digest,
                purpose: .rollback
            )
            let result = try await adapter.writeCalibration(rollbackArtifact)
            guard result.outcome == .success, result.moduleState == .knownGood else {
                journal.append(.rollback, .failure, result.summary)
                return (.terminalRecoveryRequired, "Terminal simulator recovery required; no vehicle recovery procedure exists. Fixture procedure identifier: '\(procedure)'.")
            }
            let verification = try await adapter.verifyReadback(expected: rollbackArtifact)
            guard verification.passed,
                  verification.identityMatches,
                  verification.readbackDigest == backup.digest else {
                journal.append(.rollback, .failure, verification.summary)
                return (.terminalRecoveryRequired, "Terminal simulator recovery required because rollback identity/readback did not verify; no vehicle recovery procedure exists. Fixture procedure identifier: '\(procedure)'.")
            }
            do {
                let faultsAfterRollback = try await adapter.readFaults()
                journal.record(faultsAfter: faultsAfterRollback)
                let baselineCritical = Set(baselineFaults.filter { $0.severity == .critical }.map(\.identity))
                let newCriticalFaults = faultsAfterRollback.filter { $0.severity == .critical && !baselineCritical.contains($0.identity) }
                guard newCriticalFaults.isEmpty else {
                    journal.append(.rollback, .failure, "Critical faults remain after simulator rollback.", detail: ["faultCount": String(newCriticalFaults.count)])
                    return (.terminalRecoveryRequired, "Terminal simulator recovery required because critical faults remain after rollback; no vehicle recovery procedure exists. Fixture procedure identifier: '\(procedure)'.")
                }
            } catch {
                journal.append(.rollback, .failure, "The simulator rollback fault scan failed.", detail: ["error": error.localizedDescription])
                return (.terminalRecoveryRequired, "Terminal simulator recovery required because the post-rollback fault scan failed; no vehicle recovery procedure exists. Fixture procedure identifier: '\(procedure)'.")
            }
            journal.append(.rollback, .success, "Simulator rollback completed; identity, original digest, and critical-fault comparison verified.")
            return (.restored, "Automatic simulator rollback completed; identity, original digest, and critical-fault comparison verified.")
        } catch {
            journal.append(.rollback, .failure, "Simulator rollback failed.", detail: ["error": error.localizedDescription])
            return (.terminalRecoveryRequired, "Rollback failed: \(error.localizedDescription). Terminal simulator recovery required; no vehicle recovery procedure exists. Fixture procedure identifier: '\(procedure)'.")
        }
    }

    private func makeReport(
        checks: [ReflashPreflightCheck],
        safetyReports: [ReflashSafetyGateReport],
        additionalGates: [SafetyGate],
        blockers: [String]
    ) -> ReflashPreflightReport {
        ReflashPreflightReport(
            passed: blockers.isEmpty
                && checks.allSatisfy(\.passed)
                && safetyReports.allSatisfy(\.passed)
                && additionalGates.allSatisfy { $0.status == .satisfied && !$0.evidenceIdentifier.isEmpty },
            checks: checks,
            safetyGates: safetyReports.sorted { $0.kind.rawValue < $1.kind.rawValue },
            additionalSafetyGates: additionalGates,
            blockers: blockers
        )
    }
}
