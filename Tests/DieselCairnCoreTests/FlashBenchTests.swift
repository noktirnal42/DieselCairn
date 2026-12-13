import XCTest
@testable import DieselCairnCore

final class FlashBenchTests: XCTestCase {
    func testCommitAndRestoreAreModuleSpecific() throws {
        var bench = FlashBench()
        let factory = bench.read(.engine)
        let other = bench.read(.transmission)
        let image = Data(repeating: 42, count: 9000).dropFirst(7)
        let receipt = try bench.program(.engine, payload: image, expectedSHA256: FlashBench.digest(image))
        XCTAssertEqual(receipt.byteCount, 8993)
        XCTAssertEqual(bench.read(.engine), image)
        XCTAssertEqual(bench.read(.transmission), other)
        XCTAssertFalse(bench.restore(.transmission))
        XCTAssertTrue(bench.restore(.engine))
        XCTAssertEqual(bench.read(.engine), factory)
        XCTAssertFalse(bench.restore(.engine))
    }

    func testFailuresPreserveActiveAndBackup() throws {
        var bench = FlashBench()
        let factory = bench.read(.transmission)
        let active = Data([1])
        _ = try bench.program(.transmission, payload: active, expectedSHA256: FlashBench.digest(active))
        let image = Data([2])
        let digest = FlashBench.digest(image)
        XCTAssertThrowsError(try bench.program(.transmission, payload: image, expectedSHA256: "incorrect"))
        XCTAssertThrowsError(try bench.program(.engine, payload: Data(), expectedSHA256: FlashBench.digest(Data())))
        XCTAssertThrowsError(try bench.transfer(.transmission, payload: image, expectedSHA256: digest) { $0[0] = 3 })
        XCTAssertThrowsError(try bench.transfer(.transmission, payload: image, expectedSHA256: digest) { _ in
            throw FlashBench.Failure.interrupted
        })
        XCTAssertEqual(bench.read(.transmission), active)
        XCTAssertTrue(bench.restore(.transmission))
        XCTAssertEqual(bench.read(.transmission), factory)
    }

    func testConsentRejectsPartialRecordsAndCanBeRevoked() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: dir) }
        let manager = FlashConsentManager(directory: dir)
        func record(_ identity: String, complete: Bool) -> FlashConsentRecord {
            FlashConsentRecord(lawfulPurpose: .repair, vehicleVIN: "testVIN", vehicleModel: "testModel",
                moduleTarget: "Engine ECM", moduleIdentity: identity, operatorAcknowledged: true,
                acknowledgments: complete ? Dictionary(uniqueKeysWithValues:
                    FlashConsentRecord.Acknowledgment.allCases.map { ($0, true) }) : [:])
        }
        XCTAssertThrowsError(try manager.saveConsent(record("serial/", complete: true)))
        XCTAssertThrowsError(try manager.saveConsent(record("serial/cal", complete: false)))
        try manager.saveConsent(record("serial/cal", complete: true))
        let reader = FlashConsentManager(directory: dir)
        XCTAssertNotNil(reader.validConsent(for: "testVIN", vehicleModel: "testModel", moduleTarget: "Engine ECM", moduleIdentity: "serial/cal"))
        XCTAssertNil(reader.validConsent(for: "other", vehicleModel: "testModel", moduleTarget: "Engine ECM", moduleIdentity: "serial/cal"))
        try manager.clearConsent()
        XCTAssertNil(reader.loadConsent())
    }
}
