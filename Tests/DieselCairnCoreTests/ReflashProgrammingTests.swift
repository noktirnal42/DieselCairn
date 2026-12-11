import XCTest
import DieselCairnCore
import DieselCairnModels

final class ReflashProgrammingTests: XCTestCase {
    private let fixedDate = Date(timeIntervalSince1970: 1_700_000_000)

    func testTargetBuilderRequiresExactVehicleAndModuleIdentity() throws {
        var vehicle = VehicleProfile()
        XCTAssertThrowsError(try ReflashTargetIdentityBuilder.build(vehicle: vehicle, module: .engineECM)) { error in
            XCTAssertEqual(error as? ReflashTargetIdentityError, .unresolvedFields(["vin"]))
        }

        vehicle.vin = "SHORT"
        XCTAssertThrowsError(try ReflashTargetIdentityBuilder.build(vehicle: vehicle, module: .engineECM)) { error in
            XCTAssertEqual(error as? ReflashTargetIdentityError, .unresolvedFields(["vin"]))
        }

        vehicle.vin = "1F7ABC12345678901"
        vehicle.engineECMSerial = "ECM-123"
        vehicle.engineCalibrationID = "CAL-456"
        let target = try ReflashTargetIdentityBuilder.build(vehicle: vehicle, module: .engineECM)

        XCTAssertEqual(target.module, .engineECM)
        XCTAssertEqual(target.moduleSerial, "ECM-123")
        XCTAssertEqual(target.calibrationID, "CAL-456")
        XCTAssertEqual(target.vehicleVINDigest.hexadecimalValue.count, 64)
        XCTAssertFalse(target.identifier.contains(vehicle.vin))
        XCTAssertTrue(target.validationIssues().isEmpty)
    }

    func testTCMTargetRequiresTransmissionSerial() {
        var vehicle = VehicleProfile()
        vehicle.vin = "1F7ABC12345678901"
        vehicle.tcmSerial = "TCM-123"
        vehicle.transmissionCalibrationID = "CAL-789"

        XCTAssertThrowsError(try ReflashTargetIdentityBuilder.build(vehicle: vehicle, module: .transmissionTCM)) { error in
            XCTAssertEqual(error as? ReflashTargetIdentityError, .unresolvedFields(["transmissionSerial must be recorded for a TCM target"]))
        }
    }

    func testTCMTargetIdentifierIncludesTransmissionSerial() {
        let first = makeTCMTarget(transmissionSerial: "TRANS-A")
        let second = makeTCMTarget(transmissionSerial: "TRANS-B")

        XCTAssertNotEqual(first.identifier, second.identifier)
        XCTAssertTrue(first.identifier.contains("TRANS-A"))
        XCTAssertFalse(first.identifier.contains("TRANS-B"))
    }

    func testTargetIdentifierCannotCollideThroughDelimiterAmbiguity() {
        let first = makeTarget(moduleSerial: "A:B", calibrationID: "C")
        let second = makeTarget(moduleSerial: "A", calibrationID: "B:C")

        XCTAssertNotEqual(first.identifier, second.identifier)
    }

    func testAdministrativeAuthorizationIsExactTargetScopedAndDoesNotClaimProtocolAuthentication() {
        let target = makeTarget()
        let evidence = [
            makeEvidence(kind: .complianceReview, target: target),
            makeEvidence(kind: .customerAuthorization, target: target)
        ]

        let result = ReflashAuthorizer.authorize(target: target, evidence: evidence, now: fixedDate)

        XCTAssertEqual(result.decision, .approved)
        XCTAssertEqual(result.record?.target, target)
        XCTAssertEqual(result.record?.evidence.count, 2)
        XCTAssertEqual(result.record?.protocolAuthenticationStatus, .notAttempted)
        XCTAssertTrue(result.record?.protocolAuthenticationSummary.contains("No seed/key") == true)
    }

    func testAdministrativeAuthorizationRejectsWrongTargetAndExpiredEvidence() {
        let target = makeTarget()
        let other = makeTarget(moduleSerial: "OTHER")
        let wrongTarget = ReflashAuthorizer.authorize(
            target: target,
            evidence: [
                makeEvidence(kind: .complianceReview, target: other),
                makeEvidence(kind: .customerAuthorization, target: target)
            ],
            now: fixedDate
        )
        XCTAssertEqual(wrongTarget.decision, .rejected)
        XCTAssertTrue(wrongTarget.blockers.contains { $0.contains("not scoped to target") })

        let expired = ReflashAuthorizer.authorize(
            target: target,
            evidence: [
                makeEvidence(kind: .complianceReview, target: target),
                makeEvidence(
                    kind: .customerAuthorization,
                    target: target,
                    expiresAt: fixedDate.addingTimeInterval(-1)
                )
            ],
            now: fixedDate
        )
        XCTAssertEqual(expired.decision, .rejected)
        XCTAssertTrue(expired.blockers.contains { $0.contains("expired") })

        let pending = ReflashAuthorizer.authorize(
            target: target,
            evidence: [
                makeEvidence(kind: .complianceReview, target: target, status: .pending),
                makeEvidence(kind: .customerAuthorization, target: target)
            ],
            now: fixedDate
        )
        XCTAssertEqual(pending.decision, .rejected)
        XCTAssertTrue(pending.blockers.contains { $0.contains("not approved") })
    }

    func testAuthorizationRejectsInvalidOrDuplicateSubmittedEvidence() {
        let target = makeTarget()
        let duplicate = makeEvidence(kind: .complianceReview, target: target)
        let result = ReflashAuthorizer.authorize(
            target: target,
            evidence: [
                duplicate,
                duplicate,
                makeEvidence(kind: .customerAuthorization, target: target)
            ],
            now: fixedDate
        )

        XCTAssertEqual(result.decision, .rejected)
        XCTAssertNil(result.record)
        XCTAssertTrue(result.blockers.contains { $0.contains("duplicated") })
    }

    func testWriteEngineRevalidatesAStoredAuthorizationRecord() async {
        let target = makeTarget()
        let incomplete = ReflashAuthorizationRecord(
            target: target,
            policyIdentifier: ReflashAuthorizationPolicy.simulatorAdministrative.identifier,
            evidence: [makeEvidence(kind: .complianceReview, target: target)],
            authorizedAt: fixedDate
        )
        let adapter = SimulatedProgrammingAdapter(targetIdentity: target)
        let outcome = await ReflashProgrammingEngine().execute(
            request: makeRequest(target: target),
            authorization: incomplete,
            profile: ReflashTargetProfile.simulator(target: target),
            adapter: adapter
        )

        XCTAssertEqual(outcome.state, .blocked)
        XCTAssertTrue(outcome.preflight.blockers.contains { $0.contains("customerAuthorization") })
        let programWriteCount = await adapter.programWriteCount
        XCTAssertEqual(programWriteCount, 0)
    }

    func testSuccessfulSimulatorDryRunProducesVerifiedReadbackAndAuditLog() async throws {
        let target = makeTarget()
        let authorization = makeAuthorization(target: target)
        let profile = ReflashTargetProfile.simulator(target: target)
        let adapter = SimulatedProgrammingAdapter(targetIdentity: target)
        let request = makeRequest(target: target)

        let outcome = await ReflashProgrammingEngine().execute(
            request: request,
            authorization: authorization,
            profile: profile,
            adapter: adapter
        )

        XCTAssertEqual(outcome.state, .completed)
        XCTAssertEqual(outcome.phase, .complete)
        XCTAssertTrue(outcome.preflight.passed)
        XCTAssertEqual(outcome.preflight.safetyGates.count, 5)
        XCTAssertEqual(
            Set(outcome.preflight.safetyGates.map(\.kind)),
            Set(ProgrammingSafetyGateKind.allCases)
        )
        XCTAssertTrue(outcome.preflight.safetyGates.allSatisfy(\.passed))
        XCTAssertNotNil(outcome.operationLog.sourceArtifact)
        XCTAssertEqual(outcome.operationLog.targetArtifact.sha256, request.payload.digest)
        XCTAssertEqual(outcome.operationLog.logDigest.count, 64)
        XCTAssertTrue(outcome.operationLog.hasValidDigest)
        XCTAssertEqual(outcome.operationLog.preflightChecks.count, ReflashPreflightCheckKind.allCases.count)
        XCTAssertEqual(outcome.operationLog.simulatorSnapshot?.supplyVoltage, 13.8)
        XCTAssertEqual(outcome.operationLog.protocolAuthenticationStatus, .notAttempted)
        XCTAssertEqual(outcome.operationLog.rollbackAvailability, .unavailable)
        XCTAssertTrue(outcome.operationLog.events.contains { $0.phase == .backup })
        XCTAssertTrue(outcome.operationLog.events.contains { $0.phase == .verify })
        let programWriteCount = await adapter.programWriteCount
        XCTAssertEqual(programWriteCount, 1)

        let encoded = try JSONEncoder().encode(outcome.operationLog)
        XCTAssertFalse(String(decoding: encoded, as: UTF8.self).contains("1F7ABC12345678901"))

        var tamperedObject = try XCTUnwrap(JSONSerialization.jsonObject(with: encoded) as? [String: Any])
        tamperedObject["logDigest"] = String(repeating: "0", count: 64)
        let tamperedData = try JSONSerialization.data(withJSONObject: tamperedObject)
        let tamperedLog = try JSONDecoder().decode(ReflashOperationLog.self, from: tamperedData)
        XCTAssertFalse(tamperedLog.hasValidDigest)
    }

    func testOperationLogNeverStoresPlaintextVIN() async throws {
        var vehicle = VehicleProfile()
        vehicle.vin = "1F7ABC12345678901"
        vehicle.year = "2009"
        vehicle.make = "International"
        vehicle.model = "RE300"
        vehicle.engineECMSerial = "ECM-123"
        vehicle.engineCalibrationID = "CAL-456"
        let target = try ReflashTargetIdentityBuilder.build(vehicle: vehicle, module: .engineECM)

        let outcome = await ReflashProgrammingEngine().execute(
            request: makeRequest(target: target),
            authorization: makeAuthorization(target: target),
            profile: ReflashTargetProfile.simulator(target: target),
            adapter: SimulatedProgrammingAdapter(targetIdentity: target)
        )

        let encoded = try JSONEncoder().encode(outcome.operationLog)
        XCTAssertFalse(String(decoding: encoded, as: UTF8.self).contains(vehicle.vin))
        XCTAssertTrue(outcome.operationLog.target.vehicleVINDigest.hexadecimalValue.count == 64)
    }

    func testMissingAuthorizationBlocksBeforeAnySimulatorWrite() async {
        let target = makeTarget()
        let profile = ReflashTargetProfile.simulator(target: target)
        let adapter = SimulatedProgrammingAdapter(targetIdentity: target)

        let outcome = await ReflashProgrammingEngine().execute(
            request: makeRequest(target: target),
            authorization: nil,
            profile: profile,
            adapter: adapter
        )

        XCTAssertEqual(outcome.state, .blocked)
        XCTAssertEqual(outcome.phase, .validate)
        XCTAssertEqual(outcome.preflight.safetyGates.count, ProgrammingSafetyGateKind.allCases.count)
        XCTAssertTrue(outcome.preflight.blockers.contains { $0.contains("authorization") })
        let programWriteCount = await adapter.programWriteCount
        XCTAssertEqual(programWriteCount, 0)
    }

    func testObservedIdentityMismatchBlocksBeforeAnySimulatorWrite() async {
        let target = makeTarget()
        let adapter = SimulatedProgrammingAdapter(targetIdentity: target, fault: .identityMismatch)
        let outcome = await ReflashProgrammingEngine().execute(
            request: makeRequest(target: target),
            authorization: makeAuthorization(target: target),
            profile: ReflashTargetProfile.simulator(target: target),
            adapter: adapter
        )

        XCTAssertEqual(outcome.state, .blocked)
        XCTAssertTrue(outcome.preflight.blockers.contains { $0.contains("Observed target") })
        let programWriteCount = await adapter.programWriteCount
        XCTAssertEqual(programWriteCount, 0)
    }

    func testFixturePowerGateFailsClosedAndNamesTheFixture() async {
        let target = makeTarget()
        var snapshot = makeSnapshot()
        snapshot = ReflashSimulatorSnapshot(
            isSessionRunning: snapshot.isSessionRunning,
            virtualAdapterConnected: snapshot.virtualAdapterConnected,
            adapterHardwareHealthy: snapshot.adapterHardwareHealthy,
            adapterHeartbeatAlive: snapshot.adapterHeartbeatAlive,
            adapterAndBusBitratesMatch: snapshot.adapterAndBusBitratesMatch,
            moduleNodeOnline: snapshot.moduleNodeOnline,
            ignitionState: snapshot.ignitionState,
            supplyVoltage: 11.0,
            maximumPowerInterruptionMilliseconds: 0,
            fixtureIdentifier: snapshot.fixtureIdentifier
        )
        var request = makeRequest(target: target)
        request = ReflashWriteRequest(
            operationID: request.operationID,
            mode: request.mode,
            target: request.target,
            payload: request.payload,
            operatorIdentifier: request.operatorIdentifier,
            operatorConsent: request.operatorConsent,
            approvedPlanDigest: request.approvedPlanDigest,
            simulatorSnapshot: snapshot
        )

        let outcome = await ReflashProgrammingEngine().execute(
            request: request,
            authorization: makeAuthorization(target: target),
            profile: ReflashTargetProfile.simulator(target: target),
            adapter: SimulatedProgrammingAdapter(targetIdentity: target)
        )

        XCTAssertEqual(outcome.state, .blocked)
        let power = outcome.preflight.safetyGates.first { $0.kind == .stablePower }
        XCTAssertEqual(power?.passed, false)
        XCTAssertTrue(power?.blockers.first?.contains("SIMULATOR fixture") == true)
    }

    func testLiveModeIsBlockedBeforeAnySimulatorWrite() async {
        let target = makeTarget()
        var request = makeRequest(target: target)
        request = ReflashWriteRequest(
            operationID: request.operationID,
            mode: .live,
            target: request.target,
            payload: request.payload,
            operatorIdentifier: request.operatorIdentifier,
            operatorConsent: request.operatorConsent,
            approvedPlanDigest: request.approvedPlanDigest,
            simulatorSnapshot: request.simulatorSnapshot
        )

        let adapter = SimulatedProgrammingAdapter(targetIdentity: target)
        let outcome = await ReflashProgrammingEngine().execute(
            request: request,
            authorization: makeAuthorization(target: target),
            profile: ReflashTargetProfile.simulator(target: target),
            adapter: adapter
        )

        XCTAssertEqual(outcome.state, .blocked)
        XCTAssertTrue(outcome.preflight.blockers.contains { $0.contains("Live reflash") })
        let identityReadCount = await adapter.identityReadCount
        let programWriteCount = await adapter.programWriteCount
        XCTAssertEqual(identityReadCount, 0)
        XCTAssertEqual(programWriteCount, 0)
    }

    func testBackupFailureAbortsBeforeProgramming() async {
        let target = makeTarget()
        let adapter = SimulatedProgrammingAdapter(targetIdentity: target, fault: .backupReadFailure)
        let outcome = await ReflashProgrammingEngine().execute(
            request: makeRequest(target: target),
            authorization: makeAuthorization(target: target),
            profile: ReflashTargetProfile.simulator(target: target),
            adapter: adapter
        )

        XCTAssertEqual(outcome.state, .blocked)
        XCTAssertEqual(outcome.phase, .validate)
        XCTAssertTrue(outcome.preflight.blockers.contains { $0.contains("rollback capability") })
        let programWriteCount = await adapter.programWriteCount
        XCTAssertEqual(programWriteCount, 0)
    }

    func testProgramFailureAutomaticallyRestoresAndVerifiesTheBackup() async {
        let target = makeTarget()
        let adapter = SimulatedProgrammingAdapter(targetIdentity: target, fault: .programWriteFailure)
        let outcome = await ReflashProgrammingEngine().execute(
            request: makeRequest(target: target),
            authorization: makeAuthorization(target: target),
            profile: ReflashTargetProfile.simulator(target: target),
            adapter: adapter
        )

        XCTAssertEqual(outcome.state, .aborted)
        XCTAssertEqual(outcome.phase, .program)
        XCTAssertEqual(outcome.operationLog.rollbackAvailability, .restored)
        let programWriteCount = await adapter.programWriteCount
        let rollbackWriteCount = await adapter.rollbackWriteCount
        XCTAssertEqual(programWriteCount, 1)
        XCTAssertEqual(rollbackWriteCount, 1)
        XCTAssertTrue(outcome.operationLog.events.contains { $0.phase == .rollback && $0.outcome == .success })
    }

    func testReadbackMismatchTriggersAutomaticRollback() async {
        let target = makeTarget()
        let adapter = SimulatedProgrammingAdapter(targetIdentity: target, fault: .readbackMismatchOnce)
        let outcome = await ReflashProgrammingEngine().execute(
            request: makeRequest(target: target),
            authorization: makeAuthorization(target: target),
            profile: ReflashTargetProfile.simulator(target: target),
            adapter: adapter
        )

        XCTAssertEqual(outcome.state, .aborted)
        XCTAssertEqual(outcome.phase, .verify)
        XCTAssertEqual(outcome.operationLog.rollbackAvailability, .restored)
        let rollbackWriteCount = await adapter.rollbackWriteCount
        XCTAssertEqual(rollbackWriteCount, 1)
    }

    func testKnownGoodVerificationFailureDoesNotForceRollback() async {
        let target = makeTarget()
        let adapter = SimulatedProgrammingAdapter(targetIdentity: target, fault: .verificationFailureKnownGood)
        let outcome = await ReflashProgrammingEngine().execute(
            request: makeRequest(target: target),
            authorization: makeAuthorization(target: target),
            profile: ReflashTargetProfile.simulator(target: target),
            adapter: adapter
        )

        XCTAssertEqual(outcome.state, .aborted)
        XCTAssertEqual(outcome.phase, .verify)
        XCTAssertEqual(outcome.operationLog.rollbackAvailability, .unavailable)
        let rollbackWriteCount = await adapter.rollbackWriteCount
        XCTAssertEqual(rollbackWriteCount, 0)
    }

    func testFailedRollbackEntersTerminalRecoveryState() async {
        let target = makeTarget()
        let adapter = SimulatedProgrammingAdapter(targetIdentity: target, fault: .allWriteFailure)
        let outcome = await ReflashProgrammingEngine().execute(
            request: makeRequest(target: target),
            authorization: makeAuthorization(target: target),
            profile: ReflashTargetProfile.simulator(target: target),
            adapter: adapter
        )

        XCTAssertEqual(outcome.state, .aborted)
        XCTAssertEqual(outcome.operationLog.rollbackAvailability, .terminalRecoveryRequired)
        XCTAssertTrue(outcome.message.contains("Terminal simulator recovery required"))
        XCTAssertFalse(outcome.message.contains("physical recovery procedure"))
    }

    // MARK: - Fixtures

    private func makeTarget(
        moduleSerial: String = "ECM-123",
        calibrationID: String = "CAL-456"
    ) -> ReflashTargetIdentity {
        ReflashTargetIdentity(
            vehicleVINDigest: ArtifactDigest(
                algorithm: .sha256,
                hexadecimalValue: String(repeating: "ab", count: 32)
            ),
            modelYear: 2009,
            make: "International",
            model: "RE300",
            module: .engineECM,
            moduleSerial: moduleSerial,
            calibrationID: calibrationID
        )
    }

    private func makeTCMTarget(transmissionSerial: String) -> ReflashTargetIdentity {
        ReflashTargetIdentity(
            vehicleVINDigest: ArtifactDigest(
                algorithm: .sha256,
                hexadecimalValue: String(repeating: "ab", count: 32)
            ),
            modelYear: 2009,
            make: "International",
            model: "RE300",
            module: .transmissionTCM,
            moduleSerial: "TCM-123",
            calibrationID: "CAL-789",
            transmissionSerial: transmissionSerial
        )
    }

    private func makeEvidence(
        kind: AuthorizationEvidenceKind,
        target: ReflashTargetIdentity,
        status: AuthorizationEvidenceStatus = .approved,
        expiresAt: Date? = nil
    ) -> AuthorizationApprovalEvidence {
        AuthorizationApprovalEvidence(
            identifier: "evidence.\(kind.rawValue)",
            kind: kind,
            status: status,
            scope: "programming",
            targetIdentifier: target.identifier,
            issuer: "test-issuer",
            issuedAt: fixedDate.addingTimeInterval(-60),
            expiresAt: expiresAt
        )
    }

    private func makeAuthorization(target: ReflashTargetIdentity) -> ReflashAuthorizationRecord {
        let result = ReflashAuthorizer.authorize(
            target: target,
            evidence: [
                makeEvidence(kind: .complianceReview, target: target),
                makeEvidence(kind: .customerAuthorization, target: target)
            ],
            now: fixedDate
        )
        return result.record!
    }

    private func makeSnapshot() -> ReflashSimulatorSnapshot {
        ReflashSimulatorSnapshot(
            isSessionRunning: true,
            virtualAdapterConnected: true,
            adapterHardwareHealthy: true,
            adapterHeartbeatAlive: true,
            adapterAndBusBitratesMatch: true,
            moduleNodeOnline: true,
            ignitionState: .run,
            supplyVoltage: 13.8,
            maximumPowerInterruptionMilliseconds: 0,
            fixtureIdentifier: "diagnostic-simulator.default"
        )
    }

    private func makeRequest(target: ReflashTargetIdentity) -> ReflashWriteRequest {
        let payload = ReflashPayload(fileName: "fixture.bin", bytes: Data("simulator payload".utf8))
        let plan = ReflashProgrammingPlanBuilder.simulatorPlan(
            target: target,
            payload: payload,
            steps: ReflashProgrammingPlanBuilder.simulatorSteps
        )
        return ReflashWriteRequest(
            mode: .simulator,
            target: target,
            payload: payload,
            operatorIdentifier: "test-operator",
            operatorConsent: true,
            approvedPlanDigest: plan.digest,
            simulatorSnapshot: makeSnapshot()
        )
    }
}
