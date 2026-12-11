import Foundation

/// A fail-closed evidence collector for an Allison maximum-gear-range increase request
/// (Allison SIL 19-TR-08 Rev D, "Calibration Maximum Gear Range Increase Policy").
///
/// This type never produces a calibration, never contacts Allison, and never claims a
/// vehicle is eligible on its own. It only tracks which of the facts Allison's own
/// published policy requires are known, and whether a request path has what it needs to
/// proceed. Everything here is read-side evidence; no write capability is implied or
/// implemented.
///
/// The published policy states the OEM must approve the change — not Allison, and not the
/// vehicle owner. This checklist supports either filling out that OEM-approval request
/// (see `RangeIncreaseRequest`) or recording the facts a licensed third-party service
/// provider will ask for before they will do the work themselves.
public struct RangeEligibilityChecklist: Codable, Equatable, Sendable {
    /// How the owner intends to have an approved calibration applied. This type does not
    /// perform any of these; it only tracks the evidence each one needs.
    public enum ServiceRoute: String, Codable, CaseIterable, Sendable {
        /// Allison's own path: an OEM-factory approval letter/email plus a signed owner
        /// release, submitted through an Allison distributor/dealer.
        case oemApproval
        /// A licensed third-party service (mail-in TCM reprogram-and-return, or similar)
        /// that holds its own dealer/Allison access and does the write itself.
        case licensedThirdPartyService
        case undecided
    }

    public var route: ServiceRoute = .undecided

    // Exact target identity (SIL 19-TR-08 requires this regardless of route).
    public var transmissionFamilyConfirmedOnNameplate: Bool = false
    public var transmissionSerialKnown: Bool = false
    public var tcmPartOrAssemblyNumberKnown: Bool = false
    public var tcmSerialKnown: Bool = false
    public var currentCalibrationIDKnown: Bool = false

    // Hardware capability (SIL §1.2: 3000/4000-series units can all reach six speeds;
    // 1000/2000 need a post-2006-06-28 build date and N/V-ratio checks).
    public var hardwareFamilySupportsSixSpeed: Bool = false

    // Driveline/safety facts the policy treats as hard gates, not display-only warnings.
    public var tireSpeedRatingMPHKnown: Bool = false
    public var axleRatioKnown: Bool = false
    public var computedGearLimitedSpeedMPH: Double?

    // Route-specific evidence.
    /// Required only for `.oemApproval`: a letter/email on OEM letterhead naming the VIN
    /// and transmission serial as approved, per SIL 19-TR-08 Form A — or a Calibration Load
    /// Track Record per Form B. Never set this to true without the document in hand.
    public var oemApprovalDocumentOnFile: Bool = false
    /// Required only for in-service vehicles per the SIL: the signed Vehicle Owner
    /// Acknowledgement and Release (road noise, road speed, tire-speed-rating risk).
    public var ownerAcknowledgementSigned: Bool = false
    /// Required only for `.licensedThirdPartyService`: the provider's own written identity
    /// requirements (CIN/assembly number, VIN) have been collected and sent to them.
    public var serviceProviderRequirementsCollected: Bool = false

    public init() {}

    /// Every fact SIL 19-TR-08 requires before a request can be sent, in plain English,
    /// in the order the policy lists them. Empty only when nothing is missing.
    public var unresolvedRequirements: [String] {
        var missing: [String] = []
        if !transmissionFamilyConfirmedOnNameplate { missing.append("Confirm the transmission family/model from its nameplate, not the shift selector alone") }
        if !transmissionSerialKnown { missing.append("Read the transmission serial number") }
        if !tcmPartOrAssemblyNumberKnown { missing.append("Read the TCM part/assembly number") }
        if !tcmSerialKnown { missing.append("Read the TCM serial number") }
        if !currentCalibrationIDKnown { missing.append("Read the current calibration ID (CIN)") }
        if !hardwareFamilySupportsSixSpeed { missing.append("Confirm the installed hardware family supports six speeds (3000/4000 series, or 1000/2000 built after 2006-06-28 with matching N/V ratio)") }
        if !tireSpeedRatingMPHKnown { missing.append("Record the installed tires' speed rating") }
        if !axleRatioKnown { missing.append("Record the rear axle ratio") }
        switch route {
        case .oemApproval:
            if !oemApprovalDocumentOnFile { missing.append("Obtain the OEM-factory approval document (SIL 19-TR-08 Form A or B)") }
            if !ownerAcknowledgementSigned { missing.append("Sign the Vehicle Owner Acknowledgement and Release") }
        case .licensedThirdPartyService:
            if !serviceProviderRequirementsCollected { missing.append("Collect the service provider's written identity requirements and send them the required identifiers") }
        case .undecided:
            missing.append("Choose a service route: OEM approval, or a licensed third-party service")
        }
        return missing
    }

    /// True only when every requirement for the selected route is resolved. This does not
    /// mean Allison or a provider has approved anything — only that DieselCairn has
    /// everything it would need to send a complete request or provider package.
    public var isReadyToRequest: Bool { unresolvedRequirements.isEmpty }
}
