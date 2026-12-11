# Flash Studio Specification

## Purpose

Flash Studio is the companion project builder and future programming workspace for the target 2009 International RE300. It handles engine ECM and Allison TCM records separately and preserves the complete chain from vehicle identity to source file and programming result.

## Implemented now

- Edit and locally persist a vehicle profile.
- Decode basic VIN fields through the NHTSA vPIC API; keep manual values editable and show decode source/date.
- Import one OEM/raw file up to 64 MiB.
- Preserve original bytes in a JSON project package with source filename, module target, vehicle record, notes, byte count, SHA-256, schema version, and an explicit unassigned execution profile.
- Record administrative authorization evidence against one exact target: VIN SHA-256 digest, vehicle/model, module family, module serial, calibration ID, and (for a TCM) transmission serial. A VIN alone is never a target identity.
- Keep administrative approval separate from protocol authentication: an approved evidence record does **not** claim that a seed/key exchange, OEM login, access-level check, or live vendor session succeeded.
- Run a simulator-only safe-write workflow with the existing `SafetyGate` and `ProgrammingSafetyRequirements` contracts, immutable in-memory backup, explicit operator consent, readback digest verification, conditional rollback/recovery, and a digest-bound append-only operation journal.
- Expose `reflash_authorize` and `reflash_write` through MCP. Both are simulator-scoped; `reflash_write` rejects live mode and sends no CAN/J1708 frame.

The JSON package remains a project container only. It is not currently executable or accepted by an OEM programming tool. It may contain licensed/proprietary material and must not be checked into Git. The simulator workflow is a safe-write rehearsal, not evidence of OEM compatibility or protocol support.

## Required next features

- Parse supported Navistar OEM packages and Allison calibration packages only after file formats and licensing permit.
- Show metadata, part/calibration IDs, target module family, version, image segments/address ranges, signature/checksum state, and compatibility report.
- Compare two compatible images with semantic field diffs where their format is documented; otherwise provide byte/segment diffs only.
- Never modify signed/calibrated bytes without a documented, authorized procedure. No arbitrary table editor until parameter definitions, units, ranges, checksum rules, and target application are established.
- Build an executable flash plan only after a target-specific container format, protocol profile, transport profile, power/ignition measurement source, and recovery procedure have been verified.
- Expand simulator fault injection to cover progress, timeout, interruption-window violations, adapter/USB/BLE loss, and post-write fault scans without changing the live boundary.
- Require the target profile's own stable-power limits, an original read/backup when the module supports it, immutable payload hash, plan review, explicit vehicle state, and final confirmation before any actual write. Numeric power limits in the simulator are fixture inputs, not vehicle requirements.
- After any future verified write, retain operation ID, timestamp, operator, a VIN digest (not plaintext VIN in shared logs), ECM/TCM IDs, old/new calibration IDs, adapter/firmware versions, authorization references, power samples, raw event log, verification results, faults, and rollback availability.

## Target-specific facts required

Before creating executable procedures, document the exact ECM and TCM hardware/software generations, original calibration IDs, manufacturer-supported file acquisition route, container layout, authenticity checks, programming service/protocol, required credentials or OEM workflow, timing/flow-control, erase/program granularity, recovery/boot behavior, power requirements, and post-flash checks. The first implementation must use manufacturer-authorized source files and procedures for this exact vehicle configuration.

## Sixth-range (6th gear) enablement — core capability

Sixth-range enablement for the Allison MD3060 is a **core DieselCairn capability**. The archived official materials establish an OEM-approval/owner-release service path, but the exact calibration container, target binding, and programming protocol remain unverified. DieselCairn therefore treats the vendor load-station path as a bounded RE target and implements only the vendor-neutral, simulator-safe workflow until that evidence exists.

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
5. **Stable-power gate**: use the verified target profile's minimum/maximum voltage and interruption limits; an unset or unverified threshold fails closed. Simulator thresholds are explicitly labelled fixtures.
6. **Vehicle flash (blocked)**: run only after the exact vendor protocol, transport, container, entitlement/training, power measurement, and recovery procedures are verified; then program → verify → post-write identity/fault scan
7. **Road test**: live gear/slip/temp logging, shift quality checklist
8. **One-tap restore**: reflash original backup image

Allison SIL 19-TR-08 (Rev D) states the hardware and OEM approval dependencies. The current implementation preserves those dependencies as fail-closed evidence gates and rehearses the vendor-neutral safe-write workflow in memory. It does not yet implement the Allison factory mechanism, replace an Allison-authorized service outlet, or create its own calibration.

## ECM/TCM pairing — core capability

ECM/TCM pairing is a **core DieselCairn capability**. When an ECM or TCM is replaced, re-flashed, or swapped, DieselCairn brings the pair back into a consistent, communicating, verified configuration.

### Pairing workflow

1. **Inventory**: read ECM (VIN, ESN, SID, calibration ID, transmission-type param) and TCM (serial, CIN, calibration ID, engine-type config, max range)
2. **Compare**: show every mismatch (transmission-type vs actual, gear count, VIN binding, engine-type config)
3. **Resolve (live path blocked)**:
   - Apply the TCM engine-type/max-torque/retarder configuration only through an exact-target, vendor-documented procedure; the owned archive does not establish the Allison command grammar.
   - Apply the ECM transmission-type/gear-count configuration only through an exact-target, vendor-documented procedure; the owned archive does not establish the Navistar command grammar.
   - Clear adaptive values only under the documented service procedure and after its required authorization/preconditions are verified.
4. **Verify (future live path)**: capture the documented post-write handshake, confirm no critical DTCs and the expected gear display, and retain the verification evidence
5. **Export pairing report**: timestamp, VIN, before/after params, operator, hash

### Safety gates (shared with all writes)

- Immutable backup of both modules before any write
- Payload hash verification (SHA-256)
- Stable-power check using only the verified target profile's limits (simulator fixture values are labelled and are not vehicle requirements)
- Explicit plan review and user confirmation
- Bench validation (dry-run) before vehicle write
- Post-write verification (identity, fault scan, handshake)
- Digest-bound append-only operation log with rollback/recovery path
