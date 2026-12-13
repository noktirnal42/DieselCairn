# Flash Studio Specification

## Purpose

Flash Studio is the companion project builder and future programming workspace for the target 2009 International RE300. It handles engine ECM and Allison TCM records separately and preserves the complete chain from vehicle identity to source file and programming result.

## Implemented now

- Edit and locally persist a vehicle profile.
- Decode basic VIN fields through the NHTSA vPIC API; keep manual values editable and show decode source/date.
- Import one OEM/raw file up to 64 MiB.
- Preserve original bytes in a JSON project package with source filename, module target, vehicle record, notes, byte count, SHA-256, schema version, and an explicit unassigned execution profile.

The JSON package is a project container only. It is not currently executable or accepted by an OEM programming tool. It may contain licensed/proprietary material and must not be checked into Git.

The app and MCP server each have independent, volatile ECM and TCM banks. The MCP tools `flash_simulate_write` and `flash_simulate_restore` operate only within one server process. The app records operator acknowledgments locally. No MCP tool grants consent or issues live writes.

For necessary circumvention, document the specific vehicle function, purpose, exclusions and independent legality of the proposed modification. See the [dated exemption review](docs/COMPLIANCE_DMCA_1201.md). Access rights do not determine whether a signed image can safely or lawfully be changed.

## Required next features

- Parse supported Navistar OEM packages and Allison calibration packages only after file formats and licensing permit.
- Show metadata, part/calibration IDs, target module family, version, image segments/address ranges, signature/checksum state, and compatibility report.
- Compare two compatible images with semantic field diffs where their format is documented; otherwise provide byte/segment diffs only.
- Never modify signed/calibrated bytes without a documented, authorized procedure. No arbitrary table editor until parameter definitions, units, ranges, checksum rules, and target application are established.
- Build a flash plan from a validated module profile, package type, exact module identity, and applicable authorization evidence.
- Simulate start, erase/program/verify stages, progress, timeout, voltage drop, USB/BLE disconnect, target mismatch, rollback/recovery, and post-flash identity/fault scan.
- Require a stable-power check, original read/backup when the module supports it, immutable payload hash, plan review, explicit vehicle state, and final confirmation before any actual write.
- After writes, retain operation ID, timestamp, operator, VIN, ECM/TCM IDs, old/new calibration IDs, adapter/firmware versions, authorization references, voltage history, raw event log, verification results, and faults.

## Target-specific facts required

Before creating executable procedures, document the exact ECM and TCM hardware/software generations, original calibration IDs, manufacturer-supported file acquisition route, container layout, authenticity checks, programming service/protocol, required credentials or OEM workflow, timing/flow-control, erase/program granularity, recovery/boot behavior, power requirements, and post-flash checks. Verify rights to the source files and validate the procedure for this exact vehicle configuration.

## Sixth-range (6th gear) enablement — core capability

Sixth-range enablement for an eligible Allison MD3060 is a planned workflow. The workflow uses the same factory mechanism (TCM calibration update via RP1210/USB-NR) with a guided, verified, reversible process.

### Assessment workflow (evidence collector + eligibility gate)

- Read Allison transmission family/model and serial from tag; read TCM serial, generation, calibration ID (CIN), and current max range.
- Capture VIN, tire speed rating, relevant N/V/ratio data, installed gear/sensor hardware, and requested operation.
- Attach OEM approval and Allison support correspondence/track record when required (per SIL 19-TR-08).
- Match only the authorized Allison calibration/profile for the exact target (CIN-matched).
- Show an eligibility result with every unresolved condition (tire/axle ratio, OEM letter, hardware, TCM generation).

### Programming workflow (core capability with safety gates)

1. **Immutable backup**: read and archive full original TCM calibration image (SHA-256, timestamp, VIN)
2. **Target calibration**: select CIN-matched 6-speed calibration from owner-licensed Allison package
3. **Compatibility report**: CID match, checksum, parameter diff (max range, shift tables, ratios), SIL 19-TR-08 flags
4. **Bench dry-run**: program simulator/bench TCM → verify readback → fault scan
5. **Stable-power gate**: voltage > 12.5V sustained, adapter heartbeat, explicit confirmation
6. **Vehicle flash**: RP1210/USB-NR program → verify → post-write identity/fault scan
7. **Road test**: live gear/slip/temp logging, shift quality checklist
8. **One-tap restore**: reflash original backup image

Allison SIL 19-TR-08 (Rev D) states the hardware and OEM approval dependencies. The workflow implements the factory mechanism independently; it does not replace an Allison-authorized service outlet or create its own calibration.

## ECM/TCM pairing — core capability

ECM/TCM pairing is a **core DieselCairn capability**. When an ECM or TCM is replaced, re-flashed, or swapped, DieselCairn brings the pair back into a consistent, communicating, verified configuration.

### Pairing workflow

1. **Inventory**: read ECM (VIN, ESN, SID, calibration ID, transmission-type param) and TCM (serial, CIN, calibration ID, engine-type config, max range)
2. **Compare**: show every mismatch (transmission-type vs actual, gear count, VIN binding, engine-type config)
3. **Resolve**:
   - Write TCM engine-type/max-torque/retarder config (via DOC/RP1210)
   - Write ECM transmission-type/gear-count (via NavKal/RP1210)
   - Clear adaptive values (TCM clutch fill, ECM fuel trims) per documented service procedure
4. **Verify**: live J1939 capture → TSC1/ETC/EEC handshake, no DTCs, gear display matches
5. **Export pairing report**: timestamp, VIN, before/after params, operator, hash

### Safety gates (shared with all writes)

- Immutable backup of both modules before any write
- Payload hash verification (SHA-256)
- Stable-power check (voltage > 12.5V, adapter heartbeat)
- Explicit plan review and user confirmation
- Bench validation (dry-run) before vehicle write
- Post-write verification (identity, fault scan, handshake)
- Signed operation log with rollback path

## Operator-assisted NavKal workflow

[NavKal handoff](docs/NAVKAL_HANDOFF.md) uses a minimal worksheet and a separate self-reported result. An operator report must never set live write capability, mark hardware readback verified or replace the stored vehicle identity. The workflow has no programming payload or MCP write surface.
