import XCTest
@testable import DieselCairnCore

final class UDS27SecurityAccessTests: XCTestCase {
    private let vin = "1HVBBABP09H123456"
    private let model = "2009 International RE300"
    private let target = "TCM"
    private let identity = "Allison 3000PTS/SN 0000000000"

    // MARK: - Tests

    func testUnlocksWithValidConsentAndDummyProvider() async throws {
        let channel = ScriptedChannel([
            [0x67, 0x01, 0x12, 0x34],
            [0x67, 0x02],
        ])
        let client = makeClient(channel: channel)
        let result = try await client.unlock(provider: XorProvider())

        XCTAssertFalse(result.alreadyUnlocked)
        XCTAssertEqual(result.seed, 0x1234)
        XCTAssertEqual(result.audit.map(\.event), [.seedRequested, .seedReceived, .keyComputed, .keySent, .unlocked])
        // 0x1234 ^ 0xABCD == 0xB9F9
        let sent = await channel.requests
        XCTAssertEqual(sent, [
            [0x27, 0x01],
            [0x27, 0x02, 0xB9, 0xF9],
        ])
    }

    func testZeroSeedMeansAlreadyUnlockedAndSendsNoKey() async throws {
        let channel = ScriptedChannel([[0x67, 0x03, 0x00, 0x00]])
        let client = makeClient(channel: channel, level: 3)
        let result = try await client.unlock(provider: XorProvider())

        XCTAssertTrue(result.alreadyUnlocked)
        XCTAssertEqual(result.seed, 0)
        let sent = await channel.requests
        XCTAssertEqual(sent, [[0x27, 0x03]])
    }

    func testMissingConsentFailsBeforeAnyFrameIsSent() async throws {
        let channel = ScriptedChannel([])
        let client = UDSSecurityAccessClient(channel: channel, scope: scope(level: 1), consent: nil)

        await XCTAssertThrowsErrorAsync(try await client.unlock(provider: XorProvider())) { error in
            XCTAssertEqual(error as? UDSSecurityAccessError, .consentRequired)
        }
        let sent = await channel.requests
        XCTAssertEqual(sent, [])
    }

    func testConsentForAnotherVehicleIsRejected() async throws {
        let channel = ScriptedChannel([])
        let client = makeClient(channel: channel, consent: consent(vin: "9BWZZZ377VT004251"))

        await XCTAssertThrowsErrorAsync(try await client.unlock(provider: XorProvider())) { error in
            XCTAssertEqual(error as? UDSSecurityAccessError, .consentRequired)
        }
        let sent = await channel.requests
        XCTAssertEqual(sent, [])
    }

    func testResponsePendingKeepsWaitingForTheSeed() async throws {
        let channel = ScriptedChannel([
            [0x7F, 0x27, 0x78],
            [0x67, 0x01, 0x11, 0x22],
            [0x7F, 0x27, 0x78],
            [0x67, 0x02],
        ])
        let client = makeClient(channel: channel)
        let result = try await client.unlock(provider: XorProvider())

        XCTAssertEqual(result.seed, 0x1122)
        let sent = await channel.requests
        XCTAssertEqual(sent.count, 4)
    }

    func testInvalidKeySurfacesAsKeyRejectedAndCountsAttempt() async throws {
        let channel = ScriptedChannel([
            [0x67, 0x01, 0x12, 0x34],
            [0x7F, 0x27, 0x35],
        ])
        let client = makeClient(channel: channel)

        await XCTAssertThrowsErrorAsync(try await client.unlock(provider: XorProvider())) { error in
            XCTAssertEqual(error as? UDSSecurityAccessError, .keyRejected(level: 1))
        }
        let sent = await channel.requests
        XCTAssertEqual(sent.count, 2)
    }

    func testThirdInvalidKeyReportsTooManyAttempts() async throws {
        let channel = ScriptedChannel([
            [0x67, 0x01, 0x00, 0x01], [0x7F, 0x27, 0x35],
            [0x67, 0x01, 0x00, 0x02], [0x7F, 0x27, 0x35],
            [0x67, 0x01, 0x00, 0x03], [0x7F, 0x27, 0x35],
        ])
        let client = makeClient(channel: channel)

        await XCTAssertThrowsErrorAsync(try await client.unlock(provider: XorProvider())) { error in
            XCTAssertEqual(error as? UDSSecurityAccessError, .keyRejected(level: 1))
        }
        await XCTAssertThrowsErrorAsync(try await client.unlock(provider: XorProvider())) { error in
            XCTAssertEqual(error as? UDSSecurityAccessError, .keyRejected(level: 1))
        }
        await XCTAssertThrowsErrorAsync(try await client.unlock(provider: XorProvider())) { error in
            XCTAssertEqual(error as? UDSSecurityAccessError, .tooManyAttempts(level: 1))
        }
    }

    func testProviderWithoutLevelIsRejectedBeforeContactingTheModule() async throws {
        let channel = ScriptedChannel([])
        let client = makeClient(channel: channel)

        await XCTAssertThrowsErrorAsync(try await client.unlock(provider: XorProvider(levels: [3]))) { error in
            XCTAssertEqual(error as? UDSSecurityAccessError, .providerUnsupportedLevel(1))
        }
        let sent = await channel.requests
        XCTAssertEqual(sent, [])
    }

    func testShortSeedIsMalformed() async throws {
        let channel = ScriptedChannel([[0x67, 0x01, 0x12]])
        let client = makeClient(channel: channel)

        await XCTAssertThrowsErrorAsync(try await client.unlock(provider: XorProvider())) { error in
            guard case .some(.malformedResponse) = (error as? UDSSecurityAccessError) else {
                return XCTFail("Expected malformedResponse, got \(error)")
            }
        }
    }

    func testKeyResponseEchoMustMatchRequestedLevel() async throws {
        let channel = ScriptedChannel([
            [0x67, 0x01, 0x12, 0x34],
            [0x67, 0x04],
        ])
        let client = makeClient(channel: channel)

        await XCTAssertThrowsErrorAsync(try await client.unlock(provider: XorProvider())) { error in
            guard case .some(.malformedResponse) = (error as? UDSSecurityAccessError) else {
                return XCTFail("Expected malformedResponse, got \(error)")
            }
        }
    }

    func testRepeatedUnlockSkipsTheModule() async throws {
        let channel = ScriptedChannel([
            [0x67, 0x01, 0x12, 0x34],
            [0x67, 0x02],
        ])
        let client = makeClient(channel: channel)
        _ = try await client.unlock(provider: XorProvider())
        let second = try await client.unlock(provider: XorProvider())

        XCTAssertTrue(second.alreadyUnlocked)
        let sent = await channel.requests
        XCTAssertEqual(sent.count, 2)
    }

    func testCustomerPasswordPadsAndRejectsOverlongInput() throws {
        XCTAssertEqual(try VehicleCustomerPassword("").bytes, Array(repeating: UInt8(0x20), count: 8))
        XCTAssertTrue(try VehicleCustomerPassword("").isBlank)
        XCTAssertEqual(try VehicleCustomerPassword("abc").bytes, [0x61, 0x62, 0x63, 0x20, 0x20, 0x20, 0x20, 0x20])
        XCTAssertFalse(try VehicleCustomerPassword("abc").isBlank)

        XCTAssertThrowsError(try VehicleCustomerPassword("123456789")) { error in
            XCTAssertEqual(error as? VehicleCustomerPassword.ValidationError, .tooLong(9))
        }
        XCTAssertThrowsError(try VehicleCustomerPassword("päss")) { error in
            XCTAssertEqual(error as? VehicleCustomerPassword.ValidationError, .nonASCII)
        }
    }

    // MARK: - Helpers

    private func scope(level: UInt8) -> UDSModuleScope {
        UDSModuleScope(
            vehicleVIN: vin,
            vehicleModel: model,
            moduleTarget: target,
            moduleIdentity: identity,
            securityLevel: level)
    }

    private func consent(vin: String? = nil) -> FlashConsentRecord {
        FlashConsentRecord(
            lawfulPurpose: .repair,
            vehicleVIN: vin ?? self.vin,
            vehicleModel: model,
            moduleTarget: target,
            moduleIdentity: identity,
            operatorAcknowledged: true,
            acknowledgments: Dictionary(
                uniqueKeysWithValues: FlashConsentRecord.Acknowledgment.allCases.map { ($0, true) }))
    }

    private func makeClient(
        channel: ScriptedChannel,
        level: UInt8 = 1,
        consent: FlashConsentRecord? = nil
    ) -> UDSSecurityAccessClient {
        UDSSecurityAccessClient(
            channel: channel,
            scope: scope(level: level),
            consent: consent ?? self.consent())
    }
}

/// Dummy provider for tests only. It proves the state machine without carrying
/// any manufacturer algorithm.
private struct XorProvider: UDSSeedKeyProvider {
    let providerName = "test-xor"
    let supportedSecurityLevels: Set<UInt8>

    init(levels: Set<UInt8> = [1, 3]) {
        self.supportedSecurityLevels = levels
    }

    func key(forSeed seed: UInt16, securityLevel: UInt8) throws -> UInt16 {
        guard supportedSecurityLevels.contains(securityLevel) else {
            throw UDSSeedKeyProviderError.unsupportedSecurityLevel(securityLevel)
        }
        return seed ^ 0xABCD
    }
}

private actor ScriptedChannel: UDSMessageChannel {
    private var responses: [[UInt8]]
    private(set) var requests: [[UInt8]] = []

    init(_ responses: [[UInt8]]) {
        self.responses = responses
    }

    func exchange(_ request: [UInt8], timeout: TimeInterval) async throws -> [UInt8] {
        requests.append(request)
        guard !responses.isEmpty else { throw UDSChannelError.timeout(timeout) }
        return responses.removeFirst()
    }
}

/// XCTest has no async throwing assertion helper.
private func XCTAssertThrowsErrorAsync<T>(
    _ expression: @autoclosure () async throws -> T,
    file: StaticString = #filePath,
    line: UInt = #line,
    _ handler: (Error) -> Void = { _ in }
) async {
    do {
        _ = try await expression()
        XCTFail("Expected an error to be thrown.", file: file, line: line)
    } catch {
        handler(error)
    }
}
