import Foundation

/// How far a catalogue entry has been checked. Nothing starts above `.listed`.
public enum AdapterVerification: String, Codable, Comparable, Sendable {
    /// Named as a candidate from public product information only.
    case listed
    /// Driver code exists and passes mock/fixture tests.
    case fixtureTested
    /// Received frames from a closed bench bus with this device.
    case benchReceive
    /// Transmitted harmless fixture frames on a closed bench bus.
    case benchTransmit

    private var rank: Int {
        switch self {
        case .listed: 0
        case .fixtureTested: 1
        case .benchReceive: 2
        case .benchTransmit: 3
        }
    }
    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rank < rhs.rank }
}

/// One supported or planned adapter family. Vendor-neutral: an entry describes what a device class needs,
/// and `examples` are public product names for the user's reference, not endorsements or compatibility claims.
public struct AdapterProfile: Codable, Equatable, Identifiable, Sendable {
    public var id: String
    public var displayName: String
    public var dialect: AdapterDialect
    public var links: [AdapterLinkKind]
    public var networks: Set<AdapterNetwork>
    public var supportsCANFD: Bool
    /// Firmware or mode the device must be in for this profile to apply.
    public var requiredFirmware: String?
    public var usbVendorID: UInt16?
    public var usbProductID: UInt16?
    public var isDIY: Bool
    public var examples: [String]
    public var notes: String
    public var verification: AdapterVerification
    /// Whether any code in this repo can drive it yet.
    public var driverAvailable: Bool

    public init(id: String, displayName: String, dialect: AdapterDialect, links: [AdapterLinkKind], networks: Set<AdapterNetwork>, supportsCANFD: Bool = false, requiredFirmware: String? = nil, usbVendorID: UInt16? = nil, usbProductID: UInt16? = nil, isDIY: Bool = false, examples: [String] = [], notes: String = "", verification: AdapterVerification = .listed, driverAvailable: Bool = false) {
        self.id = id
        self.displayName = displayName
        self.dialect = dialect
        self.links = links
        self.networks = networks
        self.supportsCANFD = supportsCANFD
        self.requiredFirmware = requiredFirmware
        self.usbVendorID = usbVendorID
        self.usbProductID = usbProductID
        self.isDIY = isDIY
        self.examples = examples
        self.notes = notes
        self.verification = verification
        self.driverAvailable = driverAvailable
    }

    /// J1708/J1587 is offered only when the profile lists it; CAN-only profiles never imply it.
    public var supportsJ1708: Bool { networks.contains(.j1587J1708) }
}

public enum AdapterCatalogue {
    /// Built-in profiles. All are `listed` unless a test or bench record says otherwise.
    public static let profiles: [AdapterProfile] = [
        AdapterProfile(
            id: "slcan-usb-can",
            displayName: "USB-CAN adapter, SLCAN serial firmware",
            dialect: .slcan, links: [.usbSerial], networks: [.j1939CAN, .obd2CAN],
            requiredFirmware: "SLCAN (serial) firmware, not gs_usb/candlelight",
            examples: ["CANable 2.0 class devices such as DSD TECH SH-C31A (flash slcan firmware)", "CANable 1.0 class devices", "Lawicel-style CANUSB"],
            notes: "Classic CAN only through this driver, even if the hardware supports CAN FD. Received frames carry no hardware timestamp.",
            verification: .fixtureTested, driverAvailable: true),
        AdapterProfile(
            id: "gsusb-usb-can",
            displayName: "USB-CAN adapter, gs_usb (candlelight) firmware",
            dialect: .gsUSB, links: [.usbVendorLibrary], networks: [.j1939CAN, .obd2CAN], supportsCANFD: true,
            requiredFirmware: "candlelight / gs_usb firmware",
            usbVendorID: 0x1D50, usbProductID: 0x606F,
            examples: ["CANable 2.0 class devices such as DSD TECH SH-C31A (ships with candlelight)", "CANtact-style and other candlelight-compatible adapters"],
            notes: "No serial port. Needs a USB host library on macOS. Gives hardware timestamps and bit-timing control. CAN FD is a separate capability and is not used for this vehicle.",
            driverAvailable: false),
        AdapterProfile(
            id: "elm-obd",
            displayName: "ELM327-style OBD-II adapter",
            dialect: .elmAT, links: [.usbSerial, .bluetoothLE, .bluetoothClassic, .wifiTCP], networks: [.obd2CAN],
            examples: ["Generic ELM327 USB, Bluetooth and Wi-Fi dongles", "STN-based OBD adapters, which add extended commands"],
            notes: "Request/response, not a raw bus tap. Fine for OBD-II identity and PIDs. Passive heavy-duty J1939 capture is limited or unsupported, and cheap clones are unreliable. Verify each device before use.",
            driverAvailable: false),
        AdapterProfile(
            id: "vendor-pcan-style",
            displayName: "Vendor-library USB-CAN interface",
            dialect: .passThrough, links: [.usbVendorLibrary], networks: [.j1939CAN, .obd2CAN],
            examples: ["PEAK PCAN-USB (vendor macOS library)", "Other interfaces that ship their own macOS library"],
            notes: "Needs the vendor's library and licence review before any code is added. Not bundled.",
            driverAvailable: false),
        AdapterProfile(
            id: "rp1210-hd-interface",
            displayName: "Heavy-duty RP1210 interface (via host bridge)",
            dialect: .rp1210, links: [.usbVendorLibrary], networks: [.j1939CAN, .j1587J1708],
            examples: ["NEXIQ USB-Link 2/3", "Noregon and Dearborn heavy-duty interfaces"],
            notes: "Vendor drivers are Windows-only. Reached through a Windows host or VM bridge, which adds latency, so read and capture only. No writes through an emulated VM. The adapter, not the host, must guarantee J1708 timing.",
            driverAvailable: false),
        AdapterProfile(
            id: "network-gateway",
            displayName: "TCP CAN gateway on a separate host",
            dialect: .networkGateway, links: [.wifiTCP], networks: [.j1939CAN, .obd2CAN],
            isDIY: true,
            examples: ["Small Linux board with a CAN controller streaming frames over Wi-Fi"],
            notes: "Lets iOS use any SocketCAN-capable hardware without USB. Frame timing is host-side, so this is for capture and bench work.",
            driverAvailable: false),
        AdapterProfile(
            id: "diy-dieselcairn-v1",
            displayName: "DieselCairn DIY adapter (framed v1)",
            dialect: .dieselCairnV1, links: [.usbSerial, .bluetoothLE], networks: [.j1939CAN, .j1587J1708],
            isDIY: true,
            examples: ["Arduino Leonardo + MCP2515 (firmware in repo)", "STM32 + MCP2515", "ESP32 with built-in CAN controller and a transceiver", "RP2040 or Teensy with a CAN transceiver"],
            notes: "Same framing on every board. The only path planned to carry J1708/J1587 with adapter-side timing, and only after the dual-link hardware is built and validated.",
            driverAvailable: false)
    ]

    public static func profile(id: String) -> AdapterProfile? { profiles.first { $0.id == id } }

    /// Profiles matching a USB vendor/product pair, for device detection.
    public static func profiles(usbVendorID: UInt16, usbProductID: UInt16) -> [AdapterProfile] {
        profiles.filter { $0.usbVendorID == usbVendorID && $0.usbProductID == usbProductID }
    }

    /// Profiles that can be used for a workflow needing every listed network.
    public static func profiles(supporting required: Set<AdapterNetwork>) -> [AdapterProfile] {
        profiles.filter { required.isSubset(of: $0.networks) }
    }
}
