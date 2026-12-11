import XCTest
import DieselCairnCore

@MainActor
final class FlashStudioSessionTests: XCTestCase {
    func testAuthorizationStartsPendingAndSyntheticFixtureNeverClaimsProtocolAuthentication() {
        let session = FlashStudioSession()
        XCTAssertEqual(session.authorizationState, .pending)
        XCTAssertNil(session.authorizationRecord)

        session.recordSimulatorAuthorization(target: makeTarget())

        XCTAssertEqual(session.authorizationState, .approved)
        XCTAssertEqual(session.authorizationRecord?.protocolAuthenticationStatus, .notAttempted)
        XCTAssertEqual(session.authorizationRecord?.evidence.count, 2)
        XCTAssertTrue(session.authorizationRecord?.protocolAuthenticationSummary.contains("No seed/key") == true)
    }

    func testDryRunIsBlockedWhenTheIsolatedBenchIsNotConnected() async {
        let target = makeTarget()
        let session = FlashStudioSession()
        session.recordSimulatorAuthorization(target: target)
        let payload = ReflashPayload(fileName: "fixture.bin", bytes: Data("fixture".utf8))
        await session.prepareSimulatorPlan(payload: payload, target: target)

        await session.runSimulatorDryRun(
            payload: payload,
            target: target,
            operatorIdentifier: "test-operator",
            operatorConsent: true,
            approvedPlanDigest: session.programPlan!.digest,
            simulator: DiagnosticSimulator()
        )

        XCTAssertEqual(session.dryRunState, .blocked)
        XCTAssertFalse(session.preflightReport?.passed ?? true)
        XCTAssertTrue(session.preflightReport?.blockers.contains { $0.contains("virtual bench") } == true)
        XCTAssertEqual(session.operationLog?.finalState, .blocked)
        XCTAssertEqual(session.operationLog?.protocolAuthenticationStatus, .notAttempted)
    }

    func testMissingOperatorConsentBlocksTheSimulatorWorkflow() async {
        let target = makeTarget()
        let simulator = DiagnosticSimulator()
        simulator.startVirtualSession()
        let session = FlashStudioSession()
        session.recordSimulatorAuthorization(target: target)
        let payload = ReflashPayload(fileName: "fixture.bin", bytes: Data("fixture".utf8))
        await session.prepareSimulatorPlan(payload: payload, target: target)

        await session.runSimulatorDryRun(
            payload: payload,
            target: target,
            operatorIdentifier: "test-operator",
            operatorConsent: false,
            approvedPlanDigest: session.programPlan!.digest,
            simulator: simulator
        )

        XCTAssertEqual(session.dryRunState, .blocked)
        XCTAssertTrue(session.preflightReport?.blockers.contains { $0.contains("consent") } == true)
    }

    func testConnectedIsolatedBenchCompletesOnlyTheSimulatorWorkflow() async {
        let target = makeTarget()
        let simulator = DiagnosticSimulator()
        simulator.startVirtualSession()
        let session = FlashStudioSession()
        session.recordSimulatorAuthorization(target: target)
        let payload = ReflashPayload(fileName: "fixture.bin", bytes: Data("fixture".utf8))
        await session.prepareSimulatorPlan(payload: payload, target: target)

        await session.runSimulatorDryRun(
            payload: payload,
            target: target,
            operatorIdentifier: "test-operator",
            operatorConsent: true,
            approvedPlanDigest: session.programPlan!.digest,
            simulator: simulator
        )

        XCTAssertEqual(session.dryRunState, .completed)
        XCTAssertTrue(session.preflightReport?.passed == true)
        XCTAssertEqual(session.operationLog?.finalState, .completed)
        XCTAssertEqual(session.operationLog?.rollbackAvailability, .unavailable)
        XCTAssertEqual(session.operationLog?.protocolAuthenticationStatus, .notAttempted)
    }

    private func makeTarget() -> ReflashTargetIdentity {
        ReflashTargetIdentity(
            vehicleVINDigest: ArtifactDigest(
                algorithm: .sha256,
                hexadecimalValue: String(repeating: "ab", count: 32)
            ),
            modelYear: 2009,
            make: "International",
            model: "RE300",
            module: .engineECM,
            moduleSerial: "ECM-123",
            calibrationID: "CAL-456"
        )
    }
}
