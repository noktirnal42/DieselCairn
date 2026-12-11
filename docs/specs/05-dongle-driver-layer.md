# DieselCairn Spec 05 — Dongle/Driver Adapter Abstraction Layer

**Status:** Implementation-ready for the orchestrator, 2026-12-07. Rewritten to remove placeholder USB identifiers, endpoint guesses, and unsupported driver/OS compatibility claims. This document specifies **requirements and architecture**, plus the platform constraints that are actually established.

**Scope:** how DieselCairn talks to diagnostic hardware, and what each platform can and cannot do. The programming protocol that rides on top of the adapter is Spec 04; the DTC and parameter semantics are Spec 02.

---

## 1. Evidence boundary

| Class | Meaning | Use in this spec |
|---|---|---|
| VERIFIED | Confirmed by an authoritative public source or by two independent sources | J1939/J1587 protocol requirements; NEXIQ driver architecture as established by the archived installer extraction |
| STANDARD | Public SAE/TMC behavior | J1939-21 framing, J1587 framing over J1708 |
| REPOSITORY | Existing DieselCairn value logic | `J1939Frame`, `J1939BAMReassembler`, `J1708Model`, `ConnectionManager` |
| CAPTURE REQUIRED | OEM/device-specific | USB VID/PID, endpoints, driver packages, kernel-driver architecture |
| UNKNOWN | Not established | whether a specific adapter can be driven on macOS/Linux at all; the exact driver stack required by each vendor path |

### 1.1 What was removed and why

| Withdrawn claim | Reason |
|---|---|
| `NEXIQ_VID = 0x1234`, `NEXIQ_PID_USBLINK2 = 0x5678`, `NEXIQ_PID_USBLINK3 = 0x5679` | The file itself said “Example”. Placeholder values presented as constants. |
| `EP_BULK_IN = 0x81`, `EP_BULK_OUT = 0x02`, `EP_INTR_IN = 0x83` | Invented endpoint addresses. |
| `DPA5_VID = 0x04D8`, `DPA5_PID = 0x005A` | Microchip’s VID does not identify a Dearborn device. Unverified. |
| “NEXIQ/Dearborn RP1210/USB-NR drivers are x86/x64 kernel drivers — require x86_64 Windows VM” as a settled fact | The *direction* is supported (the archived NEXIQ eTechnician extraction shows an x86-native toolchain), but the exact driver architecture, whether a kernel driver is required at all, and whether an x64 VM suffices, are not established. See §3. |
| “macOS/Linux support is user-mode only (no kernel driver)” | Asserted without evidence. |
| Per-adapter capability checkmarks (✅/❌) in the compatibility matrix | No adapter has been tested. A checkmark asserted a compatibility that was never observed. |
| Concrete driver-installer URLs | Some may be stale or wrong; the requirement matrix is what the app needs. |
| The Rust `rp1210-bridge` example referencing a `rp1210` crate that does not exist in that form | Illustrative code that would not compile; it read as implementation. |
| SPICE/UTM XML key names (`UsbSharing`, `UsbBusSupport`, `MaximumUsbShare`) | These are UTM configuration keys whose exact names and semantics must be read from the installed UTM version, not assumed. |

---

## 2. Adapter requirements

### 2.1 Requirements matrix

This matrix defines **protocol requirements**, not unverified driver compatibility. No row may be marked “supported” until bench-verified on the target platform.

| Operation | Required physical/protocol capability | Common adapter claim | Compatibility status |
|---|---|---|---|
| J1939 discovery | Classic CAN, 29-bit ID, target bit rate | NEXIQ USB-Link, DPA, SocketCAN, custom CAN | CAPTURE/BENCH REQUIRED per platform |
| J1939 TP.BAM reassembly | Complete CAN frames with timestamps | Same | Implementable in software — repository has `J1939BAMReassembler` |
| J1939 RTS/CTS transport | Complete CAN frames plus flow control | Same | Implementable in software — **not yet implemented**; repository accepts BAM only |
| J1587 diagnostics | J1708 transceiver plus 9,600-baud framing | Multi-protocol heavy-duty interface | CAPTURE/BENCH REQUIRED |
| TCM programming | Vendor-documented/lawful protocol and stable power | RP1210/USB-NR path under investigation | UNKNOWN until RE/bench evidence |
| ECM parameter write | Vendor-documented/lawful protocol and authorization | Navistar service path under investigation | UNKNOWN until RE/bench evidence |

### 2.2 Protocol requirements the app must be able to express

```swift
public enum BusProtocolFamily: String, Codable, Equatable, Sendable, CaseIterable {
    case j1939
    case j1587
    case j1708
}

public struct AdapterCapabilities: Codable, Equatable, Sendable {
    public let classicJ1939: Bool
    public let j1939TransportBAM: Bool
    public let j1939TransportRTSCTS: Bool
    public let j1587OverJ1708: Bool
    public let passThru: Bool
    public let maximumBaud: UInt32
}
```

An adapter is usable for an operation only when it declares the capability the operation requires. The app must never infer a capability from the device name.

### 2.3 Selection logic

```swift
public func selectAdapter(
    for operation: DiagnosticOperation,
    discovered: [AdapterDevice]
) -> AdapterSelection {
    let capable = discovered.filter { $0.capabilities.supports(operation.requiredCapabilities) }
    switch capable.count {
    case 0:
        return .unavailable(reason: .noCapableAdapter)
    case 1:
        return .selected(capable[0])
    default:
        // Prefer the adapter the user has marked as preferred; otherwise require an explicit choice.
        return .ambiguous(candidates: capable)
    }
}
```

Selection is capability-driven and explicit. There is no hard-coded vendor priority order, because priority implies a compatibility ranking that has never been tested. When several capable adapters are present, the user chooses; the choice is remembered per session.

---

## 3. Platform constraints — what is actually established

### 3.1 The x86_64 question

The following facts are established from the archived official installer extraction:

- The archived NEXIQ eTechnician installer extracts **x86-native** components.
- The archived Allison TCM Reflash wrapper is a PE32/x86 executable.
- The archived NavKal distribution is Java-based with an x86-native component set.

What is **not** established:

- whether the specific vendor path for this bus requires a **kernel** driver or only a user-mode library;
- whether an x86_64 Windows VM is sufficient, or whether an x86 (32-bit) environment is required;
- whether any macOS/Linux path exists for these vendor tools at all.

**Therefore:** an x86_64-emulated Windows VM is a **conditional** plan, not a settled requirement. It becomes justified only when a specific driver’s architecture is inspected and found to be a kernel driver that cannot run user-mode.

The existing ARM64 Windows 11 UTM VM is **not** to be deleted, and **not** to be booted without explicit owner notification.

### 3.2 Platform matrix

| Capability | macOS | Linux | Windows (host or VM) |
|---|---|---|---|
| SocketCAN / native CAN | ✖ (requires third-party driver or a supported device) | ✔ (`can0`, `vcan0`) | ✖ (vendor SDK dependent) |
| CDC-ACM serial (custom adapter) | ✔ | ✔ | ✔ |
| libusb user-mode access to a USB adapter | ✔ (requires the device to enumerate; driver claims unverified) | ✔ | ✔ |
| Vendor RP1210/USB-NR path | UNKNOWN | UNKNOWN | UNKNOWN |
| Vendor J2534 path | UNKNOWN | UNKNOWN | UNKNOWN |

“UNKNOWN” means *not yet determined by evidence*. It does not mean unavailable.

### 3.3 The custom open adapter

DieselCairn’s long-term path is an open-hardware adapter that DieselCairn controls end to end. That removes vendor driver dependency for the diagnostic functions and makes the macOS/Linux support real rather than aspirational.

| Property | Requirement |
|---|---|
| Physical layer | CAN transceiver (e.g. MCP2551/MCP25625 class) |
| Host interface | USB CDC-ACM (simple, cross-platform) or WinUSB + libusb (higher throughput) |
| MCU | Any low-power MCU with a CAN controller and USB peripheral; the specific part is a build choice |
| J1939 support | Full 29-bit ID handling, TP.BAM **and** RTS/CTS, request/response, address claim |
| J1587 support | J1708 transceiver plus a UART; 9,600 baud, 8-N-1, sum-complement checksum to `0xFF` |
| Programming support | Only what the DieselCairn-owned protocol adapter needs; the adapter is *not* a bypass of any vendor access control |
| Licensing | Open hardware and open firmware, so the tool does not depend on a vendor subscription |
| Update path | Signed firmware updates with an explicit bootloader |

**Rule:** the open adapter is a *diagnostic and lawful-interface* device. It must not be designed to defeat an OEM authentication or licensing control.

---

## 4. Abstraction architecture

```text
┌──────────────────────────────────────────────────────────────┐
│                    DieselCairn Application                    │
├──────────────────────────────────────────────────────────────┤
│  AdapterManager                                              │
│  ├── discovers adapters through a PlatformAdapterProvider    │
│  ├── selects an adapter by capability for the operation      │
│  └── manages session lifecycle and heartbeats                │
└──────────────────────────────────────────────────────────────┘
                              │
        ┌─────────────────────┼─────────────────────┐
        ▼                     ▼                     ▼
┌───────────────┐    ┌────────────────┐    ┌──────────────────┐
│ macOS Provider│    │ Linux Provider │    │ Windows Provider │
│ (user-mode)   │    │ (user-mode)    │    │ (host or VM)     │
└───────┬───────┘    └────────┬───────┘    └────────┬─────────┘
        │                     │                     │
        ▼                     ▼                     ▼
┌───────────────┐    ┌────────────────┐    ┌──────────────────┐
│ SocketCAN/    │    │ SocketCAN      │    │ Vendor SDK /     │
│ CDC-ACM /     │    │ CDC-ACM /      │    │ pass-thru DLL,   │
│ libusb        │    │ libusb         │    │ behind a bridge  │
└───────────────┘    └────────────────┘    └──────────────────┘
```

### 4.1 Platform provider contract

```swift
public protocol PlatformAdapterProvider: Sendable {
    func discoverAdapters() async -> [AdapterDevice]
    func openSession(device: AdapterDevice, configuration: AdapterSessionConfiguration) async throws -> VehicleAdapterSession
    func driverStatus(for device: AdapterDevice) -> AdapterDriverStatus
}

public struct AdapterSessionConfiguration: Sendable {
    public let protocols: Set<BusProtocolFamily>
    public let baudRate: UInt32
    public let filters: [MessageFilter]
    public let enableProgrammingExtensions: Bool
}

public enum AdapterDriverStatus: Equatable, Sendable {
    case available
    case driverRequired(detail: String)
    case incompatible(detail: String)
    case virtualOnly(detail: String)
    case unknown(detail: String)
}
```

`AdapterDriverStatus.unknown` is the correct default for any adapter whose driver situation has not been established. The app must display “unverified on this platform”, not “unsupported”.

### 4.2 Device discovery

```swift
public struct AdapterDevice: Codable, Equatable, Identifiable, Sendable {
    public let id: String
    public let displayName: String
    public let transport: AdapterTransportKind
    public let capabilities: AdapterCapabilities
    public let driverStatus: AdapterDriverStatus
    public let provenance: DiscoveryProvenance
}

public enum DiscoveryProvenance: Codable, Equatable, Sendable {
    /// Identified by an explicitly configured USB VID/PID pair, supplied by the user or a profile.
    case configuredUsbId(vendorID: Int, productID: Int)
    /// Identified by a serial-port path on this platform.
    case serialPort(path: String)
    /// Identified by a native CAN interface name.
    case nativeInterface(name: String)
    /// Recognized by a heuristic (name substring). Never sufficient to declare a capability.
    case nameHeuristic
}
```

**Rule:** a device discovered by `nameHeuristic` may be *offered* to the user, but the app must not populate its capability set from the name. Capabilities come from the device class or from a user-supplied profile, and are marked unverified until bench-tested.

---

## 5. Host/VM bridge

If a vendor path requires a Windows environment, the macOS app needs a bridge. The bridge is a **transport**, not a protocol implementation: it forwards frames and opaque control calls.

```json
// Host → bridge: open a session
{"cmd": "open", "clientID": 1, "device": "<opaque device token>"}

// Bridge → host: session established
{"evt": "opened", "clientID": 1, "adapter": {"displayName": "…", "capabilities": {"classicJ1939": true, "j1939TransportBAM": true, "j1939TransportRTSCTS": false, "j1587OverJ1708": true, "passThru": true, "maximumBaud": 250000}}}

// Host → bridge: send a frame
{"cmd": "send", "clientID": 1, "pgn": 65226, "priority": 6, "sourceAddress": 249, "destinationAddress": 255, "data": []}

// Bridge → host: frame received
{"evt": "received", "clientID": 1, "pgn": 65226, "priority": 6, "sourceAddress": 0, "destinationAddress": 255, "data": [0, 0, 0, 0, 0, 0, 255, 255], "timestamp": 1733636400.125}

// Host → bridge: opaque vendor control
{"cmd": "control", "clientID": 1, "opaque": "<base64>"}
```

**Bridge requirements:**

- The bridge never interprets a payload beyond framing. All DTC/parameter semantics stay in the app.
- The bridge authenticates the host and rejects any other client.
- The bridge reports adapter capabilities, so the app can apply the same capability checks in every environment.
- The bridge must be restartable without leaving a half-open session on the adapter.
- The transport (TCP, WebSocket, Unix socket) is a build decision. It must not change the semantics above.

**USB redirection configuration must be read from the installed UTM version’s own configuration format**, not from a remembered key list.

---

## 6. Test vectors

### 6.1 Capability-driven selection

```swift
let j1939Only = AdapterDevice(
    id: "a", displayName: "Test A", transport: .nativeCAN,
    capabilities: AdapterCapabilities(classicJ1939: true, j1939TransportBAM: true,
                                      j1939TransportRTSCTS: false, j1587OverJ1708: false,
                                      passThru: false, maximumBaud: 500_000),
    driverStatus: .available, provenance: .nativeInterface(name: "can0")
)
let j1587Only = AdapterDevice(
    id: "b", displayName: "Test B", transport: .nativeSerial,
    capabilities: AdapterCapabilities(classicJ1939: false, j1939TransportBAM: false,
                                      j1939TransportRTSCTS: false, j1587OverJ1708: true,
                                      passThru: false, maximumBaud: 0),
    driverStatus: .available, provenance: .serialPort(path: "/dev/ttyUSB0")
)

// A J1587 operation must not select device "a".
// A J1939 operation must not select device "b".
```

### 6.2 J1939 round trip

```text
Request address claim globally:
  CAN ID: 18 EA FF F9
  DATA:   00 EE 00

Expect two address-claim responses:
  CAN ID: 18 EE 00 00    (source address 0x00)
  CAN ID: 18 EE 03 03    (source address 0x03)

Assert response.sourceAddress values are 0x00 and 0x03.
These are synthetic expectations for the simulator; they do not assert the owner’s bus addresses.
```

### 6.3 Bridge framing

```json
// Host → bridge
{"cmd": "send", "clientID": 1, "pgn": 65226, "priority": 6, "sourceAddress": 249, "destinationAddress": 255, "data": []}

// Bridge → host
{"evt": "received", "clientID": 1, "pgn": 65226, "priority": 6, "sourceAddress": 0, "destinationAddress": 255, "data": [0, 0, 0, 0, 0, 0, 255, 255], "timestamp": 1733636400.125}
```

---

## 7. Implementation checklist

- [ ] Implement `PlatformAdapterProvider` and `VehicleAdapterSession` as the two seams.
- [ ] Express every adapter capability explicitly; never infer from a device name.
- [ ] Use `AdapterDriverStatus.unknown` as the default for any unestablished device.
- [ ] Implement capability-driven adapter selection with an explicit user choice when ambiguous.
- [ ] Implement SocketCAN integration on Linux (`can0`, `vcan0`) including CAN FD rejection.
- [ ] Implement CDC-ACM serial sessions for the open adapter on macOS and Linux.
- [ ] Implement the host/VM bridge protocol of §5 with host authentication.
- [ ] Implement J1939 RTS/CTS transport alongside the existing BAM reassembler.
- [ ] Implement J1587 framing per Spec 01 §3 (sum-complement checksum to `0xFF`).
- [ ] Do not hard-code any USB VID/PID or endpoint until one is captured from the actual device.
- [ ] Read the UTM/VM configuration format from the installed version.

---

## 8. Open items

| Item | Evidence needed | Priority |
|---|---|---|
| Whether the vendor path needs a kernel driver or only a user-mode library | Driver-package inspection: architecture, signing, exported API | P1 |
| Whether x86_64 Windows is sufficient, or x86 is required | Same inspection plus a documented compatibility statement | P1 |
| Whether any macOS/Linux path exists for the vendor tools | Vendor documentation and device-driver inspection | P1 |
| USB VID/PID and endpoint layout of the adapter the owner owns | `system_profiler SPUSBDataType` / `ioreg` on the owner’s machine, or vendor documentation | P1 |
| Exact J1939 bit rate of the owner’s bus | Bench capture | P1 |
| Which J1587 MID/PID set the bus uses | Capture (see Spec 02 §9) | P1 |
| Choice of open-adapter MCU and transceiver | Engineering decision after the diagnostic scope is settled | P2 |
| Bridge transport choice (TCP / WebSocket / Unix socket) | Engineering decision | P2 |

---

## 9. References

1. SAE J1939-21 (Data Link Layer), J1939-71, J1939-73 — licensed standards.
2. SAE J1587 / J1708 project profile in `ProtocolSpec.md` and `docs/wiki/protocols/j1708-j1587.md`.
3. TMC RP1210C (RP1210 Interface Specification) and SAE J2534-1/-2 (Pass-Thru) — cited for scope only; no command-level detail is reproduced.
4. `docs/specs/01-module-discovery.md` §6 — adapter requirements matrix.
5. `docs/specs/02-diagnostics-dtc-parameters.md` §9 — J1587 dictionary status.
6. `docs/specs/04-flash-programming-transport.md` §2 — adapter API abstraction and protocol-adapter contract.
7. Archived official installer evidence: `archive/software/allison/MANIFEST.json`, `archive/software/navistar/MANIFEST.json`, `archive/software/nexiq/MANIFEST.json`. Raw files are gitignored and are not redistributed.
8. Existing implementation: `Sources/iScanCore/J1939Transport.swift`, `Sources/iScanModels/J1708Model.swift`, `Sources/iScanCore/ConnectionManager.swift`.

---

*This specification contains no proprietary driver code, no placeholder device identifiers, and no unverified compatibility checkmarks. Requirement matrices and architecture only; device specifics are named capture targets.*
