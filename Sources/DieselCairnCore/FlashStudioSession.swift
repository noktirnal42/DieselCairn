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
    @Published public private(set) var programPlan: ReflashProgramPlan?
    @Published public private(set) var planBlockers: [String] = []
    @Published public private(set) var lastMessage = ""
    private var activeRunGeneration = UUID()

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
        activeRunGeneration = UUID()
        authorizationState = .pending
        authorizationRecord = nil
        authorizationBlockers = []
        dryRunState = .idle
        preflightReport = nil
        operationLog = nil
        programPlan = nil
        planBlockers = []
        lastMessage = ""
    }

    public func invalidateSimulatorResults() {
        activeRunGeneration = UUID()
        dryRunState = .idle
        preflightReport = nil
        operationLog = nil
        programPlan = nil
        planBlockers = []
        lastMessage = ""
    }

    public func invalidateSimulatorAudit() {
        activeRunGeneration = UUID()
        dryRunState = .idle
        preflightReport = nil
        operationLog = nil
        lastMessage = ""
    }

    public func prepareSimulatorPlan(payload: ReflashPayload, target: ReflashTargetIdentity) async {
        activeRunGeneration = UUID()
        dryRunState = .idle
        preflightReport = nil
        operationLog = nil
        programPlan = nil
        planBlockers = []
        do {
            let adapter = SimulatedProgrammingAdapter(targetIdentity: target)
            let steps = try await adapter.plannedSteps(for: .applyCalibration)
            let plan = ReflashProgrammingPlanBuilder.simulatorPlan(target: target, payload: payload, steps: steps)
            let blockers = planBlockers(for: plan)
            programPlan = blockers.isEmpty ? plan : nil
            planBlockers = blockers
            lastMessage = blockers.isEmpty
                ? "SIMULATOR plan prepared for this exact target and payload digest."
                : "The simulator plan could not be prepared."
        } catch {
            planBlockers = [error.localizedDescription]
            lastMessage = "The simulator plan could not be prepared."
        }
    }

    private func planBlockers(for plan: ReflashProgramPlan) -> [String] {
        var blockers: [String] = []
        if plan.targetIdentifier.isEmpty { blockers.append("The plan has no target identifier.") }
        if plan.payloadDigest.algorithm != .sha256 || !ReflashDigest.isValidSHA256(plan.payloadDigest.hexadecimalValue) {
            blockers.append("The plan payload digest is invalid.")
        }
        if plan.steps.isEmpty { blockers.append("The plan has no steps.") }
        if plan.digest.isEmpty { blockers.append("The plan digest could not be computed.") }
        return blockers
    }

    /// Executes only the isolated in-memory safe-write workflow.
    public func runSimulatorDryRun(
        payload: ReflashPayload,
        target: ReflashTargetIdentity,
        operatorIdentifier: String,
        operatorConsent: Bool,
        approvedPlanDigest: String,
        simulator: DiagnosticSimulator
    ) async {
        let generation = UUID()
        activeRunGeneration = generation
        guard let plan = programPlan,
              plan.targetIdentifier == target.identifier,
              plan.payloadDigest == payload.digest,
              plan.digest == approvedPlanDigest else {
            dryRunState = .blocked
            preflightReport = nil
            operationLog = nil
            lastMessage = "The simulator plan is missing or stale for this target and payload."
            return
        }

        dryRunState = .running
        lastMessage = "Running the simulator dry run; no vehicle write is possible."

        let request = ReflashWriteRequest(
            mode: .simulator,
            target: target,
            payload: payload,
            operatorIdentifier: operatorIdentifier,
            operatorConsent: operatorConsent,
            approvedPlanDigest: approvedPlanDigest,
            simulatorSnapshot: simulator.reflashSimulatorSnapshot(for: target.module)
        )
        let outcome = await ReflashProgrammingEngine().execute(
            request: request,
            authorization: authorizationRecord,
            profile: ReflashTargetProfile.simulator(target: target),
            adapter: SimulatedProgrammingAdapter(targetIdentity: target)
        )
        guard activeRunGeneration == generation else { return }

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
