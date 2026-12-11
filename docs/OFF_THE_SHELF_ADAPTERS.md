# Off-the-shelf adapter and scan-tool support (design)

Status: design plus a minimal scaffold. Nothing here has been run against hardware or a vehicle, and the scaffold has not been compiled in CI yet. It is vendor-neutral: we target wire dialects and capabilities, not brands.

## Goals

1. Use common, inexpensive adapters (generic USB-CAN, ELM327-style OBD dongles, pass-through interfaces) as a first-class path next to DieselCairn's own adapter.
2. Keep the optional DIY adapter path (`AdapterProtocol.md`, `Firmware/`) and make it one driver among several.
3. Keep every safety rule already in the repo: listen-only by default, no transmit without explicit arming, simulated/replay/live source always labelled, no claim of vehicle compatibility without bench evidence.

## What the existing code already gives us

- `AdapterFrameCodec`: DieselCairn v1 COBS/CRC framing, including reserved J1587 message types. Swift side and the Leonardo firmware agree; host transport is not integrated.
- `AdapterPath` / `ConnectionManager.connect(adapter:)`: enum of four paths, all returning "not yet implemented".
- `J1939Decoder`, `J1587Message`, `J1708Timing`: protocol parsing, independent of transport.
- `DiagnosticSimulator`: already routes frames through the adapter packet codec, so a driver that yields `CANFrame` values can feed the same decode path.

## Layers

```
App / ConnectionManager
   |  frames, mode, capabilities
AdapterDriver   (dialect: dieselCairnV1 | slcan | elmAT | passThrough)
   |  bytes
AdapterTransport (usbSerial | bluetoothLE | wifiTCP | usbVendorLibrary | mock)
```

- `AdapterTransport` moves bytes only. It knows nothing about CAN.
- `AdapterDriver` owns one dialect. It encodes commands, parses received bytes into `CANFrame`, and enforces listen-only: `encodeTransmit` throws unless the host armed transmit.
- A future "profile" table maps a detected device (USB VID/PID, BLE service, banner string) to a dialect plus defaults. Model quirks live in profiles, not drivers.
- `AdapterCapabilities` is what the UI and checks read. Everything defaults to off.

The scaffold in this PR adds `AdapterDriver.swift` (types and protocols) and `SLCANDriver.swift` (first non-native dialect, fully testable without hardware) with unit tests.

## Dialects, in priority order

| Dialect | Typical hardware | Networks | Feasibility on macOS/iOS | Notes |
|---|---|---|---|---|
| DieselCairn v1 | DIY Leonardo/STM32/FT232H builds | J1939 CAN, J1708 (future) | Serial on macOS; BLE gateway needed on iOS | Exists; needs a serial transport and driver wrapper around `AdapterFrameCodec`. |
| SLCAN (ASCII) | Generic USB-CAN adapters, many open-hardware adapters | J1939 CAN, OBD-II CAN | USB serial on macOS. iOS only via BLE/Wi-Fi bridges. | Implemented in scaffold: bitrate, listen-only open, `t`/`T` receive, gated transmit. Does not provide timestamps or error counters. |
| ELM-style AT | Cheap OBD-II dongles (USB, BLE, Wi-Fi) | OBD-II CAN; limited J1939 | Works over BLE/Wi-Fi on iOS | Request/response, not a raw bus tap. Throughput and passive monitoring are limited, and clone quality varies. Good for OBD-II identity and PIDs, weak for heavy-duty bus capture. |
| Pass-through (J2534-style) | Commercial vehicle interfaces | Depends on device | Vendor libraries are mostly Windows-only. macOS support must be checked per vendor. | Defer. Needs per-vendor legal and licensing review before any code. |

SocketCAN is Linux-only and is out of scope for the apps. It may be useful for a CI or bench host later.

## J1708/J1587 is a hard limit for off-the-shelf parts

Most generic adapters expose CAN only. J1708 needs adapter-side idle qualification, priority delay, echo/collision detection and bounded retry (`HardwareDesign.md`, `J1708Timing`). Host timing over USB or BLE cannot provide this.

Rules:
- A driver reports `.j1587J1708` in `networks` only if the adapter documents it, and sets `adapterSideJ1708Timing` only if the adapter guarantees the timing.
- Without that flag, J1708 is receive-only at best, and transmit is refused.
- Anything that needs both links (the documented MaxxForce flow uses J1708 and J1939) stays on the DIY dual-link adapter or a validated dual-link commercial device. A CAN-only off-the-shelf adapter is never offered for that workflow.

## Adapter catalogue

Code: `AdapterCatalogue` (`Sources/DieselCairnCore/AdapterCatalogue.swift`). Every entry starts at `listed` (public product information only). The owner has no adapter or scan tool yet, so nothing is bench-verified. Examples are product names for reference, not compatibility claims, and prices were not checked except as noted.

### First target: DSD TECH SH-C31A (Newegg item 9SIC3DZKU68279)

From the listing: USB to CAN adapter with CAN FD support, based on the open-source CANable 2.0, about $35. It ships with candlelight (gs_usb) firmware, and the seller says slcan firmware is needed for CAN FD. USB only: no Bluetooth or Wi-Fi. The listing says nothing about OBD-II, J1939 or J1708.

What that means for DieselCairn:

- It is a CAN-only adapter. It covers J1939 and OBD-II CAN, and cannot do J1708/J1587, so it cannot do the full MaxxForce flow that needs both links.
- With **slcan firmware** it works with the `SLCANDriver` already merged. This is the fastest path. Over a serial port it works on macOS. It is not usable directly from iOS.
- With **candlelight (gs_usb) firmware**, as shipped, it needs a gs_usb driver over a USB host library. That driver is not written yet. It would give hardware timestamps and bit-timing control.
- The listing says it adds protection circuitry. That does not make it vehicle-safe: isolation, transient immunity and the connector are unverified. Bench use first, per the electrical rules above.
- Plan: first-boot check reads the USB ID. `1D50:606F` is the usual candlelight ID, so the app can say "this device is in gs_usb mode, switch to slcan firmware or wait for the gs_usb driver" rather than failing silently. Reflashing is the user's step, using the seller's instructions.

### Catalogue

| Profile | Dialect | Link | Networks | Driver today | Notes |
|---|---|---|---|---|---|
| USB-CAN, SLCAN firmware (CANable class, SH-C31A in slcan mode, Lawicel-style) | slcan | USB serial | J1939 CAN, OBD-II CAN | Yes (fixture-tested) | Classic CAN only, no hardware timestamps. |
| USB-CAN, gs_usb/candlelight firmware | gsUSB | USB host library | J1939 CAN, OBD-II CAN | No | Needs USB library on macOS. CAN FD not used for this vehicle. |
| ELM327-style and STN-based OBD adapters | elmAT | USB, BLE, Wi-Fi | OBD-II CAN | No | Request/response. Limited J1939. Clones vary. Best route for iOS with cheap hardware. |
| Vendor-library USB-CAN (PCAN-style) | passThrough | Vendor library | CAN | No | Licence review before code. |
| Heavy-duty RP1210 interface (USB-Link, Noregon, Dearborn) | rp1210 | Windows bridge | J1939, J1708 | No | Windows-only drivers. Capture only through the VM bridge. These are the only commercial devices in the list that can carry J1708. |
| TCP CAN gateway on a separate host | networkGateway | Wi-Fi | CAN | No | DIY. Gives iOS access to any SocketCAN hardware. |
| DieselCairn DIY adapter | dieselCairnV1 | USB serial, BLE | J1939, J1708 (planned) | No (codec only) | Leonardo + MCP2515 firmware exists. |

### DIY options

- **Arduino Leonardo + MCP2515**: firmware already in `Firmware/`.
- **STM32 + MCP2515**: planned in the hardware guide.
- **ESP32**: has a built-in CAN controller and needs only a transceiver. Native BLE and Wi-Fi make it the natural iOS gateway.
- **RP2040 or Teensy**: low-cost boards with a CAN transceiver, either running the DieselCairn framing or an SLCAN firmware.
- **FT232H + MCP2515**: bench instrument, not a standalone adapter, as already noted.
- **Raspberry Pi-class board + CAN HAT** as a TCP gateway.
- **Flashing a CANable-class board with SLCAN firmware** is the cheapest DIY step if the owner buys the SH-C31A.
- **J1708**: needs a dedicated PHY and device-side timing on a microcontroller, per `HardwareDesign.md`. No off-the-shelf CAN adapter substitutes for it.

Every DIY board keeps the same rules: listen-only by default, physical transmit interlock where the design has one, and no vehicle connection until the connector and electrical review is done.

## Safety model (applies to every driver)

- Open sequence ends in listen-only. SLCAN uses `L`.
- Transmit requires an explicit host arm, and DIY hardware additionally requires its physical interlock.
- ECM/TCM programming and fault clearing are not generic frame transmit and cannot be enabled by any driver. They keep the separate workflow in `AdapterProtocol.md` and `FlashStudioSpec.md`.
- Source label stays Live/Replay/Simulated, with adapter identity in the record.
- Unknown, clone or unverified devices are shown as "unverified" until a bench check passes. A compile or a passing mock test is not evidence of vehicle compatibility.
- Do not attach any adapter to the vehicle until the RE300 connector, active buses and bitrate are confirmed (see `HardwareDesign.md`).

## DIY adapter path

Unchanged hardware plan. Software change: wrap `AdapterFrameCodec` in a `DieselCairnV1Driver` that implements `AdapterDriver`, so DIY and commercial adapters look identical to the app. Add J1587 record types to the driver once the firmware implements them.

## Plan

1. Done: types, SLCAN driver, tests, this doc, adapter catalogue.
2. `ConnectionManager` takes an `AdapterDriver` + `AdapterTransport` pair instead of the `AdapterPath` stub, keeps the simulator as a separate explicit state.
3. macOS USB serial transport (IOKit/`/dev/cu.*`), with device allow-list by VID/PID and a user confirmation step.
4. `DieselCairnV1Driver`.
5. BLE and Wi-Fi transports for iOS, which also cover ELM-style dongles.
6. ELM-style driver for OBD-II identity and PIDs, with clear limits in the UI.
7. Bench validation matrix per device: receive on a closed bench bus against the CAN simulator node, then gated transmit with harmless fixtures. Record results in `docs/DEVICE_QA.md`.
8. Revisit pass-through only after licensing and macOS support are confirmed.

## Open questions

- Which specific adapters does the owner already have or want to support first? This decides which profile entries come first.
- Minimum acceptable behavior on iOS for CAN-only adapters (BLE/Wi-Fi bridges only?).
- Whether to ship a device allow-list or let users add profiles.
