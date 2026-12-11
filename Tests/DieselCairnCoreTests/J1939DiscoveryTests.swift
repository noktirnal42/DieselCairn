import XCTest
import DieselCairnModels
@testable import DieselCairnCore

final class J1939DiscoveryTests: XCTestCase {
    func testNAMERoundTripAndFieldPositions() throws {
        let name = J1939NAME(identityNumber: 0x12345, manufacturerCode: 0x2A5, ecuInstance: 2, functionInstance: 5, function: 0,
                             vehicleSystem: 0x15, vehicleSystemInstance: 3, industryGroup: 1, arbitraryAddressCapable: true)
        let decoded = try XCTUnwrap(J1939NAME(payload: name.payload))
        XCTAssertEqual(decoded, name)
        XCTAssertEqual(decoded.identityNumber, 0x12345)
        XCTAssertEqual(decoded.manufacturerCode, 0x2A5)
        XCTAssertEqual(decoded.function, 0)
        XCTAssertEqual(decoded.industryGroup, 1)
        XCTAssertTrue(decoded.arbitraryAddressCapable)
        XCTAssertEqual(name.raw >> 63, 1)          // AAC is the top bit
        XCTAssertEqual((name.raw >> 48) & 1, 0)    // reserved bit stays clear
        XCTAssertNil(J1939NAME(payload: [1, 2, 3]))
    }

    func testRequestFrameUsesPGNEA00WithLittleEndianRequestedPGN() {
        let frame = J1939Identification.requestFrame(for: 0xFEDA, destination: 0x03, source: 0xF9)
        XCTAssertEqual(frame.pgn, 0xEA00)
        XCTAssertEqual(frame.payload, [0xDA, 0xFE, 0x00])
        XCTAssertEqual(frame.identifier & 0xFF, 0xF9)
        XCTAssertEqual((frame.identifier >> 8) & 0xFF, 0x03)   // PS field is the destination address
        XCTAssertEqual(J1939Identification.addressClaimRequest().payload, [0x00, 0xEE, 0x00])
    }

    func testIdentificationParsers() {
        let ecuid = Array("12345-A*SN0042*Engine*DT466*Navistar*".utf8)
        let parsed = J1939Identification.parseECUIdentification(ecuid)
        XCTAssertEqual(parsed?.partNumber, "12345-A")
        XCTAssertEqual(parsed?.serialNumber, "SN0042")
        XCTAssertEqual(parsed?.manufacturerName, "Navistar")
        XCTAssertEqual(J1939Identification.parseSoftwareIdentification([2] + Array("CAL1.0*CIN7*".utf8)), ["CAL1.0", "CIN7"])
        XCTAssertNil(J1939Identification.parseSoftwareIdentification([0, 0x2A]))
        XCTAssertNil(J1939Identification.parseECUIdentification(Array("a*b*".utf8)))
    }

    func testInventoryCollectsAddressClaimsAndIgnoresNullAddress() {
        let engine = J1939NAME(identityNumber: 1, manufacturerCode: 100, function: 0)
        let trans = J1939NAME(identityNumber: 2, manufacturerCode: 200, function: 3)
        var inventory = ModuleInventory()
        let claim = { (name: J1939NAME, sa: UInt8) in J1939Frame(identifier: J1939Frame.makeIdentifier(pgn: 0xEE00 | 0xFF, sourceAddress: sa, priority: 6), payload: name.payload) }
        XCTAssertTrue(inventory.ingest(claim(engine, 0)))
        XCTAssertTrue(inventory.ingest(claim(trans, 3)))
        XCTAssertFalse(inventory.ingest(claim(trans, 3)), "duplicate claim does not change the inventory")
        XCTAssertFalse(inventory.ingest(claim(trans, 0xFE)), "null address cannot be a module")
        XCTAssertEqual(inventory.sorted.map(\.sourceAddress), [0, 3])
        inventory.attachECUID(.init(partNumber: "p", serialNumber: "s", location: "l", type: "t", manufacturerName: nil), to: 3)
        XCTAssertEqual(inventory.modules[3]?.ecuIdentification?.serialNumber, "s")
    }

    func testDM1UsesJ1939_73BitLayout() throws {
        // SPN 110 (0x6E), FMI 3, OC 5, CM 0 -> bytes 6E 00 03 05; SPN high bits live in the top three bits of byte 3.
        let decoded = try XCTUnwrap(J1939FaultCatalog.decodeDTCs([0x00, 0xFF, 0x6E, 0x00, 0x03, 0x05, 0xFF, 0xFF]))
        XCTAssertEqual(decoded, [J1939DTC(spn: 110, fmi: 3, occurrenceCount: 5, conversionMethod: false)])
        // SPN 0x7FFFF (all 19 bits) with FMI 31: byte 3 = 0xFF.
        let high = try XCTUnwrap(J1939FaultCatalog.decodeDTCs([0, 0xFF, 0xFF, 0xFF, 0xFF, 0x00, 0xFF, 0xFF]))
        XCTAssertEqual(high.first?.spn, 0x7FFFF)
        XCTAssertEqual(high.first?.fmi, 31)
    }
}
