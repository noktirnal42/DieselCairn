# DieselCairn Spec 07 — Sixth-Range Evidence, Service Paths, and Reproducibility Boundary

**Status:** Implementation-ready evidence supplement, 2026-12-07. This is a sibling to `2026-12-06-expanded-features-design.md`; it does not modify that approved design.

**Scope:** maximum-range increase for the owner-reported 2009 International RE300/PB305 with owner-reported Allison 3000PTS/MD3060 baseline. The exact installed TCM identity, assembly number, calibration ID, ROM size, transmission serial number, axle ratio, and OEM approval are still required. No private VIN or owner identity appears in this document.

**Evidence classes used below:**

- **FACT** — directly stated by an official document, current vendor page, or directly observable page content.
- **COMMUNITY REPORT** — a first-hand account or video, not proof of compatibility or authorization.
- **INFERENCE** — a conclusion drawn from facts/reports; must be independently verified before it controls a write.
- **UNKNOWN** — not established.

---

## 1. Official Allison policy — SIL 19-TR-08 Rev D

### 1.1 Archived source

| Field | Value |
|---|---|
| Public source | NHTSA-hosted manufacturer communication PDF: `https://static.nhtsa.gov/odi/tsbs/2020/MC-10183366-0001.pdf` |
| Local research copy | `archive/.work/allison/sil/MC-10183366-0001.pdf` |
| SHA-256 | `6c041831aa5d107ee6daa5c9412a2597ad865b2475f513fc6108a4095286a0e1` |
| Size | 284,988 bytes |
| PDF pages | 6 pages |
| Extraction | `pdftotext -layout` plus a local macOS PDFKit/Vision OCR script because the embedded SIL font has a nonstandard text mapping |
| Page map | PDF pages 1–2 are a Mack knowledge-base article; PDF pages 3–5 are SIL pages 1–3; PDF page 6 is the Vehicle Owner Acknowledgement and Release form |

**Evidence status:** FACT. This is an official NHTSA-hosted copy containing the complete three-page SIL and attached release form. It does not prove that the owner has an approved calibration or that the exact vehicle is eligible.

### 1.2 Normative policy facts

| SIL section | FACT | DieselCairn consequence |
|---|---|---|
| Subject; models affected | “Calibration Maximum Gear Range Increase Policy”; 1000, 2000, 3000, and 4000 product families | The policy is applicable to the 3000 family, but applicability to this exact vehicle still requires exact identity and OEM approval. |
| Definition | Maximum gear range is the greatest range attained in primary or secondary mode | DieselCairn must identify the actual requested range rather than assume that “sixth gear” means the same primary/secondary range in every calibration. |
| OEM approval | Allison must receive documentation that the OEM approves the configuration before a new calibration is released | An owner acknowledgement alone is insufficient. The OEM approval is a separate safety/authorization gate. |
| Who may authorize | The OEM must approve; neither Allison nor the vehicle owner can authorize the change | The approval record must identify an OEM source, not a dealer opinion or forum post. |
| Road-speed effect | Increasing maximum range can require an OEM-determined road-speed limit so operation remains within tire speed rating | The compatibility report must contain tire speed rating, computed gear-limited speed, axle ratio, and any required speed limit. A missing value fails closed. |
| 3000/4000 hardware | All 3000/4000-series transmissions have the ability to achieve six speeds | This supports a six-speed-capable hardware family, but does **not** identify the exact TCM, prove the installed valve-body configuration, or authorize this vehicle. |
| 1000/2000 hardware | Only units built after 2006-06-28 have required hardware; separate N/V-ratio requirements apply | Do not generalize the 3000-family statement to other Allison families. |
| Approval form A | OEM-factory letter/email on OEM letterhead or identifiable OEM email source; states approval; lists required lowest tire speed rating; identifies approving representative and contact; lists approved VINs and transmission serial numbers | The DieselCairn authorization record must preserve the source, approver, date, tire rating, VIN list, and transmission serial list. |
| Approval form B | A Calibration Load Track Record showing that the vehicle’s TCM/ECU previously carried the requested range, viewed by serial number in Allison Unit History | A previously successful load may support a new request; it is not a transferable calibration and must not be assumed available for this unit. |
| Owner notification | Owner must be notified of increased drivetrain/road noise and increased road speed | The signed form is not a substitute for the complete notification workflow. |
| Tire speed | Operation must remain at or below the tire maximum speed rating; gear or road-speed limiting may be required | Tire rating and limiting decision are hard gates, not display-only warnings. |
| Documentation submission | Approval is forwarded through the Allison distributor/dealer with the calibration request; the SIL names `Calibration_Support@allisontransmission.com` and references CSS-Service/ACCT request tooling | The official path is a dealer-assisted request, not a public downloadable self-service calibration. |
| In-service vehicle | Vehicle Owner Acknowledgement and Release must accompany OEM approval; it is not required for changes before first delivery | This bus is in service, so both approval and release records are required for the official path. |
| Release risks | Increased road noise; increased road speed; tire-speed, stopping-time, and stopping-distance risks | The consent record must include those risks verbatim or link to the immutable archived form revision. |

### 1.3 What the SIL does not establish

- **UNKNOWN:** that the owner’s exact MD3060/3000PTS unit has the required 3000-family hardware configuration.
- **UNKNOWN:** the installed TCM part number, assembly number, serial number, current CIN, ROM capacity, and existing calibration hash.
- **UNKNOWN:** the OEM’s final maximum gear-limited speed and whether a road-speed limit is required.
- **UNKNOWN:** whether International/IC Bus will approve this particular rebuilt/conversion use.
- **UNKNOWN:** the exact calibration file, request form contents, and availability path through the Allison service channel.
- **UNKNOWN:** the Allison HUB login state during this research pass; the previously authenticated HUB session had expired by 2026-12-07, so HUB-only search results were not treated as complete.

---

## 2. Service-path classification

The classification is about dependency, not whether a path is legal or safe.

### 2.1 Type A — recurring subscription/tool access

Examples evidenced in Navistar material:

- Navistar SDS product keys expire and require reactivation (archived SDS guide, pp. 4–5).
- SDS Basic excludes Parameter Upgrade and Blank Module Flash; SDS Pro enables them.
- Parameter Upgrade is approved through the Navistar Dealer Network and requires Internet access.
- Some changes are not supported outside that dealer network: emissions-label replacement, horsepower upgrade, engine-replacement programming, and component serial-number updates.

**Boundary:** a recurring subscription may be useful reference access, but neither the SIL nor the evidenced community mail-in path requires an annual Allison/Navistar subscription. Type A is therefore **not a dead end**.

### 2.2 Type B — one-time approval/file/service

| Path | Mechanism | Exact identity required | Published/reported cost | Evidence and limits |
|---|---|---|---|---|
| OEM approval + certified Allison facility | OEM reviews driveline/tire specifications; dealer forwards approval to Allison; Allison releases a per-transmission higher-range calibration; owner release required | VIN, transmission serial, TCM identity, tire/axle data; exact approval form fields | No reliable current price found | FACT: SIL 19-TR-08 Rev D. COMMUNITY REPORT: 2018 Skoolie Forum process description. |
| PCM Performance WTEC3 reprogram-and-return | Mail the TCM; PCM reprograms it for six-speed and returns it | CIN/assembly number required; VIN may be needed | $400 programming + return shipping for WTEC3 | FACT: current PCM Performance TCM page. Constraint: service is limited to current 500 KB ROM WTEC3 `WT3ECU909` or higher; older part numbers need hardware upgrade. |
| PCM Performance A41/A42/A43/A51/A52/A53/A59 | Mail-in reprogram-and-return | CIN/assembly number; VIN may assist | $400 programming + return shipping | FACT: current vendor page. |
| PCM Performance new TCM | New hardware, optionally six-speed calibrated; VIN/CIN-based programming | VIN and original TCM photo/identity; alternate hardware may be selected | WTEC3 new TCM $2,495; A-series examples $1,495–$3,245 | FACT: current vendor page. A new module does not by itself prove driveline approval or compatibility with this bus. |
| Charlie Ball / Express Equipment Sales | Mail-in TCM programming | Exact TCM/CIN/assembly identity | $400 programming including return shipping in a 2023 post | COMMUNITY REPORT: Skoolie Forum post dated 2023-09-27. Availability and current price are UNKNOWN. |
| Chuck Cassady mail-in demonstration | Demonstrates a community mail-in six-range workflow | Exact TCM identity is expected by the service model, but the video does not establish this bus’s eligibility | “a few hundred bucks” | COMMUNITY REPORT: Chuck Cassady YouTube video “NO PERMISSION NEEDED — Unlocking 6th gear on your skoolie’s Allison transmission by mail,” 2024-04-21. Mechanism and compatibility are UNKNOWN without the service provider’s written requirements. |
| Donor/replacement TCM | Replace the module, then validate/provision the exact identity | Part number, assembly/CIN, VIN binding, throttle/interface configuration, and vehicle configuration | Current PCM new-unit prices above; used/donor pricing not verified | FACT: PCM documents alternate-hardware substitution by quote. COMMUNITY REPORT: a 2021 Reddit post quoted a new six-range TCM at $1,350. Do not assume a donor will accept the current ECM or preserve the original backup. |

### 2.3 Type C — independently reproducible once the format/protocol is known

DieselCairn’s independent path is:

1. Read and preserve the exact target identity and original calibration.
2. Decode the container and calibration-transfer protocol independently.
3. Validate an owner-authorized target calibration without redistributing it.
4. Produce a signed compatibility decision, safe-write plan, immutable backup, recovery plan, and audit record.
5. Program through an independently implemented lawful interface.
6. Read back the exact identity/calibration hash, scan faults, and perform a controlled functional verification.

**Important boundary:** a community programmer’s ability to produce a calibration does not prove that the format is unsigned, that the calibration may be copied, or that the owner may redistribute it. PCM Performance explicitly says it embeds unique identifiers in custom calibrations, retains records, and requires the buyer not to share or resell custom work. DieselCairn must honor ownership/license terms and must not publish calibration payloads.

---

## 3. Exact-target identity record

The pairing/sixth-range workflow must not proceed with placeholders. The following record is required:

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

---

## 4. Service selection state machine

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

Routes are alternatives only when they produce an equivalent, verified target identity and authorization record. “Provider reported success” is not a substitute for readback.

---

## 5. Compatibility and verification requirements

### 5.1 Pre-change

- Exact TCM part/assembly/serial/CIN/ROM size.
- Original calibration or parameter export, SHA-256, and restore feasibility.
- OEM approval and required tire-speed/road-limit decision when the official route is selected.
- Provider-specific written identity requirements when the community route is selected.
- Driveline calculation with stated tire circumference and final-drive ratio.
- Stable-power and communication watchdog plan.

### 5.2 Post-change

- TCM identity and calibration ID readback.
- Raw image hash when a full image was transferred; otherwise an explicit report of what could and could not be read.
- No new active critical DTC.
- Selected-range display and TCM/ECM torque-management behavior observed.
- Road-speed limiter behavior checked when required by approval.
- Shift-quality/adaptive relearn procedure recorded separately.
- Original module and original backup retained for recovery.

### 5.3 Recovery implications

- **Reflash:** retain the original module/image and confirm that restore programming is supported by the same lawful interface.
- **Donor/new TCM swap:** retain the failed original and donor; backup both identities; expect the donor’s VIN/serial binding and ECM pairing to require provisioning or validation.
- **Programming-only:** retain the module identity before and after; do not infer successful range enablement solely from a gear-count field without live behavior.

---

## 6. Required evidence record

Every service-path claim in DieselCairn should record:

| Field | Requirement |
|---|---|
| `sourceUrl` | Exact public/vendor URL |
| `sourceClass` | `official`, `vendor`, `community`, `static-analysis`, `live-capture`, `inference` |
| `observedAt` | Date |
| `quoteOrObservable` | Exact supporting excerpt or observation |
| `appliesTo` | Exact product family/TCM/year constraints |
| `cost` | Amount, currency, date, and whether it includes shipping/hardware |
| `identityBinding` | VIN/CIN/serial/part-number requirements |
| `reproducibility` | `one-time-file`, `per-unit`, `recurring`, or `unknown` |
| `authorization` | Approval/license/access-control constraint |
| `recovery` | Backup/restore implications |
| `confidence` | `confirmed`, `reported`, `inferred`, `unknown` |

---

## 7. Sources

1. Allison SIL 19-TR-08 Rev D, May 2017, embedded in NHTSA-hosted `MC-10183366-0001.pdf`; local hash and page map in §1.1.
2. Navistar Service Diagnostics Solutions User Guide, archived copy `archive/.work/vendor-research/ned/international_sds_guide.pdf`, SHA-256 `8191202172ea088cf695a0df127b18ec5043c21abe125fb37c00310f5323473a` (licensing, parameter-change authorization, smart-charger/voltage UI, and dealer-network boundaries).
3. Navistar Engine Diagnostics User Guide, archived copy `archive/.work/vendor-research/ned/international_ned_guide.pdf`, SHA-256 `6edf7215b13d56b7071bd6b433566996504a1a0ba1ec1bd3f50cea2caad87ac3` (diagnostic, freeze-frame, parameter export/read/write, and service-test feature model).
4. PCM Performance, “Programmed Allison TCMs,” `https://www.pcmperformance.com/TCMs.html`, observed 2026-12-07.
5. Skoolie Forum, “Allison MD3060 unlock tutorial,” `https://www.skoolie.net/threads/allison-md3060-unlock-tutorial.677192/`, observed 2026-12-07.
6. Skoolie Forum, “Documenting my Cat RE-Rate and unlocking Allison 6th speed,” `https://www.skoolie.net/threads/documenting-my-cat-re-rate-and-unlocking-allison-6th-speed.697839/`, observed 2026-12-07.
7. Chuck Cassady, “NO PERMISSION NEEDED — Unlocking 6th gear on your skoolie’s Allison transmission by mail,” `https://www.youtube.com/watch?v=99AnIjTr_w8`, observed 2026-12-07.
8. Reddit r/skoolies, “6th gear unlock sources,” `https://www.reddit.com/r/skoolies/comments/sownea/6th_gear_unlock_sources/`, observed 2026-12-07. Community report only.

---

*This specification contains no calibration payload, proprietary binary, private VIN, or owner identity. It defines evidence, authorization, identity, and verification boundaries for lawful sixth-range work.*
