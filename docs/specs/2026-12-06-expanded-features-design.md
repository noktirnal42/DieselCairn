# DieselCairn expanded feature design: sixth-range unlock, ECM/TCM pairing, and beyond-factory features

Status: DRAFT for owner approval. Written 2026-12-06 by the orchestrator session. Statements marked **[VERIFY]** are hypotheses until confirmed by RE of the factory software (Allison DOC / TCM Reflash, Navistar ServiceMaxx / NavKal / Diamond Logic Builder, NEXIQ eTechnician), official documents, or bench evidence. Evidence IDs and file hashes live in `archive/` manifests (not in Git).

## 1. Intent

DieselCairn is the owner's open-source, native macOS/iOS replacement for the factory toolchain for a 2009 International RE300 / PB305 (MaxxForce DT, Allison MD3060). No accounts, DRM, per-feature fees or lockouts. It reimplements factory capabilities independently (no copied proprietary code, no redistributed licensed data) and then goes beyond them.

Flashing, calibration transfer, configuration backup/restore, module pairing, and lawful supported configuration/performance changes are **core product capabilities**. Target-specific identity, file-compatibility, stable-power, backup/recovery, bench-validation and post-write verification are engineering safety gates on every write; they are not reasons to omit the feature.

## 2. New headline features

### 2.1 Sixth-range (6th gear) enablement for the MD3060
Goal: enable the Allison MD3060 6th range on this bus using the same mechanism Allison's own tools use, with a guided, verified, reversible workflow.
- Background **[VERIFY]**: MD3060 hardware is 6-speed; max range is a TCM calibration/feature setting; Allison TCM Reflash/DOC writes calibration; SIL 19-TR-08 Rev D cites OEM approval/hardware dependencies; tire/axle ratio and speed-sensor data affect eligibility.
- Workflow: (1) read tag/TCM identity, serial, calibration ID, current max range, ratios, output speed, tire/axle data; (2) read and archive original TCM calibration (backup); (3) pick the calibration/profile that matches the exact target (from owner-licensed Allison package or an independently generated profile if the format is understood); (4) compatibility + checksum/signature report; (5) bench/simulator dry run; (6) stable-power gate, flash, verify, post-write identity/fault scan; (7) road-test checklist with live gear/slip/temp logging; (8) one-tap restore of the original calibration.
- RE tasks: DOC and TCM Reflash flows, reflash container format, calibration parameter map (max range, shift tables, ratios), authentication/seed-key (if any), J1939/J1587 programming transport, USB-NR hardware dependency.

### 2.2 Engine/transmission ECM-TCM pairing
Goal: when an ECM or TCM is replaced, re-flashed, or swapped, bring the pair back into a consistent, communicating, verified configuration without dealer tools.
- Background **[VERIFY]**: TCM/ECM exchange torque/speed requests over J1939 (TSC1, ETC1/2, EEC1, EEC2), TCM configures engine-type/max torque/retarder options, VIN/serial/security data may be bound; MaxxForce DT ECM EGES parameters and TCM I/O-function settings need to match.
- Capabilities: inventory of every module's VIN/serial/calibration ID/source address; pairing wizard (read both, compare, show mismatches, write TCM engine-type/option set, ECM transmission-type parameter, clear/learn adaptive values); verify torque-management handshake live; export a "pairing report" attached to the vehicle record.
- RE tasks: ServiceMaxx/NavKal parameter lists and programming routines, Allison DOC "TCM configuration/replacement" flows, J1939 DM and proprietary PGNs seen in captures, any seed/key or VIN-binding logic.

### 2.3 Module configuration backup/restore ("Vehicle Passport")
Read and archive every reachable module's identity, calibration IDs, programmable parameters and (where supported) full images; diff over time; restore.

## 3. Brainstormed features beyond factory software

Diagnostics and service
1. **Unified live data**: J1708/J1587 and J1939 side by side, with a mapped parameter database (SPN/FMI, PID/SID) from SAE docs and RE findings; gauges, graphs, min/max, derived values.
2. **DTC intelligence**: history, first/last seen, occurrence counts, freeze-frame, trend charts, plain-language causes linked to the manual section and wiring diagram for the circuit.
3. **Guided diagnostics**: decision trees built from the service manuals (engine, Allison, ABS, body), with the measurements to take and expected values.
4. **Active service tests**: injector balance/cylinder cutout, EGR/VGT actuation, forced DPF regen/status, fan/AC/relay outputs, TCM clutch-fill/adaptive reset, ABS valve cycling (only where protocol is understood and bench-validated).
5. **Allison transmission suite**: fluid-life/oil condition, clutch adaptives, shift quality and slip monitor, prognostics, shift-schedule viewer, range-inhibit/ PTO / output settings, TCM fault history.
6. **MaxxForce DT suite**: programmable parameters (governor, road-speed limit, idle shutdown, cruise, PTO), fuel/boost/EGR/coolant health, DPF soot/ash and regen history, oil/fuel pressure trends, injector codes.
7. **Body/multiplex (Diamond Logic Builder equivalent)**: read/configure body-builder I/O, switch/lamp functions, interlocks, school-bus equipment (stop-arm, flashers, doors) with safety interlock warnings.

Data, knowledge, automation
8. **Offline manual library**: searchable service manuals, wiring diagrams, connector pinouts and TSBs in-app (from `archive/`), linked to DTCs and modules.
9. **Wiring/diagram viewer** with circuit tracing and connector pin tables; owner annotations.
10. **Maintenance and history log**: engine hours, mileage, service intervals, fuel economy, parts used, photos; reminders; exportable.
11. **Trip/GPS logger and grade/weight analysis** to inform shift behavior and fuel economy.
12. **Standards-based logging and replay**: CSV, ASC/BLF, MDF4; replay captures into the simulator; DBC/KCD/J1939 DA import/export.
13. **Automation API/MCP server**: scripted tests, scheduled health reports, agent-friendly tool surface (repo already has an MCP server).
14. **Always-on monitor** on iPhone over BLE: alerts for coolant, oil, trans temp, DTCs, regen events, battery voltage.
15. **Pre-trip/post-trip checklist** that reads live data and flags anomalies.
16. **Battery/charging/house-system health** (skoolie-specific): voltage sag, alternator output, parasitic draw trends.

Platform and safety
17. **Safe-write framework** shared by all writes: immutable backup, payload hash, voltage guard, abort/recovery, post-write verification, signed operation log, dry-run in simulator.
18. **Pluggable platform modules** (OEM/engine/transmission/adapter profiles) to extend to other skoolie platforms (Blue Bird, Thomas/Freightliner, IC, Cummins, Cat, Detroit), with regression fixtures.
19. **Bench simulator / HIL**: virtual ECM/TCM/ABS/IPC nodes for testing every workflow before touching the bus.
20. **Adapter abstraction**: STM32/Arduino/FT232H + CAN, RP1210/J2534 pass-through via the Windows VM, NEXIQ-compatible fallback.
21. **Privacy**: no telemetry, no accounts, local-first; optional encrypted sync of the owner's own data.
22. **Community packs**: shareable, hash-verified profiles/parameter maps/diagnostic trees containing no proprietary payloads.

## 4. Goals, non-goals, anti-goals
- Goals: every factory capability needed for this bus, independently implemented; verified writes with recovery; excellent diagnosis UX; documentation sufficient to maintain the bus.
- Non-goals: emissions-system defeat/delete or tampering features; circumventing others' licenses; redistributing OEM binaries or calibrations.
- Anti-goals: any workflow that can brick a module without backup and recovery path; features that can only be exercised on a live vehicle without a simulator test.

## 5. Approaches considered
A. **Reimplement from RE evidence, bench-validate, then ship per-capability** (recommended): highest safety, slower first write.
B. Drive the factory Windows tools from macOS via the UTM VM and RP1210 pass-through first, reimplement later: quickest path to a working unlock/pairing, keeps dependency on vendor tools in the interim.
C. Hybrid (recommended in practice): use B as the validated reference on the bench (capture traffic, confirm behavior), build A against those captures.

## 6. Acquisition and RE work items (owned by the OpenCode sessions)
See `archive/README.md` for layout. New items for: Allison DOC/TCM Reflash (container + parameter map + max-range setting), ServiceMaxx/NavKal parameter and programming tables, Diamond Logic Builder body parameter model, NEXIQ/RP1210 usage, J1939 proprietary PGNs, Allison SIL 19-TR-08 and OEM approval texts, MaxxForce DT/ESG manuals, wiring diagrams. Evidence goes into versioned manifests with REA evidence IDs and SHA-256.

## 7. Open questions for the owner
1. May I assume the Windows VM (UTM) can have USB devices (the adapter/NEXIQ) passed through for reference captures?
2. Do you hold an active Allison DOC subscription/dealer-level access for TCM Reflash, or only the HUB account visible in the browser pane?
3. Priority order: 6th range first, or ECM/TCM pairing first?
