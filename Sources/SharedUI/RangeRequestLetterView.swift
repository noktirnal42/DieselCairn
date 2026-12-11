import SwiftUI
import DieselCairnModels
#if os(macOS)
import AppKit
#else
import UIKit
#endif

/// Fill in, preview, print, share or email the manufacturer approval request for a higher
/// maximum gear range (Allison SIL 19-TR-08). Nothing is sent automatically.
struct RangeRequestLetterView: View {
    let profile: VehicleProfile
    @State private var request: RangeIncreaseRequest
    @Environment(\.openURL) private var openURL
    @State private var copied = false

    init(profile: VehicleProfile) {
        self.profile = profile
        _request = State(initialValue: RangeIncreaseRequest(profile: profile))
    }

    private let columns = [GridItem(.adaptive(minimum: 220), alignment: .leading)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                SurfaceCard {
                    SectionEyebrow(text: "MAXIMUM GEAR RANGE APPROVAL REQUEST")
                    Text("Allison will only release a higher maximum gear range calibration with written approval from the vehicle manufacturer (SIL 19-TR-08 Rev D). This prepares that request. It does not send anything, and a reply from the manufacturer is not guaranteed.")
                        .font(.callout).foregroundStyle(DieselCairnBrand.muted)
                }
                SurfaceCard {
                    SectionEyebrow(text: "YOU")
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                        field("Your name", $request.requesterName)
                        field("Role (optional)", $request.requesterRole)
                        field("Organization", $request.organization)
                        field("Phone", $request.phone)
                        field("Email", $request.email)
                        field("Mailing address", $request.mailingAddress)
                    }
                }
                SurfaceCard {
                    SectionEyebrow(text: "MANUFACTURER FACTORY CONTACT")
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                        field("Contact name", $request.recipientName)
                        field("Department", $request.recipientDepartment)
                        field("Email address or mailing address", $request.recipientAddressOrEmail)
                    }
                    Text("The SIL requires the approval to come from the OEM factory, not a dealer. Enter a contact you obtained from the manufacturer.")
                        .font(.caption).foregroundStyle(DieselCairnBrand.muted)
                }
                SurfaceCard {
                    SectionEyebrow(text: "VEHICLE AND DRIVELINE")
                    LazyVGrid(columns: columns, alignment: .leading, spacing: 12) {
                        field("VIN", $request.vin)
                        field("Transmission model", $request.transmissionModel)
                        field("Transmission serial number", $request.transmissionSerial)
                        field("TCM serial number", $request.tcmSerial)
                        field("Current max range", $request.currentMaximumRange)
                        field("Requested max range", $request.requestedMaximumRange)
                        field("Tire size", $request.tireSize)
                        field("Axle ratio", $request.axleRatio)
                        field("Tire speed rating (mph)", $request.currentTireSpeedRatingMPH)
                    }
                    DatePicker("Letter date", selection: $request.date, displayedComponents: .date)
                }
                SurfaceCard {
                    SectionEyebrow(text: "PREVIEW")
                    if !request.isComplete {
                        Text("Still missing: \(request.missingRequiredFields.joined(separator: ", ")). Blanks print as lines you can fill in by hand.")
                            .font(.caption).foregroundStyle(DieselCairnBrand.warning)
                    }
                    Text(request.letterText())
                        .font(.system(.callout, design: .serif))
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    HStack(spacing: 10) {
                        Button("Copy text") { copy() }
                        ShareLink(item: request.letterText(), subject: Text(request.subject)) { Text("Share / save…") }
                        #if os(macOS)
                        Button("Print…") { printLetter() }
                        #endif
                        Button("Open email draft") {
                            if let url = request.mailtoURL() { openURL(url) }
                        }
                        .disabled(request.mailtoURL() == nil)
                        if copied { Text("Copied").font(.caption).foregroundStyle(DieselCairnBrand.success) }
                    }
                    if request.mailtoURL() == nil {
                        Text("Enter an email address above to enable the email draft. The draft opens in your mail app for review; DieselCairn never sends it.")
                            .font(.caption).foregroundStyle(DieselCairnBrand.muted)
                    }
                }
            }
            .padding(20)
        }
    }

    private func field(_ title: String, _ text: Binding<String>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.caption).foregroundStyle(DieselCairnBrand.muted)
            TextField(title, text: text).textFieldStyle(.roundedBorder)
        }
    }

    private func copy() {
        #if os(macOS)
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(request.letterText(), forType: .string)
        #else
        UIPasteboard.general.string = request.letterText()
        #endif
        copied = true
    }

    #if os(macOS)
    private func printLetter() {
        let view = NSTextView(frame: NSRect(x: 0, y: 0, width: 468, height: 648))
        view.font = NSFont(name: "Georgia", size: 12) ?? .systemFont(ofSize: 12)
        view.string = request.letterText()
        view.textColor = .black
        view.backgroundColor = .white
        let info = NSPrintInfo.shared.copy() as! NSPrintInfo
        info.topMargin = 72; info.bottomMargin = 72; info.leftMargin = 72; info.rightMargin = 72
        NSPrintOperation(view: view, printInfo: info).run()
    }
    #endif
}
