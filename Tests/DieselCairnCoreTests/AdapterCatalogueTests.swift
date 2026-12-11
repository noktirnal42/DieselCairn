import XCTest
import DieselCairnCore

final class AdapterCatalogueTests: XCTestCase {
    func testIDsAreUnique() {
        let ids = AdapterCatalogue.profiles.map(\.id)
        XCTAssertEqual(ids.count, Set(ids).count)
    }

    func testNothingClaimsBenchVerificationYet() {
        XCTAssertTrue(AdapterCatalogue.profiles.allSatisfy { $0.verification <= .fixtureTested })
    }

    func testOnlyProfilesWithDriversClaimFixtureTesting() {
        for profile in AdapterCatalogue.profiles where profile.verification == .fixtureTested {
            XCTAssertTrue(profile.driverAvailable, profile.id)
        }
    }

    func testJ1708WorkflowsExcludeCANOnlyAdapters() {
        let needed: Set<AdapterNetwork> = [.j1939CAN, .j1587J1708]
        let ids = AdapterCatalogue.profiles(supporting: needed).map(\.id)
        XCTAssertFalse(ids.contains("slcan-usb-can"))
        XCTAssertFalse(ids.contains("gsusb-usb-can"))
        XCTAssertTrue(ids.contains("diy-dieselcairn-v1"))
    }

    func testCandlelightUSBIDMatchesOnlyGSUSBProfile() {
        let matches = AdapterCatalogue.profiles(usbVendorID: 0x1D50, usbProductID: 0x606F)
        XCTAssertEqual(matches.map(\.id), ["gsusb-usb-can"])
    }

    func testSLCANProfileMatchesDriverCapabilities() {
        let profile = AdapterCatalogue.profile(id: "slcan-usb-can")
        XCTAssertEqual(profile?.dialect, SLCANDriver().capabilities.dialect)
        XCTAssertEqual(profile?.networks, SLCANDriver().capabilities.networks)
    }
}
