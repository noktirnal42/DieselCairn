import XCTest
@testable import DieselCairnModels

final class ModulePairingInventoryTests: XCTestCase {
    func testConsistentWhenEverythingAgrees() {
        var inventory = ModulePairingInventory()
        inventory.engineModel = "MaxxForce DT"
        inventory.transmissionModel = "Allison 3000PTS"
        inventory.engineSerialNumber = "466HM2U3057741"
        inventory.transmissionSerialNumber = "6510800079"
        inventory.ecm.reportedCounterpartConfig = "Allison 3000PTS"
        inventory.ecm.serialNumber = "466HM2U3057741"
        inventory.tcm.reportedCounterpartConfig = "MaxxForce DT"
        inventory.tcm.serialNumber = "6510800079"

        XCTAssertTrue(inventory.isConsistent)
        XCTAssertEqual(inventory.summaryLines(), ["No module-reported mismatches found against the recorded vehicle identity."])
    }

    func testDetectsTransmissionSerialMismatchAfterSwap() {
        var inventory = ModulePairingInventory()
        inventory.transmissionModel = "Allison 3000PTS"
        inventory.transmissionSerialNumber = "6510800079"
        inventory.tcm.serialNumber = "OLD-DONOR-SERIAL"
        inventory.swapPerformed = true

        XCTAssertFalse(inventory.isConsistent)
        XCTAssertEqual(inventory.mismatches.count, 1)
        XCTAssertEqual(inventory.mismatches.first?.field, .transmissionSerial)
        XCTAssertTrue(inventory.summaryLines().first?.contains("expected after the recorded swap") == true)
    }

    func testFlagsUnexpectedMismatchWhenNoSwapRecorded() {
        var inventory = ModulePairingInventory()
        inventory.engineModel = "MaxxForce DT"
        inventory.ecm.reportedCounterpartConfig = "Allison 3000 (five-speed)"
        inventory.transmissionModel = "Allison 3000PTS (six-speed)"
        inventory.swapPerformed = false

        XCTAssertFalse(inventory.isConsistent)
        XCTAssertTrue(inventory.summaryLines().first?.contains("unexpected") == true)
    }

    func testEmptyFieldsAreNotTreatedAsMismatches() {
        var inventory = ModulePairingInventory()
        inventory.transmissionModel = "Allison 3000PTS"
        // tcm.reportedCounterpartConfig left blank: not yet read, not a disagreement.
        XCTAssertTrue(inventory.isConsistent)
    }
}
