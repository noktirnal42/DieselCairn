import Foundation
import Combine

public enum FlashStudioAuthorizationState: String, Equatable, Hashable, Sendable {
    case pending
    case approved
    case rejected
}

public enum FlashStudioDryRunState: String, Equatable, Hashable, Sendable {
    case idle
    case running
    case completed
    case aborted
    case blocked
}

/// UI-safe session state for the Flash Studio simulator workflow.
///
/// The session has no live transport, seed/key, OEM command, or physical-write method.
@MainActor
public final class FlashStudioSession: ObservableObject {
    @Published public private(set) var authorizationState: FlashStudioAuthorizationState = .pending
    @Published public private(set) var authorizationRecord: ReflashAuthorizationRecord?
    @Published public private(set) var authorizationBlockers: [String] = []
    @Published public private(set) var dryRunState: FlashStudioDryRunState = .idle
    @Published public private(set) var preflightReport: ReflashPreflightReport?
    @Published public private(set) var operationLog: ReflashOperationLog?
    @Published public private(set) var lastMessage = ""

    public init() {}

    /// Records an explicitly synthetic administrative fixture. It is not OEM authorization.
    public func recordSimulatorAuthorization(target: ReflashTargetIdentity) {
        let now = Date.now
        let evidence = [
            AuthorizationApprovalEvidence(
                identifier: "simulator.fixture.compliance.\(UUID().uuidString)",
                kind: .complianceReview,
                status: .approved,
                scope: "programming",
                targetIdentifier: target.identifier,
                issuer: "DieselCairn simulator fixture",
                issuedAt: now
            ),
            AuthorizationApprovalEvidence(
                identifier: "simulator.fixture.customer.\(UUID().uuidString)",
                kind: .customerAuthorization,
                status: .approved,
                scope: "programming",
                targetIdentifier: target.identifier,
                issuer: "DieselCairn simulator fixture",
                issuedAt: now
            )
        ]
        let result = ReflashAuthorizer.authorize(
            target: target,
            evidence: evidence,
            policy: .simulatorAdministrative
        )
        authorizationBlockers = result.blockers
        authorizationRecord = result.record
        authorizationState = result.decision == .approved ? .approved : .rejected
        dryRunState = .idle
        preflightReport = nil
        operationLog = nil
        lastMessage = result.decision == .approved
            ? "SIMULATOR administrative fixture approved for the exact target. No protocol authentication was performed."
            : "The simulator authorization fixture could not be approved."
    }

    public func clearAuthorization() {
        authorizationState = .pending
        authorizationRecord = nil
        authorizationBlockers = []
        dryRunState = .idle
        preflightReport = nil
        operationLog = nil
        lastMessage = ""
    }

    /// Executes only the isolated in-memory safe-write workflow.
    public func runSimulatorDryRun(
        payload: ReflashPayload,
        target: ReflashTargetIdentity,
        operatorIdentifier: String,
        operatorConsent: Bool,
        simulator: DiagnosticSimulator
    ) async {
        dryRunState = .running
        lastMessage = "Running the simulator dry run; no vehicle write is possible."

        let request = ReflashWriteRequest(
            mode: .simulator,
            target: target,
            payload: payload,
            operatorIdentifier: operatorIdentifier,
            operatorConsent: operatorConsent,
            simulatorSnapshot: simulator.reflashSimulatorSnapshot(for: target.module)
        )
        let outcome = await ReflashProgrammingEngine().execute(
            request: request,
            authorization: authorizationRecord,
            profile: ReflashTargetProfile.simulator(target: target),
            adapter: SimulatedProgrammingAdapter(targetIdentity: target)
        )

        preflightReport = outcome.preflight
        operationLog = outcome.operationLog
        lastMessage = outcome.message
        switch outcome.state {
        case .completed: dryRunState = .completed
        case .aborted: dryRunState = .aborted
        case .blocked: dryRunState = .blocked
        }
    }
}
