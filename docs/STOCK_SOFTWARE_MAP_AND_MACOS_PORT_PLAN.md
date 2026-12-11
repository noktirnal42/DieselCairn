# Stock Software and Driver Map, and macOS Port Plan

Status: first-pass survey of the repository at commit `998d36f` (2026-12-10). Everything here comes from the files in this repo. Nothing was observed on a vehicle, an adapter, or a vendor installer. Where that matters, the text says so.

## 1. Read this first: what the repo does and does not contain

1. **No stock/vendor binaries, installers, drivers, decompilation output, disassembly, or Ghidra projects are in this repository.** `FIRMWARE_RESEARCH.md` states that no firmware or calibration binary was downloaded, and the OEM PDFs it mentions were kept outside Git in `/tmp/i_scan_research/`. There is therefore nothing here to decompile or recompile yet. Any "RE" work on stock software so far has been done against public documentation only.
2. **DieselCairn is already a native macOS/iOS Swift app**, not a port of a stock app. The macOS port question is therefore mostly about (a) replacing the vendor tools the workflow depends on, and (b) finishing the adapter, driver and protocol layers that are still stubs.
3. **"iScan" appears only as a leftover module name.** The SwiftPM targets `iScanCore` and `iScanModels` (and the test imports) carry it. No file documents what the "iScan" stock product is. The project goal ("stock software ... owned by them") needs that product identified. See open questions in section 8.

For this document, "stock software" means the vendor toolchain the repo's research says the real vehicle workflow depends on: Navistar NavKal and NED, Allison DOC (and TCM Reflash), the RP1210 vehicle-interface layer those tools use, and any off-the-shelf scan-tool hardware. The unidentified "iScan" product is tracked separately as an open item.

## 2. Component inventory

### 2.1 DieselCairn code that exists today

| Component | Location | What it does | Platform coupling |
|---|---|---|---|
| Models | `Sources/iScanModels` | J1939 frame and parameter model, J1587 message with checksum, J1708 timing helpers, vehicle profile | Pure Swift, portable |
| Core | `Sources/iScanCore` | COBS+CRC16 adapter codec, J1939 decoder, NHTSA vPIC VIN decoder, virtual-bench simulator, `ConnectionManager` | Pure Swift plus `URLSession`, `Combine` |
| UI | `Sources/SharedUI` | SwiftUI root view, brand assets, Flash Studio project package | SwiftUI, macOS 13+ / iOS 16+ |
| Mac app | `Sources/MacOS`, `project.yml` | App entry; XcodeGen builds `dev.noktirnal.dieselcairn` | macOS 13+ |
| iOS app | `Sources/iOS` | App entry; signed builds were installed on a physical iPhone per `DEVICE_QA.md` | iOS 16+ |
| MCP server | `Sources/MCP/main.swift` | `DieselCairnMCP`, a JSON-RPC tool server over the simulator, profile and flash-project logic. Its source says it has no live ECM/TCM write tool. | Swift, stdio |
| Adapter firmware | `Firmware/ArduinoLeonardoAdapter` | Leonardo + MCP2515 CAN bridge, listen-only by default, TX needs a physical jumper plus host `SET_MODE` | AVR, `mcp_can` (LGPL-2.1+) |
| Docs and site | `docs/`, `mkdocs.yml`, `.github/workflows/pages.yml` | Wiki and GitHub Pages site | Python, mkdocs |

### 2.2 Stock and vendor components the workflow depends on

| Component | Owner | Role in the real workflow | Evidence in repo | Status |
|---|---|---|---|---|
| NavKal | Navistar | MaxxForce ECM calibration programming. Bulletin IK2600282 says it uses J1708 for "Save Request" and J1939 for "Program". | `ProtocolSpec.md`, `HardwareDesign.md`, `FIRMWARE_RESEARCH.md` | Installer needs an authorized Navistar account. Anonymous download returned HTTP 403. Not obtained. |
| NED (Navistar Engine Diagnostics) | Navistar | Engine diagnostics. "Simulate Non-Connected Engine" browses procedures only and does not emit bus traffic. | `FIRMWARE_RESEARCH.md` | Public guide only. Not obtained. |
| Allison DOC (Classic, Premium, Fleets, Premium + Flash) | Allison | TCM diagnostics and reflash. Requires a subscription and an RP1210C-compliant interface. DOC Classic covers 4th Gen; the owner's 3000PTS generation is unconfirmed. | `FIRMWARE_RESEARCH.md` | Not obtained. Generation unverified. |
| Allison TCM Reflash service | Allison | Calibration lookup by TCM serial, VIN, assembly number or transmission serial. Not an offline blob. | `FIRMWARE_RESEARCH.md` | Licensed service. |
| RP1210 / RP1210C VCI drivers | TMC / adapter vendors | Windows DLL API that NavKal, DOC and similar tools use to talk to an adapter. | Referenced only through Allison's subscription requirement | Windows-centric. Not in repo. |
| OEM calibration containers and signatures | Navistar, Allison | Signed packages, seed/key or authenticated programming. Allison Service Tip 1321 covers 6th-generation authentication. | `ProtocolSpec.md`, `FlashStudioSpec.md` | Formats undocumented here. The repo says not to guess them. |
| "iScan" product | unknown | Unknown | Module names only | Unidentified. |

## 3. Protocols

| Layer | Used for | Implemented in DieselCairn | Gap |
|---|---|---|---|
| J1939 over classic CAN (29-bit, 8-byte) | Engine and TCM data, DM1/DM2, programming leg in NavKal | Frame model, PGN extraction, a few standard decoders (EEC1, EEC2, ET1, LFE1, IC1, AMB), synthetic ETC2 | No TP.CM/TP.DT, address claim, request/response, DM1/DM2 parsing on a live bus, or bitrate confirmation. The RE300 bus rate is unverified. |
| J1708 (9600 8N1, dominant/recessive) | NavKal "Save Request" leg | Timing helper (`J1708Timing`) and software simulator model | No physical adapter. Needs a real-time MCU for idle qualification, priority delay, echo and collision detection. |
| J1587 over J1708 | MID/PID messages | `J1587Message` with checksum, 21-byte limit | No vehicle PID dictionary. The docs say it needs licensed or manual evidence. |
| Adapter serial protocol v1 | App to adapter | COBS + CRC-16/CCITT-FALSE codec in Swift and C++. Types: HELLO, CAPABILITIES, SET_MODE, CAN_RX, CAN_TX, TX_RESULT, BUS_STATUS, ERROR. 115200 baud. | The app's `ConnectionManager.connect` returns a failure on purpose. No serial, USB or BLE transport exists. The codec has no J1708 message types yet, although `AdapterProtocol.md` defines a dual-link record. |
| OEM programming sequences (Navistar, Allison) | Flashing | None. `flash_write_capability` reports live programming as not implemented. | Container formats, security and recovery are undocumented. |
| RP1210 | Third-party tool access to a VCI | None | See section 5. |

## 4. Driver and transport map

| Path | Hardware | macOS driver or API | State |
|---|---|---|---|
| A: STM32 + MCP2515 + USB-UART | STM32F031K6 has no CAN and no USB | A USB-UART bridge shows up as a CDC/VCP serial device (`/dev/cu.usbserial-*`) | Firmware not written. |
| B: Arduino Leonardo + MCP2515 | ATmega32U4 USB-CDC | Built-in CDC-ACM driver (`/dev/cu.usbmodem*`), no vendor kext | Firmware sketch exists. The host serial transport does not. |
| C: FT232H MPSSE + MCP2515 | USB to SPI bridge | Needs libftdi/D2XX style MPSSE access. A VCP-only driver is not enough. | Not started. The old fake loopback was removed. J1708 timing cannot run on a host loop, so it needs a companion MCU. |
| BLE gateway (iOS) | BLE-capable controller | CoreBluetooth | Only specified in `AdapterProtocol.md`. |
| Off-the-shelf scan tools | RP1210 VCIs, generic J1939 USB-CAN adapters | Mostly Windows DLLs. Some adapters expose SLCAN, SocketCAN-style serial or a vendor API. | Goal says "off the shelf scan tools and/or adapters". Nothing in the repo targets one yet. |

## 5. What is tied to the original vendors

This table lists what DieselCairn cannot drop without a replacement. It separates the technical dependency from the licensing one.

| Tie | Where | Kind | Replace or remove |
|---|---|---|---|
| NavKal for ECM programming | `ProtocolSpec.md`, `FlashStudioSpec.md`, `HardwareDesign.md` | Licensed software and credentials | Do not reimplement or bypass. Keep as an external authorized step. Expose its J1708 + J1939 requirement as an adapter capability. |
| Allison DOC / TCM Reflash | `FIRMWARE_RESEARCH.md` | Licensed subscription and authentication | Same as above. DieselCairn reads identity and prepares evidence only. |
| RP1210 dependence of vendor tools | Implied by Allison's interface requirement | Windows API | To use DOC from a Mac, run it in a VM or on a Windows host. DieselCairn's own adapters need an RP1210 shim only if third-party tools must share them. That is optional. |
| Navistar and Allison names, part numbers, serials | `FIRMWARE_RESEARCH.md`, `UserManual.md`, UI strings in `DieselCairnRootView.swift` (for example "ALLISON 3000PTS" banners, line 150 and 165) | Trademark and naming | These are factual references to third-party products and are not an affiliation. Keep factual references. Add a non-affiliation notice. Move vehicle-specific strings into the profile so the UI text is not hard-coded. |
| "iScan" module and target names | `Package.swift` (`iScanCore`, `iScanModels`), 10+ source and test imports | Naming | Rename to `DieselCairnCore` and `DieselCairnModels`. The library product is already called `DieselCairnCore`. |
| Hard-coded vehicle assumptions | `VehicleProfile.swift`, `RE300PGN`/`RE300Parameter` in `VehicleModel.swift`, `transmissionSeries` default | Scope, not licensing | Generalize behind a vehicle-profile abstraction before adding vehicles. |
| NHTSA vPIC | `VINDecoder.swift`, MCP tool | Public API, privacy disclosure | Keep. Already gated by a confirmation dialog. |
| Third-party reference PDFs and generated PDFs | `output/pdf/`, `docs/` | Redistribution | Check redistribution terms of every vendor PDF before they ship. |
| Seller listing data (TCM serial formats, CINs) | `FIRMWARE_RESEARCH.md` | Provenance | Keep marked as format fixtures only. |
| `mcp_can` library | Firmware | LGPL-2.1+ | Fine, but document the license obligations in the firmware README. |
| `.gitignore` excludes `*.png`, `*.pdf`, `*.jpg` globally | repo root | Hygiene | Exceptions for brand and PDFs exist. Keep any captured vendor material out of Git by adding explicit patterns, and keep it in a private location. |

## 6. Findings that affect the port

1. The simulator, decoder, codec and models are portable Swift and already build for macOS and iOS.
2. The host-to-adapter transport is the biggest missing piece. `ConnectionManager.connect` always fails by design.
3. The adapter codec is single-link CAN. The dual-link J1939 + J1708 record in `AdapterProtocol.md` is a design only. The codec and firmware need J1708/J1587 message types before a NavKal-style workflow is representable.
4. The MCP server is large (about 32 KB in one file) and uses its own JSON-RPC handling. It works as a control surface but is a candidate for splitting up.
5. `DieselCairnRootView.swift` is about 57 KB in one file. It is hard to test and to adapt to new vehicles.
6. Documentation is a strength: evidence and "unverified" labeling are consistent. Keep that discipline.
7. Tests exist (23 per `DEVICE_QA.md`) for the codec-adjacent logic, but I did not run them. This session is Linux, and the targets need Apple frameworks.

## 7. Prioritized macOS port plan

Each item names the outcome and what it depends on. P0 means do first.

### P0: Foundations

1. **Identify the "iScan" stock product** and decide the reverse-engineering scope. Without this, "decompile stock software" has no input. Needs an answer from the owner (section 8).
2. **Rename `iScan*` targets and modules to `DieselCairn*`** and update `Package.swift`, imports and tests. Mechanical and low risk. Run `swift build` and the test suite on a Mac afterward.
3. **Add a non-affiliation notice and vendor-name audit** (README, About screen, docs). List which strings are factual references and which are branding.
4. **Add a private evidence area** (outside Git, with ignore rules) for any vendor installers, captures or Ghidra projects, and document hashes and sources in a manifest. This protects against committing licensed material, which `master_prompt.md` already forbids.

### P1: Make the live path real (read-only first)

5. **Host serial transport for Path B** (Leonardo): a `SerialAdapterTransport` over IOKit/POSIX `/dev/cu.usbmodem*` that feeds `AdapterFrameCodec.decodeStream`, handles HELLO/CAPABILITIES, and keeps listen-only. Hand it to `ConnectionManager` and show source as Live only after a verified HELLO.
6. **Transport protocol abstraction** (`AdapterTransport`) so STM32, FT232H, BLE and third-party adapters plug in without UI changes.
7. **Bench validation of Path B** on an isolated, current-limited bench: bit timing, framing, error cases. This produces the first real evidence and a capture fixture.
8. **J1939 completeness:** TP.CM/TP.DT reassembly, address claim, request PGN, DM1/DM2 parsing, with fixtures from simulator and later from captures.

### P2: Dual-link and off-the-shelf adapters

9. **Extend adapter protocol v1 to v2** with a `network` field and J1587/J1708 events, as `AdapterProtocol.md` specifies. Update Swift codec, firmware, tests, and keep v1 compatibility.
10. **J1708 adapter firmware** (real-time idle qualification, priority delay, echo and collision handling) on a separate MCU. Do not attempt it from the host.
11. **Third-party adapter support** to meet the "off-the-shelf" goal: pick one or two common adapters that expose a documented serial or SLCAN-like interface and write transports for them. RP1210 shim is optional and only worth it if sharing adapters with vendor tools matters.
12. **Path C (FT232H) transport**, with the J1708 companion MCU, and **Path A (STM32)** firmware, after Path B is proven.
13. **BLE gateway** for iOS with CoreBluetooth.

### P3: Programming workflows

14. **Document what the authorized tools do on the wire** by capturing their traffic on a bench with a licensed copy, if the owner has one. Do not publish keys or signed material. This is the legitimate part of the RE effort: observe protocol behavior from tools the owner is licensed to use.
15. **Flash Studio executable plans** only for an exact, verified target, as `FlashStudioSpec.md` requires. Until then it stays project-only.
16. **Sixth-range evidence collector** stays an evidence workflow, not a write.

### P4: Code health and release

17. Split `DieselCairnRootView.swift` and `MCP/main.swift` into feature files with tests.
18. Add a CI job that runs `swift build` and `swift test` on macOS runners. The only workflow today publishes docs.
19. Complete the unchecked MacBook and iPhone QA in `DEVICE_QA.md`.
20. Generalize vehicle profiles beyond the RE300/PB305, then add other vehicles.

## 8. Open questions for the owner

1. **What is the "iScan" stock software?** A scan-tool app (which vendor and version)? A specific desktop application, an iOS app, an adapter firmware? Where do the binaries live? The Mac has `~/ghidra_projects` and `~/.ghidra_mcp` folders, but this session was not given access to them. If those hold the iScan analysis, grant folder access and I will fold the findings into this doc.
2. Which **off-the-shelf scan tools or adapters** should DieselCairn work with first (make and model)? That decides the P2 transport work.
3. Do you hold **licensed copies of NavKal or Allison DOC** that could be observed on a bench for P3 item 14?
4. Is the **legal basis for reverse engineering** the stock "iScan" software settled (license terms, interoperability exemption)? The plan assumes DieselCairn will be clean-room in its own code and keep vendor material out of Git.
5. The repo's convention is feature branches named `codex/<topic>`. This PR uses `claude/...`. Tell me if you want it renamed.

## 9. What this survey did not check

- No code was compiled or run. The environment is Linux without Xcode.
- No vendor installer, driver, or binary was inspected, because none is in the repo.
- Claims about third-party tools (NavKal, DOC, RP1210) come from the repo's own research notes, which cite public bulletins. I did not re-verify them online.
