# Flash Studio Specification

## Purpose

Flash Studio is the companion project builder and future programming workspace for the target 2009 International RE300. It handles engine ECM and Allison TCM records separately and preserves the complete chain from vehicle identity to source file and programming result.

## Implemented now

- Edit and locally persist a vehicle profile.
- Decode basic VIN fields through the NHTSA vPIC API; keep manual values editable and show decode source/date.
- Import one OEM/raw file up to 64 MiB.
- Preserve original bytes in a JSON project package with source filename, module target, vehicle record, notes, byte count, SHA-256, schema version, and an explicit unassigned execution profile.

The JSON package is a project container only. It is not currently executable or accepted by an OEM programming tool. It may contain licensed/proprietary material and must not be checked into Git.

## Required next features

- Parse supported Navistar OEM packages and Allison calibration packages only after file formats and licensing permit.
- Show metadata, part/calibration IDs, target module family, version, image segments/address ranges, signature/checksum state, and compatibility report.
- Compare two compatible images with semantic field diffs where their format is documented; otherwise provide byte/segment diffs only.
- Modification of signed/calibrated bytes is permitted where it is a necessary step for the diagnosis, repair, or lawful modification of a vehicle function on this lawfully acquired vehicle (37 CFR 201.40(b)(13)), provided it is not for unauthorized access to other copyrighted works and the programs are not accessed through a separate subscription service. No arbitrary table editor until parameter definitions, units, ranges, checksum rules, and target application are established. Confirm each modification is lawful (including emissions legality) before executing; circumvention is not a defense to EPA/DOT or other applicable law.
- Build a flash plan from a validated module profile, package type, exact module identity, and applicable authorization evidence. Where module access controls must be circumvented for diagnosis, repair, or lawful modification, document the bypass as a necessary step and the lawful purpose.
- Simulate start, erase/program/verify stages, progress, timeout, voltage drop, USB/BLE disconnect, target mismatch, rollback/recovery, and post-flash identity/fault scan.
- Require a stable-power check, original read/backup when the module supports it, immutable payload hash, plan review, explicit vehicle state, and final confirmation before any actual write.
- After writes, retain operation ID, timestamp, operator, VIN, ECM/TCM IDs, old/new calibration IDs, adapter/firmware versions, authorization references, voltage history, raw event log, verification results, and faults.

## Target-specific facts required

Before creating executable procedures, document the exact ECM and TCM hardware/software generations, original calibration IDs, file acquisition route, container layout, authenticity checks, programming service/protocol, module access-control bypass where required, timing/flow-control, erase/program granularity, recovery/boot behavior, power requirements, and post-flash checks. Manufacturer-authorized source files and procedures are the preferred, safest route, but are not a precondition to circumvention where circumvention is a necessary step for diagnosis, repair, or lawful modification under 37 CFR 201.40(b)(13). Confirm each modification is lawful (including emissions legality) before executing.

## Sixth-range assessment workflow

- Read Allison transmission family/model and serial from tag; read TCM serial, generation, calibration ID, and current max range.
- Capture VIN, tire speed rating, relevant N/V/ratio data, installed gear/sensor hardware, and requested operation.
- Attach OEM approval and Allison support correspondence/track record when required.
- Match only the authorized Allison calibration/profile for the exact target.
- Show an eligibility result with every unresolved condition; never emit a generic "unlock sixth" write. Confirm any gear-range change is lawful (including emissions legality) and supported before issuing any write.

Allison SIL 19-TR-08 (Rev D) states the hardware and OEM approval dependencies. This workflow is an evidence collector; it does not replace an Allison-authorized service outlet or create its own calibration.
