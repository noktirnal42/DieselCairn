import Foundation

/// A fillable request to the vehicle manufacturer for the written approval Allison requires before it
/// will release a calibration with a higher maximum gear range (Allison SIL 19-TR-08 Rev D).
///
/// The model only prepares text. It does not send anything, and it never states that approval exists.
/// Blank fields are rendered as visible blanks so the printed letter can be completed by hand.
public struct RangeIncreaseRequest: Codable, Equatable, Sendable {
    // Requester
    public var requesterName: String = ""
    public var requesterRole: String = ""
    public var organization: String = ""
    public var mailingAddress: String = ""
    public var phone: String = ""
    public var email: String = ""
    public var date: Date = Date()

    // Recipient (the vehicle manufacturer's factory contact, not a dealer)
    public var recipientName: String = ""
    public var recipientDepartment: String = ""
    public var recipientAddressOrEmail: String = ""

    // Vehicle
    public var vin: String = ""
    public var year: String = ""
    public var make: String = ""
    public var model: String = ""
    public var fleetNumber: String = ""
    public var engine: String = ""
    public var transmissionModel: String = ""
    public var transmissionSerial: String = ""
    public var tcmSerial: String = ""
    public var currentMaximumRange: String = "5th"
    public var requestedMaximumRange: String = "6th"

    // Driveline facts the manufacturer will need (optional, filled in if known)
    public var tireSize: String = ""
    public var axleRatio: String = ""
    public var currentTireSpeedRatingMPH: String = ""
    public var notes: String = ""

    public init() {}

    public init(profile: VehicleProfile) {
        self.init()
        vin = profile.vin
        year = profile.year
        make = profile.make
        model = profile.model
        fleetNumber = profile.fleetNumber
        engine = profile.engine
        organization = profile.fleetOperator
        transmissionModel = profile.transmissionModel
        transmissionSerial = profile.transmissionSerial
        tcmSerial = profile.tcmSerial
    }

    /// Fields that must be filled before the letter is useful to the manufacturer.
    public var missingRequiredFields: [String] {
        let required: [(String, String)] = [
            ("Your name", requesterName),
            ("Your phone or email", phone.isEmpty ? email : phone),
            ("VIN", vin),
            ("Transmission model", transmissionModel),
            ("Transmission serial number", transmissionSerial),
            ("TCM serial number", tcmSerial),
        ]
        return required.compactMap { $0.1.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? $0.0 : nil }
    }

    public var isComplete: Bool { missingRequiredFields.isEmpty }

    /// Subject line used for the email and the letter heading.
    public var subject: String {
        let vehicle = [year, make, model].filter { !$0.isEmpty }.joined(separator: " ")
        let vinPart = vin.isEmpty ? "" : " (VIN \(vin))"
        return "Request for written approval: Allison transmission maximum gear range increase – \(vehicle.isEmpty ? "vehicle" : vehicle)\(vinPart)"
    }

    private func value(_ text: String, blank: String = "______________________") -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? blank : trimmed
    }

    private var dateText: String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "MMMM d, yyyy"
        return formatter.string(from: date)
    }

    /// Plain-text letter, suitable for the body of an email or for printing.
    public func letterText() -> String {
        var lines: [String] = []
        lines.append(dateText)
        lines.append("")
        lines.append(value(recipientName, blank: "[Manufacturer factory contact]"))
        if !recipientDepartment.isEmpty { lines.append(recipientDepartment) }
        if !recipientAddressOrEmail.isEmpty { lines.append(recipientAddressOrEmail) }
        lines.append("")
        lines.append("Re: \(subject)")
        lines.append("")
        lines.append("Dear \(recipientName.isEmpty ? "Sir or Madam" : recipientName),")
        lines.append("")
        lines.append("I am the owner/operator of the vehicle below. I am requesting your written approval for the Allison Transmission TCM calibration to allow the transmission to reach a higher maximum gear range (from \(value(currentMaximumRange, blank: "___")) to \(value(requestedMaximumRange, blank: "___"))).")
        lines.append("")
        lines.append("Allison Service Information Letter 19-TR-08, Rev. D, \"Calibration Maximum Gear Range Increase Policy,\" states that Allison will release such a calibration only with documented approval from the vehicle's OEM, because the OEM is responsible for the driveline design and tire speed rating requirements.")
        lines.append("")
        lines.append("VEHICLE")
        lines.append("  VIN: \(value(vin))")
        lines.append("  Year / make / model: \(value([year, make, model].filter { !$0.isEmpty }.joined(separator: " ")))")
        if !fleetNumber.isEmpty { lines.append("  Unit / fleet number: \(fleetNumber)") }
        lines.append("  Engine: \(value(engine))")
        lines.append("  Transmission model: \(value(transmissionModel))")
        lines.append("  Transmission serial number: \(value(transmissionSerial))")
        lines.append("  TCM serial number: \(value(tcmSerial))")
        lines.append("  Tire size: \(value(tireSize))")
        lines.append("  Axle ratio: \(value(axleRatio))")
        lines.append("  Current tire speed rating (mph): \(value(currentTireSpeedRatingMPH))")
        lines.append("")
        lines.append("Per SIL 19-TR-08, Allison needs a letter or email from the OEM factory (not a dealer), on the manufacturer's letterhead or clearly identifying the manufacturer as the source, that:")
        lines.append("  1. States approval of the change to the maximum gear range;")
        lines.append("  2. Lists the lowest maximum speed rating required for the vehicle's tires;")
        lines.append("  3. Gives the name, position and contact information of the approving representative; and")
        lines.append("  4. Lists the VIN and transmission serial number above as approved for the new gear range.")
        lines.append("")
        lines.append("If approval cannot be given, I would appreciate a written statement of the reason, and any road speed limit or other condition under which approval could be given. I understand that increasing the maximum gear range can increase road speed, drivetrain and road noise, and stopping distance, and that the vehicle must not be operated above the tire speed rating.")
        if !notes.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            lines.append("")
            lines.append("Additional information: \(notes.trimmingCharacters(in: .whitespacesAndNewlines))")
        }
        lines.append("")
        lines.append("Please send your reply to the contact below. Thank you for your help.")
        lines.append("")
        lines.append("Sincerely,")
        lines.append("")
        lines.append(value(requesterName, blank: "______________________  (signature)"))
        if !requesterRole.isEmpty { lines.append(requesterRole) }
        if !organization.isEmpty { lines.append(organization) }
        if !mailingAddress.isEmpty { lines.append(mailingAddress) }
        lines.append("Phone: \(value(phone, blank: "______________"))")
        lines.append("Email: \(value(email, blank: "______________"))")
        return lines.joined(separator: "\n")
    }

    /// A `mailto:` URL with the subject and letter pre-filled, or nil if the recipient is not a plausible address.
    /// Nothing is sent; the user's mail app opens a draft they can review.
    public func mailtoURL() -> URL? {
        let recipient = recipientAddressOrEmail.trimmingCharacters(in: .whitespacesAndNewlines)
        guard recipient.contains("@"), !recipient.contains(" "), !recipient.contains("\n") else { return nil }
        var components = URLComponents()
        components.scheme = "mailto"
        components.path = recipient
        components.queryItems = [
            URLQueryItem(name: "subject", value: subject),
            URLQueryItem(name: "body", value: letterText()),
        ]
        return components.url
    }

    /// Minimal self-contained HTML (no scripts, no external resources) for printing or saving as PDF.
    public func letterHTML() -> String {
        func escape(_ s: String) -> String {
            s.replacingOccurrences(of: "&", with: "&amp;")
                .replacingOccurrences(of: "<", with: "&lt;")
                .replacingOccurrences(of: ">", with: "&gt;")
        }
        return """
        <!doctype html><html><head><meta charset="utf-8"><title>\(escape(subject))</title>
        <style>body{font:12pt/1.45 Georgia,serif;margin:1in;white-space:pre-wrap}</style></head>
        <body>\(escape(letterText()))</body></html>
        """
    }
}
