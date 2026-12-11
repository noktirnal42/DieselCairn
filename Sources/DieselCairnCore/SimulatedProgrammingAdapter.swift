import Foundation

/// Deterministic fault modes for the in-memory programming adapter.
public enum SimulatedProgrammingFault: String, Codable, Equatable, Hashable, Sendable, CaseIterable {
    case none
    case identityMismatch
    case backupReadFailure
    case backupCapabilityMissing
    case programWriteFailure
    case allWriteFailure
    case powerSagDuringWrite
    case linkLossDuringWrite
    case readbackMismatchOnce
    case verificationFailureKnownGood
    case criticalFaultBeforeWrite
    case criticalFaultAfterWrite
}

public enum SimulatedProgrammingError: Error, Equatable, Hashable, Sendable, LocalizedError {
    case backupUnavailable

    public var errorDescription: String? {
        switch self {
        case .backupUnavailable: "The simulator backup is unavailable."
        }
    }
}

/// In-memory protocol adapter used by the Flash Studio dry run and MCP simulator.
///
/// It does not send CAN/J1708 frames, request a seed/key, authenticate to a vendor tool,
/// access a physical adapter, or modify a vehicle module.
public actor SimulatedProgrammingAdapter: ProgrammingProtocolAdapter {
    public nonisolated let targetIdentity: ReflashTargetIdentity
    public nonisolated let executionBoundary: ReflashExecutionBoundary = .simulatorOnly

    private let initialCalibration: Data
    private let fault: SimulatedProgrammingFault
    private var currentCalibration: Data
    private var verificationCount = 0
    private var hasProgrammed = false
    private var hasRolledBack = false
    public private(set) var identityReadCount = 0
    public private(set) var programWriteCount = 0
    public private(set) var rollbackWriteCount = 0

    public init(
        targetIdentity: ReflashTargetIdentity,
        initialCalibration: Data = Data("DieselCairn SIMULATOR ORIGINAL MODULE IMAGE".utf8),
        fault: SimulatedProgrammingFault = .none
    ) {
        self.targetIdentity = targetIdentity
        self.initialCalibration = initialCalibration
        self.currentCalibration = initialCalibration
        self.fault = fault
    }

    public func plannedSteps(for operation: ProgrammingOperation) async throws -> [ProgrammingStep] {
        ReflashProgrammingPlanBuilder.simulatorSteps
    }

    public func readIdentity() async throws -> ProgrammingTargetDescriptor {
        identityReadCount += 1
        if fault == .identityMismatch {
            let mismatched = ReflashTargetIdentity(
                vehicleVINDigest: targetIdentity.vehicleVINDigest,
                modelYear: targetIdentity.modelYear,
                make: targetIdentity.make,
                model: targetIdentity.model,
                module: targetIdentity.module,
                moduleSerial: targetIdentity.moduleSerial,
                calibrationID: targetIdentity.calibrationID + "-MISMATCH",
                transmissionSerial: targetIdentity.transmissionSerial
            )
            return ProgrammingTargetDescriptor(target: mismatched, source: "SIMULATOR")
        }
        return ProgrammingTargetDescriptor(target: targetIdentity, source: "SIMULATOR")
    }

    public func readCalibration() async throws -> CalibrationArtifact {
        if fault == .backupReadFailure { throw SimulatedProgrammingError.backupUnavailable }
        return CalibrationArtifact(
            target: targetIdentity,
            bytes: currentCalibration,
            purpose: .sourceBackup
        )
    }

    public func validateRollbackReadiness() async throws -> ProgrammingHandshakeResult {
        if fault == .backupReadFailure || fault == .backupCapabilityMissing {
            return ProgrammingHandshakeResult(
                passed: false,
                moduleState: .indeterminate,
                summary: "The simulator backup/rollback capability self-check failed."
            )
        }
        return ProgrammingHandshakeResult(
            passed: true,
            moduleState: .knownGood,
            summary: "The simulator adapter exposes an in-memory backup, restore, and readback-verification path."
        )
    }

    public func readFaults() async throws -> [ProgrammingFaultObservation] {
        if fault == .criticalFaultBeforeWrite {
            return [
                ProgrammingFaultObservation(
                    source: "SIMULATOR DM1",
                    code: "SPN 0 · FMI 0",
                    severity: .critical,
                    summary: "Simulator critical fault present before programming."
                )
            ]
        }
        if (fault == .criticalFaultAfterWrite || fault == .readbackMismatchOnce), hasProgrammed, !hasRolledBack {
            return [
                ProgrammingFaultObservation(
                    source: "SIMULATOR DM2",
                    code: "SPN 0 · FMI 0",
                    severity: .critical,
                    summary: "Simulator critical fault appeared after programming."
                )
            ]
        }
        return []
    }

    public func writeCalibration(_ artifact: CalibrationArtifact) async throws -> ProgrammingWriteResult {
        let isRollback = artifact.purpose == .rollback
        if isRollback {
            rollbackWriteCount += 1
        } else {
            programWriteCount += 1
        }

        if isRollback {
            if fault == .allWriteFailure {
                return ProgrammingWriteResult(
                    outcome: .failure,
                    moduleState: .indeterminate,
                    summary: "The simulator adapter rejected the rollback write.",
                    conditionSamples: [conditionSample(voltage: 13.8, linkAlive: false, heartbeatAlive: false)]
                )
            }
            currentCalibration = artifact.bytes
            hasRolledBack = true
            hasProgrammed = false
            return ProgrammingWriteResult(
                outcome: .success,
                moduleState: .knownGood,
                summary: "The simulator adapter restored the original in-memory image.",
                conditionSamples: [conditionSample(voltage: 13.8, linkAlive: true, heartbeatAlive: true)]
            )
        }

        switch fault {
        case .allWriteFailure:
            return ProgrammingWriteResult(
                outcome: .failure,
                moduleState: .indeterminate,
                summary: "The simulator adapter rejected every write and lost the link.",
                conditionSamples: [conditionSample(voltage: 13.8, linkAlive: false, heartbeatAlive: false)]
            )
        case .programWriteFailure:
            currentCalibration = partialImage(from: artifact.bytes)
            return ProgrammingWriteResult(
                outcome: .failure,
                moduleState: .partiallyWritten,
                summary: "The simulator adapter lost the link during the simulated program write.",
                conditionSamples: [conditionSample(voltage: 13.8, linkAlive: false, heartbeatAlive: true)]
            )
        case .powerSagDuringWrite:
            currentCalibration = partialImage(from: artifact.bytes)
            return ProgrammingWriteResult(
                outcome: .failure,
                moduleState: .partiallyWritten,
                summary: "The simulator fixture power sagged below the configured fixture threshold during the write.",
                conditionSamples: [conditionSample(voltage: 11.0, linkAlive: true, heartbeatAlive: true)]
            )
        case .linkLossDuringWrite:
            currentCalibration = partialImage(from: artifact.bytes)
            return ProgrammingWriteResult(
                outcome: .failure,
                moduleState: .indeterminate,
                summary: "The simulator adapter link was lost during the write.",
                conditionSamples: [conditionSample(voltage: 13.8, linkAlive: false, heartbeatAlive: true)]
            )
        default:
            currentCalibration = artifact.bytes
            hasProgrammed = true
            hasRolledBack = false
            return ProgrammingWriteResult(
                outcome: .success,
                moduleState: .knownGood,
                summary: "The simulator adapter replaced the in-memory image.",
                conditionSamples: [conditionSample(voltage: 13.8, linkAlive: true, heartbeatAlive: true)]
            )
        }
    }

    public func verifyReadback(expected: CalibrationArtifact) async throws -> ProgrammingVerification {
        verificationCount += 1
        let identityMatches = targetIdentity == expected.target

        if fault == .readbackMismatchOnce, verificationCount == 1 {
            let altered = currentCalibration + Data([0x5A])
            return ProgrammingVerification(
                passed: false,
                identityMatches: identityMatches,
                readbackDigest: ReflashDigest.sha256(altered),
                moduleState: .partiallyWritten,
                completedSteps: ["Read the simulated module identity.", "Read back the simulated calibration bytes."],
                summary: "The first simulator readback digest did not match the target artifact."
            )
        }

        if fault == .verificationFailureKnownGood {
            return ProgrammingVerification(
                passed: false,
                identityMatches: identityMatches,
                readbackDigest: ReflashDigest.sha256(currentCalibration),
                moduleState: .knownGood,
                completedSteps: ["Read the simulated module identity.", "Read back the simulated calibration bytes."],
                summary: "The simulator verification fixture failed while the module remained known-good."
            )
        }

        let digest = ReflashDigest.sha256(currentCalibration)
        let passed = identityMatches && digest == expected.digest
        return ProgrammingVerification(
            passed: passed,
            identityMatches: identityMatches,
            readbackDigest: digest,
            moduleState: .knownGood,
            completedSteps: [
                "Read the simulated module identity.",
                "Read back the simulated calibration bytes.",
                "Compare the readback SHA-256 with the target payload digest."
            ],
            faultsBefore: [],
            faultsAfter: [],
            summary: passed
                ? "The simulator readback digest matched the target artifact."
                : "The simulator readback digest did not match the target artifact."
        )
    }

    public func observePostWriteState() async throws -> ProgrammingHandshakeResult {
        ProgrammingHandshakeResult(
            passed: true,
            moduleState: .knownGood,
            summary: "The simulator post-write state is known-good."
        )
    }

    private func partialImage(from bytes: Data) -> Data {
        let prefixLength = max(1, bytes.count / 2)
        return bytes.prefix(prefixLength) + Data([0x5A])
    }

    private func conditionSample(
        voltage: Double,
        linkAlive: Bool,
        heartbeatAlive: Bool
    ) -> ProgrammingConditionSample {
        ProgrammingConditionSample(
            timestamp: .now,
            supplyVoltage: voltage,
            maximumPowerInterruptionMilliseconds: 0,
            adapterLinkAlive: linkAlive,
            adapterHeartbeatAlive: heartbeatAlive
        )
    }

    public func currentCalibrationDigest() -> ArtifactDigest {
        ReflashDigest.sha256(currentCalibration)
    }
}
