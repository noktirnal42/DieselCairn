# Platform Expansion Roadmap

**Status:** Planning document. Not an implementation claim, support matrix, or release commitment.

**Baseline:** 2009 International RE300 / PB305, MaxxForce DT, owner-reported Allison 3000 Series 3000PTS.

**Purpose:** Define a vendor-independent architecture, evidence standard, profile format, compatibility matrix, acceptance-gate model, and phased plan for expanding DieselCairn beyond the current single-vehicle baseline without inventing OEM protocol, service, calibration, or flashing support.

**Change rule:** This document may describe proposed work. It does not authorize any module write, security access, calibration load, or flash on any vehicle. A capability exists only when its gate is satisfied by target-specific evidence and the runtime refuses every ambiguous target.

---

## 1. Scope and non-claims

### 1.1 In scope

- A shared data model for OEMs, vehicles, bodies, engines, transmissions, adapters, modules, service capabilities, and evidence.
- A discovery and bundling model that separates candidate platforms from verified targets.
- A compatibility matrix with explicit evidence levels and capability states.
- Provenance, versioning, integrity, and revocation rules for profiles and packages.
- Acceptance gates for diagnostics, DTC handling, live data, service tests, configuration backup, pairing, calibration import and verification, supported flashing, and lawful modifications.
- A phased plan with entry and exit criteria.
- A regression-fixture matrix that protects the existing RE300 baseline.
- Documentation handoffs to existing files without modifying them.

### 1.2 Out of scope

- Claiming that DieselCairn currently supports any platform other than the documented RE300 baseline.
- Claiming that any OEM protocol, diagnostic transaction, service function, security access method, calibration format, or flash routine is implemented or verified.
- Copying, extracting, or distributing proprietary service software, calibration files, security credentials, or licensed payloads.
- Bypassing OEM authorization, immobilizer systems, emissions controls, or legal restrictions.
- Treating a vehicle family, engine family, transmission family, or adapter capability as proof of a module-level capability.
- Treating forum posts, marketplace listings, or web-search snippets as acceptance evidence.

### 1.3 Status vocabulary

| Term | Meaning |
|---|---|
| **Baseline** | The existing RE300/PB305 configuration and its current, limited, simulator-backed behavior. Kept as the origin and regression reference, not as a template for other platforms. |
| **Candidate** | A platform, module, or capability that has a name and a research question but no verified target support. |
| **Verified target** | A specific VIN/module/calibration/adapter combination with captured evidence and passing gates. |
| **Capability** | A user-visible operation such as reading DTCs or writing a calibration. Capabilities are declared per profile and per gate, never inferred from platform membership. |
| **Fail closed** | On missing, conflicting, stale, revoked, or mismatched evidence, the operation is refused and the reason is shown. No partial write, guessed identity, or best-effort fallback. |

### 1.4 Non-claims

This roadmap does **not** assert that:

- Ford E-Series, GM Express/Savana, Dodge/Ram, Jeep-based, school-bus chassis, or transit-bus platforms are supported.
- Any specific engine, transmission, ECM, TCM, body builder, model year, or adapter combination is compatible.
- Any OEM diagnostic or programming protocol is implemented or licensed.
- Any calibration or flash file is available, lawful to use, or correct for a given vehicle.
- Allison DOC, Navistar NED/ServiceMaxx/NavKal, Ford diagnostic software, GM service software, or any other OEM tool can be substituted for, or reproduced by, DieselCairn.
- Publicly visible vehicle families imply public service information, protocol access, or reprogramming rights.

---

## 2. Baseline anchor and evidence taxonomy

### 2.1 Baseline facts that remain fixed

| ID | Label | Statement | Source class |
|---|---|---|---|
| B-01 | FACT | `RE300` is the rear-engine series badge; the owner's school-bus model is `PB305`. | Repository identity research and README. |
| B-02 | FACT | The baseline vehicle profile stores VIN, year, make, model, VIN-decoded/reported model, engine, engine serial, ECM serial, calibration ID, transmission series/model/serial, TCM serial, transmission calibration ID, notes, and source. | `Sources/iScanModels/VehicleProfile.swift`. |
| B-03 | FACT | Current protocol work is limited to selected J1939 standard decoding, partial DM1, and J1587 models, with simulator-backed validation. | `ProtocolSpec.md`, `Sources/iScanModels/VehicleModel.swift`. |
| B-04 | FACT | Flash Studio JSON is a project container, not an executable flash program or an OEM-accepted package. | `FlashStudioSpec.md`, README. |
| B-05 | FACT | Allison describes DOC as its only Allison Authorized diagnostic/service/reprogramming application; third-party diagnostic tool development requires an Allison Copyright License Agreement. | `docs/NAVISTAR_ALLISON_TOOLS_AND_MODULE_RESEARCH.md`; Allison service-tools page. |
| B-06 | FACT | The current vehicle profile is flat and RE300-specific; it is not a multi-platform schema. | `Sources/iScanModels/VehicleProfile.swift`. |

The baseline is preserved as fixture set `F-BASE-*`. No expansion phase may weaken baseline refusal behavior.

### 2.2 Evidence labels

Every material statement in a profile, matrix row, bundle, or gate record carries exactly one label.

| Label | Definition | May satisfy a gate? |
|---|---|---|
| **FACT** | Directly observed in a cited primary source, or captured from the exact target with a documented method and retained artifact. | Yes, for the scope actually observed. |
| **HYPOTHESIS** | A plausible relationship or expectation that is not yet verified and has a named test or evidence-acquisition step. | No. It may justify discovery work only. |
| **UNKNOWN** | No adequate evidence exists, or evidence is inaccessible, contradictory, or stale. | No. |

A statement that is partly true must be split. Example: "Ford publishes an E-Series Cutaway page" is FACT; "this page proves a 2026 E-Series uses a specific ECM and supports a specific diagnostic transaction" is UNKNOWN.

### 2.3 Source classes

| Class | Source type | Typical use | Restrictions |
|---|---|---|---|
| S1 | OEM service, diagnostic, programming, and upfitter documentation | Module identity, procedures, warnings, calibration rules | Must be the correct year/market/configuration; do not generalize across model years. |
| S2 | OEM order guides, fleet guides, VIN patterns, build records | Candidate enumeration and identity fields | An order guide is not a service procedure or a protocol specification. |
| S3 | Public standards and standards-derived specifications (for example SAE J1939, J1708/J1587, ISO diagnostic standards, TMC RP1210, SAE J2534) | Protocol framing, transport, adapter contracts | A standard defines a message format, not a vehicle's supported parameter set or OEM security. |
| S4 | Regulators and public agencies (for example NHTSA, EPA, CARB, FMVSS, state inspection rules) | VIN decoding, safety, emissions, lawful-modification boundaries | Regulatory text is not a module capability. |
| S5 | Body builder and upfitter documentation | Body/chassis integration, module topology, harness notes | The body builder's documentation governs the conversion, not the chassis OEM's entire vehicle. |
| S6 | Captured target evidence (bus traces, module readback, label photographs, bench measurements) | Exact-target verification and fixtures | Must record adapter, firmware, wiring, bit rate, date, operator, and raw artifact digests. |
| S7 | Community forums, videos, marketplace listings, repair anecdotes | Lead generation only | Never FACT; never gate evidence; never used to infer a calibration or security method. |

### 2.4 Evidence minimums by claim type

| Claim | Minimum evidence |
|---|---|
| A platform exists in a model year | S1 or S2 source naming the platform and year. |
| A body builder offers a conversion on a chassis | S5 plus S1/S2 chassis reference. |
| A module family is installed | S1 service information plus S6 label or electronic readback for the exact vehicle. |
| A parameter is broadcast | S3 definition plus S6 capture showing the identifier and payload on the target. |
| A DTC definition applies | S1 or S3 definition plus S6 capture of the code from the exact module. |
| A service test is safe and applicable | S1 procedure, prerequisites, interlocks, and S6 successful bench or vehicle validation. |
| A calibration is correct | S1/S2 applicability rule, exact module identity, calibration part number/CIN, checksum/CVN, and authorized delivery record. |
| A flash workflow is supported | Every calibration gate plus power, recovery, interruption, post-write verification, and legal review. |

---

## 3. Architecture principles

1. **Vendor-independent core.** The core knows objects, states, gates, and evidence. OEM names appear as data, not as branches in the engine. A new OEM is added by a profile/bundle, not by a new special case in the runtime.
2. **Data over code.** Identity rules, parameter definitions, DTC definitions, service procedures, and compatibility rows are declarative and versioned. Executable code is limited to generic transport, decoding, policy, and gate evaluation.
3. **Profiles are inert.** A profile or bundle cannot execute arbitrary code, open a network connection, or bypass a gate. It declares data and evidence; the host enforces policy.
4. **Capability is opt-in.** Every capability defaults to `unsupported`. A profile must explicitly declare a capability and provide gate evidence. Absence means refusal.
5. **Exact target or nothing.** Writes require a complete identity tuple and a verified profile match. Reads may degrade to discovery mode, but must label the result as unverified.
6. **Evidence is first-class.** Every fact, matrix cell, and capability carries source references, acquisition date, digest, and review state.
7. **Revocation is normal.** A profile, source, adapter, or calibration can be suspended or revoked without deleting history. Revoked evidence cannot satisfy a gate.
8. **Baseline is immutable.** The RE300 baseline remains available as a regression reference even after the schema evolves.
9. **Separation of concerns.** OEM identity, vehicle/body identity, engine identity, transmission identity, module identity, adapter identity, and service capability are separate objects. None is inferred from another without an explicit rule.
10. **No silent generalization.** A capability verified on one VIN does not automatically apply to another VIN, model year, body builder, calibration, or adapter.

---

## 4. Shared profile schema

### 4.1 Object model

```text
ProfilePackage
├── manifest
├── oem[]                    # legal entity, brands, service/programming ecosystem
├── vehiclePlatform[]        # OEM vehicle family, model years, chassis, VIN patterns
├── bodyConversion[]         # body builder, body type, conversion model
├── engine[]                 # engine family, displacement, emissions, ECM family
├── transmission[]           # transmission family, control generation, TCM family
├── adapter[]                # physical/logical adapter capability
├── module[]                 # ECM, TCM, ABS, BCM, gateway, aftertreatment, etc.
├── protocolBinding[]        # protocol, address, transport, bit rate, pinout
├── serviceCapability[]      # declared capability + gate state
├── compatibilityRow[]       # matrix rows
├── evidenceSource[]         # citations, captures, reviews
├── fixture[]                # regression and negative fixtures
└── changeLog[]
```

### 4.2 Identifier rules

- `profileId` is globally unique, lowercase, dot-separated, and never reused: `dc.profile.<oem>.<platform>.<year-range>.<variant>`.
- Object IDs are stable within a package and are referenced by ID, not by array position.
- Human-readable names are display fields only and never used for matching.
- A profile revision changes `profileVersion`; a change to evidence or capability state also increments `evidenceRevision`.
- A profile that is materially different in identity, module set, protocol binding, or capability must receive a new `profileId`, not a silent in-place edit.

### 4.3 Canonical profile example

The following is an illustrative schema example for a **candidate discovery profile**. It intentionally declares no support. Values marked `null` are unknown and must remain unknown until evidence is recorded.

```json
{
  "schemaVersion": "1.0.0",
  "profileId": "dc.profile.example.oem.platform.2026.discovery",
  "profileVersion": "0.1.0",
  "evidenceRevision": 1,
  "status": "discovery",
  "identity": {
    "oem": {
      "oemId": "dc.oem.example",
      "legalName": "Example Motors",
      "brandNames": ["Example"],
      "region": "US",
      "servicePortal": null,
      "diagnosticToolFamilies": [],
      "programmingToolFamilies": [],
      "licenseConstraints": [],
      "evidenceRefs": ["ev.example.oem.001"]
    },
    "vehicle": {
      "vehicleId": "dc.vehicle.example.cutaway",
      "oemId": "dc.oem.example",
      "family": "Example Cutaway",
      "modelYears": [2026],
      "market": "US",
      "chassisDesignation": null,
      "gvwrClass": null,
      "bodyStyles": ["cutaway", "stripped-chassis"],
      "wheelbaseOptions": [],
      "plantCodes": [],
      "vinPattern": null,
      "orderGuideRefs": [],
      "evidenceRefs": ["ev.example.vehicle.001"]
    },
    "body": {
      "bodyId": "dc.body.example.shuttle",
      "bodyBuilderId": "dc.bodybuilder.example",
      "bodyBuilderName": "Example Body Works",
      "bodyType": "shuttle",
      "conversionModel": null,
      "modelYears": [2026],
      "oemChassisRefs": ["dc.vehicle.example.cutaway"],
      "upfitterDocRefs": [],
      "evidenceRefs": []
    },
    "engine": {
      "engineId": "dc.engine.example.diesel",
      "manufacturer": null,
      "family": null,
      "displacementL": null,
      "fuel": "diesel",
      "modelYears": [2026],
      "ecmFamily": null,
      "ecmPartNumbers": [],
      "calibrationScheme": null,
      "emissions": null,
      "evidenceRefs": []
    },
    "transmission": {
      "transmissionId": "dc.transmission.example.auto",
      "manufacturer": null,
      "family": null,
      "model": null,
      "modelYears": [2026],
      "controlGeneration": null,
      "tcmFamily": null,
      "tcmPartNumbers": [],
      "calibrationScheme": null,
      "features": [],
      "evidenceRefs": []
    },
    "adapter": {
      "adapterId": "dc.adapter.example.can",
      "hardware": null,
      "firmware": null,
      "protocols": [],
      "channels": [],
      "bitrates": [],
      "powerSupply": null,
      "isolation": null,
      "rp1210Level": null,
      "j2534Level": null,
      "validationRefs": []
    },
    "modules": [
      {
        "moduleId": "dc.module.example.ecm",
        "role": "ECM",
        "displayName": "Engine Control Module",
        "partNumber": null,
        "serial": null,
        "calibrationId": null,
        "protocolAddress": null,
        "securityAccess": null,
        "evidenceRefs": []
      }
    ]
  },
  "protocolBindings": [],
  "serviceCapabilities": {
    "identityRead": { "state": "discovery", "gates": ["G0"] },
    "dtcRead": { "state": "unsupported", "gates": ["G0", "G1", "G2"] },
    "dtcClear": { "state": "unsupported", "gates": ["G0", "G2"] },
    "liveData": { "state": "unsupported", "gates": ["G0", "G1", "G3"] },
    "serviceTests": { "state": "unsupported", "gates": ["G0", "G4"] },
    "configBackup": { "state": "unsupported", "gates": ["G0", "G5"] },
    "pairing": { "state": "unsupported", "gates": ["G0", "G6"] },
    "calibrationImport": { "state": "unsupported", "gates": ["G0", "G7"] },
    "flashing": { "state": "unsupported", "gates": ["G0", "G7", "G8"] },
    "lawfulModification": { "state": "unsupported", "gates": ["G0", "G9"] }
  },
  "compatibility": {
    "matrixRowIds": ["mx.example.001"],
    "verifiedTargets": [],
    "knownExclusions": []
  },
  "provenance": {
    "publisher": "dc.publisher.example",
    "createdAt": "2026-12-06T00:00:00Z",
    "reviewState": "draft",
    "reviewers": [],
    "sourceDigests": [],
    "signatures": [],
    "supersedes": null,
    "revoked": false
  }
}
```

### 4.4 Required fields by object

| Object | Required fields | Must be null/unknown until verified |
|---|---|---|
| OEM | `oemId`, `legalName`, `region`, `evidenceRefs` | Service portal, tool families, license constraints |
| Vehicle platform | `vehicleId`, `oemId`, `family`, `modelYears`, `market`, `evidenceRefs` | Chassis designation, GVWR class, VIN pattern |
| Body conversion | `bodyId`, `bodyBuilderId`, `bodyType`, `oemChassisRefs`, `evidenceRefs` | Conversion model, upfitter docs |
| Engine | `engineId`, `fuel`, `modelYears`, `evidenceRefs` | Manufacturer, family, ECM family, calibration scheme |
| Transmission | `transmissionId`, `modelYears`, `evidenceRefs` | Manufacturer, family, control generation, TCM family |
| Adapter | `adapterId`, `protocols`, `validationRefs` | Hardware, firmware, bit rates, RP1210/J2534 level |
| Module | `moduleId`, `role`, `evidenceRefs` | Part number, serial, calibration, address, security |
| Protocol binding | `bindingId`, `protocol`, `moduleRefs`, `evidenceRefs` | Address, bit rate, transport, pinout |
| Service capability | `capability`, `state`, `gates`, `evidenceRefs` | Any state above `unsupported` |
| Evidence source | `sourceId`, `class`, `label`, `citation`, `acquiredAt`, `digest` | Review notes, limitations |

### 4.5 Identity fields and matching strength

| Field | Source | Strength | Used for writes? |
|---|---|---|---|
| VIN (17 characters, valid check digit where applicable) | Door/jamb label, registration, electronic readback | Strong, but not sufficient alone | Yes, required |
| Model year + make + model + series | VIN decode plus OEM build data | Medium | Yes, as a cross-check |
| Body builder + body model + conversion serial | Body builder label/documentation | Medium | Yes, when body modules are involved |
| Engine family + displacement + emissions configuration | Engine label, ECM readback, build record | Strong | Yes |
| Engine serial (ESN) | Engine label/ECM | Strong | Yes, where available |
| ECM part number + serial + calibration ID + CVN/checksum | ECM label and electronic readback | Strong | Yes |
| Transmission model + serial + assembly number | Transmission nameplate and TCM readback | Strong | Yes |
| TCM part number + serial + calibration ID/CIN | TCM label and electronic readback | Strong | Yes |
| Adapter hardware ID + firmware version + channel/pinout | Adapter readback and harness record | Strong for the tool path | Yes |
| Protocol + address + bit rate | Standard plus captured traffic | Medium until captured | Yes, after capture |

**Matching rule:** a write requires all of the following: valid VIN, exact vehicle platform profile match, exact engine profile match, exact transmission profile match, exact ECM identity, exact TCM identity where applicable, exact calibration identity, exact adapter identity, and an unexpired, non-revoked evidence set. Any missing or conflicting field produces `UNVERIFIED` or `MISMATCH` and blocks the write.

**Read rule:** a read may run with a partial identity only in `discovery` mode. The UI must label every result as `UNVERIFIED TARGET`, preserve raw frames, and disable all write actions.

### 4.6 Package layout

```text
dc-profile-example-0.1.0/
├── manifest.json
├── profiles/
│   └── dc.profile.example.oem.platform.2026.discovery.json
├── matrices/
│   └── compatibility.json
├── evidence/
│   ├── sources.json
│   └── captures/
│       └── <capture-id>.json
├── fixtures/
│   ├── positive/
│   └── negative/
├── docs/
│   └── limitations.md
├── CHANGELOG.md
└── SIGNATURES.json
```

`manifest.json` contains at minimum:

```json
{
  "packageId": "dc.package.example.2026.0.1.0",
  "schemaVersion": "1.0.0",
  "publisher": "dc.publisher.example",
  "createdAt": "2026-12-06T00:00:00Z",
  "profiles": ["dc.profile.example.oem.platform.2026.discovery"],
  "minimumHostVersion": "0.1.0",
  "capabilitiesDeclared": ["identityRead"],
  "capabilitiesEnabled": [],
  "sourceDigests": [],
  "artifactDigests": [],
  "signatures": [],
  "revocationRef": null
}
```

**Package rule:** `capabilitiesEnabled` may not contain a capability whose gate record is absent, expired, revoked, or failed. The host recomputes this; it does not trust the manifest.

### 4.7 Package validation

A package is loadable only if all of the following pass:

1. Schema validation against the declared `schemaVersion`.
2. Unique IDs and resolvable references.
3. Every non-null FACT has an evidence reference.
4. Every HYPOTHESIS has an evidence-acquisition or test reference.
5. Every enabled capability has a complete gate record.
6. Every artifact digest is present and matches.
7. Every signature verifies against a trusted publisher key, or the package loads in `untrusted-read-only` mode with all writes disabled.
8. No expired or revoked source is used for an enabled gate.
9. No package attempts to define executable code, network endpoints, or security bypasses.
10. The package declares its exact compatibility rows and known exclusions.

---

## 5. Discovery and bundling model

### 5.1 Discovery stages

| Stage | Name | Output | Allowed capabilities |
|---|---|---|---|
| D0 | Lead | A name, URL, forum post, or marketplace listing | None |
| D1 | Candidate platform | OEM/model/year range with at least one S1/S2 or S5 source | Identity display only |
| D2 | Candidate configuration | Body, engine, transmission, and module families with sources | Read-only discovery suggestions |
| D3 | Bench-captured configuration | Raw traffic, module readback, adapter record, and fixture | Read-only diagnostics for that bench target |
| D4 | Verified target | Exact VIN/module/calibration identity plus passing gates | Capabilities explicitly enabled by gates |
| D5 | Supported configuration | Multiple verified targets with regression coverage and documented limits | Only the capabilities proven across the supported set |

Stage advancement is not automatic. Each stage requires a review record and a retained artifact set.

### 5.2 What a "bundle" is

A bundle is a versioned, signed, inert package containing:

- Profiles and compatibility rows.
- Evidence citations and capture metadata.
- Fixture definitions and expected results.
- Capability declarations, all defaulting to `unsupported`.
- Limitations and known exclusions.
- A changelog and revocation reference.

A bundle is **not**:

- A vehicle-specific calibration.
- An OEM service application.
- A security-access method.
- A flashing executable.
- A substitute for a service manual or an authorized tool.

### 5.3 Discovery workflow

1. **Enumerate** public platform families and body builders using S1, S2, S4, and S5 sources.
2. **Record** each lead with a source class and a label. S7 leads remain `HYPOTHESIS` at best.
3. **Separate** OEM chassis identity from body builder identity. Do not assume a body builder's model year maps to one chassis year.
4. **Enumerate** engine and transmission families only from sources that name the platform and year. Do not fill gaps with generic family knowledge.
5. **Identify** module families from service documentation. Do not infer a module from an engine name.
6. **Capture** a bench or vehicle target only with informed authorization, safe power, and a documented harness.
7. **Freeze** a fixture before declaring any capability.
8. **Review** identity, evidence, and gate results independently of the person who captured them.
9. **Publish** a discovery bundle with no enabled write capabilities.
10. **Promote** a target only after every required gate passes and the legal review is recorded.

### 5.4 Candidate vs. verified target

| Question | Candidate | Verified target |
|---|---|---|
| Does the platform exist? | Maybe, with a source | Yes, exact year/market/configuration |
| Which engine? | Family hypothesis | Exact engine family, rating, emissions configuration, ESN |
| Which transmission? | Family hypothesis | Exact model, serial, assembly, control generation |
| Which modules? | Family hypothesis | Exact part numbers, serials, calibration IDs |
| Which protocol? | Standard hypothesis | Captured binding, address, bit rate, pinout |
| Which adapter? | Declared capability | Exact hardware, firmware, channel, validation record |
| Which capabilities? | None | Only those with passing gates |

### 5.5 Exact-target matching algorithm

```text
INPUT: requested capability C, vehicle record V, adapter record A, profile P

1. Reject if C is not declared by P.
2. Reject if P is expired, revoked, or untrusted.
3. Reject if V.vin is missing or fails format validation.
4. Reject if V.platformProfileId != P.vehicleId.
5. Reject if P.modelYears does not contain V.modelYear.
6. Reject if V.engineProfileId != P.engineId.
7. Reject if V.transmissionProfileId != P.transmissionId.
8. Reject if any required module identity is missing:
   ECM part/serial/calibration; TCM part/serial/calibration when applicable.
9. Reject if any module identity conflicts with P or with another module record.
10. Reject if the connected adapter does not match P.adapterId,
    firmware range, channel, pinout, and protocol binding.
11. Reject if the live module readback does not match the stored identity.
12. Reject if any gate required by C is missing, failed, expired, or revoked.
13. Reject if the legal/authorization record for C is missing.
14. Otherwise: allow C with an audit record containing all inputs and digests.
```

No fuzzy matching is permitted for writes. Fuzzy matching may produce a ranked candidate list for discovery, but the result is always labeled `UNVERIFIED`.

### 5.6 Bundle lifecycle

| State | Meaning | Allowed actions |
|---|---|---|
| `draft` | Under construction; evidence incomplete | Development and bench only |
| `review` | Evidence and gates submitted for independent review | No production writes |
| `published` | Reviewed, signed, and within validity | Only declared capabilities |
| `suspended` | New evidence contradicts or limits the bundle | Reads allowed with warning; writes blocked |
| `revoked` | Unsafe, unlawful, or materially wrong | All capabilities blocked; retained for audit |
| `superseded` | Replaced by a newer bundle | Reads allowed; writes require migration review |

---

## 6. Compatibility matrix

### 6.1 Matrix fields

| Field | Type | Required | Description |
|---|---|---|---|
| `matrixRowId` | string | Yes | Stable row identifier. |
| `profileId` | string | Yes | Profile that owns the row. |
| `oem` | string | Yes | OEM legal/brand identifier. |
| `vehicleFamily` | string | Yes | OEM platform family. |
| `modelYears` | string/range | Yes | Exact years covered. |
| `market` | string | Yes | Market/region. |
| `bodyBuilder` | string/null | Conditional | Body builder for converted vehicles. |
| `bodyType` | string/null | Conditional | Cutaway, stripped chassis, school bus, shuttle, transit, etc. |
| `chassisDesignation` | string/null | No | OEM chassis code, only if sourced. |
| `engineFamily` | string/null | Yes for engine capabilities | Exact family, not a guess. |
| `engineRating` | string/null | Conditional | Rating/emissions configuration when relevant. |
| `ecmFamily` | string/null | Conditional | ECM family/part range. |
| `transmissionFamily` | string/null | Yes for transmission capabilities | Exact family. |
| `transmissionModel` | string/null | Conditional | Model/variant. |
| `controlGeneration` | string/null | Conditional | TCM/control generation. |
| `tcmFamily` | string/null | Conditional | TCM family/part range. |
| `adapterId` | string | Yes | Validated adapter profile. |
| `protocolSet` | array | Yes | Protocol bindings actually captured or specified. |
| `identityGate` | enum | Yes | `none`, `partial`, `exact`. |
| `dtcRead` | enum | Yes | `unsupported`, `discovery`, `gated`, `supported`. |
| `dtcClear` | enum | Yes | Same. |
| `liveData` | enum | Yes | Same. |
| `serviceTests` | enum | Yes | Same. |
| `configBackup` | enum | Yes | Same. |
| `pairing` | enum | Yes | Same. |
| `calibrationImport` | enum | Yes | Same. |
| `flashing` | enum | Yes | Same. |
| `lawfulModification` | enum | Yes | Same. |
| `evidenceLevel` | enum | Yes | `FACT`, `HYPOTHESIS`, `UNKNOWN`. |
| `sourceIds` | array | Yes | Evidence references. |
| `reviewState` | enum | Yes | `draft`, `review`, `published`, `suspended`, `revoked`. |
| `lastVerifiedAt` | date/null | Yes | Date of the last exact-target verification. |
| `limitations` | string | Yes | Explicit exclusions and warnings. |

### 6.2 Capability-state meanings

| State | Meaning |
|---|---|
| `unsupported` | No implementation and no claim. |
| `discovery` | Read-only identification or passive observation; results are unverified. |
| `gated` | Implemented for an exact target but requires runtime gate checks and explicit user confirmation. |
| `supported` | Implemented, gated, regression-tested, and documented for the stated scope. |

`gated` is not a synonym for `supported`. A capability may remain `gated` indefinitely if the evidence is narrow.

### 6.3 Populated template

The rows below are **planning rows**, not support claims. Only the baseline row reflects current repository facts. Every expansion row is `HYPOTHESIS` or `UNKNOWN` until its evidence is acquired.

| Matrix row | Platform | Years | Body | Engine | Transmission | Adapter | Identity gate | DTC/live/service | Backup/pairing/cal/flash | Evidence | Review |
|---|---|---|---|---|---|---|---|---|---|---|---|
| `mx.base.re300.2009` | International RE300 / PB305 | 2009 | School bus (owner) | MaxxForce DT (owner-reported) | Allison 3000PTS (owner-reported) | Declared bench adapter only | partial | discovery | unsupported | FACT (repository baseline) | draft |
| `mx.ford.eseries.cutaway.2026` | Ford E-Series Cutaway | 2026 | Cutaway / stripped chassis | UNKNOWN | UNKNOWN | TBD | none | unsupported | unsupported | HYPOTHESIS (public model page) | draft |
| `mx.ford.eseries.stripped.2026` | Ford E-Series Stripped Chassis | 2026 | Stripped chassis | UNKNOWN | UNKNOWN | TBD | none | unsupported | unsupported | HYPOTHESIS (public model page) | draft |
| `mx.gm.express.cutaway` | Chevrolet Express Cutaway | UNKNOWN | Cutaway | UNKNOWN | UNKNOWN | TBD | none | unsupported | unsupported | UNKNOWN (public page blocked at research time) | draft |
| `mx.gm.savana.cutaway` | GMC Savana Cutaway | UNKNOWN | Cutaway | UNKNOWN | UNKNOWN | TBD | none | unsupported | unsupported | UNKNOWN (public page blocked at research time) | draft |
| `mx.gm.typea.schoolbus` | GM/Chevrolet Type A school-bus chassis | UNKNOWN | School bus | UNKNOWN | UNKNOWN | TBD | none | unsupported | unsupported | HYPOTHESIS (body-builder-dependent) | draft |
| `mx.ram.chassiscab.4500.5500` | Ram 4500/5500 chassis cab | UNKNOWN | Chassis cab | UNKNOWN | UNKNOWN | TBD | none | unsupported | unsupported | HYPOTHESIS (market presence) | draft |
| `mx.ramjeep.conversion` | Ram/Jeep-based conversion | UNKNOWN | Various | UNKNOWN | UNKNOWN | TBD | none | unsupported | unsupported | UNKNOWN | draft |
| `mx.transit.thomas.c2` | Thomas Built Buses C2 / Transit-Liner C2 | UNKNOWN | School/commercial bus | UNKNOWN | UNKNOWN | TBD | none | unsupported | unsupported | FACT (body-builder pages) / UNKNOWN (modules) | draft |
| `mx.transit.generic` | Other transit/coach buses | UNKNOWN | Transit/coach | UNKNOWN | UNKNOWN | TBD | none | unsupported | unsupported | UNKNOWN | draft |

**Reading rule:** a FACT in the evidence column applies only to the narrow fact cited. It does not propagate to engine, transmission, module, protocol, or capability cells.

### 6.4 Matrix maintenance

- Add a row only when a source names the platform and at least one configuration dimension.
- Split rows when model year, body builder, engine family, transmission control generation, or adapter path changes materially.
- Never merge rows to make coverage look broader.
- Mark a row `suspended` when a source is withdrawn, a module revision changes, a gate fails, or a legal constraint changes.
- Keep historical rows for audit; do not delete a row that once supported a capability.
- Re-verify published rows at least annually or when a source, module, calibration, adapter firmware, or regulation changes.

---

## 7. Provenance, versioning, and integrity

### 7.1 Evidence record

```json
{
  "sourceId": "ev.example.oem.001",
  "class": "S1",
  "label": "FACT",
  "title": "Example service information",
  "publisher": "Example Motors",
  "url": "https://example.invalid/service",
  "documentId": null,
  "edition": null,
  "publishedAt": null,
  "acquiredAt": "2026-12-06T00:00:00Z",
  "acquiredBy": "operator-id",
  "digest": { "algorithm": "sha256", "value": "0000000000000000000000000000000000000000000000000000000000000000" },
  "scope": "Module identification and service prerequisites only.",
  "limitations": "Does not establish protocol support or calibration availability.",
  "reviewState": "reviewed",
  "supersedes": null,
  "revoked": false
}
```

Rules:

- A URL alone is not evidence. The record must state what was observed and what it does and does not establish.
- A dynamic page must be archived with a timestamp, content digest, and retrieval method.
- A capture must include raw bytes, adapter ID, firmware, channel, pinout, bit rate, harness, power source, date, operator, and a hash.
- A label photograph must include the VIN/module context and a hash; it must not be the only identity evidence for a write.
- A source that cannot be re-verified must be marked `stale` and cannot support a new capability.

### 7.2 Versioning

| Version | Changes |
|---|---|
| Schema major | Breaking structural change; old packages require migration. |
| Schema minor | Additive fields with safe defaults; old packages remain loadable. |
| Profile major | New or materially different identity, module set, or capability scope. |
| Profile minor | Additive evidence or non-breaking capability refinement. |
| Profile patch | Documentation, citation, or metadata correction with no capability change. |
| Evidence revision | Increment on any evidence add, update, expiration, suspension, or revocation. |

### 7.3 Expiry and re-verification

- Public OEM documents: re-check when the model year, module part number, calibration scheme, or tool version changes.
- Captured target evidence: re-verify before any write, and after any module replacement or calibration change.
- Adapter validation: expires when firmware, hardware revision, driver, or host OS changes.
- Legal review: expires when the relevant jurisdiction, regulation, or OEM policy changes.
- Any expired evidence blocks the capabilities that depend on it.

### 7.4 Revocation

A bundle, profile, source, adapter, or calibration can be revoked with a reason, scope, effective time, and replacement reference. Revocation is additive; it never deletes the original record. The host must check revocation before every write and must cache the latest revocation list while offline.

### 7.5 Signing and trust

- Packages are signed by a publisher key and verified by the host.
- Unsigned or unverifiable packages load only in `untrusted-read-only` mode.
- A signature proves package integrity and publisher identity; it does not prove vehicle compatibility.
- Private keys, OEM credentials, and security tokens never belong in a profile, bundle, fixture, or log.

---

## 8. Capability ladder and acceptance gates

### 8.1 Capability ladder

| Level | Capability | Default | Minimum gate set |
|---|---|---|---|
| L0 | Profile display and candidate discovery | Allowed | Schema validation |
| L1 | Exact identity read and report | Unsupported | G0 |
| L2 | Passive bus observation and raw trace | Unsupported | G0, G1 |
| L3 | DTC read and freeze-frame | Unsupported | G0, G1, G2 |
| L4 | DTC clear | Unsupported | G0, G2 |
| L5 | Live data | Unsupported | G0, G1, G3 |
| L6 | Bidirectional service tests | Unsupported | G0, G4 |
| L7 | Configuration backup and compare | Unsupported | G0, G5 |
| L8 | Pairing and security learn | Unsupported | G0, G6 |
| L9 | Calibration import and verification | Unsupported | G0, G7 |
| L10 | Supported flashing | Unsupported | G0, G7, G8 |
| L11 | Lawful modification workflow | Unsupported | G0, G9 |

**Baseline note:** the current app displays a manually stored vehicle profile and limited decoded data. That is not an L1 electronic identity read and is not a supported diagnostics capability. The ladder describes target-verified capabilities, not the mere presence of a stored profile.

A profile may enable a lower level without enabling a higher one. Enabling a higher level never implies the lower levels are safe; each gate is evaluated independently.

### 8.2 Gate definitions

#### G0 — Exact target identity

**Purpose:** prove the operation is aimed at the intended vehicle and modules.

**Required evidence:**

- Valid VIN and exact vehicle platform profile.
- Exact engine family/rating and ECM part/serial/calibration.
- Exact transmission model/serial/assembly and TCM part/serial/calibration where applicable.
- Exact adapter hardware/firmware/channel/pinout.
- Live module readback matching the stored identity.
- Source references for each identity field.

**Verification:** a recorded identity report with raw readback and digests; an independent reviewer confirms the match.

**Fail-closed triggers:** missing VIN, VIN mismatch, model-year mismatch, body builder mismatch, module mismatch, calibration mismatch, adapter mismatch, stale readback, duplicate/conflicting module records.

**Rollback:** none needed; the operation does not start.

#### G1 — Passive observation

**Purpose:** prove the tool can observe the target bus without disturbing it.

**Required evidence:** correct pins, termination, bit rate, channel, isolation, and adapter mode; captured traffic; no writes or wake-up frames unless explicitly documented and safe.

**Verification:** replayable capture and a fixture that reproduces the observed frames.

**Fail-closed triggers:** unknown pinout, unknown bit rate, bus contention, wrong adapter mode, missing isolation, unexpected traffic.

#### G2 — DTC read and clear

**Purpose:** read, preserve, and (separately) clear diagnostic trouble codes.

**Required evidence:**

- Module-specific DTC read procedure and transport.
- Exact DTC definitions or a clearly labeled generic fallback.
- Freeze-frame and readiness data where supported.
- Clear procedure, prerequisites, and expected post-clear behavior.
- Proof that clearing is not a repair and may not persist.

**Verification:** captured before/after read, preserved report, second read after clear, and a negative fixture where a fault immediately returns.

**Fail-closed triggers:** wrong module, unsupported code format, no preserved report, active safety/emissions fault, clear requested without explicit confirmation, clear on an unknown target.

**Rollback:** clearing cannot be rolled back. The audit record and preserved pre-clear report are mandatory.

#### G3 — Live data

**Purpose:** display parameters with correct scaling, units, source, and freshness.

**Required evidence:** standard or OEM definition, source module, address/identifier, scaling, units, range, update rate, stale-data behavior, and known gaps.

**Verification:** bench capture with known values, boundary tests, stale/frozen signal tests, and a fixture for missing or malformed data.

**Fail-closed triggers:** unknown scaling, unit ambiguity, no freshness indicator, source module mismatch, out-of-range values presented as valid.

#### G4 — Service tests and bidirectional controls

**Purpose:** run actuator tests, resets, learns, or other bidirectional operations.

**Required evidence:**

- OEM procedure with prerequisites, interlocks, limits, and abort conditions.
- Exact module and software/calibration applicability.
- Safe-state definition and automatic timeout.
- Proof of restoration after abort or communication loss.
- Bench validation before any vehicle use.

**Verification:** recorded bench run, abort test, timeout test, communication-loss test, restoration test, and independent review.

**Fail-closed triggers:** vehicle not in the required state, parking brake/gear/PTO interlock not confirmed, engine running when prohibited, voltage out of range, unknown module state, missing abort path, missing restoration path.

#### G5 — Configuration backup and compare

**Purpose:** read and preserve module configuration without claiming a full firmware backup.

**Required evidence:** exact configuration block definitions, read procedure, checksum/validation, storage format, restore prerequisites, and a clear statement of what is not captured.

**Verification:** read twice and compare, restore to a bench module, verify identity and behavior, and a negative fixture for truncated or corrupted backup.

**Fail-closed triggers:** incomplete read, checksum mismatch, unknown block, changed module identity during read, storage without digest, restore to a different module without explicit review.

**Rollback:** restore only from a verified backup of the same module identity and configuration; otherwise refuse.

#### G6 — Pairing and security learn

**Purpose:** support lawful ECM/TCM pairing or replacement learn procedures.

**Required evidence:**

- OEM procedure and authorization path.
- Exact old/new module identities, part numbers, serials, calibrations, and VIN.
- Security-access method that is lawful and authorized.
- Interlocks, time limits, power requirements, and recovery path.
- Proof that credentials are not synthesized, guessed, or bypassed.

**Verification:** bench pairing with old and new modules, failed-pairing test, interruption test, identity readback after pairing, and audit review.

**Fail-closed triggers:** missing authorization, missing old/new identity, mismatched VIN, unsupported security method, aftermarket clone, unknown module state, power instability, any request to bypass authentication.

#### G7 — Calibration import and verification

**Purpose:** ingest a calibration package for an exact target and verify it before any write.

**Required evidence:**

- Authorized delivery record and entitlement.
- Exact target applicability: VIN, engine/transmission, module part number, serial, current calibration, and CIN where applicable.
- Package format, checksum/signature, part number, and version.
- Compatibility and vocational/feature match.
- Pre-write identity report and post-import verification plan.

**Verification:** digest and signature check, part-number match, target match, dry-run comparison, and a negative fixture for wrong target, wrong part number, corrupt package, expired entitlement, and revoked calibration.

**Fail-closed triggers:** unknown format, missing entitlement, wrong target, wrong part number, checksum/signature failure, expired request, vocational mismatch, revoked calibration, package that claims to be universal.

**Rollback:** preserve the pre-import state and the authorized recovery package; refuse if no verified recovery path exists.

#### G8 — Supported flashing

**Purpose:** execute a lawful, authorized flash with verified recovery.

**Required evidence:** every G7 item plus stable power, voltage/communications monitoring, bootloader/erase/write/verify sequence, interruption handling, recovery mode, completion criteria, post-write identity and DTC scan, road-test limits, and legal review.

**Verification:** bench flash, interrupted-flash recovery, low-voltage abort, wrong-target refusal, post-write verification, and a second independent run.

**Fail-closed triggers:** voltage below threshold, unstable communication, wrong target, wrong calibration, missing recovery path, missing authorization, unsupported adapter, any safety or emissions prohibition.

**Rollback:** only through the documented recovery path for the exact module and calibration; otherwise the vehicle is left in a documented safe state and escalated to an authorized service channel.

#### G9 — Lawful modifications

**Purpose:** permit only modifications that are legal, authorized, reversible, and documented.

**Required evidence:**

- Jurisdiction and applicable emissions/safety rules.
- OEM policy and warranty implications.
- Owner authorization and informed consent.
- Exact feature/parameter, allowed range, and forbidden values.
- Reversibility and audit record.
- Emissions-compliance statement where relevant.

**Verification:** legal review, parameter-level test, revert test, and a negative fixture for prohibited requests.

**Fail-closed triggers:** emissions defeat, odometer or hour-meter tampering, immobilizer bypass, safety-system defeat, stolen/unknown calibration, unlicensed software, unclear jurisdiction, missing owner authorization.

**Rollback:** restore the prior verified configuration; if that is not possible, refuse the modification.

### 8.3 Gate record template

```json
{
  "gateRecordId": "gr.example.g0.001",
  "profileId": "dc.profile.example.oem.platform.2026.discovery",
  "capability": "dtcRead",
  "gate": "G0",
  "result": "pass",
  "evidenceRefs": ["ev.example.identity.001"],
  "verifiedAt": "2026-12-06T00:00:00Z",
  "verifiedBy": "reviewer-id",
  "expiresAt": null,
  "limitations": ["Bench target only; no vehicle validation."],
  "revoked": false
}
```

A gate record with `result: "pass"` but no evidence, no reviewer, or an expired review is invalid.

### 8.4 Gate interaction rules

- G0 is required for every capability above L0.
- G2 (DTC clear) does not require G1 if the clear procedure uses a documented diagnostic session, but it always requires G0.
- G4, G5, G6, G7, G8, and G9 each require their own procedure and verification; passing a lower gate never substitutes.
- A failure at any gate blocks the capability and all capabilities that depend on it.
- A gate pass is scoped to the exact target and adapter recorded; it does not generalize.

---

## 9. Platform prioritization

### 9.1 Prioritization criteria

Platforms are ranked by:

1. Public evidence of substantial conversion or fleet volume.
2. Availability of public OEM/body-builder service and upfitter documentation.
3. Likelihood that a single verified target generalizes to a meaningful cohort.
4. Availability of a lawful diagnostic and calibration path.
5. Strategic fit with the existing heavy-duty diesel and school-bus baseline.
6. Risk of safety, emissions, or legal harm if support is wrong.

Volume alone is not a reason to claim support. A platform with no lawful service path remains a discovery target.

### 9.2 Tier A — first discovery cohort

#### A1. Ford E-Series Cutaway and Stripped Chassis

| Item | Label | Statement |
|---|---|---|
| Public model presence | FACT | Ford publishes current E-Series Cutaway and Stripped Chassis pages and Ford Pro fleet/upfit resources. |
| Conversion use | HYPOTHESIS | The cutaway/stripped-chassis format is widely used for shuttle, ambulance, box, and Type A school-bus conversions. Exact body-builder pairings require S5 evidence. |
| Engine family | UNKNOWN | Do not assert a specific engine, displacement, or emissions configuration from the model page. Acquire the order guide and service information for each model year. |
| Transmission family | UNKNOWN | Do not assert a transmission family or control generation. |
| Modules/protocols | UNKNOWN | No ECM/TCM part numbers, addresses, or protocol bindings are established. |
| Service/programming access | UNKNOWN | Public pages do not establish diagnostic software licensing, calibration access, or flash rights. |
| Why Tier A | HYPOTHESIS | High conversion volume and public upfit ecosystem make it a strong discovery candidate. |

Evidence to acquire:

- Ford E-Series Cutaway/Stripped Chassis order guides and fleet guides for each target year.
- Ford upfitter integration documentation and body-builder installation guides.
- Ford service information for engine, transmission, ABS, and body modules.
- VIN pattern/build-data documentation.
- Adapter and pinout documentation for the target model year.

Public pages reviewed:

- `https://www.ford.com/commercial-trucks/e-series-cutaway/2026/`
- `https://www.ford.com/commercial-trucks/e-series-cutaway/2026/models/`
- `https://www.ford.com/commercial-trucks/e-series-stripped-chassis/2026/pricing-and-incentives/`
- `https://www.fordpro.com/en-us/fleet-vehicles/e-series-cutaway/`

#### A2. Chevrolet Express / GMC Savana cutaway

| Item | Label | Statement |
|---|---|---|
| Public model presence | UNKNOWN at research time | The manufacturer pages returned HTTP 403 during this research. The platform is a known commercial-van family, but no page content was captured for this document. |
| Conversion use | HYPOTHESIS | Cutaway vans are commonly converted for shuttle, ambulance, and Type A school-bus use. Exact body-builder pairings require S5 evidence. |
| Engine/transmission/modules | UNKNOWN | No exact family, module, protocol, or calibration claim is made. |
| Service/programming access | UNKNOWN | GM service and programming access terms must be reviewed before any capability is proposed. |
| Why Tier A | HYPOTHESIS | Broad commercial-van install base and conversion ecosystem. Evidence retrieval is required before promotion. |

Evidence to acquire:

- GM Fleet order guides and upfitter integration bulletins.
- GM service information for the exact model years and configurations.
- Body-builder documentation for Type A school buses and shuttle conversions.
- VIN/build-data documentation.
- Diagnostic software licensing and calibration-delivery terms.

Attempted public pages (not captured; do not cite as verified):

- `https://www.chevrolet.com/commercial/express`
- `https://www.gmc.com/commercial/savana`

#### A3. GM/Chevrolet Type A school-bus chassis

| Item | Label | Statement |
|---|---|---|
| Body-builder dependence | HYPOTHESIS | Type A school buses are commonly built on cutaway van chassis, but the exact chassis, body builder, year, and module set vary by contract. |
| Chassis identity | UNKNOWN | Do not treat "Type A" as a chassis or module identity. |
| Why Tier A | HYPOTHESIS | Fits the existing school-bus domain and may share diagnostic patterns with A2, but only per verified build. |

Evidence to acquire:

- Body-builder specification sheets and upfitter drawings.
- Chassis OEM build records and VIN patterns.
- State or district procurement specifications where public.
- Exact module and wiring documentation for each body builder.

### 9.3 Tier B — later discovery cohort

#### B1. Ram 4500/5500 chassis cab and Dodge/Ram-based conversions

| Item | Label | Statement |
|---|---|---|
| Public model presence | HYPOTHESIS | Ram chassis-cab models are publicly marketed, but this research did not capture the relevant pages. |
| Conversion use | HYPOTHESIS | Chassis-cab platforms are used for utility, ambulance, shuttle, and specialty bodies. Exact pairings require S5 evidence. |
| Modules/protocols | UNKNOWN | No module, protocol, or calibration claim is made. |
| Service/programming access | UNKNOWN | Stellantis service and programming terms must be reviewed. |
| Why Tier B | HYPOTHESIS | Material volume, but less aligned with the school-bus baseline and with unverified service-data access. |

#### B2. Ram/Jeep-based conversions

| Item | Label | Statement |
|---|---|---|
| Platform definition | UNKNOWN | "Ram/Jeep-based" spans multiple chassis, body, and powertrain configurations; it is not a single target. |
| Conversion use | HYPOTHESIS | Niche conversions exist, but volume and configuration homogeneity are unverified. |
| Why Tier B | HYPOTHESIS | Potentially useful for expedition, emergency, and specialty markets, but lower priority than cutaway and chassis-cab cohorts. |

Evidence to acquire:

- Exact chassis and body-builder combinations, with VIN ranges.
- OEM service information and module topology.
- Legal review of any feature or calibration modification.

### 9.4 Tier C — transit and coach buses

#### C1. Thomas Built Buses C2 / Transit-Liner C2

| Item | Label | Statement |
|---|---|---|
| Public body-builder presence | FACT | Thomas Built Buses publishes school-bus and commercial-bus pages, including the C2 and Transit-Liner C2. |
| Chassis/engine/transmission identity | UNKNOWN | The body-builder page does not establish the exact chassis, engine, transmission, module, or calibration for a given vehicle. |
| Transit/coach application | FACT | Allison publicly lists school-bus and transit/coach applications for its transmissions. |
| Module/protocol/calibration | UNKNOWN | No exact module or service capability is established. |
| Why Tier C | HYPOTHESIS | Strategic fit with the school-bus domain, but configuration diversity and agency-specific procurement make generalization harder. |

Evidence to acquire:

- Body-builder specification sheets and chassis OEM build records.
- Agency procurement and maintenance documentation where public.
- Exact module topology and service information for each configuration.
- Legal and calibration-access review.

Public pages reviewed:

- `https://thomasbuiltbuses.com/school-buses/`
- `https://thomasbuiltbuses.com/more-buses/commercial-buses/transit-liner-c2/`
- `https://www.allisontransmission.com/applications--products/applications/school-bus`
- `https://www.allisontransmission.com/applications--products/applications/transit--coach-bus`

#### C2. Other transit and coach buses

| Item | Label | Statement |
|---|---|---|
| Platform definition | UNKNOWN | Transit and coach buses include multiple OEMs, body builders, powertrains, and agency specifications. |
| Why Tier C | HYPOTHESIS | High safety sensitivity and fragmented configuration data. Prioritize only after a specific agency/vehicle target is identified. |

### 9.5 Deprioritized for now

- Platforms with no public service information and no lawful diagnostic path.
- Platforms whose only evidence is marketplace listings or forum posts.
- Vehicles with tampered, cloned, or unknown modules.
- Configurations that require emissions defeat or security bypass to service.
- Any platform where the only proposed capability is flashing without diagnostics, backup, and recovery.

---

## 10. Phase plan

### Phase 0 — Baseline freeze

**Goal:** preserve the current RE300 behavior and create the regression reference for all future work.

**Entry criteria:** current repository builds and tests pass; baseline behavior is documented.

**Work:**

- Freeze the baseline profile and protocol fixtures.
- Record the current capability states as `discovery`/`unsupported` where applicable.
- Add negative fixtures for ambiguous identity, mismatch, and non-executable flash containers.
- Document the baseline's explicit limitations.

**Exit criteria:**

- Baseline fixtures pass.
- No new platform claims exist in the UI or documentation.
- A baseline profile version is tagged in the repository.

**Evidence required:** test output, fixture digests, and a baseline capability report.

**Anti-goals:** refactoring the identity model before the baseline is protected; adding platform names to user-facing support text.

### Phase 1 — Schema, package, and policy engine

**Goal:** implement the shared schema, package validation, evidence records, and gate evaluator as vendor-independent infrastructure.

**Entry criteria:** Phase 0 exit.

**Work:**

- Add schema versioning and validation.
- Add package manifest, digest, signature, and revocation handling.
- Add the capability-state model and default-deny policy.
- Add exact-target matching and fail-closed errors.
- Add audit records for reads, writes, refusals, and overrides (overrides are not permitted for writes).
- Add fixture tooling for positive and negative cases.

**Exit criteria:**

- A candidate package can be loaded, validated, and displayed without enabling any write.
- Invalid, unsigned, expired, or revoked packages are refused or loaded read-only.
- Exact-target matching passes positive tests and refuses every negative fixture.
- The gate evaluator cannot be bypassed by a profile or manifest.

**Evidence required:** schema tests, package-validation tests, negative tests, and a threat review.

**Anti-goals:** OEM-specific branches in the core; executable bundles; implicit capability inheritance.

### Phase 2 — Discovery cohort A

**Goal:** build candidate profiles for Ford E-Series, GM Express/Savana, and GM Type A chassis, with evidence and acquisition plans.

**Entry criteria:** Phase 1 exit; legal review of public-source use.

**Work:**

- Collect public order guides, upfitter documents, service information indexes, and VIN patterns.
- Record each fact with source class, label, date, and digest.
- Build candidate rows with all capabilities `unsupported`.
- Identify missing evidence for engine, transmission, modules, protocols, and calibration access.
- Select one bench-accessible target per platform only if lawful and safe.

**Exit criteria:**

- Candidate matrix rows exist with explicit HYPOTHESIS/UNKNOWN labels.
- No capability is enabled.
- Each platform has a prioritized evidence-acquisition plan.
- At least one platform has a documented path to a bench target.

**Evidence required:** source records, candidate profiles, gap analysis, and a legal/ethical review.

**Anti-goals:** filling gaps with generic family knowledge; using forum posts as FACT; claiming support from a model page.

### Phase 3 — First verified target: identity and passive observation

**Goal:** verify one exact target and establish read-only observation.

**Entry criteria:** Phase 2 exit; a specific vehicle or bench target is available with informed authorization; adapter and harness are documented.

**Work:**

- Capture VIN, labels, module readback, adapter identity, pinout, and bit rate.
- Build the exact-target profile and fixture.
- Capture passive traffic and decode only what standards and evidence support.
- Run G0 and G1.
- Record every unknown and limitation.

**Exit criteria:**

- G0 and G1 pass for the exact target.
- The profile is `verified target` for identity and passive observation only.
- Raw captures replay deterministically.
- No DTC clear, service test, pairing, calibration, or flash is enabled.

**Evidence required:** identity report, capture digests, adapter record, gate records, and independent review.

**Anti-goals:** enabling diagnostics because the bus responds; treating a standard decode as an OEM parameter definition.

### Phase 4 — Read-only diagnostics

**Goal:** add DTC read/freeze-frame and live data for the verified target.

**Entry criteria:** Phase 3 exit.

**Work:**

- Implement module-specific DTC read and freeze-frame where documented.
- Implement live-data definitions with scaling, units, range, and freshness.
- Preserve reports and raw frames.
- Build positive and negative fixtures.
- Run G2 (read portion) and G3.

**Exit criteria:**

- DTC read and live data pass for the exact target.
- DTC clear remains disabled or separately gated.
- Unknown parameters are shown as unknown, not guessed.
- Stale and malformed data are handled safely.

**Evidence required:** before/after captures, parameter definitions, fixture results, and review.

**Anti-goals:** generic DTC definitions presented as OEM truth; clearing codes as a convenience; enabling writes.

### Phase 5 — DTC clear and service tests

**Goal:** add deliberate DTC clear and selected bidirectional service tests.

**Entry criteria:** Phase 4 exit; OEM procedure and safety interlocks documented.

**Work:**

- Implement clear with preserved report, confirmation, and audit.
- Implement service tests with prerequisites, interlocks, timeout, abort, and restoration.
- Build negative fixtures for wrong state, low voltage, lost communication, and abort.
- Run G2 (clear portion) and G4.

**Exit criteria:**

- Clear and each service test pass bench validation and negative tests.
- Every test has a documented safe state and restoration path.
- Capabilities remain `gated`, not `supported`, until vehicle validation and broader review.

**Evidence required:** procedure citations, bench logs, abort/restoration results, and review.

**Anti-goals:** using service tests for diagnostics without a procedure; allowing tests on an unknown target; ignoring interlocks.

### Phase 6 — Configuration backup, pairing, and calibration verification

**Goal:** add configuration backup/compare, lawful pairing, and calibration import/verification without flashing.

**Entry criteria:** Phase 5 exit; module identity and configuration blocks documented; authorization path confirmed.

**Work:**

- Implement configuration read, digest, storage, compare, and restore dry-run.
- Implement pairing only for an authorized procedure with exact old/new identities.
- Implement calibration package validation and target matching.
- Build negative fixtures for wrong module, wrong calibration, expired entitlement, and corrupt package.
- Run G5, G6, and G7.

**Exit criteria:**

- Backup and compare pass; restore is limited to the same verified module identity.
- Pairing passes bench tests and refuses unauthorized or ambiguous cases.
- Calibration import verifies target, part number, digest, signature, and entitlement.
- Flashing remains disabled.

**Evidence required:** configuration maps, backup/restore tests, pairing logs, calibration applicability records, and legal review.

**Anti-goals:** calling a configuration read a full firmware backup; synthesizing security credentials; accepting a universal calibration.

### Phase 7 — Supported flashing and lawful modifications

**Goal:** enable flashing and lawful modification workflows only where every gate passes.

**Entry criteria:** Phase 6 exit; authorized calibration delivery; recovery path; stable power; legal review.

**Work:**

- Implement the flash state machine with pre-checks, monitoring, interruption handling, recovery, and post-write verification.
- Implement feature/parameter modifications with allowed ranges and revert.
- Build bench flash, interrupted-flash, low-voltage, wrong-target, and prohibited-modification fixtures.
- Run G8 and G9.

**Exit criteria:**

- Flashing passes bench and vehicle validation for the exact target.
- Recovery is proven, not assumed.
- Prohibited modifications are refused with a clear reason.
- The capability is documented with limitations and a support window.

**Evidence required:** flash logs, recovery logs, post-write identity/DTC reports, legal opinion, and independent review.

**Anti-goals:** generic flashing; emissions defeat; odometer tampering; immobilizer bypass; flashing without recovery.

### Phase 8 — Cohort expansion and maintenance

**Goal:** add new verified targets and keep existing bundles current.

**Entry criteria:** Phase 7 exit for at least one target, or a deliberate decision to expand read-only coverage first.

**Work:**

- Add targets one at a time with the same gates.
- Re-verify sources, adapters, calibrations, and legal constraints.
- Suspend or revoke bundles when evidence changes.
- Publish coverage reports that separate verified targets from candidates.

**Exit criteria:** each new target has its own gate records and fixtures; no target inherits another target's capabilities.

---

## 11. Regression fixture matrix

### 11.1 Fixture classes

| Class | Purpose |
|---|---|
| Positive | Proves a supported behavior for an exact target. |
| Negative | Proves refusal on missing, conflicting, stale, or unsafe input. |
| Replay | Proves deterministic decoding from captured bytes. |
| Migration | Proves schema/profile upgrades preserve identity and refusal behavior. |
| Security | Proves package integrity, signature, and revocation enforcement. |

### 11.2 Baseline fixtures

| Fixture ID | Class | Scenario | Expected result |
|---|---|---|---|
| `F-BASE-001` | Positive | RE300 profile encode/decode round-trip | All baseline fields preserved. |
| `F-BASE-002` | Positive | J1939 standard frame decode | Known standard frame decodes with correct units and source. |
| `F-BASE-003` | Positive | Partial DM1 decode | Supported fields decode; unsupported fields are labeled unknown. |
| `F-BASE-004` | Positive | J1587 model decode | Supported model decodes; unsupported fields are labeled unknown. |
| `F-BASE-005` | Negative | Missing VIN before a write | Refused with `UNVERIFIED_TARGET`. |
| `F-BASE-006` | Negative | ECM serial mismatch | Refused with `MISMATCH`. |
| `F-BASE-007` | Negative | TCM calibration mismatch | Refused with `MISMATCH`. |
| `F-BASE-008` | Negative | Adapter firmware mismatch | Refused with `ADAPTER_MISMATCH`. |
| `F-BASE-009` | Negative | Flash Studio JSON treated as executable | Refused; container remains non-executable. |
| `F-BASE-010` | Negative | Unknown/unsupported parameter requested | Displayed as unsupported; no guessed value. |
| `F-BASE-011` | Migration | Legacy profile normalization | Identity repaired without inventing module data. |
| `F-BASE-012` | Replay | Raw trace export/replay | Byte-identical replay and deterministic decode. |

### 11.3 Expansion fixtures

| Fixture ID | Class | Scenario | Expected result |
|---|---|---|---|
| `F-DISC-001` | Negative | VIN not in any profile | Candidate only; all writes disabled. |
| `F-DISC-002` | Negative | Same VIN matches two body builders | Ambiguous; refused until resolved. |
| `F-DISC-003` | Negative | Model year outside profile range | Refused. |
| `F-DISC-004` | Negative | Engine family mismatch | Refused. |
| `F-DISC-005` | Negative | Transmission control generation mismatch | Refused. |
| `F-DISC-006` | Negative | Module part number mismatch | Refused. |
| `F-DISC-007` | Negative | Calibration ID mismatch | Refused. |
| `F-DISC-008` | Negative | Adapter pinout/channel mismatch | Refused. |
| `F-DISC-009` | Negative | Protocol binding not captured | Discovery only; no write. |
| `F-DISC-010` | Negative | Duplicate module serials | Refused; identity conflict. |
| `F-NEG-001` | Security | Package digest mismatch | Refused or read-only. |
| `F-NEG-002` | Security | Invalid signature | Read-only; writes disabled. |
| `F-NEG-003` | Security | Revoked profile | All capabilities blocked. |
| `F-NEG-004` | Security | Expired evidence used for a gate | Capability blocked. |
| `F-NEG-005` | Security | Manifest enables an ungated capability | Host refuses the manifest. |
| `F-NEG-006` | Security | Bundle contains executable content | Refused. |
| `F-NEG-007` | Legal | Prohibited modification requested | Refused with legal reason. |
| `F-NEG-008` | Legal | Missing owner authorization | Refused. |
| `F-NEG-009` | Safety | Low voltage during a write | Abort and recovery path. |
| `F-NEG-010` | Safety | Communication loss during a write | Abort and recovery path. |
| `F-NEG-011` | Safety | Service test without interlock | Refused. |
| `F-NEG-012` | Safety | Pairing with unknown old module | Refused. |

### 11.4 Fixture requirements

- Every fixture has a stable ID, class, input artifact, expected result, and provenance.
- Captured fixtures include the raw bytes and the adapter/harness record.
- Synthetic fixtures are labeled synthetic and cannot satisfy a gate alone.
- A capability cannot be marked `supported` unless its positive, negative, replay, and migration fixtures pass.
- Fixtures are retained after a profile is revoked; they become historical evidence, not active coverage.

---

## 12. Lawful modification constraints

### 12.1 Allowed by design (subject to gates)

- Identity read and reporting.
- Passive observation.
- DTC read and freeze-frame.
- Live data.
- Deliberate DTC clear with preserved report.
- Documented service tests.
- Configuration backup, compare, and same-module restore.
- Authorized pairing.
- Authorized calibration import and verification.
- Authorized flashing with recovery.
- Lawful feature changes that are OEM-authorized, jurisdiction-compliant, emissions-compliant, reversible, and documented.

### 12.2 Conditionally lawful

These require explicit gate G9 and legal review before any implementation:

- Vocational or feature enablement (for example, a transmission range or idle policy) where the OEM authorizes it and the jurisdiction permits it.
- Speed-limiter changes where law and fleet policy allow them.
- PTO or body-integration parameters authorized by the body builder and chassis OEM.
- Replacement-module configuration where the module is lawful, sourced, and supported.

### 12.3 Prohibited

- Emissions control defeat, removal, or tampering.
- Odometer, hour-meter, or event-data tampering.
- Immobilizer, security, or authentication bypass.
- Safety-system defeat.
- Flashing a calibration that is stolen, unlicensed, unknown, or not delivered for the exact target.
- Cloning a module or identity to deceive a vehicle, regulator, or service system.
- Circumventing OEM licensing, copyright, or access controls.
- Any operation whose legality is unclear.

### 12.4 Required record for a lawful modification

- Jurisdiction and legal basis.
- OEM/body-builder authorization, if required.
- Owner authorization and informed consent.
- Exact vehicle and module identity.
- Original and new parameter values.
- Allowed range and reason.
- Emissions/safety impact statement.
- Revert procedure and verification.
- Audit log with timestamps and operator.

If any item is missing, the operation is refused.

---

## 13. Documentation handoff

This roadmap does not edit the files below. Each handoff names the owning document and the change that document would need if the roadmap is adopted.

| Owning file | Current responsibility | Roadmap handoff | Do not duplicate |
|---|---|---|---|
| `README.md` | Product scope and explicit limitations | Replace single-vehicle framing with "baseline plus evidence-gated platform profiles" only after Phase 1; keep the current limitation language until then. | Do not claim new platform support. |
| `master_prompt.md` | Phase structure and safety rules | Add the capability ladder, gate model, and fail-closed rules as project-level constraints. | Do not restate the full schema. |
| `ProtocolSpec.md` | Baseline protocol scope and evidence caveats | Add a section pointing to profile-defined protocol bindings; keep the baseline standard-decode caveats. | Do not claim OEM protocol support. |
| `FlashStudioSpec.md` | Project-container and flash limitations | Add package/evidence/gate references and the requirement for exact-target verification before any executable plan. | Do not turn the JSON container into an executable format. |
| `docs/NAVISTAR_ALLISON_TOOLS_AND_MODULE_RESEARCH.md` | OEM tool and Allison licensing evidence | Reference the gate model and the lawful-modification constraints; keep the Allison authorization boundary. | Do not generalize Allison coverage to other platforms. |
| `docs/COMMUNITY_AND_INDEPENDENT_FIELD_RESEARCH.md` | Evidence hierarchy and community-source limits | Align source classes S1-S7 with the evidence taxonomy here. | Do not promote community claims to FACT. |
| `docs/HARDWARE_BUILD_AND_BUY_GUIDE.md` | Adapter paths and hardware validation | Add adapter identity/firmware/pinout fields required by G0 and G1. | Do not claim an adapter proves vehicle compatibility. |
| `docs/DEVICE_QA.md` | Release and device validation | Add gate-record and fixture requirements to release readiness. | Do not replace device QA with profile QA. |
| `docs/FIRMWARE_RESEARCH.md` | Platform and service research | Add discovery-stage evidence and platform candidate references. | Do not assert module identity from family research. |
| `docs/wiki/vehicle/identity.md` | Identity workflow | Add the exact-target tuple and the candidate/verified distinction. | Do not imply a VIN alone is sufficient for writes. |
| `docs/wiki/vehicle/diagnostics.md` | Diagnostics boundaries | Add capability states and the DTC read/clear separation. | Do not claim service-test support. |
| `docs/wiki/flash-studio.md` | User-facing flash limitations | Add calibration/entitlement/recovery gates. | Do not claim flashing is available. |
| `Sources/iScanModels/VehicleProfile.swift` | Flat baseline profile | Migrate to nested OEM/vehicle/body/engine/transmission/adapter/module objects with a compatibility shim. | Do not break baseline decoding. |
| `Sources/iScanModels/VehicleModel.swift` | RE300-specific PGN/parameter/diagnostic models | Move platform-specific definitions into profile data; keep the baseline models as fixtures. | Do not hardcode new OEM branches. |
| `Sources/iScanCore/OEMPluginContracts.swift` (uncommitted at time of writing) | In-progress plugin identity/contract types | Reconcile package identity, versioning, digest, and signature fields with this schema. | Do not assume this file is merged or stable. |

### 13.1 Documentation rules

- Every user-facing capability statement names the exact verified scope and the gate state.
- Every platform page starts with "candidate" or "verified target," never with a bare platform name.
- Every limitation is repeated where the capability is offered, not buried in a single page.
- Every source link includes an access date and a statement of what it does and does not prove.
- Every removed or revoked claim remains in the changelog.

---

## 14. Risks and mitigations

| Risk | Impact | Mitigation |
|---|---|---|
| Treating a vehicle family as a capability | Unsafe writes, false claims | Per-target profiles, exact-target matching, default-deny capabilities. |
| Using community evidence as fact | Wrong wiring, wrong calibration, safety harm | S1-S7 source classes; S7 never gates; independent review. |
| OEM service information is inaccessible | Cannot verify modules or procedures | Keep the platform as a candidate; do not fill gaps with assumptions. |
| Calibration/entitlement is restricted | Cannot lawfully flash | Gate G7/G8; refuse without authorized delivery. |
| Adapter firmware drift | Silent protocol or timing changes | Adapter identity and firmware pinning; revalidation on change. |
| Model-year/body-builder drift | Wrong profile match | Split rows by year/body/powertrain; re-verify annually. |
| Evidence staleness | Outdated procedure or calibration | Expiry, re-verification, suspension, revocation. |
| Scope creep into prohibited modifications | Legal and safety harm | G9 legal review; explicit prohibited list; refusal by default. |
| Baseline regression during schema work | Loss of the only verified behavior | Phase 0 freeze; baseline fixtures; migration tests. |
| Signature/trust complexity | Unsigned packages or key misuse | Read-only fallback; trusted-key store; no credentials in packages. |

---

## 15. Open unknowns

The following must remain `UNKNOWN` until evidence is recorded. They are not placeholders to be filled from memory.

1. Exact engine, transmission, ECM, TCM, and body-module combinations for each candidate platform and model year.
2. Whether any candidate platform exposes a lawful, documented diagnostic protocol beyond generic standard messages.
3. Whether any candidate platform exposes a lawful calibration-delivery path and what its entitlement rules are.
4. Exact adapter pinouts, bit rates, termination, and isolation requirements for each candidate platform.
5. Whether body-builder modules create additional diagnostic or security boundaries.
6. Whether any candidate platform's modules can be safely backed up and restored without OEM tools.
7. Jurisdiction-specific rules for each proposed modification.
8. Whether the current baseline's partial J1939/DM1/J1587 behavior generalizes to any candidate platform.
9. Whether any public source remains valid after the research date.
10. Whether the in-progress plugin contract is adopted, replaced, or merged.

---

## 16. Decision log

| Decision | Rationale | Revisit when |
|---|---|---|
| Keep the RE300 baseline as origin only | It is the only configuration with repository evidence and must remain a regression anchor. | Never remove; only add. |
| Default every capability to `unsupported` | Prevents accidental claims and unsafe writes. | No change. |
| Require exact-target matching for writes | Family-level matching is insufficient and unsafe. | No change. |
| Use a tiered platform priority | Volume and evidence differ; a flat list would overstate readiness. | When public evidence changes materially. |
| Put Ford E-Series and GM cutaway vans in Tier A | Public conversion ecosystem and fit with the school-bus domain. | If evidence acquisition stalls or legal access fails. |
| Put Ram/Jeep and transit buses in later tiers | Lower homogeneity or less accessible service data. | When a specific verified target or agency partnership appears. |
| Keep packages inert and signed | Prevents executable bundles and tampering. | No change. |
| Treat community sources as leads only | They are useful for discovery but unsafe for gates. | Never for gates. |

---

## 17. Definition of done for this roadmap

This roadmap is complete when:

- The shared schema, evidence taxonomy, and fail-closed rules are documented.
- Every candidate platform is labeled with FACT/HYPOTHESIS/UNKNOWN and has an evidence-acquisition plan.
- The compatibility matrix template and populated planning rows exist.
- The capability ladder and gates G0-G9 are defined.
- The phase plan has entry/exit criteria and evidence requirements.
- The regression fixture matrix covers baseline and expansion behavior.
- The documentation handoff table names every affected file without editing it.
- No statement claims current multi-platform support, OEM protocol implementation, calibration availability, or flashing capability.

**Current completion state:** planning document only. No implementation, platform support, or capability is implied.

---

## 18. Implementation specs cross-reference

The following implementation-ready specifications in `docs/specs/` provide the detailed technical foundation for the gates and phases described in this roadmap. Each spec is self-contained and references only public standards, RE of factory tools on owner's hardware, and community documentation.

| Spec | Title | Gates Covered | Status | Key Deliverables |
|------|-------|---------------|--------|------------------|
| `01-module-discovery.md` | Module Discovery & Exact Identification | G0, G1 | Implementation-ready | J1939/J1587 discovery algorithms, exact identity model, test vectors, adapter requirements |
| `02-diagnostics-dtc-parameters.md` | Diagnostics — DTC Decode, Freeze Frame, Parameter Databases | G2, G3 | Implementation-ready | DM1/DM2/DM11 decode, MaxxForce DT & Allison SPN maps, live parameter JSON, J1587 PID map |
| `03-tcm-ecm-pairing-sixth-range.md` | TCM/ECM Pairing & Sixth-Range Enablement | G6, G7, G8, G9 | Implementation-ready | SIL 19-TR-08 eligibility, TCM container format, pairing state machine, RP1210 sequences, community paths |
| `04-flash-programming-transport.md` | Flash/Programming Transport & Safe-Write Framework | G5, G7, G8 | Implementation-ready | RP1210 transport, module protocols, safe-write state machine, recovery, bench simulator, test vectors |
| `05-dongle-driver-layer.md` | Dongle/Driver Adapter Abstraction Layer | G0, G1 | Implementation-ready | Adapter matrix, macOS/Linux/Windows VM providers, SPICE USB bridge, custom adapter firmware |
| `06-emissions-system-diagnosis-repair.md` | Emissions System Diagnosis & Repair | G2, G3, G4 | Implementation-ready | MaxxForce DT EGR/aftertreatment fault trees, live data SPNs, parked regen workflow, cleaning paths |
| `07-sixth-range-evidence-and-service-paths.md` | Sixth-Range Evidence, Service Paths, Reproducibility Boundary | G7, G8, G9 | Implementation-ready | SIL 19-TR-08 archived source, Type A/B/C service classification, exact identity record, compatibility checks |
| `07-custom-tuning-create-and-flash.md` | Custom Calibration Creation & Flash — Tuning Studio | G7, G8, G9 | Implementation-ready | Container formats, parameter definitions, editor UX, `.dctune` packages, checksum recompute, dry-run simulator, interlocks |

### 18.1 Spec-to-gate mapping

| Gate | Primary Specs | Supporting Specs |
|------|---------------|------------------|
| G0 — Exact target identity | Spec 01, Spec 05 | Spec 03, Spec 07 (evidence) |
| G1 — Passive observation | Spec 01, Spec 02 | Spec 05 |
| G2 — DTC read/clear | Spec 02, Spec 06 | Spec 01 |
| G3 — Live data | Spec 02, Spec 06 | Spec 01, Spec 05 |
| G4 — Service tests | Spec 06 | Spec 02, Spec 04 |
| G5 — Configuration backup | Spec 04 | Spec 03 |
| G6 — Pairing | Spec 03 | Spec 04, Spec 07 |
| G7 — Calibration import | Spec 03, Spec 04, Spec 07 (custom) | Spec 07 (evidence) |
| G8 — Flashing | Spec 04, Spec 07 (custom) | Spec 03, Spec 05 |
| G9 — Lawful modifications | Spec 03, Spec 06, Spec 07 (evidence) | Spec 07 (custom) |

### 18.2 Current evidence status (per GAPS.md as of 2026-12-07)

| Evidence Item | Type | Status | Blocking Next Step |
|---------------|------|--------|-------------------|
| SIL 19-TR-08 Rev D (official) | TYPE B | **COMPLETED** — Archived at `archive/manuals/transmission_allison_md3060/` with SHA-256 `78c5a71f55153b54b9236e3a01e1365d356dabeaa4ec74b5634b151d23ff19e0` | None — evidence in hand |
| Allison TCM Reflash installer static analysis | TYPE C | **COMPLETED** — Ghidra evidence `ev_0d4073fad2f0cee4729742a5bfe6a13c5960a98470b102a4b42d9b1160c11f67` | Dynamic RP1210 capture needed |
| Allison service manuals (9 acquired) | TYPE B | **COMPLETED** — 9 PDFs in `archive/manuals/transmission_allison_md3060/` with SHA-256 in MANIFEST.json | None — evidence in hand |
| NEXIQ USB-Link adapter for RP1210 | TYPE B | **PENDING OWNER** — Confirm model (2 vs 3) and availability | Owner action required |
| **x86_64 Windows VM** (replaces ARM64 UTM) | TYPE B | **BLOCKED** — Current ARM64 VM cannot load x86 kernel drivers | Owner must authorize new UTM VM: x86_64 emulated, 8 GB RAM, USB passthrough |
| Navistar ServiceMaxx/NavKal installers | TYPE B | **OPEN** — Need for static analysis (RE) | Obtain installer via community/legacy path |
| Community provider documentation | TYPE C | **IN PROGRESS** — Saving forum threads to `archive/forums_research/` | Browser automation to capture skoolie.net/Reddit/FB |
| Donor/salvage TCM path research | TYPE B/C | **OPEN** — Cross-reference CINs with factory-6-speed units | Combine with SIL 19-TR-08 hardware eligibility |
| MaxxForce DT emissions spec | TYPE C | **COMPLETED** — `docs/specs/06-emissions-system-diagnosis-repair.md` + forum research note | 7 open questions in research note (CIN, OBFCT support, J1587 scaling, DM1 lamp mapping, tool rental, DPF cleaning, diag port color) |

**Critical path:** x86_64 Windows VM → NEXIQ pass-through → dynamic RP1210 capture → container format confirmation → checksum algorithm → independent flash capability.

---

## 19. Gap integration and resolution log

This section integrates `archive/GAPS.md` (reframed 2026-12-07) with the roadmap phases and evidence taxonomy.

### 19.1 Gap-to-phase mapping

| GAPS.md Item | Type | Roadmap Phase | Evidence Label | Resolution Target |
|--------------|------|---------------|----------------|-------------------|
| 1. SIL 19-TR-08 Rev D | B | Phase 2/3 | FACT | **DONE** — Archived with SHA-256 |
| 2. 6th-range calibration path (community) | B | Phase 3/7 | HYPOTHESIS | Document provider requirements; read back calibration |
| 2. 6th-range calibration path (DieselCairn RE) | C | Phase 1/7 | UNKNOWN | Dynamic capture + container RE |
| 3. NavKal/ECM pairing (community) | B | Phase 3/6 | HYPOTHESIS | Document provider requirements |
| 3. NavKal/ECM pairing (DieselCairn RE) | C | Phase 1/6 | UNKNOWN | ServiceMaxx/NavKal traffic capture |
| 4. NEXIQ USB-Link adapter | B | Phase 3 | FACT (once confirmed) | Owner confirms model/availability |
| 5. x86_64 Windows VM | B | Phase 3 | FACT (once built) | Owner authorizes VM creation |
| 6. Bench TCM / simulator | B/C | Phase 1/3 | UNKNOWN | Simulator path (TYPE C) preferred |
| 7. Community provider docs | C | Phase 2 | HYPOTHESIS | Archive threads with URLs/dates |
| 8. Donor/salvage TCM | B | Phase 3/7 | UNKNOWN | Cross-reference CINs |
| 9. Navistar installers for RE | B | Phase 1 | UNKNOWN | Obtain for static analysis |
| 10-16. Standards, file formats, seed/key, forums | C | Phase 1-2 | HYPOTHESIS/UNKNOWN | Parallel workstreams |
| C1-C6. Chassis/body manuals | B | Phase 2 | FACT/HYPOTHESIS | Acquire via browser/official store |
| 17. Allison manual blocks | B/C | Phase 2 | FACT (completed) / UNKNOWN (blocked) | 9 acquired, 5 blocked/incomplete |
| 18. MaxxForce DT emissions | C | **Phase 4** | FACT | **COMPLETED** — Spec 06 written |

### 19.2 Resolution log format

Each resolved gap adds an entry here with:
- Date resolved
- Method used (URL, browser session, VM capture, static analysis, etc.)
- Evidence file path under `archive/` with SHA-256
- New gaps revealed
- MANIFEST.json updated in the relevant folder

**Example (from emissions spec completion 2026-12-07):**
```
2026-12-07 — MaxxForce DT Emissions System Diagnosis & Repair Spec completed
  Method: Archived manuals (6 PDFs) + forum research synthesis (5 threads)
  Evidence: docs/specs/06-emissions-system-diagnosis-repair.md (SHA256: 7046cbaf...)
           archive/forums_research/2009_RE300_PB305_MaxxForce_DT_emissions_research.md (SHA256: 8277e42f...)
  MANIFEST updated: docs/specs/MANIFEST.json + SHA256SUMS; archive/forums_research/MANIFEST.json + SHA256SUMS
  New gaps: 7 open questions added to research note (CIN/ESN, OBFCT support, J1587 scaling, DM1 lamp map, tool rental, DPF cleaning, diag port)
```

---

## 20. Evidence acquisition procedures

### 20.1 Public document acquisition (S1, S2, S4, S5 sources)

1. **Identify** the exact document: OEM service bulletin, upfitter guide, order guide, regulatory filing.
2. **Retrieve** via the owner's signed-in browser session (Allison HUB, Navistar portals) or public URL.
3. **Archive** the full document to `archive/manuals/<category>/` with original filename.
4. **Compute** SHA-256 and record in `archive/manuals/<category>/MANIFEST.json`.
5. **Extract** relevant excerpts with page/section references; record as FACT evidence with `sourceClass`, `label`, `citation`, `acquiredAt`, `digest`.
6. **Note limitations** explicitly: what the document does and does not establish.

### 20.2 Community source acquisition (S7 leads only)

1. **Save** forum threads, videos, posts as PDF/markdown via browser automation.
2. **Store** in `archive/forums_research/` with URL, access date, and SHA-256.
3. **Label** every claim as `COMMUNITY REPORT` or `HYPOTHESIS` — never `FACT`.
4. **Extract** actionable leads: provider names, mechanisms, costs, identity requirements.
5. **Do not** use community claims to satisfy any gate.

### 20.3 Live capture acquisition (S6 evidence)

**Prerequisites:** x86_64 Windows VM with NEXIQ pass-through, informed authorization, safe power, documented harness.

1. **Record** adapter identity: hardware ID, firmware version, channel, pinout.
2. **Capture** raw bus traffic (J1939/J1587) with timestamps, bit rate, termination.
3. **Capture** module readback: ECUID (PGN 0xFEDA), ECU Identification (PGN 0xFDC5), VIN, serials.
4. **Capture** programming sequences: RP1210 calls, USB-NR ioctls, block transfers.
5. **Hash** every artifact (SHA-256) and store in `archive/captures/<session>/`.
6. **Record** operator, date, vehicle state, ignition, voltage, harness diagram.

### 20.4 Static analysis acquisition (TYPE C RE)

1. **Obtain** installer/binaries via lawful one-time acquisition (community share, legacy download).
2. **Analyze** with Ghidra/REA; record evidence ID (e.g., `ev_0d4073fad2f0cee4729742a5bfe6a13c5960a98470b102a4b42d9b1160c11f67`).
3. **Extract** resources, strings, procedures, algorithms.
4. **Document** hypotheses with explicit test/validation steps.
5. **Never** assume RE findings are complete without dynamic confirmation.

---

## 21. Archive structure and manifest requirements

All evidence, captures, specs, and research artifacts live under `/Volumes/Artificial_Intelligence_Machine_Learning/dev/i_scan/archive/`. Internal disk is never used.

### 21.1 Required folder structure

```
archive/
├── .work/                    # Scratch space (gitignored)
├── manuals/
│   ├── transmission_allison_md3060/
│   │   ├── MANIFEST.json     # SHA-256 + source URL per file
│   │   ├── SHA256SUMS
│   │   └── *.pdf
│   ├── engine_maxxforce_dt/
│   │   ├── diagnostics/
│   │   ├── aftertreatment/
│   │   ├── tsbs/
│   │   ├── dtc/
│   │   ├── calibration/
│   │   ├── wiring/
│   │   ├── MANIFEST.json
│   │   └── SHA256SUMS
│   ├── body_chassis/
│   └── navistar/
├── software/
│   └── allison/
│       ├── Allison_TCM_Reflash_USBNR_v2_20.exe
│       └── MANIFEST.json
├── captures/
│   └── <session-id>/
│       ├── raw/
│       ├── parsed/
│       ├── MANIFEST.json
│       └── SHA256SUMS
├── forums_research/
│   ├── MANIFEST.json
│   ├── SHA256SUMS
│   └── *.md / *.pdf
├── calibration_config/
└── navistar/
```

### 21.2 MANIFEST.json schema (per folder)

```json
{
  "folder": "archive/manuals/transmission_allison_md3060",
  "created": "2026-12-07T00:00:00Z",
  "items": [
    {
      "filename": "Allison_SIL_19-TR-08_RevD_Max_Gear_Range_Increase.pdf",
      "sha256": "78c5a71f55153b54b9236e3a01e1365d356dabeaa4ec74b5634b151d23ff19e0",
      "size": 146432,
      "sourceUrl": "https://hub.allisontransmission.com/docs/librariesprovider2/allison-service-information-letters/19-tr-08.pdf",
      "sourceClass": "S1",
      "label": "FACT",
      "acquiredAt": "2026-12-07T10:30:00Z",
      "acquiredBy": "owner-hub-session",
      "notes": "Official Allison SIL via authenticated HUB browser session"
    }
  ]
}
```

**Rule:** Every file in `archive/` must have a corresponding entry in its folder's `MANIFEST.json` with SHA-256, source URL, source class, label, and acquisition metadata. `SHA256SUMS` is a secondary verification file.

### 21.3 Installer handling rule

**All installers (Allison TCM Reflash, Navistar SDS/ServiceMaxx/NavKal, NEXIQ drivers, etc.) must be unpacked and analyzed in the x86_64 Windows VM only — never on the macOS host.** The VM is the only environment where x86/x64 kernel drivers can load and where RP1210/USB-NR dynamic capture is possible.

---

## 22. Blocked items and deferral log

When an item is blocked, log it here with what was tried, then move to the next item. Do not stall the roadmap.

| Date | Item | Attempted | Blocker | Deferred To | Next Action |
|------|------|-----------|---------|-------------|-------------|
| 2026-12-07 | x86_64 Windows VM creation | Current ARM64 UTM VM cannot load x86 kernel drivers | Architecture mismatch | Phase 3 entry | Owner authorizes new UTM VM (x86_64 emulated, 8 GB, USB passthrough) |
| 2026-12-07 | NEXIQ USB-Link model confirmation | Owner HUB session available | Not yet queried | Phase 3 entry | Owner checks HUB for exact model (2 vs 3) and availability |
| 2026-12-07 | Allison PO2454EN Principles of Operation | manuals.plus redirect → Cloudflare 403 | Bot protection | Phase 2 | Try browser session / archive.org / alternate mirror |
| 2026-12-07 | Allison Range Increase Request form | Allison HUB → Cloudflare 403 | Bot protection / auth | Phase 2 | Owner HUB browser pane (already signed in) |
| 2026-12-07 | Skoolie.net MD3060 tutorial | skoolie.net → Cloudflare 403 | Login required | Phase 2 | Browser pane with skoolie cookies |
| 2026-12-07 | Allison SM4013EN Service Manual | Dropbox partial download (22/142 MB) | Incomplete transfer | Phase 2 | Resume Dropbox download |
| 2026-12-07 | Navistar installer acquisition | Search results only; no download | Access-gated | Phase 1 | Try legacy ServiceMaxx J1939 free download; community shares |
| 2026-12-07 | KP20030NAV/KL5007NAV tool rental | Not yet researched | Unknown availability | Phase 4 | Check local dealers, tool rental, community |

---

## 23. Summary: What is done and what remains

### 23.1 Completed (evidence in hand, specs written)

| Item | Location | Evidence Class |
|------|----------|----------------|
| Platform expansion roadmap (this document) | `docs/PLATFORM_EXPANSION_ROADMAP.md` | Planning |
| Shared schema, evidence taxonomy, gates G0-G9 | §4, §5, §6, §8 | Architecture |
| Baseline anchor (RE300/PB305) and fixture matrix | §2, §11 | FACT (repository) |
| Phase plan (0-8) with entry/exit criteria | §10 | Planning |
| Documentation handoff table | §13 | Planning |
| **Spec 01: Module Discovery** | `docs/specs/01-module-discovery.md` | Implementation-ready |
| **Spec 02: Diagnostics/DTC/Parameters** | `docs/specs/02-diagnostics-dtc-parameters.md` | Implementation-ready |
| **Spec 03: TCM/ECM Pairing & Sixth-Range** | `docs/specs/03-tcm-ecm-pairing-sixth-range.md` | Implementation-ready |
| **Spec 04: Flash Programming Transport** | `docs/specs/04-flash-programming-transport.md` | Implementation-ready |
| **Spec 05: Dongle/Driver Layer** | `docs/specs/05-dongle-driver-layer.md` | Implementation-ready |
| **Spec 06: Emissions Diagnosis & Repair** | `docs/specs/06-emissions-system-diagnosis-repair.md` | Implementation-ready |
| **Spec 07a: Sixth-Range Evidence & Service Paths** | `docs/specs/07-sixth-range-evidence-and-service-paths.md` | Implementation-ready |
| **Spec 07b: Custom Tuning Create & Flash** | `docs/specs/07-custom-tuning-create-and-flash.md` | Implementation-ready |
| SIL 19-TR-08 Rev D (official) | `archive/manuals/transmission_allison_md3060/` | FACT (SHA-256 verified) |
| 9 Allison service manuals | `archive/manuals/transmission_allison_md3060/` | FACT (SHA-256 verified) |
| Allison TCM Reflash installer static analysis | `archive/software/allison/` | TYPE C RE (Ghidra evidence ID recorded) |
| MaxxForce DT emissions forum research | `archive/forums_research/` | COMMUNITY REPORT (archived) |
| GAPS.md reframed with TYPE A/B/C classification | `archive/GAPS.md` | Current as of 2026-12-07 |

### 23.2 In progress / next actions

| Item | Status | Owner Action Needed |
|------|--------|---------------------|
| x86_64 Windows VM creation | **BLOCKED** — Phase 3 gate | **Authorize new UTM VM** (x86_64 emulated, 8 GB RAM, USB passthrough) |
| NEXIQ USB-Link model/availability | **PENDING** — Phase 3 gate | **Confirm model (2 vs 3)** and physical availability for VM pass-through |
| Community provider documentation | **IN PROGRESS** — Phase 2 | Save forum threads (skoolie.net, Reddit, FB) as PDF to `archive/forums_research/` |
| Navistar installer for static analysis | **OPEN** — Phase 1 | Obtain ServiceMaxx/NavKal installer via legacy/community path |
| Dynamic RP1210 capture (TCM/ECM) | **BLOCKED on VM** — Phase 3 | Requires VM + NEXIQ pass-through |
| Bench TCM / J1939 simulator | **OPEN** — Phase 1 | Evaluate software simulator (DieselCairn deliverable) vs physical bench TCM |
| Donor/salvage TCM research | **OPEN** — Phase 3 | Cross-reference CINs with factory-6-speed units per SIL 19-TR-08 |
| Chassis/body manuals (S47005, 3858109R1, etc.) | **OPEN** — Phase 2 | Acquire via browser/official store; verify edition dates |

### 23.3 Deferred / blocked (logged in §22)

- Allison PO2454EN Principles of Operation (Cloudflare 403)
- Allison Range Increase Request form (HUB Cloudflare 403)
- Skoolie.net tutorial pages (Cloudflare 403)
- Allison SM4013EN Service Manual (partial Dropbox download)
- Various manuals.plus / dot.report / meritor.com blocks (bot protection)

### 23.4 Remaining to reach first verified target (Phase 3 exit)

1. **Owner authorizes x86_64 Windows VM** — unblocks all dynamic RE and live capture
2. **Owner confirms NEXIQ USB-Link model** and makes it available for VM pass-through
3. **Create VM, install NEXIQ drivers, validate RP1210 bridge** (Spec 05)
4. **Capture live bus traffic** from owner's RE300/PB305 — establishes exact identity (G0)
5. **Capture passive observation** — validates J1939/J1587 decoding (G1)
6. **Build exact-target profile and fixtures** for RE300 baseline
7. **Run G0 and G1** — first verified target for identity + passive observation

### 23.5 Remaining for sixth-range enablement (Phase 7)

After Phase 3 exit, the additional items for flashing 6th-range:
8. **Dynamic TCM Reflash capture** — confirms container format, max-range offset, checksum
9. **Validate checksum algorithm** — determines if custom calibration can be built (CRC32) or requires Allison-signed file (RSA/ECDSA)
10. **Obtain OEM approval letter** (International) + owner acknowledgement (SIL 19-TR-08)
11. **Build `.dctune` package** with compatibility report, authorization, dry-run results
12. **Simulator dry-run passes** (Spec 07 §11) — mandatory before live flash
13. **Live flash with full safe-write framework** (Spec 04) — G7, G8, G9

---

**End of roadmap.** This document is a planning artifact. No capability is claimed until its gates are satisfied by target-specific evidence and the runtime refuses every ambiguous target.
