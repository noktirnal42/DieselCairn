import XCTest
import CryptoKit
import DieselCairnUI
import DieselCairnModels

final class FlashPackageBuilderTests: XCTestCase {
    func testBuilderRejectsEmptyPayload() {
        XCTAssertThrowsError(
            try FlashPackageBuilder.build(
                vehicle: VehicleProfile(),
                module: "Engine ECM",
                filename: "empty.bin",
                payload: Data(),
                notes: ""
            )
        ) { error in
            XCTAssertEqual(error as? FlashPackageBuilderError, .emptyPayload)
        }
    }

    func testBuilderPreservesDigestAndProjectOnlyBoundary() throws {
        let payload = Data("calibration fixture".utf8)
        let data = try FlashPackageBuilder.build(
            vehicle: VehicleProfile(),
            module: "Engine ECM",
            filename: "fixture.bin",
            payload: payload,
            notes: "test"
        )
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let manifest = try decoder.decode(FlashProjectManifest.self, from: data)
        let digest = SHA256.hash(data: payload).map { String(format: "%02x", $0) }.joined()

        XCTAssertEqual(manifest.sha256, digest)
        XCTAssertEqual(manifest.payloadByteCount, payload.count)
        XCTAssertEqual(manifest.executionProfile, "UNASSIGNED")
        XCTAssertTrue(manifest.status.contains("PROJECT_ONLY"))
        XCTAssertEqual(Data(base64Encoded: manifest.payloadBase64), payload)
    }
}
