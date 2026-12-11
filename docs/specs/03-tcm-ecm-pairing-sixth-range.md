# DieselCairn Spec 03 — TCM/ECM Pairing and Sixth-Range Enablement

**Status:** Implementation-ready for the orchestrator, 2026-12-07. Rewritten to remove speculative mechanism claims. Structure, state machines, data contracts and fail-closed rules are specified; every target-specific mechanism below remains UNKNOWN until confirmed by archived-installer static analysis, official documentation, or bench capture.

**Scope:** maximum-range (sixth-range) enablement and ECM/TCM pairing for the owner-reported 2009 International RE300/PB305 with owner-reported Allison 3000PTS/MD3060 baseline. The exact installed TCM identity, assembly number, calibration ID, ROM size, transmission serial number, axle ratio, and OEM approval are still required. No private VIN or owner identity appears in this document.

**Sibling specification:** `docs/specs/07-sixth-range-evidence-and-service-paths.md` holds the official SIL policy facts, the service-path dependency classification (Type A/B/C), the community cost evidence, and the recovery implications. **This document does not restate or contradict it; it references it.**

---

## 1. Evidence boundary

| Class | Meaning | Use in this spec |
|---|---|---|
| VERIFIED | Confirmed by an authoritative public source or by two independent sources | SPN names/layouts (Spec 02), SIL policy facts (Spec 07 §1) |
| STANDARD | Public SAE behavior corroborated by the repository implementation/tests | J1939 identifier fields, NAME bit layout, Request PGN encoding |
| REPOSITORY | Existing DieselCairn value logic | `J1939Frame`, `J1939Identification`, `ModuleInventory`, `OEMPluginContracts` safety-gate model |
| CAPTURE REQUIRED | OEM-specific or bus-specific | TCM/ECM identity fields, pairing parameter set, calibration container layout, write protocol |
| UNKNOWN | Not established | whether a seed/key exists, the range-increase field location, donor compatibility, exact pairing PGNs |

### 1.1 What this specification deliberately does not contain

The previous revision of this document asserted specific byte offsets, parameter SPNs, protocol PGNs, donor CIN ranges and service prices. None of that had a source. The following are **withdrawn** and must not be reintroduced without new evidence:

| Withdrawn claim | Why it was removed |
|---|---|
| TCM calibration container header at `0x00`, CIN at `0x06`, serial at `0x0E`, VIN at `0x26`, “Max Range” byte at `0x37`, shift-table offset at `0x3A` | Fabricated. No container layout has been established. The container format is an RE target. |
| Shift-table and gear-ratio table binary structures | Fabricated. Not observed in any artifact. |
| “Max Range Offset `0x37` in `.a68`/`.s2`/`.fil`/`.bin`” | Fabricated, and the file extensions themselves are unverified community reports. |
| Pairing PGNs `0xFEB0` / `0xFEB1` and the SPNs 644–649 | No public or captured evidence. `0xFEB0`/`0xFEB1` are `0xFEB0` = 65200 / `0xFEB1` = 65201, which are not established as pairing messages. |
| “Gear Count = SPN 524”, “TCM Serial Binding = SPN 525”, “VIN Binding = SPN 247” | SPN 524 is *Transmission Selected Gear*, SPN 525 is *Transmission Requested Gear*, SPN 247 is *Engine Total Hours of Operation* (NHTSA SS 1033423). These pairings are wrong. |
| “Max Gear Range = SPN 634 bitfield, bit 5 = 6th gear enable” | SPN 634 is not a range-inhibit parameter. |
| USB-NR command set `0x10`–`0x14`, `0x20`/`0x21` seed/key | No capture. Purely speculative. |
| `RP1210_SendMessage(PGN=0xFDC5, …)` programming sequences and hex test vectors | `0xFDC5` (65221) is *Electronic Transmission Controller 4*, a response PGN, not a programming channel. The sequences were invented. |
| ServiceMaxx parameter PGNs `0xFEB0`/`0xFEB1`/`0xFEB2` with “ParamID + Value” payloads | No evidence. |
| Donor CIN ranges (`45xxxxx` = 3000 PTS 6-speed, `48xxxxx` = MD3060 5-speed, …) | No source. This mapping appears to be invented. |
| Provider price table (Chuck Cassady ~$400, MaxxForce Solutions ~$300–500, Charlie Ball ~$200–400, dealer ~$500–800) | Prices are in Spec 07 §2.2 with their actual evidence class and dates. Several of the prices above are not in that table and have no source. |

---

## 2. Official eligibility requirements

SIL 19-TR-08 Rev D requirements are recorded in full in **Spec 07 §1.2**. The binding subset for implementation:

| Requirement | Implementation consequence |
|---|---|
| Allison must receive documentation that the **OEM approves** the configuration before a new calibration is released | An owner acknowledgement alone never satisfies the gate. The approval record must identify an OEM source. |
| Neither Allison nor the owner can authorize the change | The approval record must not be satisfied by a dealer opinion or forum post. |
| Increasing maximum range can require an OEM-determined road-speed limit so operation stays within tire speed rating | The compatibility report must contain tire speed rating, computed gear-limited speed, axle ratio, and any required speed limit. **A missing value fails closed.** |
| All 3000/4000-series transmissions have the ability to achieve six speeds | Supports a six-speed-capable hardware *family*. Does **not** identify this unit, prove the installed valve-body configuration, or authorize this vehicle. |
| Maximum gear range is the greatest range attained in primary or secondary mode | DieselCairn must identify the actual requested range rather than assume “sixth gear” means the same primary/secondary range in every calibration. |
| Approval form A requires: OEM letterhead or identifiable OEM email source; statement of approval; required lowest tire speed rating; approving representative and contact; approved VIN list and transmission serial numbers | The authorization record must preserve source, approver, date, tire rating, VIN list, and transmission serial list. |
| In-service vehicle requires a signed Vehicle Owner Acknowledgement and Release | This bus is in service → both approval and release records are required for the official path. |
| Release risks: increased road noise; increased road speed; tire-speed, stopping-time and stopping-distance risks | The consent record must include those risks verbatim or link to the immutable archived form revision. |

**Never derive eligibility from a displayed gear count.** A five-speed display is not proof of a five-speed limit, and a six-speed display is not proof of a successful range change.

---

## 3. Exact-target identity record

Reproduced from Spec 07 §3 because this document consumes it directly. `null` means *unresolved*, never zero.

```json
{
  "vehicleIdentity": {
    "vinDigest": "sha256:<locally computed digest>",
    "vinPlaintextStorage": "private-only",
    "modelYear": 2009,
    "make": "International",
    "model": "RE300",
    "factoryModel": "PB305"
  },
  "transmission": {
    "reportedSeries": "3000",
    "reportedModel": "3000PTS/MD3060",
    "transmissionSerial": null,
    "tcmPartNumber": null,
    "tcmAssemblyNumber": null,
    "tcmSerial": null,
    "tcmGeneration": null,
    "romSizeBytes": null,
    "currentCalibrationId": null,
    "currentCalibrationSHA256": null,
    "maxRangeEvidence": []
  },
  "driveline": {
    "tireDesignation": "11R22.5",
    "tireLoadRange": "H",
    "tireSpeedRatingMph": null,
    "rearAxleRatio": null,
    "tireCircumferenceInches": null,
    "computedSixthGearMaxMph": null
  },
  "authorization": {
    "oemApprovalDocument": null,
    "oemApprovalSource": null,
    "approvedVinDigest": null,
    "approvedTransmissionSerials": [],
    "requiredTireSpeedRatingMph": null,
    "requiredRoadSpeedLimitMph": null,
    "ownerRelease": null
  }
}
```

**Fail-closed rule:** `null` values are unresolved, not zero. No compatibility decision may pass while any identity, authorization, or speed field required by the selected workflow is unresolved.

**Owner-reported tire data** (already on file; the speed rating and axle ratio remain to be confirmed):
rear `11R22.5 H` 14-ply dual, `22.5x8.25` rims, 689 kPa rear and 827 kPa front.

---

## 4. Service selection

The full classification, cost evidence and recovery implications live in **Spec 07 §2**. Implementation consumes it as three alternatives:

| Route | Type | Description | DieselCairn role |
|---|---|---|---|
| OEM + certified Allison facility | B | OEM reviews driveline/tire specifications; dealer forwards approval; Allison releases a per-transmission higher-range calibration; owner release required | Evidence capture, request packet, readback verification of the returned module |
| Community mail-in programming | B | Owner sends the TCM; provider reprograms and returns it | Identity assembly, request packet, post-return readback and hash comparison |
| DieselCairn independent programming | C | DieselCairn decodes the container and protocol itself, then performs the gated write | Full capability — not a referral |

Routes are alternatives only when they produce an equivalent, verified target identity and authorization record. “Provider reported success” is not a substitute for readback.

**Important boundary (Spec 07 §2.3):** a community programmer’s ability to produce a calibration does not prove that the format is unsigned, that the calibration may be copied, or that the owner may redistribute it. DieselCairn must honor ownership/license terms and must not publish calibration payloads.

---

## 5. Pairing — what is established vs. what is not

### 5.1 Established generic J1939 messages

These are standard transport messages that any ECM/TCM pair exchanges. They are **not** pairing commands, and they do not carry a pairing credential.

| PGN | Hex | Label | Owner | Role in pairing analysis |
|---:|---|---|---|---|
| 61444 | `0xF004` | Electronic Engine Controller 1 (EEC1) | ECM | Engine torque/speed state the TCM consumes |
| 61443 | `0xF003` | Electronic Engine Controller 2 (EEC2) | ECM | Accelerator, load, road-speed-limit status |
| 61442 | `0xF002` | Electronic Transmission Controller 1 (ETC1) | TCM | Driveline engagement, clutch slip, shaft speeds |
| 61440 | `0xF000` | Electronic Retarder Controller 1 (ERC1) | Retarder | Retarder enable and torque |
| 65262 | `0xFEEE` | Engine Temperature 1 (ET1) | ECM | Engine temperatures |
| 65272 | `0xFEF8` | Transmission Fluids 1 (TRF1) | TCM | Transmission oil level/pressure/temperature |
| 65221 | `0xFEC5` | Electronic Transmission Controller 4 (ETC4) | TCM | Synchronizer clutch/brake values — a response PGN, requested via `0xEA00` with payload `C5 FD 00` |
| 65242 | `0xFEDA` | Software Identification (SOFT) | ANY | Response PGN; field meanings are manufacturer-specific |
| 65226 | `0xFECA` | DM1 Active DTCs | ANY | Post-write fault verification |

Verified byte layouts for all of these are in **Spec 02 §7**.

### 5.2 The TSC1 correction

The previous revision listed “TSC1 — PGN `0x0000`”. TSC1 (Torque/Speed Control 1) is **PGN 240 (`0x00F0`)**. `0x00` is the null/reserved PGN. Torque/speed-control requests also use **PGN 896 (`0x0380`)** for variable-rate control. Both are standard.

Whether this bus carries TSC1 or TSC2 traffic is **CAPTURE REQUIRED** — do not assume a control-source message exists.

### 5.3 What pairing actually means here, and what is unknown

| Question | Status |
|---|---|
| Which ECM parameters encode the expected transmission model / configuration | UNKNOWN — CAPTURE REQUIRED |
| Which TCM parameters encode the expected engine model / configuration | UNKNOWN — CAPTURE REQUIRED |
| How those two sets are validated against each other | UNKNOWN — CAPTURE REQUIRED |
| Whether a mismatch causes a fault, a limp mode, or nothing observable | UNKNOWN — CAPTURE REQUIRED |
| Whether pairing is a one-time write, a recurring negotiation, or a VIN/serial binding | UNKNOWN — CAPTURE REQUIRED |
| Whether the TCM binds to a VIN, a transmission serial, an ECM serial, or none | UNKNOWN — CAPTURE REQUIRED |
| Whether an existing seed/key challenge exists on the TCM or ECM write path | UNKNOWN — CAPTURE REQUIRED |
| Whether ECM/TCM identity fields are carried in SOFT/ECUID responses | CAPTURE REQUIRED (the response PGNs are standard; the field semantics are not) |

> **Never synthesize a pairing credential, never derive one from the VIN alone, and never issue a generic write when module IDs or calibration compatibility are uncertain.**

### 5.4 Pairing evidence capture

```text
PAIRING_EVIDENCE
  → capture address claims for every SA on the bus
  → capture the full SOFT (0xFEDA) and ECUID (0xFDC5) responses from each SA
  → capture EEC1, EEC2, ETC1, TRF1, ET1 continuously during: key-on, crank, idle, 1st-gear drive, upshift through the range
  → capture DM1 at 1 Hz for the whole session
  → record: which SA transmitted which PGN, at what rate, with which values
  → record every observed mismatch between ECM-declared and TCM-declared configuration
```

The deliverable is a **profile**, not a decision. From that profile DieselCairn can later implement a real mismatch detector instead of guessing at parameter identities.

---

## 6. Sixth-range enablement — capability model

### 6.1 The capability is committed

Sixth-range enablement is a **core DieselCairn capability**, not out of scope and not a permanent referral. Its current implementation status is *not yet implemented or validated* because the target identity, container format and protocol are unknown. The work proceeds on the transport, container-format, backup/restore and bench-validation tracks **that this capability requires** — not instead of it.

### 6.2 Container-format RE target

The container format of an Allison calibration request/load package is an RE target. TRF70 documents calibration *requests* identified by TCM serial, assembly number, VIN, transmission serial or (4th Gen) CIN, downloaded from PCCSWeb/CDS and installed by a load station. It does not publish the container’s internal structure.

Candidate on-disk extensions reported by community sources (`.a68`, `.s2`, `.fil`, `.bin`) are **UNKNOWN and unverified**.

The RE objective, in order:

| # | Objective | Evidence needed |
|---:|---|---|
| 1 | Identify the container format from the archived official installer | Static analysis of `Allison_TCM_Reflash_USBNR_v2_20.exe` (see `archive/software/allison/MANIFEST.json`, SHA-256 `41c7aa231f2f6d68c386d8949adb6b1ec0199bd5e847e760344ec5a89ce48c1a`) and of the DOC installer |
| 2 | Establish the header/magic/version structure | Byte-level analysis of a container obtained lawfully for the exact target |
| 3 | Establish how the target identity is bound | Locate and decode the identity fields |
| 4 | Establish how range/calibration data is encoded | Structural analysis; compare two containers only if both are lawfully obtained for the same exact target |
| 5 | Establish the checksum/integrity scheme | Recompute over the byte range the format defines |
| 6 | Establish whether the payload is signed | Look for a signature block and a key reference. **Do not attempt to defeat a signature.** |

Until objectives 1–3 are complete, no container can be parsed and no compatibility decision can be made.

### 6.3 Range-change decision model

The DieselCairn decision is a **documented compatibility decision**, not a field flip:

```json
{
  "decisionId": "uuid",
  "decidedAt": "ISO-8601",
  "target": { "tcmSerial": "…", "tcmAssemblyNumber": "…", "currentCalibrationId": "…" },
  "requested": { "maxRange": 6, "requestedRangeIdentity": "primary|secondary|unspecified" },
  "evidence": [
    { "source": "SIL 19-TR-08 Rev D", "class": "official", "finding": "3000-family hardware can achieve six speeds" },
    { "source": "OEM approval letter", "class": "official", "digest": "sha256:…" },
    { "source": "owner release", "class": "official", "digest": "sha256:…" },
    { "source": "bench validation", "class": "bench", "digest": "sha256:…" }
  ],
  "driveline": { "tireSpeedRatingMph": null, "axleRatio": null, "computedMaxMph": null, "requiredRoadSpeedLimitMph": null },
  "outcome": "approved|rejected|blocked",
  "blockers": [ "… unresolved fields … " ],
  "signer": "operator identity or key id"
}
```

`outcome` may be `approved` only when every field required by the selected route is resolved. Any unresolved required field ⇒ `blocked` with the field named.

### 6.4 Service-selection state machine

Reproduced from Spec 07 §4 for implementation:

```text
INVENTORY
  → EXACT_IDENTITY
      fail if TCM/transmission identity is unknown
  → HARDWARE_CAPABILITY
      fail if six-speed hardware or valve-body capability is not established
  → OEM_ROUTE
      collect OEM approval + required tire rating/limit + owner release
      submit through authorized Allison service channel
  → COMMUNITY_ROUTE
      collect provider written requirements
      preserve exact identity and original module
      receive programmed module or new module
      read back identity/calibration; compare with expected provider record
  → INDEPENDENT_ROUTE
      requires independently decoded container/protocol + bench validation
      no proprietary payload redistribution
  → BENCH_VALIDATE
  → AUTHORIZED_WRITE
  → POST_WRITE_VERIFY
  → RECORD
```

### 6.5 Pre- and post-change requirements

Pre-change (Spec 07 §5.1) and post-change (Spec 07 §5.2) lists apply unchanged. The post-write obligations specific to this spec:

- Read back the TCM identity and calibration ID; compare byte-for-byte against the expected record.
- Read back the full calibration hash when a full image was transferred; otherwise report explicitly what could and could not be read.
- Confirm no new active critical DTC in DM1 (Spec 02 §3).
- Observe the selected-range display and the ECM/TCM torque-management behavior.
- Check road-speed limiter behavior when required by the approval.
- Record the shift-quality/adaptive relearn procedure separately.
- Retain the original module and original backup.

**Do not infer successful range enablement solely from a gear-count field without live behavior.**

---

## 7. Safety gates

The programming safety gates are already modelled in the repository at `Sources/iScanCore/OEMPluginContracts.swift`:

| Gate kind | Repository type | Requirement |
|---|---|---|
| `stablePower` | `StablePowerRequirement` | minimumVoltage / maximumVoltage / maximumInterruptionMilliseconds, **target- and profile-specific**; unset ⇒ fail closed |
| `backup` | `BackupRequirement` | immutable backup record with a verified SHA-256 digest |
| `recovery` | `RecoveryRequirement` | named recovery procedure and the rollback artifact |
| `benchValidation` | `BenchValidationRequirement` | named validation evidence and accepted fixture identifiers |
| `postWriteVerification` | `PostWriteVerificationRequirement` | verification steps; readback digest required |

The transport, operation-log and rollback framework that consumes these gates is in **Spec 04**.

> **Voltage threshold policy (corrected).** The previous revision asserted `> 12.5 V sustained for 30 s` and `≥ 11.5 V during flash` as authoritative. Those numbers are **not sourced**. They may appear only inside simulator fixtures, explicitly labelled as fixture parameters. In production the thresholds come from the target profile; a missing threshold fails closed.

---

## 8. Implementation checklist

- [ ] Model the identity record of §3 with `null` = unresolved and a fail-closed compatibility gate.
- [ ] Assemble the evidence packet of §5.4 into a profile, not a decision.
- [ ] Implement the §6.4 state machine with named blockers on every `blocked` outcome.
- [ ] Consume the §6.3 compatibility decision model; sign and persist it.
- [ ] Reuse `OEMPluginContracts` safety-gate types; do not create a parallel gate model.
- [ ] Source voltage thresholds from the target profile only; label simulator values as fixtures.
- [ ] Reference Spec 07 for policy facts, service paths, costs and recovery implications instead of duplicating them.
- [ ] Add no container offsets, pairing PGNs, donor CIN ranges or prices without a new cited source.

---

## 9. Open items requiring evidence

| Item | Evidence needed | Priority |
|---|---|---|
| TCM calibration container header/structure | Static analysis of the archived official installer + a lawfully obtained container for the exact target | P1 |
| Identity-binding fields in the container | Byte-level analysis | P1 |
| Range/calibration data encoding | Structural analysis; two-target comparison | P1 |
| Checksum/integrity scheme | Recomputation | P1 |
| Whether the payload is signed | Signature-block inspection; **no defeat attempt** | P1 |
| ECM configuration parameter set | Live capture + Navistar procedure | P1 |
| TCM configuration parameter set | Live capture + Allison procedure | P1 |
| Whether a seed/key challenge exists | Capture a write attempt | P1 |
| ECM/TCM write protocol | Capture a NavKal and/or DOC session | P1 |
| Exact identity of the owner’s TCM (part, assembly, serial, CIN, ROM size) | Module labels + live identification | P1 |
| Axle ratio and tire speed rating | Build sheet / owner measurement | P1 |
| OEM approval for this VIN | International/IC Bus | P1 |
| Donor-TCM compatibility rules | Manufacturer documentation; **no invented CIN ranges** | P2 |
| Shift-quality/adaptive relearn procedure | Allison service documentation | P2 |

---

## 10. References

1. `docs/specs/07-sixth-range-evidence-and-service-paths.md` — SIL 19-TR-08 Rev D policy facts, Type A/B/C service-path classification, provider cost evidence with dates, recovery implications, and the evidence-record schema.
2. `docs/specs/02-diagnostics-dtc-parameters.md` — verified DM PGNs, DM1/DM2 byte layouts, parameter layouts, source-address table.
3. `docs/specs/04-flash-programming-transport.md` — safe-write framework, operation log, rollback.
4. `docs/specs/05-dongle-driver-layer.md` — adapter/driver requirement matrices.
5. `docs/specs/01-module-discovery.md` — module identity model and fail-closed compatibility rule.
6. Allison SIL 19-TR-08 Rev D — NHTSA-hosted copy `archive/.work/allison/sil/MC-10183366-0001.pdf`, SHA-256 `6c041831aa5d107ee6daa5c9412a2597ad865b2475f513fc6108a4095286a0e1`.
7. Allison TCM Reflash User Guide TRF70 (archived; calibration-request identification and load-station workflow).
8. Navistar ServiceMaxx / NED / NavKal user guides (archived under `archive/.work/vendor-research/ned/`).
9. NHTSA SS 1033423 — SPN/FMI/SA descriptions (see Spec 02 §12).
10. `Sources/iScanCore/OEMPluginContracts.swift` — programming project, safety-gate and authorization-evidence contracts.

---

*This specification contains no calibration payload, proprietary binary, private VIN, or owner identity. It defines evidence, authorization, identity, and verification boundaries for lawful sixth-range and pairing work.*
