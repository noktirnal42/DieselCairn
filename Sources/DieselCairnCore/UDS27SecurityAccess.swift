import Foundation

// MARK: - Seed/key provider

/// Supplies the seed-to-key transformation for one security level.
///
/// The public tree intentionally contains no real manufacturer algorithm or
/// table. A provider for a specific module is supplied locally at runtime (see
/// `Private/AllisonSeedKey/README.md`); the engine here is the ISO 14229 `0x27`
/// state machine, which is the same for every module.
public protocol UDSSeedKeyProvider: Sendable {
    /// Human-readable name used in the audit log. Never include key material here.
    var providerName: String { get }
    /// Security levels this provider can answer. Request/response levels are odd
    /// (seed) and even (key); the set contains the odd request levels.
    var supportedSecurityLevels: Set<UInt8> { get }
    func key(forSeed seed: UInt16, securityLevel: UInt8) throws -> UInt16
}

public enum UDSSeedKeyProviderError: Error, LocalizedError, Equatable, Sendable {
    case unsupportedSecurityLevel(UInt8)

    public var errorDescription: String? {
        switch self {
        case .unsupportedSecurityLevel(let level):
            return "The seed/key provider does not implement security level \(level)."
        }
    }
}

// MARK: - Transport

/// Sends one already-reassembled UDS request and returns one reassembled UDS
/// response. Implementations own ISO-TP framing, flow control, and the physical
/// carrier (CAN, J1939 PGN 0xDA00, or a bench harness).
public protocol UDSMessageChannel: Sendable {
    func exchange(_ request: [UInt8], timeout: TimeInterval) async throws -> [UInt8]
}

public enum UDSChannelError: Error, LocalizedError, Equatable, Sendable {
    case timeout(TimeInterval)
    case frameRejected(String)

    public var errorDescription: String? {
        switch self {
        case .timeout(let seconds): return "No UDS response within \(seconds) s."
        case .frameRejected(let reason): return "UDS frame rejected: \(reason)"
        }
    }
}

// MARK: - Scope and audit

/// The vehicle + module pair a security-access session is bound to. A session
/// is valid for exactly one of these; it never carries over to another module.
public struct UDSModuleScope: Equatable, Sendable {
    public let vehicleVIN: String
    public let vehicleModel: String
    public let moduleTarget: String
    public let moduleIdentity: String
    public let securityLevel: UInt8

    public init(vehicleVIN: String, vehicleModel: String, moduleTarget: String, moduleIdentity: String, securityLevel: UInt8) {
        self.vehicleVIN = vehicleVIN
        self.vehicleModel = vehicleModel
        self.moduleTarget = moduleTarget
        self.moduleIdentity = moduleIdentity
        self.securityLevel = securityLevel
    }
}

public struct UDSSecurityAccessAuditEntry: Codable, Equatable, Sendable {
    public enum Event: String, Codable, Sendable {
        case consentDenied
        case seedRequested
        case seedReceived
        case alreadyUnlocked
        case keyComputed
        case keySent
        case unlocked
        case keyRejected
        case negativeResponse
        case transportFailure
    }

    public let timestamp: Date
    public let event: Event
    public let level: UInt8
    public let detail: String

    public init(timestamp: Date = .now, event: Event, level: UInt8, detail: String) {
        self.timestamp = timestamp
        self.event = event
        self.level = level
        self.detail = detail
    }
}

public struct UDSSecurityAccessResult: Equatable, Sendable {
    public let level: UInt8
    public let seed: UInt16
    public let alreadyUnlocked: Bool
    public let audit: [UDSSecurityAccessAuditEntry]
}

// MARK: - Errors

public enum UDSSecurityAccessError: Error, LocalizedError, Equatable, Sendable {
    case consentRequired
    case busy
    case providerUnsupportedLevel(UInt8)
    case negativeResponse(request: UInt8, code: UInt8)
    case malformedResponse(String)
    case pendingResponseLimitExceeded
    case repeatRequestLimitExceeded
    case keyRejected(level: UInt8)
    case tooManyAttempts(level: UInt8)
    case requiredDelayNotElapsed(level: UInt8)

    public var errorDescription: String? {
        switch self {
        case .consentRequired:
            return "No recorded 37 CFR 201.40(b)(13) consent matches this vehicle and module. Record consent before security access."
        case .busy:
            return "Another security-access sequence is already running on this client."
        case .providerUnsupportedLevel(let level):
            return "The seed/key provider does not implement security level \(level)."
        case .negativeResponse(let request, let code):
            return String(format: "UDS 0x%02X was rejected with NRC 0x%02X.", request, code)
        case .malformedResponse(let reason):
            return "Malformed UDS security-access response: \(reason)"
        case .pendingResponseLimitExceeded:
            return "The module kept answering NRC 0x78 (response pending) past the retry limit."
        case .repeatRequestLimitExceeded:
            return "The module kept answering NRC 0x21 (busy, repeat request) past the retry limit."
        case .keyRejected(let level):
            return "The module rejected the key for security level \(level)."
        case .tooManyAttempts(let level):
            return "The module reports too many failed attempts for security level \(level). Wait for its lockout timer before retrying."
        case .requiredDelayNotElapsed(let level):
            return "The module requires a delay before another attempt at security level \(level)."
        }
    }
}

// MARK: - Client

/// Driver for the ISO 14229 `0x27` SecurityAccess service.
///
/// Flow: `27 <level>` → seed, then `27 <level+1> <key hi> <key lo>` → unlocked.
/// A zero seed means the module is already unlocked. `0x78` keeps the request
/// pending; `0x21` repeats it. Every step is gated on a recorded consent for the
/// exact vehicle + module in `scope`.
public actor UDSSecurityAccessClient {
    public let scope: UDSModuleScope

    private let channel: UDSMessageChannel
    private let consent: FlashConsentRecord?
    private let responseTimeout: TimeInterval
    private let maxPendingResponses: Int
    private let maxRepeatRequests: Int
    private let maxKeyAttempts: Int

    private var isBusy = false
    private var audit: [UDSSecurityAccessAuditEntry] = []
    private var unlockedLevels: Set<UInt8> = []
    private var keyAttempts: [UInt8: Int] = [:]

    public init(
        channel: UDSMessageChannel,
        scope: UDSModuleScope,
        consent: FlashConsentRecord?,
        responseTimeout: TimeInterval = TimeInterval(udsDefaultResponseTimeoutMillis) / 1_000,
        maxPendingResponses: Int = 10,
        maxRepeatRequests: Int = 3,
        maxKeyAttempts: Int = 3
    ) {
        self.channel = channel
        self.scope = scope
        self.consent = consent
        self.responseTimeout = responseTimeout
        self.maxPendingResponses = maxPendingResponses
        self.maxRepeatRequests = maxRepeatRequests
        self.maxKeyAttempts = maxKeyAttempts
    }

    /// Returns the audit trail accumulated by this client.
    public func auditLog() -> [UDSSecurityAccessAuditEntry] { audit }

    /// Requests a seed and answers it with `provider`, unlocking `scope.securityLevel`.
    public func unlock(provider: UDSSeedKeyProvider) async throws -> UDSSecurityAccessResult {
        guard !isBusy else { throw UDSSecurityAccessError.busy }
        isBusy = true
        defer { isBusy = false }

        let level = scope.securityLevel

        guard consent?.isValid(
            for: scope.vehicleVIN,
            vehicleModel: scope.vehicleModel,
            moduleTarget: scope.moduleTarget,
            moduleIdentity: scope.moduleIdentity
        ) == true else {
            record(.consentDenied, level: level, detail: "No valid consent for \(scope.moduleTarget) \(scope.moduleIdentity).")
            throw UDSSecurityAccessError.consentRequired
        }

        guard provider.supportedSecurityLevels.contains(level) else {
            throw UDSSecurityAccessError.providerUnsupportedLevel(level)
        }

        if unlockedLevels.contains(level) {
            record(.alreadyUnlocked, level: level, detail: "Level already unlocked in this session.")
            return UDSSecurityAccessResult(level: level, seed: 0, alreadyUnlocked: true, audit: audit)
        }

        record(.seedRequested, level: level, detail: hex([0x27, level]))
        let seedResponse = try await exchange([0x27, level], level: level)

        let seed: UInt16
        switch seedResponse {
        case .positive(_, let payload):
            guard payload.count == 3, payload[0] == level else {
                throw UDSSecurityAccessError.malformedResponse(
                    "expected 67 \(String(format: "%02X", level)) <seed hi> <seed lo>, got \(hex(payload))")
            }
            seed = (UInt16(payload[1]) << 8) | UInt16(payload[2])
            record(.seedReceived, level: level, detail: String(format: "seed 0x%04X", seed))
        case .negative(_, .failed(let code)):
            throw UDSSecurityAccessError.negativeResponse(request: 0x27, code: code)
        case .negative, .mismatch:
            throw UDSSecurityAccessError.malformedResponse("unexpected negative or mismatched seed response")
        }

        if seed == 0 {
            unlockedLevels.insert(level)
            record(.alreadyUnlocked, level: level, detail: "Module returned a zero seed; no key is required.")
            return UDSSecurityAccessResult(level: level, seed: 0, alreadyUnlocked: true, audit: audit)
        }

        let key = try provider.key(forSeed: seed, securityLevel: level)
        record(.keyComputed, level: level, detail: "computed by \(provider.providerName)")

        let keyRequest: [UInt8] = [0x27, level &+ 1, UInt8(key >> 8), UInt8(key & 0xFF)]
        record(.keySent, level: level, detail: "27 \(String(format: "%02X", level &+ 1)) ** **")
        let keyResponse = try await exchange(keyRequest, level: level)

        switch keyResponse {
        case .positive(_, let payload):
            guard payload.first == level &+ 1 else {
                throw UDSSecurityAccessError.malformedResponse(
                    "expected 67 \(String(format: "%02X", level &+ 1)), got \(hex(payload))")
            }
            unlockedLevels.insert(level)
            keyAttempts[level] = 0
            record(.unlocked, level: level, detail: "Security level \(level) unlocked.")
            return UDSSecurityAccessResult(level: level, seed: seed, alreadyUnlocked: false, audit: audit)
        case .negative(_, .failed(let code)):
            switch code {
            case 0x35:
                let attempts = (keyAttempts[level] ?? 0) + 1
                keyAttempts[level] = attempts
                record(.keyRejected, level: level, detail: "NRC 0x35, attempt \(attempts) of \(maxKeyAttempts).")
                if attempts >= maxKeyAttempts {
                    throw UDSSecurityAccessError.tooManyAttempts(level: level)
                }
                throw UDSSecurityAccessError.keyRejected(level: level)
            case 0x36:
                throw UDSSecurityAccessError.tooManyAttempts(level: level)
            case 0x37:
                throw UDSSecurityAccessError.requiredDelayNotElapsed(level: level)
            default:
                throw UDSSecurityAccessError.negativeResponse(request: 0x27, code: code)
            }
        case .negative, .mismatch:
            throw UDSSecurityAccessError.malformedResponse("unexpected negative or mismatched key response")
        }
    }

    private func exchange(_ request: [UInt8], level: UInt8) async throws -> UDSResponse {
        var pending = 0
        var repeats = 0
        while true {
            let payload: [UInt8]
            do {
                payload = try await channel.exchange(request, timeout: responseTimeout)
            } catch {
                record(.transportFailure, level: level, detail: String(describing: error))
                throw error
            }
            let response = UDSResponse(requestedServiceID: request[0], payload: payload)
            switch response {
            case .negative(_, .keepWaiting):
                pending += 1
                if pending > maxPendingResponses {
                    throw UDSSecurityAccessError.pendingResponseLimitExceeded
                }
                continue
            case .negative(_, .repeatRequest):
                repeats += 1
                if repeats > maxRepeatRequests {
                    throw UDSSecurityAccessError.repeatRequestLimitExceeded
                }
                continue
            case .negative(_, .failed(let code)):
                record(.negativeResponse, level: level, detail: String(format: "NRC 0x%02X", code))
                return response
            default:
                return response
            }
        }
    }

    private func record(_ event: UDSSecurityAccessAuditEntry.Event, level: UInt8, detail: String) {
        audit.append(UDSSecurityAccessAuditEntry(event: event, level: level, detail: detail))
    }

    private func hex<S: Sequence>(_ bytes: S) -> String where S.Element == UInt8 {
        bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
    }
}

// MARK: - Vehicle customer password

/// The vehicle's own 8-byte customer/fleet password, space-padded as it appears
/// on the wire. This type embeds no OEM default: `VehicleCustomerPassword("")`
/// serializes to eight spaces, which is how the factory diagnostic path
/// represents a vehicle with no password configured. Supply a non-empty value
/// only when the owner knows the password set on this vehicle.
public struct VehicleCustomerPassword: Equatable, Sendable {
    public static let wireLength = 8

    public enum ValidationError: Error, LocalizedError, Equatable, Sendable {
        case tooLong(Int)
        case nonASCII

        public var errorDescription: String? {
            switch self {
            case .tooLong(let count): return "A customer password is at most 8 ASCII characters; got \(count)."
            case .nonASCII: return "A customer password must be ASCII."
            }
        }
    }

    public let bytes: [UInt8]

    public var isBlank: Bool { bytes.allSatisfy { $0 == 0x20 } }

    public init(_ password: String) throws {
        let ascii = Array(password.utf8)
        guard ascii.count <= Self.wireLength else { throw ValidationError.tooLong(ascii.count) }
        guard ascii.allSatisfy({ $0 < 0x80 }) else { throw ValidationError.nonASCII }
        self.bytes = ascii + Array(repeating: 0x20, count: Self.wireLength - ascii.count)
    }

    public init(wireBytes: [UInt8]) throws {
        guard wireBytes.count == Self.wireLength else { throw ValidationError.tooLong(wireBytes.count) }
        guard wireBytes.allSatisfy({ $0 < 0x80 }) else { throw ValidationError.nonASCII }
        self.bytes = wireBytes
    }
}
