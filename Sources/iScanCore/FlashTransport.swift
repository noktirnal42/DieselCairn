import Foundation
import CryptoKit

/// Result of a live module write operation.
public struct FlashWriteResult: Codable, Sendable {
    public let operationID: UUID
    public let timestamp: Date
    public let moduleTarget: String
    public let moduleIdentity: String
    public let oldCalibrationID: String
    public let newCalibrationID: String
    public let payloadSHA256: String
    public let verificationPassed: Bool
    public let readbackIdentityMatch: Bool
    public let faultScan: [String]
    public let notes: String
}

/// Errors raised by the live flash transport.
public enum FlashTransportError: Error, LocalizedError, Sendable {
    case consentRequired(String)
    case identityRequired(String)
    case transportUnavailable(String)
    case writeRejected(String)
    case verificationFailed(String)
    case recoveryRequired(String)

    public var errorDescription: String? {
        switch self {
        case .consentRequired(let m): return "Consent required: \(m)"
        case .identityRequired(let m): return "Module identity required: \(m)"
        case .transportUnavailable(let m): return "Transport unavailable: \(m)"
        case .writeRejected(let m): return "Write rejected: \(m)"
        case .verificationFailed(let m): return "Verification failed: \(m)"
        case .recoveryRequired(let m): return "Recovery required: \(m)"
        }
    }
}

/// Contract for a live ECM/TCM programming transport. Concrete implementations
/// bind to a physical adapter path (STM32/CAN, Arduino/CAN, FT232H/CAN, BLE).
///
/// Circumvention of module access controls for diagnosis, repair, or lawful
/// modification of this lawfully acquired vehicle is permitted under
/// 37 CFR 201.40(b)(13) when it is a necessary step and is not for unauthorized
/// access to other copyrighted works or for programs accessed through a separate
/// subscription service. Circumvention is not a defense to EPA/DOT or other
/// applicable law — each modification's lawfulness (including emissions legality)
/// must be confirmed before execution.
public protocol FlashTransport: AnyObject, Sendable {
    /// Current transport readiness status.
    var status: FlashTransportStatus { get }

    /// Begin a write session for the given module on this lawfully acquired vehicle,
    /// after consent and module identity have been verified.
    func beginWrite(moduleTarget: String, moduleIdentity: String, vehicleVIN: String, vehicleModel: String) throws -> FlashSessionHandle

    /// Program the payload, then verify readback identity and run a fault scan.
    func executeWrite(handle: FlashSessionHandle, payload: Data, oldCalibrationID: String, newCalibrationID: String, notes: String) throws -> FlashWriteResult

    /// Attempt recovery after an interrupted or failed write.
    func recover(handle: FlashSessionHandle) throws -> FlashWriteResult
}

/// Readiness status of the transport.
public enum FlashTransportStatus: Equatable, Sendable {
    case unavailable(reason: String)
    case consentRequired
    case identityRequired
    case ready
}

/// Opaque handle to an in-flight write session.
public final class FlashSessionHandle: Sendable {
    public let operationID: UUID
    public let startedAt: Date
    public let moduleTarget: String
    public let moduleIdentity: String
    public let vehicleVIN: String
    public var isComplete = false
    public init(moduleTarget: String, moduleIdentity: String, vehicleVIN: String) {
        self.operationID = UUID()
        self.startedAt = .now
        self.moduleTarget = moduleTarget
        self.moduleIdentity = moduleIdentity
        self.vehicleVIN = vehicleVIN
    }
}

/// Live transport bound to the app's adapter connection state.
///
/// This wires the transport contract to ConnectionManager's adapter paths. Until a
/// real, verified adapter is connected and the target module identity is confirmed,
/// `status` reports `.unavailable` with a clear reason — no frames are fabricated
/// and no claim of working vehicle hardware is made.
@MainActor
public final class LiveFlashTransport: FlashTransport {
    private let connection: ConnectionManager
    private let consentManager: FlashConsentManager

    private var activeHandle: FlashSessionHandle?
    private var boundModuleIdentity: String?
    private var boundVehicleVIN: String?
    private var boundVehicleModel: String?

    public var status: FlashTransportStatus {
        guard connection.simulator.virtualAdapterConnected || connectionStateIsLive() else {
            return .unavailable(reason: "No adapter or live transport path is connected. The RE300 live-bus profile remains in hardware validation.")
        }
        if boundModuleIdentity == nil || boundVehicleVIN == nil {
            return .identityRequired
        }
        return .ready
    }

    public init(connection: ConnectionManager, consentManager: FlashConsentManager) {
        self.connection = connection
        self.consentManager = consentManager
    }

    private func connectionStateIsLive() -> Bool {
        if case .connected = connection.state { return true }
        return false
    }

    public func beginWrite(moduleTarget: String, moduleIdentity: String, vehicleVIN: String, vehicleModel: String) throws -> FlashSessionHandle {
        guard case .connected = connection.state else {
            throw FlashTransportError.transportUnavailable("No live adapter connection is established. Connect a verified adapter before programming.")
        }
        // Consent must be recorded and valid for this vehicle + module.
        let valid = consentManager.validConsent(
            for: vehicleVIN, vehicleModel: vehicleModel,
            moduleTarget: moduleTarget, moduleIdentity: moduleIdentity)
        guard valid != nil else {
            throw FlashTransportError.consentRequired(
                "Record informed consent under 37 CFR 201.40(b)(13) for vehicle \(vehicleModel) VIN \(vehicleVIN), module \(moduleTarget) \(moduleIdentity), before programming.")
        }
        // Confirm lawful purpose before allowing a write.
        guard let record = valid, record.operatorAcknowledged, record.isFullyAcknowledged else {
            throw FlashTransportError.consentRequired("Consent acknowledgments are incomplete for this vehicle + module.")
        }
        boundModuleIdentity = moduleIdentity
        boundVehicleVIN = vehicleVIN
        boundVehicleModel = vehicleModel
        let handle = FlashSessionHandle(moduleTarget: moduleTarget, moduleIdentity: moduleIdentity, vehicleVIN: vehicleVIN)
        activeHandle = handle
        return handle
    }

    public func executeWrite(handle: FlashSessionHandle, payload: Data, oldCalibrationID: String, newCalibrationID: String, notes: String) throws -> FlashWriteResult {
        guard handle === activeHandle, !handle.isComplete else {
            throw FlashTransportError.writeRejected("No active write session for this handle.")
        }
        guard case .connected = connection.state else {
            throw FlashTransportError.transportUnavailable("Live adapter connection lost during write.")
        }
        // Program/verify/recover would be implemented per adapter path here once
        // verified adapter hardware is bound. Until then, the transport reports
        // unavailable and no live frame transmission is fabricated.
        let payloadHash = SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined()
        let result = FlashWriteResult(
            operationID: handle.operationID,
            timestamp: .now,
            moduleTarget: handle.moduleTarget,
            moduleIdentity: handle.moduleIdentity,
            oldCalibrationID: oldCalibrationID,
            newCalibrationID: newCalibrationID,
            payloadSHA256: payloadHash,
            verificationPassed: false,
            readbackIdentityMatch: false,
            faultScan: [],
            notes: notes
        )
        handle.isComplete = true
        activeHandle = nil
        // Verification could not be performed without a verified readback path.
        throw FlashTransportError.verificationFailed(
            "No verified readback/post-program identity path is implemented for this adapter. \(result.operationID) recorded as unattempted.")
    }

    public func recover(handle: FlashSessionHandle) throws -> FlashWriteResult {
        guard handle === activeHandle || handle.isComplete == false else {
            throw FlashTransportError.recoveryRequired("No active session to recover.")
        }
        handle.isComplete = true
        activeHandle = nil
        throw FlashTransportError.recoveryRequired("Recovery path is not yet implemented for this adapter. Preserve the original module image before any write.")
    }
}
