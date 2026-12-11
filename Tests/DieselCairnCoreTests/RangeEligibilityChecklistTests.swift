import XCTest
@testable import DieselCairnModels

final class RangeEligibilityChecklistTests: XCTestCase {
    func testUndecidedRouteListsRouteChoiceFirst() {
        let checklist = RangeEligibilityChecklist()
        XCTAssertFalse(checklist.isReadyToRequest)
        XCTAssertTrue(checklist.unresolvedRequirements.contains("Choose a service route: OEM approval, or a licensed third-party service"))
    }

    func testOemApprovalRouteRequiresApprovalDocumentAndRelease() {
        var checklist = RangeEligibilityChecklist()
        checklist.route = .oemApproval
        checklist.transmissionFamilyConfirmedOnNameplate = true
        checklist.transmissionSerialKnown = true
        checklist.tcmPartOrAssemblyNumberKnown = true
        checklist.tcmSerialKnown = true
        checklist.currentCalibrationIDKnown = true
        checklist.hardwareFamilySupportsSixSpeed = true
        checklist.tireSpeedRatingMPHKnown = true
        checklist.axleRatioKnown = true

        XCTAssertFalse(checklist.isReadyToRequest)
        XCTAssertEqual(checklist.unresolvedRequirements, [
            "Obtain the OEM-factory approval document (SIL 19-TR-08 Form A or B)",
            "Sign the Vehicle Owner Acknowledgement and Release",
        ])

        checklist.oemApprovalDocumentOnFile = true
        checklist.ownerAcknowledgementSigned = true
        XCTAssertTrue(checklist.isReadyToRequest)
    }

    func testLicensedServiceRouteDoesNotRequireOemDocument() {
        var checklist = RangeEligibilityChecklist()
        checklist.route = .licensedThirdPartyService
        checklist.transmissionFamilyConfirmedOnNameplate = true
        checklist.transmissionSerialKnown = true
        checklist.tcmPartOrAssemblyNumberKnown = true
        checklist.tcmSerialKnown = true
        checklist.currentCalibrationIDKnown = true
        checklist.hardwareFamilySupportsSixSpeed = true
        checklist.tireSpeedRatingMPHKnown = true
        checklist.axleRatioKnown = true
        checklist.serviceProviderRequirementsCollected = true

        XCTAssertTrue(checklist.isReadyToRequest)
        XCTAssertFalse(checklist.unresolvedRequirements.contains { $0.contains("OEM-factory approval") })
    }

    func testMissingHardwareFamilyFactIsReported() {
        var checklist = RangeEligibilityChecklist()
        checklist.route = .licensedThirdPartyService
        XCTAssertTrue(checklist.unresolvedRequirements.contains("Confirm the installed hardware family supports six speeds (3000/4000 series, or 1000/2000 built after 2006-06-28 with matching N/V ratio)"))
    }
}
