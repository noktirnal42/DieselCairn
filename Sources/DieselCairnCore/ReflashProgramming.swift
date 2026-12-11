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

    public init(outcome: ProgrammingWriteOutcome, moduleState: ProgrammingModuleState, summary: String) {
        self.outcome = outcome
        self.moduleState = moduleState
        self.summary = summary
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
                status: .pending,
                evidenceIdentifier: "simulator.fixture.stable-power",
                summary: "Simulator fixture power measurement; not a vehicle requirement."
            ),
            backup: SafetyGate(
                identifier: "gate.simulator.backup",
                kind: .backup,
                status: .pending,
                evidenceIdentifier: "simulator.fixture.backup",
                summary: "An immutable in-memory simulator backup is captured before programming."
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
    public let adapterAndBusBitratesMatch: Bool
    public let moduleNodeOnline: Bool
    public let supplyVoltage: Double
    public let maximumPowerInterruptionMilliseconds: Int
    public let fixtureIdentifier: String

    public init(
        isSessionRunning: Bool,
        virtualAdapterConnected: Bool,
        adapterHardwareHealthy: Bool,
        adapterAndBusBitratesMatch: Bool,
        moduleNodeOnline: Bool,
        supplyVoltage: Double,
        maximumPowerInterruptionMilliseconds: Int = 0,
        fixtureIdentifier: String = "diagnostic-simulator.default"
    ) {
        self.isSessionRunning = isSessionRunning
        self.virtualAdapterConnected = virtualAdapterConnected
        self.adapterHardwareHealthy = adapterHardwareHealthy
        self.adapterAndBusBitratesMatch = adapterAndBusBitratesMatch
        self.moduleNodeOnline = moduleNodeOnline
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
    public let simulatorSnapshot: ReflashSimulatorSnapshot

    public init(
        operationID: UUID = UUID(),
        mode: ReflashExecutionMode = .simulator,
        target: ReflashTargetIdentity,
        payload: ReflashPayload,
        operatorIdentifier: String,
        operatorConsent: Bool,
        simulatorSnapshot: ReflashSimulatorSnapshot
    ) {
        self.operationID = operationID
        self.mode = mode
        self.target = target
        self.payload = payload
        self.operatorIdentifier = operatorIdentifier
        self.operatorConsent = operatorConsent
        self.simulatorSnapshot = simulatorSnapshot
    }
}

public enum ReflashPreflightCheckKind: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case executionBoundary
    case exactTarget
    case observedTarget
    case payloadIntegrity
    case payloadFormat
    case administrativeAuthorization
    case operatorConsent
    case simulatorSession
    case adapterHealth
    case bitrateMatch
    case moduleAvailability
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
    public let authorization: ReflashAuthorizationRecord?
    public let safetyGates: [SafetyGate]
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
    let authorization: ReflashAuthorizationRecord?
    let safetyGates: [SafetyGate]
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
            authorization: authorization,
            safetyGates: safetyGates,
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
    private let authorization: ReflashAuthorizationRecord?
    private var events: [ReflashOperationEvent] = []
    private var gates: [SafetyGate] = []

    public init(
        operationID: UUID,
        startedAt: Date,
        operatorIdentifier: String,
        target: ReflashTargetIdentity,
        targetArtifact: ReflashArtifactReference,
        authorization: ReflashAuthorizationRecord?
    ) {
        self.operationID = operationID
        self.startedAt = startedAt
        self.operatorIdentifier = operatorIdentifier
        self.target = target
        self.targetArtifact = targetArtifact
        self.authorization = authorization
    }

    public func append(
        _ phase: ReflashPhase,
        _ outcome: ReflashEventOutcome,
        _ message: String,
        detail: [String: String] = [:]
    ) {
        events.append(ReflashOperationEvent(phase: phase, outcome: outcome, message: message, detail: detail))
    }

    public func record(gate: SafetyGate) {
        gates.removeAll { $0.kind == gate.kind }
        gates.append(gate)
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
            authorization: authorization,
            safetyGates: gates.sorted { $0.kind.rawValue < $1.kind.rawValue },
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
            authorization: authorization,
            safetyGates: content.safetyGates,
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
            identifier: request.payload.fileName.isEmpty ? "payload.bin" : request.payload.fileName,
            sha256: request.payload.digest,
            byteCount: request.payload.bytes.count
        )
        let journal = ReflashOperationJournal(
            operationID: request.operationID,
            startedAt: startedAt,
            operatorIdentifier: request.operatorIdentifier,
            target: request.target,
            targetArtifact: targetArtifact,
            authorization: authorization
        )
        journal.append(.validate, .info, "Validation started.")

        var checks: [ReflashPreflightCheck] = []
        var safetyReports: [ReflashSafetyGateReport] = []
        let additionalGates = profile.safetyRequirements.additionalGates

        func addCheck(_ kind: ReflashPreflightCheckKind, _ passed: Bool, _ summary: String, blockers: [String] = []) {
            checks.append(ReflashPreflightCheck(kind: kind, passed: passed, summary: summary, blockers: blockers))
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

        addCheck(
            .executionBoundary,
            request.mode == .simulator
                && profile.executionBoundary == .simulatorOnly
                && adapter.executionBoundary == .simulatorOnly,
            request.mode == .simulator
                ? "SIMULATOR execution boundary; no live transport is available."
                : "Live reflash execution is not implemented.",
            blockers: request.mode == .simulator ? [] : ["Live reflash execution is blocked until an exact target protocol profile is verified."]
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

        let payloadAccepted = !request.payload.bytes.isEmpty
            && request.payload.bytes.count <= ReflashPayload.maximumByteCount
            && request.payload.digest == ReflashDigest.sha256(request.payload.bytes)
        addCheck(
            .payloadIntegrity,
            payloadAccepted,
            payloadAccepted ? "Payload SHA-256 and size were verified." : "Payload is empty, oversized, or failed digest verification.",
            blockers: payloadAccepted ? [] : ["The payload must contain 1...\(ReflashPayload.maximumByteCount) bytes and match its computed SHA-256."]
        )
        addCheck(
            .payloadFormat,
            true,
            "SIMULATOR opaque payload accepted; this is not an OEM format or compatibility claim."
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
            .bitrateMatch,
            snapshot.adapterAndBusBitratesMatch,
            snapshot.adapterAndBusBitratesMatch ? "Simulator adapter and bus bitrates match." : "Simulator adapter and bus bitrates differ.",
            blockers: snapshot.adapterAndBusBitratesMatch ? [] : ["The simulator adapter and bus bitrates must match."]
        )
        addCheck(
            .moduleAvailability,
            snapshot.moduleNodeOnline,
            snapshot.moduleNodeOnline ? "The selected simulator module node is online." : "The selected simulator module node is offline.",
            blockers: snapshot.moduleNodeOnline ? [] : ["The selected simulator module node must be online."]
        )

        evaluatePowerGate(profile: profile, snapshot: snapshot, addGate: addGate)
        evaluateDeclaredGate(.recovery, profile: profile, addGate: addGate)
        evaluateDeclaredGate(.benchValidation, profile: profile, snapshot: snapshot, addGate: addGate)
        evaluateDeclaredGate(.postWriteVerification, profile: profile, addGate: addGate)
        addGate(
            .backup,
            false,
            "The simulator backup is pending and will be captured before any simulated programming action."
        )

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
        let sourceArtifact = ReflashArtifactReference(
            identifier: backupRequirement?.backupRecordIdentifier ?? "simulator.backup",
            sha256: backup.digest,
            byteCount: backup.bytes.count
        )
        journal.append(.backup, .success, "The simulator backup was captured and verified.")

        // PREPARE
        journal.append(.prepare, .info, "Preparing the simulator target artifact.")
        let targetCalibration = CalibrationArtifact(target: request.target, bytes: request.payload.bytes, digest: request.payload.digest)
        journal.append(.prepare, .success, "The simulator target artifact digest was verified.")

        // CONFIRM
        journal.append(.confirm, .success, "The operator reviewed the simulator plan and gave explicit consent.")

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
                profile: profile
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

        guard writeResult.outcome == .success else {
            let shouldRollback = writeResult.moduleState != .knownGood
            let rollback: (availability: ReflashRollbackAvailability, message: String)
            if shouldRollback {
                rollback = await performRollback(adapter: adapter, backup: backup, journal: journal, profile: profile)
            } else {
                journal.append(.abort, .failure, writeResult.summary)
                rollback = (.offered, "The module is known-good; rollback remains available but was not forced.")
            }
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
                message: "\(writeResult.summary) \(rollback.message)",
                preflight: report,
                operationLog: log
            )
        }
        journal.append(.program, .success, "The simulated programming operation completed.")

        // VERIFY
        journal.append(.verify, .info, "Verifying the simulated module by readback.")
        let verification: ProgrammingVerification
        do {
            verification = try await adapter.verifyReadback(expected: targetCalibration)
        } catch {
            let rollback = await performRollback(adapter: adapter, backup: backup, journal: journal, profile: profile)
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

        if !verification.passed || !verification.identityMatches || verification.readbackDigest != targetCalibration.digest {
            let shouldRollback = verification.moduleState != .knownGood
            let rollback: (availability: ReflashRollbackAvailability, message: String)
            if shouldRollback {
                rollback = await performRollback(adapter: adapter, backup: backup, journal: journal, profile: profile)
            } else {
                journal.append(.abort, .failure, verification.summary)
                rollback = (.offered, "The module is known-good; rollback remains available but was not forced.")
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
                phase: .verify,
                message: "\(verification.summary) \(rollback.message)",
                preflight: report,
                operationLog: log
            )
        }
        journal.append(.verify, .success, "Simulator identity and readback digest matched the target artifact.")

        // HANDSHAKE
        journal.append(.handshake, .info, "Observing the simulated post-write state.")
        let handshake: ProgrammingHandshakeResult
        do {
            handshake = try await adapter.observePostWriteState()
        } catch {
            let rollback = await performRollback(adapter: adapter, backup: backup, journal: journal, profile: profile)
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

        guard handshake.passed else {
            let shouldRollback = handshake.moduleState != .knownGood
            let rollback: (availability: ReflashRollbackAvailability, message: String)
            if shouldRollback {
                rollback = await performRollback(adapter: adapter, backup: backup, journal: journal, profile: profile)
            } else {
                journal.append(.abort, .failure, handshake.summary)
                rollback = (.offered, "The module is known-good; rollback remains available but was not forced.")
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
            rollbackAvailability: .ready
        )
        return ReflashWriteOutcome(
            state: .completed,
            phase: .complete,
            message: "SIMULATOR dry run completed; no vehicle write occurred.",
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
        guard let requirement = profile.safetyRequirements.stablePowerRequirement else {
            addGate(.stablePower, false, "The target profile has no stable-power requirement.", ["The stable-power requirement is missing."])
            return
        }
        let voltageValid = snapshot.supplyVoltage >= requirement.minimumVoltage
            && snapshot.supplyVoltage <= requirement.maximumVoltage
        let interruptionValid = snapshot.maximumPowerInterruptionMilliseconds <= requirement.maximumInterruptionMilliseconds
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
        let blockers: [String] = []
            + (voltageValid ? [] : ["\(measurementLabel) supply voltage \(snapshot.supplyVoltage) V is outside the \(sourceLabel) range \(requirement.minimumVoltage)...\(requirement.maximumVoltage) V."])
            + (interruptionValid ? [] : ["\(measurementLabel) power interruption \(snapshot.maximumPowerInterruptionMilliseconds) ms exceeds the \(sourceLabel) limit \(requirement.maximumInterruptionMilliseconds) ms."])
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
                // Requirement is present.
            } else {
                blockers.append("The recovery procedure requirement is missing.")
            }
        } else if kind == .benchValidation {
            if let requirement = profile.safetyRequirements.benchValidationRequirement,
               !requirement.acceptedFixtureIdentifiers.isEmpty {
                if let snapshot = snapshot,
                   !requirement.acceptedFixtureIdentifiers.contains(snapshot.fixtureIdentifier) {
                    blockers.append("Simulator fixture '\(snapshot.fixtureIdentifier)' is not accepted by the bench-validation requirement.")
                }
            } else {
                blockers.append("The bench-validation fixture requirement is missing.")
            }
        } else if kind == .postWriteVerification {
            if profile.safetyRequirements.postWriteVerificationRequirement?.verificationSteps.isEmpty != false {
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

    private func performRollback(
        adapter: any ProgrammingProtocolAdapter,
        backup: CalibrationArtifact,
        journal: ReflashOperationJournal,
        profile: ReflashTargetProfile
    ) async -> (availability: ReflashRollbackAvailability, message: String) {
        journal.append(.rollback, .info, "Attempting automatic simulator rollback.")
        do {
            let rollbackArtifact = CalibrationArtifact(
                target: backup.target,
                bytes: backup.bytes,
                digest: backup.digest,
                purpose: .rollback
            )
            let result = try await adapter.writeCalibration(rollbackArtifact)
            guard result.outcome == .success else {
                journal.append(.rollback, .failure, result.summary)
                let procedure = profile.safetyRequirements.recoveryRequirement?.procedureIdentifier ?? "undefined recovery procedure"
                return (.terminalRecoveryRequired, "Rollback failed; follow the named physical recovery procedure '\(procedure)' before claiming module health.")
            }
            let verification = try await adapter.verifyReadback(expected: rollbackArtifact)
            guard verification.passed, verification.readbackDigest == backup.digest else {
                journal.append(.rollback, .failure, verification.summary)
                let procedure = profile.safetyRequirements.recoveryRequirement?.procedureIdentifier ?? "undefined recovery procedure"
                return (.terminalRecoveryRequired, "Rollback readback did not verify; follow the named physical recovery procedure '\(procedure)' before claiming module health.")
            }
            journal.append(.rollback, .success, "Simulator rollback completed and the original digest was verified.")
            return (.ready, "Automatic simulator rollback completed and the original digest was verified.")
        } catch {
            journal.append(.rollback, .failure, "Simulator rollback failed.", detail: ["error": error.localizedDescription])
            let procedure = profile.safetyRequirements.recoveryRequirement?.procedureIdentifier ?? "undefined recovery procedure"
            return (.terminalRecoveryRequired, "Rollback failed: \(error.localizedDescription). Follow the named physical recovery procedure '\(procedure)' before claiming module health.")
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
