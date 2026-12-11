# DieselCairn research: Sixth-range (6th gear) unlock and ECM/TCM pairing for 2009 International RE300 / PB305 (MaxxForce DT, Allison MD3060)

**Status:** Working draft. Evidence IDs refer to files in `archive/` with SHA-256 hashes in per-folder `MANIFEST.json` / `SHA256SUMS`. Proprietary code/binaries are **not** in this document or in Git.

---

## 1. Sixth-range unlock — mechanism and evidence

### 1.1 Factory mechanism (what Allison's own tools do)

| Source | Key finding |
|--------|-------------|
| **Allison SIL 19-TR-08 Rev D** (via forum citations, to be downloaded) | Defines OEM approval path, hardware dependencies, tire/axle ratio and speed-sensor requirements for range increase. Sixth gear is a calibration feature gate, not a hardware add-on. |
| **Allison TCM Reflash User Guide TRF70** (`archive/manuals/transmission_allison_md3060/hub_doc/Allison_TCM_Reflash_User_Guide_TRF70.pdf`, SHA-256: `665bfa954b3b0c2a3dae0895eb3876a8eee1f930516377844ea7b8364fe09437`) | Describes the load-station workflow: (a) identify TCM serial/calibration/CIN, (b) select replacement calibration from authorized package, (c) program via RP1210/USB-NR, (d) verify. Calibration selection is VIN/serial-bound; OEM approval letter required for range changes. |
| **Allison DOC R155-R156 OEM Requirements** (`archive/manuals/transmission_allison_md3060/hub_doc/Allison_DOC_R155-R156_OEM_Requirements_2026-08-03.pdf`, SHA-256: `bc23056b97e78ae4835d5ad9f3155edd0097fbc3adc4533a799774547d91955e`) | Table of OEM-specific configuration allowances. International/Navistar entries govern what DOC will permit for this bus. |
| **Skoolie.net forum threads** (archived in `archive/forums_research/`) | Owner reports: 6th gear unlock via (1) Allison dealer with OEM approval letter (often denied for school bus conversions), (2) third-party TCM reflash services ($200–$400 mail-in), (3) TCM swap with 6-speed CIN. Notable: "Allison DOC is only a diagnostic, there is no way to unlock sixth gear using their programs without a new calibration directly from Allison" (Nov 2016 thread). |

### 1.2 TCM calibration format and parameter map (RE targets)

| Item | Current knowledge | RE needed |
|------|-------------------|-----------|
| **Reflash container format** | Allison TCM Reflash packages deliver `.a68`, `.s2`, `.fil`, or `.bin` files (per AI overview on calibration files). The TRF70 guide references "calibration file" selection but not internal structure. | Static analysis of `Allison_TCM_Reflash_USBNR_v2_20.exe` in Windows VM; capture RP1210/USB-NR traffic during a dry-run program cycle. |
| **Max range parameter** | Called "Maximum Range" or "Max Range" in Allison docs. Stored in calibration as an enumerated value (5 vs 6). SIL 19-TR-08 references it. | Map offset/encoding in calibration binary; verify it is the only gate or if shift tables/ratio tables must also match. |
| **Shift tables / ratio tables** | 3000/MD series uses shift schedule tables indexed by throttle, output speed, mode. 6th gear requires valid 6th ratio entry and shift points. | Extract and document table structure from a known-6th and known-5th calibration pair (requires authorized files). |
| **Seed/key / VIN binding** | TRF70 guide: "Calibration Identification Number (CIN)" ties to transmission serial; VIN/ESN binding on ECM side via NavKal. | Observe programming transport for challenge/response; check if USB-NR adapter provides auth. |
| **Programming transport** | RP1210C over USB-NR (NEXIQ USB-Link 2/3). DOC and TCM Reflash both use this. | Capture full session (connect, identify, read, program, verify) in VM with bus or simulator. |
| **DOC "TCM replacement" flow** | DOC Premium+Flash supports "TCM configuration/replacement" wizard: read old TCM identity, select matching calibration, program new/used TCM. | Run DOC in VM, observe J1939/RP1210 sequence; compare to standalone TCM Reflash tool. |

### 1.3 Eligibility checklist (from SIL 19-TR-08 + forum synthesis)

1. **Transmission family/model**: MD3060 (3000PTS) — hardware supports 6 ranges.
2. **TCM generation**: Must be 4th-gen (WTEC III) or later with flashable CIN. Verify via TCM label + electronic ID.
3. **Current CIN/calibration**: Read and archive. Must know exact CIN to select correct 6-speed successor.
4. **Tire revolutions per mile / axle ratio / output speed sensor**: Must support target top speed in 6th. SIL 19-TR-08 has tables.
5. **OEM approval**: International/Navistar must authorize for this VIN/body. DOC R155-R156 table shows International allowances.
6. **Hardware**: Correct speed sensors, selector (push-button vs T-handle), wiring harness for 6th range solenoid.
7. **ECM pairing**: MaxxForce DT ECM must have matching transmission-type parameter (see §2).

### 1.4 Reversible workflow (target for DieselCairn)

```
1. Connect via RP1210 (NEXIQ USB-Link) → read TCM identity: serial, CIN, calibration ID, current max range
2. Read full calibration image (backup) → store immutable SHA-256, timestamp, VIN
3. Fetch/construct target calibration:
   a. Preferred: owner-licensed Allison TCM Reflash package (CIN-matched)
   b. Fallback: independently understood parameter edit (only if format fully documented)
4. Compatibility report: CID match, checksum, parameter diff (max range, shift tables, ratios), SIL 19-TR-08 eligibility flags
5. Bench dry-run: simulator or bench TCM → program → verify readback → fault scan
6. Stable-power gate (voltage > 12.5V, adapter heartbeat) → vehicle flash
7. Post-write: verify TCM identity, max range = 6, no new DTCs, shift adaptation reset
8. Road test: live gear/slip/temp logging, shift quality checklist
9. One-tap restore: reflash original backup image
```

---

## 2. ECM/TCM pairing — mechanism and evidence

### 2.1 Factory pairing data flow (what ServiceMaxx/NavKal/DOC do)

| Interaction | Protocol | Parameters involved | Notes |
|-------------|----------|---------------------|-------|
| **Torque/speed request** | J1939 TSC1 (PGN 0x00) | Engine torque request, speed control conditions | TCM → ECM |
| **Engine torque/speed status** | J1939 ETC1/2 (PGN 0xF000/0xF001), EEC1/2 (PGN 0xF004/0xF003) | Actual torque, speed, accelerator position, engine config | ECM → TCM |
| **TCM configuration** | J1939 proprietary PGNs + DOC RP1210 | Engine type, max torque, retarder enable, transmission type | Written during TCM replacement/config |
| **ECM transmission parameters** | NavKal/ServiceMaxx (proprietary over J1939/J1708) | Transmission type, gear count, TCM serial/VIN binding | Written during ECM replacement or pairing |
| **VIN/serial binding** | NavKal (ECM) + TCM Reflash (TCM) | VIN, engine ESN, ECM SID, TCM serial, transmission serial | May enforce "married" pair; seed/key on write |

### 2.2 Known pairing parameters (from RE targets + forum synthesis)

**Allison TCM side (DOC / TCM Reflash):**
- Engine Type / Max Torque / Retarder Type — selects torque management maps
- Transmission Type / Vocational Model (PTS/RDS/HS) — selects shift schedules
- VIN / Transmission Serial — binding for calibration authorization
- TCM Serial / CIN — identity for calibration matching

**Navistar ECM side (NavKal / ServiceMaxx / NED):**
- Transmission Type (Allison 3000/MD vs 2000/2500 vs other) — enables correct J1939 message set
- Gear Count (5 vs 6) — may gate 6th range request in TSC1
- TCM Serial / VIN binding — anti-theft / anti-swap
- Programmable parameters: road speed governor, PTO, idle shutdown, cruise (separate from pairing)

### 2.3 Pairing wizard workflow (target for DieselCairn)

```
1. Inventory: read ECM (VIN, ESN, SID, calibration ID, transmission-type param)
             read TCM (serial, CIN, calibration ID, engine-type config, max range)
2. Compare: show every mismatch (transmission-type vs actual, gear count, VIN binding)
3. Resolve:
   a. Write TCM engine-type/max-torque/retarder config (via DOC/RP1210)
   b. Write ECM transmission-type/gear-count (via NavKal/RP1210)
   c. Clear adaptive values (TCM clutch fill, ECM fuel trims) — documented service procedure
4. Verify: live J1939 capture → TSC1/ETC/EEC handshake, no DTCs, gear display matches
5. Export pairing report: timestamp, VIN, before/after params, operator, hash
```

### 2.4 Seed/key / VIN binding — open questions

| Question | Current hypothesis | RE needed |
|----------|-------------------|-----------|
| Does TCM Reflash require seed/key for calibration write? | TRF70 guide implies CIN matching is the gate; no explicit seed/key mentioned for 4th-gen. | Capture USB-NR traffic during program; check for challenge/response. |
| Does NavKal require seed/key for ECM transmission-type write? | NavKal Pro has "blank module programming"; standard may be VIN-locked. | Observe NavKal RP1210 session in VM. |
| Is there a "marriage" DTC if VIN/serial mismatch? | Forum reports: "TCM/ECM must be married"; DTCs set on mismatch. | Induce mismatch on bench/simulator; read DTCs. |

---

## 3. Evidence inventory (archive/ hashes)

### 3.1 Allison DOC / TCM Reflash manuals (`archive/manuals/transmission_allison_md3060/hub_doc/`)

| File | SHA-256 | Role |
|------|---------|------|
| Allison_TCM_Reflash_User_Guide_TRF70.pdf | `665bfa954b3b0c2a3dae0895eb3876a8eee1f930516377844ea7b8364fe09437` | Primary reflash procedure |
| Allison_DOC_R155-R156_OEM_Requirements_2026-08-03.pdf | `bc23056b97e78ae4835d5ad9f3155edd0097fbc3adc4533a799774547d91955e` | OEM allowances table |
| Allison_DOC_User_Guide.pdf | `0f5b20bf732ba864c5ed6d37ab65bba5c0a129ae6ba4b9ce5638e769e2d6bed2` | DOC feature reference |
| Allison_TCM_Reflash_EULA.pdf | `ef993abe18a819c02b1442377523fe8bde0cc395efc728a07d8f4dec051fd2d4` | License terms |
| Allison_TCM_Reflash_Load_Station_Checklist.pdf | `8e33f51ba9ba845d01ecf59060223a0326591a18f0e25382094f9cda7b795340` | Load station prerequisites |

### 3.2 Allison software installers (`archive/software/allison/`)

| File | SHA-256 (to be computed) | Role |
|------|--------------------------|------|
| Allison_TCM_Reflash_USBNR_v2_20.exe | *pending* | TCM Reflash tool (USB-NR / RP1210) |
| Allison_DOC_Installer_2026.2.exe | *pending* | DOC diagnostic + Premium Flash |
| Allison_DOC_Classic_Installer_2026.2.exe | *pending* | DOC Classic tier |
| AllisonSupplementaryFiles_2025K252.zip | *pending* | Supplementary calibrations/drivers |

### 3.3 Forum research (`archive/forums_research/`)

| File | Source | Key findings |
|------|--------|--------------|
| search_skoolie_net_Allison_MD3060_6th_gear_unlock.md | skoolie.net | OEM approval path, third-party reflash services, TCM swap reports |
| search_school_bus_conversion_MaxxForce_DT_6th_gear_unlock_Allison.md | skoolie.net, Reddit, Facebook | Chuck Cassady mail-in unlock, MaxxForce Solutions, r/skoolies discussions |
| search_skoolie_net_International_MaxxForce_DT_flash_calibration.md | skoolie.net | NavKal required for ECM flash, Nexiq USB-Link adapter, hard-coded emissions params |

### 3.4 Navistar software / calibration research (`archive/navistar/`, `archive/calibration_config/`)

| File | Key findings |
|------|--------------|
| search_Navistar_NavKal_calibration_International_MaxxForce_DT.md | NavKal = OEM ECM calibration/flash tool; Pro tier for blank module; file formats .cdb, .nav, .zenc, .bin |
| search_International_ECM_TCM_calibration_files_MaxxForce_DT_2009.md | ECM/TCM cal files separate; NavKal for ECM, TCM Reflash for TCM; matching requires ESN, VIN, ECM C-suffix, CIN |

---

## 4. Swift protocol / model plan (for DieselCairn implementation)

### 4.1 Core models

```swift
// Vehicle identity (immutable once created)
struct VehicleIdentity {
    let vin: String
    let buildSheet: BuildSheet?           // from authorized OEM record
    let ecm: ModuleIdentity?
    let tcm: ModuleIdentity?
    let created: Date
    let updated: Date
}

// Module identity from live read
struct ModuleIdentity {
    let sourceAddress: UInt8              // J1939 SA
    let serialNumber: String
    let partNumber: String
    let calibrationID: String             // CID / CIN
    let softwareVersion: String
    let hardwareRevision: String          // C-suffix for ECM
    let supportedServices: Set<Service>   // discovered via DM0/DM1
}

// Sixth-range eligibility assessment
struct SixthRangeAssessment {
    let vehicle: VehicleIdentity
    let tcm: ModuleIdentity
    let currentMaxRange: Int              // 5 or 6
    let targetCalibration: CalibrationRef?
    let sil19TR08Flags: SILFlags
    let eligibility: EligibilityResult    // .eligible / .conditional / .ineligible(reasons)
    let conditions: [Condition]           // unresolved: tire ratio, OEM letter, hardware
}

// Pairing state
struct PairingState {
    let ecmTransmissionType: TransmissionType?
    let ecmGearCount: Int?
    let tcmEngineType: EngineType?
    let tcmMaxTorque: Int?
    let tcmRetarderConfig: RetarderConfig?
    let vinBindingECM: Bool
    let vinBindingTCM: Bool
    let mismatches: [PairingMismatch]
    let handshakeOK: Bool?                // after live J1939 capture
}
```

### 4.2 Service protocols (RP1210 / J1939)

```swift
protocol TCMReflashService {
    // Read
    func readTCMIdentity() async throws -> ModuleIdentity
    func readFullCalibration() async throws -> CalibrationImage
    
    // Write (with all safety gates)
    func writeCalibration(_ image: CalibrationImage, plan: FlashPlan) async throws -> FlashResult
    
    // Verify
    func verifyPostFlash() async throws -> VerificationReport
}

protocol ECMPairingService {
    func readECMParameters() async throws -> ECMPairingParams
    func writeTransmissionType(_ type: TransmissionType, gearCount: Int) async throws
    func clearAdaptives() async throws
}
```

### 4.3 Safety gates (shared with Flash Studio)

```swift
struct FlashPlan {
    let vehicle: VehicleIdentity
    let targetModule: ModuleTarget        // .ecm / .tcm
    let sourceImage: CalibrationImage     // original backup
    let targetImage: CalibrationImage     // new calibration
    let compatibility: CompatibilityReport
    let authorization: AuthorizationEvidence  // OEM letter, subscription proof, owner consent
    let safetyGates: SafetyGates
}

struct SafetyGates {
    let stableVoltage: VoltageThreshold   // > 12.5V sustained
    let adapterHeartbeat: Bool            // RP1210 link alive
    let immutableBackupHash: String       // SHA-256 of original
    let planReviewed: Bool                // explicit user confirmation
    let benchValidated: Bool              // dry-run passed
}
```

---

## 5. REA evidence IDs (to be populated during RE)

| Task | Target | Evidence ID (REA) | Status |
|------|--------|-------------------|--------|
| Static analysis: Allison_TCM_Reflash_USBNR_v2_20.exe | `archive/software/allison/Allison_TCM_Reflash_USBNR_v2_20.exe` | `REA-2026-XXXX` | Pending |
| Static analysis: Allison_DOC_Installer_2026.2.exe | `archive/software/allison/Allison_DOC_Installer_2026.2.exe` | `REA-2026-XXXX` | Pending |
| Dynamic capture: TCM Reflash RP1210 session (VM) | Windows VM + NEXIQ USB-Link | `REA-2026-XXXX` | Pending |
| Dynamic capture: DOC TCM replacement wizard (VM) | Windows VM + NEXIQ USB-Link | `REA-2026-XXXX` | Pending |
| Dynamic capture: NavKal ECM parameter write (VM) | Windows VM + NEXIQ USB-Link | `REA-2026-XXXX` | Pending |
| Calibration binary diff: 5-speed vs 6-speed CIN pair | Authorized Allison package | `REA-2026-XXXX` | Pending |
| J1939 proprietary PGN capture during pairing | Vehicle or bench | `REA-2026-XXXX` | Pending |

---

## 6. Gaps requiring owner action

| Gap | Blocker | Next step |
|-----|---------|-----------|
| **Allison SIL 19-TR-08 Rev D** (authoritative range-increase requirements) | Not publicly downloadable; may require Allison HUB login or dealer access | Try archive.org / forum-posted copies; request via HUB account in browser pane |
| **Authorized 6-speed calibration for this exact CIN** | Requires Allison TCM Reflash subscription + OEM approval letter | Owner must obtain via Allison dealer or authorized third-party reflash service |
| **NavKal subscription for ECM-side pairing** | $600–$700/year; requires Navistar account | Decide if owner will purchase; else rely on ServiceMaxx J1939 (limited) |
| **NEXIQ USB-Link 2/3 adapter for RP1210 captures** | Hardware needed for VM pass-through | Owner to confirm adapter availability for VM USB pass-through |
| **Windows VM USB pass-through for NEXIQ** | UTM configuration | Test USB device pass-through before RE session |
| **Bench TCM or simulator for dry-run** | Physical TCM or high-fidelity simulator | Acquire bench TCM (same CIN) or build J1939 simulator node |

---

## 7. Next leads (priority order)

1. **Download SIL 19-TR-08 Rev D** — search archive.org, Allison HUB, forum mirrors; save to `archive/manuals/transmission_allison_md3060/`
2. **Static analysis of Allison TCM Reflash installer** — run in Windows VM with REA/Ghidra; extract RP1210 DLLs, USB-NR driver, calibration container parser
3. **Static analysis of Allison DOC installer** — same; extract DOC calibration selection logic, OEM requirements enforcement
4. **RP1210 traffic capture** — configure VM with NEXIQ USB-Link pass-through; run TCM Reflash "identify" and "read calibration" dry-run; save PCAP to `archive/vm_exchange/`
5. **NavKal session capture** — if owner has subscription, capture ECM parameter read/write in VM
6. **J1939 live capture on bus** — with owner's adapter; capture TSC1/ETC/EEC handshake, DTCs, gear display data
7. **Build parameter map** — from captured calibrations + TRF70 guide + SIL 19-TR-08; document max range offset, shift table structure, checksum algorithm

---

## 8. License / redistribution notes

- All Allison DOC / TCM Reflash manuals and installers are **vendor-licensed**, archived under `archive/` for owner-authorized interoperability research only. **No redistribution.**
- Navistar ServiceMaxx / NavKal / NED materials same.
- Forum threads (skoolie.net, Reddit, Facebook) saved as PDF/markdown with URLs in `archive/forums_research/` — fair use for research.
- DieselCairn implements **independent reimplementation** from protocol evidence; no proprietary code or calibration binaries in the repo.
- SHA-256 hashes and evidence IDs published; binaries kept in gitignored `archive/`.

---

*Generated by DieselCairn research session. Update with each RE cycle. Evidence IDs and hashes are authoritative; narrative is working hypothesis until confirmed.*