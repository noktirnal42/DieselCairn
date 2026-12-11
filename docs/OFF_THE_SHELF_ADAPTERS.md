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

1. This PR: types, SLCAN driver, tests, this doc.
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
