import XCTest
@testable import DieselCairnModels

final class RangeIncreaseRequestTests: XCTestCase {
    private func completeRequest() -> RangeIncreaseRequest {
        var r = RangeIncreaseRequest(profile: VehicleProfile())
        r.requesterName = "Pat Owner"
        r.phone = "555-0100"
        r.vin = "1HVBBAANX9H000000"
        r.transmissionModel = "3000PTS"
        r.transmissionSerial = "6510000000"
        r.tcmSerial = "TCM-0001"
        r.recipientAddressOrEmail = "approvals@example.com"
        return r
    }

    func testEmptyRequestListsMissingFieldsAndIsNotComplete() {
        var r = RangeIncreaseRequest()
        r.vin = ""
        XCTAssertFalse(r.isComplete)
        XCTAssertTrue(r.missingRequiredFields.contains("VIN"))
        XCTAssertTrue(r.missingRequiredFields.contains("TCM serial number"))
    }

    func testCompleteRequestHasNoMissingFields() {
        XCTAssertTrue(completeRequest().isComplete)
    }

    func testLetterCitesSILAndContainsAllSILRequiredElements() {
        let text = completeRequest().letterText()
        XCTAssertTrue(text.contains("19-TR-08"))
        XCTAssertTrue(text.contains("1HVBBAANX9H000000"))
        XCTAssertTrue(text.contains("6510000000"))
        XCTAssertTrue(text.contains("TCM-0001"))
        XCTAssertTrue(text.contains("lowest maximum speed rating"))
        XCTAssertTrue(text.contains("name, position and contact information"))
    }

    func testBlankFieldsRenderAsVisibleBlanksNotEmptyText() {
        let text = RangeIncreaseRequest().letterText()
        XCTAssertTrue(text.contains("TCM serial number: ______"))
    }

    func testLetterNeverClaimsApprovalExists() {
        let text = completeRequest().letterText().lowercased()
        XCTAssertFalse(text.contains("has been approved"))
        XCTAssertFalse(text.contains("is approved"))
    }

    func testMailtoRequiresPlausibleAddressAndEncodesBody() {
        var r = completeRequest()
        let url = r.mailtoURL()
        XCTAssertEqual(url?.scheme, "mailto")
        XCTAssertTrue(url?.absoluteString.contains("subject=") == true)
        r.recipientAddressOrEmail = "123 Main St"
        XCTAssertNil(r.mailtoURL())
        r.recipientAddressOrEmail = "a@b.com\nbcc=evil@x.com"
        XCTAssertNil(r.mailtoURL())
    }

    func testHTMLEscapesMarkup() {
        var r = completeRequest()
        r.notes = "<script>alert(1)</script> & more"
        let html = r.letterHTML()
        XCTAssertFalse(html.contains("<script>alert"))
        XCTAssertTrue(html.contains("&lt;script&gt;"))
    }
}
