# Open Diagnostic and Flash Ecosystem — Architecture and Phased Roadmap

**Status:** draft, 2026-12-07. Written by the orchestrator after the delegated "Design open ecosystem" sessions failed (provider rate limit, then guessed URLs and a search quota error).
**Reference vehicles:** 2009 International RE300 / IC Bus PB305, MaxxForce DT (J1939 + J1587/J1708), Allison MD3060 (WTEC III, J1939).
**Scope:** an owner-operated, offline-first alternative to the practical functions of Allison DOC and Navistar OEM tools (ServiceMaxx, NavKal, TCM Reflash), designed for J1939/J1708 heavy-duty vehicles generally.

This document sets direction and sequencing. It does not restate the implementation specs; those live in [docs/specs/](specs/) and are cross-referenced in §14.

---

## 1. Evidence rules used here

| Tag | Meaning |
|---|---|
| STANDARD | Public, well-established protocol behaviour (SAE J1939 family, J1587/J1708, ISO 15765, ISO 14229). Stated from general knowledge of the standards; the standards text itself was **not** fetched for this draft because SAE and ISO pages are paywalled or block automated access. |
| FETCHED | A URL in §15 that returned HTTP 200 on 2026-12-07 when checked with `curl`. This confirms the page exists, not that every claim here is on it. |
| REPO | Already stated in this repository's specs or code. |
| HYPOTHESIS | A design choice or a vendor behaviour that has not been observed. |
| UNKNOWN | Not established. Must be resolved by capture or documentation before it is built on. |

Anything about OEM tool internals (USB-NR protocol, NavKal write sequences, calibration container formats, seed/key) is HYPOTHESIS or UNKNOWN. [Spec 04 §1](specs/04-flash-programming-transport.md) records the same boundary and its string search of the TCM Reflash installer found no protocol identifiers.

## 2. Goals and non-goals

**Goals**
1. A mechanic or owner can read codes, live data, freeze frames, and identification from these buses without a vendor subscription.
2. Diagnostics work offline, on a laptop or phone, in a shop or on the side of a road.
3. Every capability beyond read-only is gated by evidence of its safety, and every write is reversible or bench-proven first.
4. The data model and plugin boundary are open, so other people can add vehicles, adapters and report formats.

**Non-goals**
- Defeating emissions controls, anti-theft or immobiliser functions, odometer or hour-meter values, or access controls on other people's equipment.
- Circumventing authentication to modules the user does not own or is not authorised to service.
- Redistributing vendor installers, firmware or calibration files. The archive is a private evidence store for the owner (see [archive/README.md](../archive/README.md)).
- Replacing OEM warranty or safety-recall processes.

## 3. Why arbitrary ECU flashing is dangerous

The case for a staged ladder (§8) rests on these specific hazards:

1. **Bricking.** Reflashing interrupted by power loss, a bus error or a wrong block leaves a module in bootloader or dead. Heavy-duty ECMs and TCMs often have no recovery path short of bench programming or replacement.
2. **Wrong calibration for the hardware.** Calibrations are bound to hardware revision, engine family and, for transmissions, axle ratio, tyre size and output-speed limits. A calibration that is valid for another unit can cause shift or torque behaviour the driveline was not designed for.
3. **Safety coupling.** ECM, TCM, ABS and instrument cluster exchange messages. A pairing mismatch can trigger limp mode, wrong speed signals or lost retarder and brake coordination. The vehicle is a school-bus-class platform, so failure consequences are higher.
4. **Integrity data.** Checksums, CINs/serials and, where present, signatures are tied to the image. A hand-edited image can pass a naive length check and still be rejected, or worse, accepted and misbehave.
5. **Regulatory exposure.** Changes to emissions-relevant calibration are tampering under the Clean Air Act (see §11).
6. **No ground truth.** Without a captured, known-good stock image there is nothing to roll back to.

Therefore: no write until a verified stock backup exists, a dry run has passed on a simulator or bench unit, the target and image identity match, and power and bus conditions are within limits. This is the safe-write framework in [Spec 04 §3](specs/04-flash-programming-transport.md).

## 4. Architecture

```text
┌─ Apps: DieselCairn (macOS/iOS), CLI, headless fleet agent ───────────────┐
│  Diagnostics UI · Parameter editor · Flash Studio · Reports · Fleet sync │
└───────────────┬──────────────────────────────────────────────────────────┘
                │  open local API (Swift package + JSON-RPC/HTTP on localhost)
┌───────────────▼──────────────────────────────────────────────────────────┐
│ Vehicle model: profiles, SPN/PID/DTC databases, parameter definitions    │
├──────────────────────────────────────────────────────────────────────────┤
│ Diagnostic services: DM1/DM2/DM3/DM11, freeze frame, J1587 PIDs, UDS     │
├──────────────────────────────────────────────────────────────────────────┤
│ Safe-write framework: backup → gates → write → verify → rollback → log   │
├──────────────────────────────────────────────────────────────────────────┤
│ Transport: J1939-21 (TP/BAM/RTS-CTS), J1708/J1587, ISO-TP (15765-2)      │
├──────────────────────────────────────────────────────────────────────────┤
│ Adapter abstraction: RP1210 (VM bridge) · SocketCAN · serial · simulator │
└──────────────────────────────────────────────────────────────────────────┘
```

**Design rules**
- **Read-only by construction.** The default build exposes no write path. Write capability is a separate module that must be enabled and carries its own tests.
- **Capability-driven adapter selection.** The app asks an adapter what it can do (J1939 at 250/500 kbps, J1708, CAN FD, ISO-TP) rather than assuming. See [Spec 05](specs/05-dongle-driver-layer.md).
- **Evidence-tagged data.** Every parameter, DTC description and procedure carries its provenance so users can see what is standard, what is observed, and what is a hypothesis.
- **Offline-first.** All databases ship with the app. Network features (sync, remote help) are opt-in and degrade to nothing.
- **Operation log.** Every session produces an immutable, hashed log of frames, actions and operator identity ([Spec 04 §4](specs/04-flash-programming-transport.md)). This doubles as evidence preservation.

## 5. Hardware and protocol layers

| Layer | Need for the reference bus | Notes |
|---|---|---|
| J1939 CAN 250 kbps (11/29-bit, extended ID) | Required. 2009 MaxxForce DT and Allison use J1939 at 250 kbps. | STANDARD. Some later engines run 500 kbps; the app must detect, not assume. |
| J1708/J1587 (RS-485 differential, 9600 baud) | Required for legacy ECM/ABS/cluster data and J1587 PIDs. | STANDARD. Needs a dedicated J1708 interface; most CAN dongles do not provide it. |
| J1939-21 transport (BAM, RTS/CTS) | Required for multi-frame DM1/DM2, identification and calibration IDs. | STANDARD. REPO has `J1939BAMReassembler`. |
| J1939-73 diagnostics (DM1, DM2, DM3, DM11, DM13, DM14/DM15 memory access) | Required for read; memory access is a write-adjacent risk. | STANDARD for the messages; per-ECU support is UNKNOWN until observed. |
| J1939-81 network management (address claim) | Required to claim an address without clashing. | STANDARD. REPO has `J1939Discovery`. |
| J1939-22 (CAN FD) | Not needed for the reference bus. Design the frame types so FD can be added. | Justified only for newer vehicles; defer. |
| ISO 15765-2 (ISO-TP) | Needed only where a module speaks UDS over CAN. | Pre-2010 heavy-duty modules mostly do not. |
| ISO 14229 UDS | Plan the abstraction; do not assume the reference ECUs implement it. | UNKNOWN for MaxxForce DT ECM and Allison TCM. |
| DoIP (ISO 13400) | Not justified now. Revisit for vehicles with Ethernet diagnostics. | |

**Adapter options**
- **RP1210 devices (NEXIQ USB-Link, Noregon DLA+ and similar):** vendor Windows drivers. Reach them from macOS through the Windows VM bridge described in [Spec 05 §5](specs/05-dongle-driver-layer.md). Whether the reference tools require a specific interface is UNKNOWN.
- **SocketCAN-class hardware** on Linux hosts (and a Linux bench box): the kernel exposes J1939 directly; see the kernel documentation in §15.
- **A custom open adapter** (CAN + J1708 front end, USB or Bluetooth): the long-term way to avoid dependence on vendor drivers. Spec 05 §3.3 covers requirements.
- **Simulator** ([docs/SIMULATOR.md](SIMULATOR.md)): required before any hardware write path exists.

## 6. Open-source building blocks

All URLs below were fetched with HTTP 200 (§15). Licences were **not** reviewed; check each before linking or redistributing.

| Need | Candidate | Use |
|---|---|---|
| Linux CAN stack and tools | linux-can/can-utils; kernel SocketCAN and J1939 docs | `candump`, `cansend`, `j1939` utilities, kernel J1939 sockets for a Linux bench host |
| ISO-TP | hartkopp/can-isotp | Reference for ISO 15765-2 framing |
| Python scripting and bus abstraction | hardbyte/python-can; juergenH87/python-can-j1939 | Bench tools, capture parsing, quick prototypes |
| CAN log analysis GUI | collin80/SavvyCAN | Reverse-engineering captures |
| ODX/PDX and UDS databases | mercedes-benz/odxtools | Format reference where ODX data exists |
| DBC examples | commaai/opendbc | Examples of signal databases (automotive, not heavy-duty) |
| J1587 parsing | ainfosec/pretty_j1587 (listed in [docs/wiki/references.md](wiki/references.md), not re-fetched here) | PID decoding reference |

None of these include a heavy-duty OEM flash implementation. The SPN/FMI descriptions and proprietary PGNs still have to come from licensed documents or observation (§12).

## 7. Standards references

Cited by number and title; links are not given where the publisher blocks automated access.

- SAE J1939 family: J1939-21 (data link), -71 (application), -73 (diagnostics), -81 (network management), -22 (CAN FD). SAE catalogue pages for J1939 and J1939-81 were fetched (§15).
- SAE J1708 and J1587 (serial data link and message format for heavy-duty vehicles).
- ISO 11898 (CAN), ISO 15765-2 (ISO-TP), ISO 14229 (UDS), ISO 13400 (DoIP). ISO pages returned HTTP 403 and were not verified.
- TMC RP1210 (Windows API for vehicle network adapters). rp1210.com was fetched (§15).
- UN Regulations No. 155 (cybersecurity) and No. 156 (software updates), and ISO/SAE 21434. UNECE and ISO pages returned HTTP 403; cited by number only.

## 8. Capability ladder

Each rung needs its acceptance gate before the next is built or exposed.

| Rung | Capability | Gate to proceed |
|---|---|---|
| 0 | Simulator and log replay | Frame round trips pass; DM1/DM2 and BAM tests pass (repo test suite) |
| 1 | **Read-only diagnostics:** identification, DM1/DM2, freeze frame, live SPN/PID | Verified against a real reference vehicle and, where possible, against the OEM tool's own readout |
| 2 | **Parameter identification:** read parameters, label them with evidence class, never write | Each parameter traced to a document or capture; unknowns stay unknown |
| 3 | **Backup and verify:** capture stock calibration/parameter images with hashes | Round-trip read matches twice; stored encrypted and immutable ([Spec 07 §8](specs/07-custom-tuning-create-and-flash.md)) |
| 4 | **Controlled parameter write** (non-emissions, reversible, e.g. transmission range parameters) | Bench-proven on a donor unit; rollback proven; authorisation evidence recorded |
| 5 | **Signed, controlled flashing** of whole images | Container format and any signature or seed/key mechanism established by documentation or authorised capture; bootloader recovery path known |
| 6 | **Calibration features** (create/edit tunes) | Only non-emissions parameters; validation rules and diff view in Spec 07; no emissions-related edits ever |

The sixth-range request on this bus sits at rung 4 in the best case, and may be satisfied by a service path (SIL 19-TR-08, third-party reflash, donor TCM) without any DieselCairn write at all. See [docs/wiki/research/sixth-range-and-pairing.md](wiki/research/sixth-range-and-pairing.md) and Spec 07-sixth-range.

## 9. Security and anti-lock concerns

- **Authentication on modules.** Many modules use seed/key or signed images. DieselCairn must not guess or brute-force keys, and does not ship extracted vendor keys. If a mechanism cannot be used with documentation or the owner's own licensed tool, the capability stays out of scope or is delivered as "prepare package for the licensed tool".
- **Immobiliser and theft deterrents.** Out of scope; no feature touches them.
- **Tool security.** The write module requires an explicit unlock, an operator identity, and a typed confirmation of vehicle identity before every write. Logs are tamper-evident (hash chain).
- **Supply chain.** Plugins that talk to adapters or modules are signed; the host refuses unsigned write-capable plugins. This follows the safety-gate and authorisation-evidence models already in `OEMPluginContracts`.
- **Privacy.** VINs and fleet data are stored locally by default; any sync is opt-in and encrypted.

## 10. Open APIs and plugin model

- **Local API** for: adapter discovery, session open/close, frame send/receive, diagnostic reads, operation-log retrieval. Stable JSON schema, versioned.
- **Vehicle profile format** (shared schema in the [platform roadmap §4](PLATFORM_EXPANSION_ROADMAP.md)): module list, bus config, parameter definitions with evidence class, procedures, safety gates.
- **Plugin contracts** for OEM-specific adapters and procedures (REPO: `OEMPluginContracts`). A plugin declares capabilities and the safety gates it requires; the host enforces them.
- **Export formats:** plain JSON/CSV for DTCs, live data and reports; `.dctune` packages for tunes ([Spec 07 §6](specs/07-custom-tuning-create-and-flash.md)).

## 11. Legal and interoperability safeguards

These are product rules, not legal advice. Have counsel review before any commercial release.

1. **Emissions.** Clean Air Act section 203 prohibits tampering with and defeat devices for emissions controls (42 U.S.C. 7522). The tune editor must refuse emissions-related parameters (EGR, DPF/aftertreatment, NOx, injection quantity/timing affecting emissions) and the app must not offer any way around them. Diagnosis and repair of emissions systems is allowed and is the purpose of [Spec 06](specs/06-emissions-system-diagnosis-repair.md). Statute and rules: 42 U.S.C. 7522, 42 U.S.C. 7524 (civil penalties) and 40 CFR Part 85 Subpart R, all fetched in §15.
2. **Circumvention law.** 17 U.S.C. 1201 restricts circumventing access controls on copyrighted software; the Copyright Office runs triennial exemptions, including for vehicle diagnosis, repair and modification. Whether a particular DieselCairn feature falls inside a current exemption has not been analysed. Pages fetched in §15. Treat any feature that touches an access control as needing a written legal review first.
3. **No redistribution.** The archive of vendor installers and documents stays private to the owner. DieselCairn does not host, bundle or link to circumvention material.
4. **Own-equipment rule.** Write features require the user to assert ownership or authorisation for the vehicle; this is stored in the operation log.
5. **Licence hygiene.** Record the licence of every open-source dependency and every data source before it ships.
6. **Safety-critical disclaimer.** The tool provides information and procedures; it does not certify a vehicle as roadworthy or compliant.

## 12. Data sources and what is not available

Available now (REPO / archive): Allison service and troubleshooting manuals, SIL 19-TR-08 Rev D, NHTSA TSBs, Navistar MSI documents, MaxxForce DT engine docs, the Allison DOC user documentation and installers (private archive). Not available and therefore UNKNOWN: Allison TCM container format and any signing, NavKal write sequences, proprietary J1939 PGNs for ECM/TCM pairing, MaxxForce ECM calibration format. [archive/GAPS.md](../archive/GAPS.md) tracks these. Closing them needs either documentation the owner is licensed to use or authorised captures through the Windows VM and a NEXIQ-class adapter, both of which are still pending.

## 13. Business model

Principle: the diagnostic and safety-critical core is open; money comes from services, not from locking users in.

| Layer | Licence / price | Rationale |
|---|---|---|
| Core protocol stack, vehicle model, read-only diagnostics | Open source (licence to be chosen, see §17) | Trust, contribution, auditability |
| Flash/write modules and signed plugin host | Open source code; paid support and certified bench kits optional | Safety-critical code should be inspectable |
| Curated, verified vehicle data packs (profiles, procedures, test vectors) | One-time purchase or sponsorship, no recurring requirement to keep using what was bought | Matches the owner directive in GAPS.md: no dependence on recurring OEM-style subscriptions |
| Fleet features: sync, dashboards, remote help | Optional hosted tier with self-host option | Offline operation is never degraded |
| Hardware (open adapter) | At cost plus margin | Removes vendor-driver dependency |

## 14. Requirements matrix

| ID | Requirement | Priority | Source / spec | Verified by |
|---|---|---|---|---|
| R1 | Read DM1/DM2 over J1939 incl. multi-frame BAM | Must | Spec 02, Spec 06 | Unit tests, reference bus |
| R2 | J1587 PID read over J1708 | Must | Spec 02 | Bench with J1708 interface |
| R3 | Component identification (ECM, TCM, ABS, IPC) | Must | Spec 01 | Reference bus |
| R4 | Adapter abstraction with capability discovery | Must | Spec 05 | Simulator + one real adapter |
| R5 | Offline operation with local databases | Must | This doc §4 | Airplane-mode test |
| R6 | Operation log, hash-chained | Must | Spec 04 §4 | Tamper test |
| R7 | Stock backup before any write | Must | Spec 04 §3, Spec 07 §8 | Backup/restore test |
| R8 | Write gates: identity match, power, bus state, authorisation | Must | Spec 04 §3.1 | Gate unit tests |
| R9 | Simulator and dry-run for all writes | Must | Spec 04 §5 | CI |
| R10 | Sixth-range service path support (procedure, evidence, request packet) | Should | Spec 03, Spec 07-sixth-range | Doc review |
| R11 | Emissions diagnosis and parked regen workflow | Should | Spec 06 | Reference vehicle |
| R12 | Tune editor, non-emissions only, with diff and rollback | Could | Spec 07 | Bench unit |
| R13 | Refuse emissions-related edits | Must (if R12 built) | §11 | Validation tests |
| R14 | Fleet profile sync and reports | Could | §13 | Pilot |
| R15 | Remote/workshop session sharing (read-only by default) | Could | §10 | Pilot |
| R16 | CAN FD / J1939-22 / DoIP | Won't now | §5 | Revisit |

## 15. Verified reference URLs (HTTP 200 on 2026-12-07)

- https://github.com/linux-can/can-utils
- https://github.com/hartkopp/can-isotp
- https://github.com/hardbyte/python-can and https://python-can.readthedocs.io
- https://github.com/juergenH87/python-can-j1939
- https://github.com/collin80/SavvyCAN
- https://github.com/mercedes-benz/odxtools
- https://github.com/commaai/opendbc
- https://www.kernel.org/doc/html/latest/networking/can.html and https://www.kernel.org/doc/html/latest/networking/j1939.html
- https://www.sae.org/standards/content/j1939/ and https://www.sae.org/standards/content/j1939-81_202205/
- https://www.rp1210.com
- https://www.law.cornell.edu/uscode/text/42/7522 and https://www.law.cornell.edu/uscode/text/42/7524
- https://www.law.cornell.edu/cfr/text/40/part-85/subpart-R
- https://www.law.cornell.edu/uscode/text/17/1201, https://www.copyright.gov/1201/ and https://www.copyright.gov/1201/2024/

URLs that returned 404 or 403 are intentionally omitted. "Verified" here means the page loaded; the content was not read line by line for this draft.

## 16. Phased roadmap

| Phase | Deliverable | Exit criteria |
|---|---|---|
| **P0 — Foundation (largely done)** | Simulator, J1939 frame/BAM/discovery code, J1587 model, document library, plugin contracts, 82 passing tests | Tests green; specs 01–07 reviewed |
| **P1 — MVP: read-only diagnostics** | macOS/iOS app reading DM1/DM2, identification, live data on the reference bus via a supported adapter; offline databases; operation log; report export | Matches OEM tool readout on the reference bus; no write code present |
| **P2 — Evidence and parameters** | Windows VM set up; authorised RP1210 captures; parameter map for the reference ECM/TCM with evidence classes; closes the GAPS.md RE items or records them as unobtainable | Each parameter traced; unknowns listed |
| **P3 — Backup and bench** | Backup/restore, bench TCM/J1939 simulator, safe-write framework with rollback tested on a donor unit | Round-trip and rollback proven on bench, no road vehicle involved |
| **P4 — Controlled writes** | Reversible non-emissions parameter writes (starting with the transmission range question if a licensed route exists) | Gate unit tests, bench proof, legal review done |
| **P5 — Tune editor and fleet** | Spec 07 editor with refusal of emissions edits; fleet sync; workshop sharing | Pilot with a small number of vehicles |

## 17. Decision points

1. **Open-source licence** for core and write modules (permissive vs copyleft; interplay with any GPL CAN tools).
2. **Adapter strategy:** commit to RP1210 via VM bridge only, or fund the custom open adapter in P2/P3.
3. **Whether the reference tools need a specific adapter** (UNKNOWN until captured).
4. **Legal review** of the 17 U.S.C. 1201 position before P4 and of the business model before charging for anything.
5. **Sixth-range route:** pursue the Allison service path (SIL 19-TR-08 with an OEM approval letter), a third-party reflash, a donor TCM, or reverse-engineering the container. Ordered by risk: service path, donor, third party, own write.
6. **Scope of tuning:** confirm tuning is limited to non-emissions parameters, and decide how that boundary is enforced in the editor.

## 18. Validation plan

1. **Unit and replay tests:** frame encoding, BAM reassembly, DM1/DM2 parsing, J1587 decoding, gate logic. Run in CI.
2. **Simulator tests:** all write flows run against the simulator including injected faults (bus drop, power loss, checksum failure) and must roll back.
3. **Reference-bus comparison:** read identification and DTCs with DieselCairn and with the OEM tool on the same vehicle; differences are bugs or documented gaps.
4. **Bench unit tests:** donor TCM/ECM on a bench harness; backup, write, verify, rollback, repeated.
5. **Evidence checks:** every parameter and procedure has a source or is tagged HYPOTHESIS/UNKNOWN; a script lints for untagged claims.
6. **Legal and safety review gates** at P4 and before any public release.
7. **Evidence preservation:** capture files and logs are hashed and stored in the archive with manifests, so results can be reproduced.

## 19. Cross-references

[Spec 01 discovery](specs/01-module-discovery.md) · [02 diagnostics and parameters](specs/02-diagnostics-dtc-parameters.md) · [03 TCM/ECM pairing and sixth range](specs/03-tcm-ecm-pairing-sixth-range.md) · [04 flash transport and safe-write](specs/04-flash-programming-transport.md) · [05 dongle/driver layer](specs/05-dongle-driver-layer.md) · [06 emissions diagnosis and repair](specs/06-emissions-system-diagnosis-repair.md) · [07 tuning](specs/07-custom-tuning-create-and-flash.md) · [Platform expansion roadmap](PLATFORM_EXPANSION_ROADMAP.md) · [Hardware guide](HARDWARE_BUILD_AND_BUY_GUIDE.md)
