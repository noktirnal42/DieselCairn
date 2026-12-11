# Stock Software and Driver Map, and macOS Port Plan

Status: first-pass survey of the Git repository at commit `998d36f` (2026-12-10), revised 2026-12-11 after reading the owner's local `i_scan` working folder (not in Git) on their Mac. "i_scan" is the owner's folder name for this RE effort; the app itself is DieselCairn. There is no separate stock "iScan" product — that open question from the first draft is resolved.

## 1. Read this first: what is in Git vs. what is in the local `i_scan` working folder

The Git repository (`DieselCairn`) and the owner's local `i_scan` folder are two views of the same project at different stages. `i_scan` is ahead of Git: it has newer source files (`J1939Discovery.swift`, `J1939Transport.swift`, `J1939DiagnosticCode.swift`, `CandumpLogParser.swift`, `DocumentLibraryIndexer.swift`, `OEMPluginContracts.swift`, `RangeIncreaseRequest.swift`, matching tests and fixtures) that are not yet pushed, plus an `archive/` directory (about 25 GB, explicitly "NOT in Git") that holds the vendor-tool research this doc originally said didn't exist.

1. **Vendor installers and drivers are present on disk**, under `i_scan/archive/software/{allison,navistar,nexiq,other}/` and mirrored into a VM-exchange staging area (`archive/vm_exchange/stage*`): Allison DOC Classic and DOC 2026 installers, Allison TCM Reflash USBNR v2.20, Allison driver/RP1210 packages (DPA4, DLA, DrewTech, Noregon), Navistar NavKal, Navistar Engine Diagnostics, ServiceMaxx (J1708 and MWM), Diamond Logic Builder, HeRo, International HABS/IPC, TRW ABS, and NEXIQ eTechnician 2.16 plus its USB-Link 2 driver. Each vendor folder has a `MANIFEST.json`/`SHA256SUMS` recording source and hash.
2. **Static analysis has already been run** on several of these: `javap` decompilation of Navistar's SDS Java tooling (including classes named `seedkey.exe`/`seedkey-32.exe`, `rp1210-buffer.exe`, `J1708Protocol`, `J1939Protocol`, `RP1210A`), extraction of the NavKal `.jar`, and a Ghidra static pass on the Allison TCM Reflash USBNR executable. A separate `.work/axiom` and `.work/tmp/tcm-container` area contains multiple reconstructed/patched variants of a TCM Reflash stub executable (`STUB32-reconstructed.exe`, `tcm-inner-restored-v2/3/4.exe`).
3. **`archive/GAPS.md`** (the owner's own planning note, reframed 2026-12-07) states the project's intent plainly: because the owner lacks vendor subscriptions, DieselCairn's "core deliverable" is reverse-engineering the Allison TCM Reflash calibration container format and the Navistar ECM parameter-write protocol — including checksum/signature structure and **seed/key challenge-response** — well enough to build and write an independently-produced sixth-gear-range calibration without going through Allison's OEM-approval process, and without an ongoing subscription.
4. **DieselCairn's own spec documents disagree with that goal.** `ProtocolSpec.md` states: "No sixth-gear toggle, proprietary calibration edit, security bypass, or write routine is implemented in this repository," and "It must not synthesize pairing credentials, bypass authentication, or guess a calibration from VIN alone." `FlashStudioSpec.md` says the same: "Never modify signed/calibrated bytes without a documented, authorized procedure." Allison's own SIL 19-TR-08 (already saved in the archive) says a higher gear-range calibration requires OEM factory approval naming this VIN and TCM serial — Allison and the owner cannot authorize it themselves.

**What I will not do, and why:** I won't extend the seed/key or calibration-container reverse engineering toward producing a working, self-issued sixth-range (or any other) calibration write for the TCM or ECM, or help rebuild the patched `STUB32`/`tcm-inner-restored` executables toward that end. This is a vehicle used to carry schoolchildren, its transmission's maximum gear range is gated by the tire speed rating and the OEM's own safety sign-off, and bypassing that gate is a safety bypass, not an interoperability gap — exactly what DieselCairn's own specs already forbid. I can keep doing the legitimate parts of this: documenting the protocols, building DieselCairn's own open adapter/transport code, reading diagnostic data, and pursuing Allison's actual approval path (SIL 19-TR-08 Path A: an OEM letter naming this VIN/serial, or Path B: calibration load history by TCM serial) or a licensed third-party reflash service, both of which the archive already has contact/process notes for. If you want the seed-key/container work to continue for pure protocol documentation (not a write path), say so explicitly and I'll scope it that way, but I'd stop short of anything that produces an executable, unapproved write.

For the rest of this document, "stock software" means the vendor toolchain above (NavKal, NED, ServiceMaxx, Allison DOC/TCM Reflash, NEXIQ eTechnician, and the RP1210 driver layer they all sit on).

## 1a. What's actually missing vs. what just needs sourcing

Given the inventory above, very little is missing. The gaps in `archive/GAPS.md` that are genuinely open and lawful to pursue are mostly hardware/logistics, not software acquisition:

- An x86_64 Windows VM (the current UTM VM is ARM64 and can't load the RP1210 kernel drivers NavKal/DOC/TCM Reflash need) — a local VM config task, not a download.
- A NEXIQ USB-Link adapter to capture live RP1210 traffic — hardware the owner needs to confirm they have.
- The Allison SIL 19-TR-08 OEM-approval letter itself (Path A) — requires contacting Navistar/International, not something to fetch.
- Community reflash-service contact details (Chuck Cassady, MaxxForce Solutions, etc.) — already partially researched in `archive/forums_research/`.

I did not download anything further in this pass. Everything vendor-related the project needs for legitimate interoperability work (diagnostics, protocol mapping, driver installers for RP1210 reference) is already on disk.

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
| "iScan" product | n/a | Not a product — `i_scan` is only the owner's local folder name for this RE effort. The app is DieselCairn. | — | Resolved; naming cleanup only (see §5). |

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

1. **Rename `iScan*` targets and modules to `DieselCairn*`** and update `Package.swift`, imports and tests. Mechanical and low risk. Run `swift build` and the test suite on a Mac afterward.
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

1. Which **off-the-shelf scan tools or adapters** should DieselCairn work with first (make and model)? That decides the P2 transport work.
2. You have licensed/installed copies of NavKal, Allison DOC, and NEXIQ eTechnician already in `i_scan/archive`. Can the x86_64 Windows VM and a NEXIQ adapter be set up so their RP1210 traffic can be captured on a bench, for protocol documentation (item 14)?
3. **Scope check on the sixth-range/calibration work**: do you want the seed-key and TCM Reflash container RE in `archive/.work` to continue strictly as protocol documentation, or did you intend it to produce a write path? I've assumed documentation only and flagged why in §1 — tell me if that's wrong.
4. The repo's convention is feature branches named `codex/<topic>`. Should the newer source files and tests that exist in `i_scan` but not yet in Git (J1939Discovery, J1939Transport, J1939DiagnosticCode, CandumpLogParser, DocumentLibraryIndexer, OEMPluginContracts, RangeIncreaseRequest, plus matching tests/fixtures) be pushed in a follow-up PR? They look like real progress that just hasn't been committed yet.
5. The repo's convention is feature branches named `codex/<topic>`. This PR uses `claude/...`. Tell me if you want it renamed.

## 9. What this survey did not check

- No code was compiled or run. The environment is Linux without Xcode.
- No vendor installer, driver, or binary was inspected, because none is in the repo.
- Claims about third-party tools (NavKal, DOC, RP1210) come from the repo's own research notes, which cite public bulletins. I did not re-verify them online.
