# DieselCairn Spec: Custom Calibration Creation & Flash — Tuning Studio

**Status:** Implementation-ready spec for orchestrator. No proprietary calibration data. All structures from RE of Allison TCM Reflash/DOC, Navistar ServiceMaxx/NavKal, and community-captured binaries on owner's hardware.

---

## 1. Scope & Intent

DieselCairn Tuning Studio lets the owner **create, validate, package, and flash** custom calibrations for:

| Module | Generation | Target Parameters |
|--------|------------|-------------------|
| Allison TCM | WTEC III (4th-gen MD3060) | Shift tables (throttle×speed→gear, hysteresis), 6th-range enable, ratio tables, solenoid timing, adaptive limits |
| MaxxForce DT ECM | 2009 (ESG) | **Non-emissions only**: governor limits, road-speed limit, idle shutdown, cruise/PTO config, torque curve shaping (fueling), fan/AC logic, engine brake, VGT vane schedule (non-EGR), fuel pressure target, rail pressure limits |

**Out of scope (do not implement):**
- DPF/SCR/EGR delete or defeat parameters
- Emissions-critical parameter presets that circumvent regulations
- Any calibration that disables OBD monitors or readiness
- Pre-built "tune files" for distribution — owner builds their own from validated parameters

---

## 2. Calibration Container Format Model

### 2.1 Allison TCM Container (`.a68` / `.s2` / `.fil` / `.bin`)

> **RE Source:** Static analysis of `Allison_TCM_Reflash_USBNR_v2_20.exe` (Ghidra evidence `ev_0d4073fad2f0cee4729742a5bfe6a13c5960a98470b102a4b42d9b1160c11f67`) + dynamic RP1210 capture (pending VM).

| Field | Offset | Size | Type | Description |
|-------|--------|------|------|-------------|
| Magic | 0x00 | 4 | ASCII | `"ALSN"` or `"TRF7"` |
| Version | 0x04 | 2 | UInt16 | Container version (e.g., 0x0220) |
| CIN | 0x06 | 8 | ASCII | Calibration ID (e.g., `"45678901"`) |
| Target TCM Serial | 0x0E | 12 | ASCII | TCM unit serial |
| Target Trans Serial | 0x1A | 12 | ASCII | Transmission serial |
| VIN | 0x26 | 17 | ASCII | Vehicle VIN (padded) |
| Max Range | 0x37 | 1 | UInt8 | **5 or 6** — 6th gear enable |
| Shift Table Count | 0x38 | 2 | UInt16 | Number of shift schedules (typically 4) |
| Shift Table Offset | 0x3A | 4 | UInt32 | Byte offset to shift table array |
| Ratio Table Offset | 0x3E | 4 | UInt32 | Byte offset to gear ratio table |
| Solenoid Table Offset | 0x42 | 4 | UInt32 | Byte offset to solenoid timing |
| Adaptive Table Offset | 0x46 | 4 | UInt32 | Byte offset to adaptive limits |
| Checksum Type | 0x4A | 1 | UInt8 | 0=CRC32, 1=CRC16, 2=Vendor CRC |
| Checksum Value | 0x4B | 4 | UInt32 | Checksum of payload (excl. header) |
| Digital Signature | 0x4F | 64-256 | Bytes | **TBD** — if present, RSA-2048/ECDSA-P256 |
| Payload Data | var | var | Binary | Shift, ratio, solenoid, adaptive tables |

#### 2.1.1 Shift Table Structure (per table, at `Shift Table Offset`)

| Field | Size | Type | Description |
|-------|------|------|-------------|
| Table ID | 1 | UInt8 | 0=Primary, 1=Secondary, 2=PTO, 3=Retarder |
| Mode | 1 | UInt8 | 0=Normal, 1=Performance, 2=Economy |
| Throttle Axis Count | 2 | UInt16 | N (typically 11: 0,10,20…100%) |
| Speed Axis Count | 2 | UInt16 | M (typically 16: output RPM breakpoints) |
| Throttle Axis | 2×N | UInt16[] | Throttle % × 100 (0–10000) |
| Speed Axis | 2×M | UInt16[] | Output shaft RPM (0–3000+) |
| Gear Map | 1×N×M | UInt8[] | Target gear per cell (1–6) |
| Up-Shift Hysteresis | 2×N×M | UInt16[] | RPM hysteresis for up-shift |
| Down-Shift Hysteresis | 2×N×M | UInt16[] | RPM hysteresis for down-shift |
| Lockup Map | 1×N×M | UInt8[] | 0=open, 1=lockup (per cell) |

#### 2.1.2 Gear Ratio Table (at `Ratio Table Offset`)

| Field | Size | Type | Description |
|-------|------|------|-------------|
| Gear Count | 1 | UInt8 | 5 or 6 |
| Ratios | 4×6 | Float32[] | Input/output ratio per gear (1st–6th) |

#### 2.1.3 Solenoid Timing Table (at `Solenoid Table Offset`)

| Field | Size | Type | Description |
|-------|------|------|-------------|
| Solenoid Count | 1 | UInt8 | Typically 6 (C1–C6) |
| Per Solenoid: Fill Time | 2 | UInt16 | ms × 10 (0–6553.5 ms) |
| Per Solenoid: Exhaust Time | 2 | UInt16 | ms × 10 |
| Per Solenoid: Modulation Freq | 2 | UInt16 | Hz |
| Per Solenoid: PID Gains | 3×2 | UInt16[3] | Kp, Ki, Kd × 1000 |

#### 2.1.4 Adaptive Limits Table (at `Adaptive Table Offset`)

| Field | Size | Type | Description |
|-------|------|------|-------------|
| Clutch Fill Min/Max | 2×2 | UInt16[2] | ms × 10 |
| Shift Time Target Min/Max | 2×2 | UInt16[2] | ms × 10 |
| Pressure Offset Limits | 2×2 | Int16[2] | kPa × 10 (signed) |

---

### 2.2 MaxxForce DT ECM Container (`.cdb` / `.nav` / `.zenc` / `.bin`)

> **RE Source:** NavKal/ServiceMaxx traffic capture (pending VM + NEXIQ). Parameter IDs from ServiceMaxx J1939 PGN 0xFEB0/0xFEB1/0xFEB2.

| Field | Offset | Size | Type | Description |
|-------|--------|------|------|-------------|
| Magic | 0x00 | 4 | ASCII | `"NAVK"`, `"SMXX"`, or `"ZENC"` |
| Version | 0x04 | 2 | UInt16 | |
| CID (Calibration ID) | 0x06 | 8 | ASCII | e.g., `"98765432"` |
| ECM Serial | 0x0E | 12 | ASCII | |
| VIN | 0x1A | 17 | ASCII | |
| Parameter Count | 0x2B | 2 | UInt16 | Number of parameter entries |
| Parameter Table Offset | 0x2D | 4 | UInt32 | Offset to parameter array |
| Checksum Type | 0x31 | 1 | UInt8 | 0=CRC32, 1=Additive, 2=Vendor |
| Checksum Value | 0x32 | 4 | UInt32 | |
| Digital Signature | 0x36 | 64-256 | Bytes | **TBD** — NavKal Pro may sign |
| Payload | var | var | Binary | Parameter entries |

#### 2.2.1 Parameter Entry (repeated `Parameter Count` times at `Parameter Table Offset`)

| Field | Size | Type | Description |
|-------|------|------|-------------|
| Param ID (SPN) | 4 | UInt32 | SAE SPN (e.g., 523=Transmission Type) |
| Param Sub-ID (SID) | 2 | UInt16 | Vendor sub-index |
| Data Type | 1 | UInt8 | 0=UInt8, 1=UInt16, 2=UInt32, 3=Int16, 4=Int32, 5=Float32, 6=ASCII |
| Access Flags | 1 | UInt8 | Bit 0=Read, 1=Write, 2=Emissions-related |
| Min Value | 8 | Bytes | Type-appropriate (union) |
| Max Value | 8 | Bytes | Type-appropriate (union) |
| Default Value | 8 | Bytes | Type-appropriate (union) |
| Current Value | 8 | Bytes | Type-appropriate (union) |
| Unit Code | 2 | UInt16 | See Unit Code table below |
| Description Offset | 4 | UInt32 | Offset into string table (0=none) |

#### 2.2.2 Unit Codes (subset for non-emissions parameters)

| Code | Unit | Display |
|------|------|---------|
| 0x0001 | RPM | rpm |
| 0x0002 | km/h | km/h |
| 0x0003 | mph | mph |
| 0x0004 | Percent | % |
| 0x0005 | Degrees C | °C |
| 0x0006 | kPa | kPa |
| 0x0007 | bar | bar |
| 0x0008 | Nm | N·m |
| 0x0009 | Seconds | s |
| 0x000A | Milliseconds | ms |
| 0x000B | Liters/hour | L/h |
| 0x000C | g/kWh | g/kWh |
| 0x000D | Boolean | On/Off |
| 0x000E | Enum (custom) | — |

---

## 3. Parameter Definitions — Non-Emissions MaxxForce DT (2009 ESG)

> **Source:** ServiceMaxx parameter list (PGN 0xFEB2 response) + NavKal programmable parameter guide + community documentation. **Emissions-related parameters (flag bit 2 = 1) are EXCLUDED from editor UI.**

| SPN | SID | Name | Type | Min | Max | Default | Unit | Description | Emissions Flag |
|-----|-----|------|------|-----|-----|---------|------|-------------|----------------|
| 190 | 0 | Engine Speed Governor Upper Limit | UInt16 | 2000 | 3200 | 2600 | RPM | Max governed speed | 0 |
| 523 | 0 | Transmission Type | UInt8 | 0 | 15 | 0 | Enum | 0=Allison 3000/MD | 0 |
| 524 | 0 | Gear Count | UInt8 | 5 | 6 | 5 | Count | **Must match TCM max range** | 0 |
| 1237 | 0 | Road Speed Limit | UInt16 | 0 | 130 | 105 | km/h | 0 = disabled | 0 |
| 1238 | 0 | Road Speed Limit Enable | UInt8 | 0 | 1 | 1 | Bool | | 0 |
| 807 | 0 | Cruise Control Enable | UInt8 | 0 | 1 | 1 | Bool | | 0 |
| 808 | 0 | Cruise Control Max Speed | UInt16 | 0 | 130 | 105 | km/h | | 0 |
| 809 | 0 | Cruise Control Min Speed | UInt16 | 30 | 80 | 40 | km/h | | 0 |
| 810 | 0 | PTO Enable | UInt8 | 0 | 1 | 0 | Bool | | 0 |
| 811 | 0 | PTO Max Engine Speed | UInt16 | 600 | 2600 | 1200 | RPM | | 0 |
| 812 | 0 | PTO Accelerator Override | UInt8 | 0 | 1 | 0 | Bool | | 0 |
| 920 | 0 | Idle Shutdown Enable | UInt8 | 0 | 1 | 0 | Bool | | 0 |
| 921 | 0 | Idle Shutdown Time | UInt16 | 5 | 60 | 5 | Minutes | | 0 |
| 922 | 0 | Idle Shutdown Override | UInt8 | 0 | 1 | 0 | Bool | | 0 |
| 1127 | 0 | Engine Brake Enable | UInt8 | 0 | 1 | 1 | Bool | | 0 |
| 1128 | 0 | Engine Brake Levels | UInt8 | 1 | 3 | 3 | Count | | 0 |
| 1129 | 0 | Engine Brake Min Speed | UInt16 | 800 | 1500 | 1000 | RPM | | 0 |
| 1639 | 0 | Fan Control Mode | UInt8 | 0 | 3 | 1 | Enum | 0=Auto, 1=On, 2=AC, 3=Manual | 0 |
| 1640 | 0 | Fan On Temperature | UInt16 | 80 | 110 | 95 | °C | | 0 |
| 1641 | 0 | Fan Off Temperature | UInt16 | 70 | 100 | 85 | °C | | 0 |
| 1075 | 0 | Fuel Pressure Target | UInt16 | 20000 | 160000 | 85000 | kPa | Rail pressure target | 0 |
| 1076 | 0 | Fuel Pressure Limit High | UInt16 | 100000 | 180000 | 160000 | kPa | | 0 |
| 1077 | 0 | Fuel Pressure Limit Low | UInt16 | 10000 | 50000 | 20000 | kPa | | 0 |
| 1322 | 0 | Torque Curve Point 1 Speed | UInt16 | 600 | 2600 | 1200 | RPM | User-definable torque map | 0 |
| 1323 | 0 | Torque Curve Point 1 Torque | UInt16 | 0 | 4000 | 860 | Nm | | 0 |
| … | … | Torque Curve Points 2–8 | … | … | … | … | … | 8-point curve | 0 |
| 3563 | 0 | VGT Vane Position Min | UInt8 | 0 | 100 | 15 | % | Non-EGR operating range | 0 |
| 3564 | 0 | VGT Vane Position Max | UInt8 | 0 | 100 | 85 | % | | 0 |
| 3565 | 0 | VGT Response Rate | UInt16 | 10 | 500 | 100 | %/s | | 0 |

> **Note:** Parameters with `Emissions Flag = 1` (e.g., SPN 3216 DPF Soot Level, SPN 3217 DPF Ash Level, SPN 3246 EGR Valve Position, SPN 4334 SCR Dosing) are **read-only** in Tuning Studio and excluded from custom calibration builds.

---

## 4. Parameter Definitions — Allison WTEC III TCM (MD3060)

> **Source:** TCM Reflash container RE + TRF70 guide + SIL 19-TR-08 + DOC calibration view.

| Param ID | Name | Type | Min | Max | Default | Unit | Description |
|----------|------|------|-----|-----|---------|------|-------------|
| 0x01 | Max Gear Range | UInt8 | 5 | 6 | 5 | Count | **6 = 6th gear enabled** |
| 0x10 | Primary Shift Table ID | UInt8 | 0 | 3 | 0 | Enum | Active shift schedule |
| 0x11 | Shift Table Throttle Axis[11] | UInt16[11] | 0 | 10000 | 0,1000… | 0.01% | Throttle breakpoints |
| 0x12 | Shift Table Speed Axis[16] | UInt16[16] | 0 | 3000 | 0,200… | RPM | Output speed breakpoints |
| 0x13 | Shift Table Gear Map[11×16] | UInt8[176] | 1 | 6 | — | Gear | Target gear per cell |
| 0x14 | Up-Shift Hysteresis[11×16] | UInt16[176] | 0 | 500 | 50 | RPM | |
| 0x15 | Down-Shift Hysteresis[11×16] | UInt16[176] | 0 | 500 | 50 | RPM | |
| 0x16 | Lockup Map[11×16] | UInt8[176] | 0 | 1 | — | Bool | Torque converter lockup |
| 0x20 | Gear Ratios[6] | Float32[6] | 0.5 | 5.0 | Factory | Ratio | Input/output per gear |
| 0x30 | Solenoid Fill Time[6] | UInt16[6] | 10 | 2000 | Factory | 0.1 ms | C1–C6 fill |
| 0x31 | Solenoid Exhaust Time[6] | UInt16[6] | 10 | 2000 | Factory | 0.1 ms | |
| 0x32 | Solenoid Modulation Freq[6] | UInt16[6] | 50 | 500 | Factory | Hz | |
| 0x33 | Solenoid PID Kp[6] | UInt16[6] | 0 | 65535 | Factory | ×1000 | |
| 0x34 | Solenoid PID Ki[6] | UInt16[6] | 0 | 65535 | Factory | ×1000 | |
| 0x35 | Solenoid PID Kd[6] | UInt16[6] | 0 | 65535 | Factory | ×1000 | |
| 0x40 | Clutch Fill Adaptive Min | UInt16 | 10 | 500 | 50 | 0.1 ms | |
| 0x41 | Clutch Fill Adaptive Max | UInt16 | 50 | 2000 | 500 | 0.1 ms | |
| 0x42 | Shift Time Target Min | UInt16 | 100 | 1000 | 300 | 0.1 ms | |
| 0x43 | Shift Time Target Max | UInt16 | 200 | 2000 | 800 | 0.1 ms | |

---

## 5. Editor UX — Tuning Studio

### 5.1 Workspace Layout

```
┌─────────────────────────────────────────────────────────────────┐
│ DieselCairn Tuning Studio                                        │
├─────────────────┬───────────────────────────────────────────────┤
│ Module Selector │ Parameter Editor / Table Editor               │
│ ├ TCM (MD3060)  │                                               │
│ └ ECM (MaxxForce)│  [Tabs: Shift Tables | Ratios | Solenoids]   │
├─────────────────┼───────────────────────────────────────────────┤
│ Validation      │ Diff View (Original ↔ Custom)                 │
│ ├ ✅ Checksum   │  - Red: decreased value                       │
│ ├ ✅ Range      │  - Green: increased value                     │
│ ├ ✅ Cross-ref  │  - Yellow: added/removed row                  │
│ └ ✅ Interlocks │                                               │
├─────────────────┴───────────────────────────────────────────────┤
│ Action Bar: [Validate] [Build Package] [Dry-Run] [Flash]        │
└─────────────────────────────────────────────────────────────────┘
```

### 5.2 Parameter Editor Behaviors

| Interaction | Behavior |
|-------------|----------|
| Edit scalar parameter | Inline numeric input with unit suffix, min/max clamp, tooltip with description |
| Edit shift table | Grid view (throttle × speed) with gear selector dropdown per cell; heatmap overlay |
| Edit ratio table | 6-row table with float input; auto-validate monotonic decreasing |
| Edit solenoid table | 6-row table with grouped Kp/Ki/Kd; per-solenoid enable toggle |
| Bulk edit | Select multiple cells → apply offset/multiplier/preset |
| Undo/Redo | Full history (50 steps) per session; persisted in `.dctune` workspace file |
| Search/Filter | Filter parameters by name, SPN, category, emissions flag |

### 5.3 Validation Rules (Run on every edit + before Build)

```swift
struct ValidationRule {
    let id: String
    let severity: Severity  // .error / .warning / .info
    let check: (CalibrationImage) -> ValidationResult
}

let validationRules = [
    // TCM
    ValidationRule("tcm.maxRange", .error) { img in
        img.maxRange >= 5 && img.maxRange <= 6
    },
    ValidationRule("tcm.shiftTable.monotonic", .warning) { img in
        // Gear should not decrease as speed increases at fixed throttle
        img.shiftTables.allSatisfy { table in
            (0..<table.speedCount-1).allSatisfy { s in
                (0..<table.throttleCount).allSatisfy { t in
                    table.gearMap[t][s] <= table.gearMap[t][s+1] + 1
                }
            }
        }
    },
    ValidationRule("tcm.ratios.descending", .error) { img in
        img.ratios.indices.dropFirst().allSatisfy { i in
            img.ratios[i] < img.ratios[i-1]
        }
    },
    ValidationRule("tcm.solenoid.fillTime", .warning) { img in
        img.solenoids.allSatisfy { 50...2000 ~= $0.fillTime }
    },
    
    // ECM (non-emissions only)
    ValidationRule("ecm.gearCountMatchesTCM", .error) { img in
        // Cross-module check: requires TCM image loaded
        guard let tcm = workspace.tcmImage else { return .skipped }
        return img.ecmGearCount == tcm.maxRange
    },
    ValidationRule("ecm.roadSpeedLimit", .warning) { img in
        img.roadSpeedLimit == 0 || (50...130).contains(img.roadSpeedLimit)
    },
    ValidationRule("ecm.torqueCurve.monotonic", .warning) { img in
        // Torque should generally rise then fall with RPM
        let points = img.torqueCurvePoints
        return points.indices.dropFirst().allSatisfy { i in
            points[i].rpm > points[i-1].rpm
        }
    },
    
    // Cross-module
    ValidationRule("cross.vinMatch", .error) { img in
        img.vin == workspace.vehicle.vin
    },
    ValidationRule("cross.cinFormat", .warning) { img in
        img.cin.allSatisfy { $0.isNumber } && img.cin.count == 8
    }
]
```

### 5.4 Diff View

- **Original** column: values from stock backup (immutable)
- **Custom** column: current editor values
- **Delta** column: computed difference with color coding
- **Risk** column: `.safe` / `.caution` / `.high` based on parameter criticality
- Export diff as Markdown/HTML for review

---

## 6. Tune Packages (`.dctune`)

### 6.1 Package Structure

```
MyTune_2026-12-07.dctune  (ZIP archive, no compression)
├── manifest.json          # Package metadata + hashes
├── tcm_calibration.bin    # TCM container (if modified)
├── ecm_calibration.bin    # ECM container (if modified)
├── stock_backup/
│   ├── tcm_original.bin   # Immutable SHA-256 recorded
│   └── ecm_original.bin   # Immutable SHA-256 recorded
├── diff_report.md         # Human-readable diff
├── compatibility.json     # CompatibilityReport (see §8)
└── signature.ed25519      # Ed25519 signature of manifest.json
```

### 6.2 manifest.json Schema

```json
{
  "packageVersion": 1,
  "created": "2026-12-07T14:30:00Z",
  "operator": "owner@example.com",
  "vehicle": {
    "vinDigest": "sha256:<locally computed digest>",
    "vinPlaintextStorage": "private-only",
    "chassis": "RE300",
    "body": "PB305",
    "engine": "MaxxForce DT 2009",
    "transmission": "Allison MD3060 WTEC III"
  },
  "modules": {
    "tcm": {
      "included": true,
      "sourceCIN": "45678901",
      "targetCIN": "45678902",
      "sourceMaxRange": 5,
      "targetMaxRange": 6,
      "sha256": "a1b2c3d4...",
      "size": 131072
    },
    "ecm": {
      "included": true,
      "sourceCID": "98765432",
      "targetCID": "98765433",
      "sha256": "e5f6g7h8...",
      "size": 262144
    }
  },
  "stockBackup": {
    "tcm": {
      "sha256": "00112233...",
      "size": 131072,
      "timestamp": "2026-12-07T10:00:00Z"
    },
    "ecm": {
      "sha256": "44556677...",
      "size": 262144,
      "timestamp": "2026-12-07T10:00:00Z"
    }
  },
  "authorization": {
    "sil19tr08": true,
    "oemApprovalLetter": "International_Approval_2026-12-01.pdf",
    "ownerAcknowledgement": true,
    "operatorConsentTimestamp": "2026-12-07T14:25:00Z"
  },
  "compatibility": {
    "reportId": "compat-2026-12-07-001",
    "overall": "PASS",
    "checks": [...]
  }
}
```

### 6.3 Package Integrity

- `manifest.json` is **canonical JSON** (sorted keys, no whitespace) for signing
- `signature.ed25519` = Ed25519(manifest.json) using owner's private key (stored in macOS Secure Enclave)
- On load: verify signature → verify all SHA-256 hashes match files → verify VIN/CIN match vehicle record
- Package is **immutable once signed** — any edit creates new package with new signature

---

## 7. Checksum Recompute

### 7.1 Allison TCM Container

```swift
func recomputeTCMChecksum(container: inout TCMCalibrationContainer) {
    // Payload = everything after header (offset 0x4B onwards)
    let payload = container.data.advanced(by: 0x4B)
    
    switch container.header.checksumType {
    case 0: // CRC32 (ISO 3309 / Ethernet polynomial 0x04C11DB7)
        container.header.checksumValue = crc32(payload, polynomial: 0x04C11DB7, init: 0xFFFFFFFF, xorOut: 0xFFFFFFFF, reflectIn: true, reflectOut: true)
    case 1: // CRC16 (CCITT-FALSE 0x1021)
        container.header.checksumValue = UInt32(crc16(payload, polynomial: 0x1021, init: 0xFFFF, xorOut: 0x0000, reflectIn: false, reflectOut: false))
    case 2: // Vendor (Allison proprietary) — RE from TCM Reflash binary
        container.header.checksumValue = allisonVendorChecksum(payload)  // Implemented from Ghidra RE
    default:
        throw ChecksumError.unknownType(container.header.checksumType)
    }
    
    // If digital signature present, it MUST be recomputed by Allison — cannot forge
    // DieselCairn documents the algorithm; owner must obtain signed file for validation
    if container.header.signatureLength > 0 {
        log.warning("Container has digital signature — cannot re-sign. Flash will fail if TCM verifies signature.")
    }
}
```

### 7.2 MaxxForce DT ECM Container

```swift
func recomputeECMChecksum(container: inout ECMCalibrationContainer) {
    let payload = container.data.advanced(by: container.header.payloadOffset)
    
    switch container.header.checksumType {
    case 0: // CRC32 (same polynomial as TCM)
        container.header.checksumValue = crc32(payload, polynomial: 0x04C11DB7, init: 0xFFFFFFFF, xorOut: 0xFFFFFFFF, reflectIn: true, reflectOut: true)
    case 1: // Additive checksum (sum of all bytes mod 2^32)
        container.header.checksumValue = payload.reduce(0) { $0 &+ UInt32($1) }
    case 2: // Navistar vendor — RE from NavKal binary
        container.header.checksumValue = navistarVendorChecksum(payload)
    default:
        throw ChecksumError.unknownType(container.header.checksumType)
    }
}
```

> **Critical:** If container has a **cryptographic signature** (RSA/ECDSA), DieselCairn **cannot** recompute it. The flash will fail on-module verification. Owner must:
> 1. Obtain one valid signed calibration from Allison/Navistar (community path)
> 2. Use it as reference to confirm checksum algorithm
> 3. Accept that custom calibrations may only work if TCM/ECM **does not enforce signature** (4th-gen WTEC III hypothesis: no sig enforcement)

---

## 8. Stock Backup & Rollback

### 8.1 Backup Procedure (Immutable, AES-256 Encrypted at Rest)

```swift
struct BackupOperation {
    let vehicle: VehicleIdentity
    let module: ModuleTarget
    let timestamp: Date
    let originalImage: Data
    let sha256: String
    let encryptionKey: Data  // Derived from owner's Secure Enclave key
    let storagePath: URL     // ~/DieselCairn/Backups/{VIN}/{module}_{timestamp}.bak.enc
}

func performBackup(module: ModuleTarget, session: RP1210Session) async throws -> BackupOperation {
    // 1. Read full calibration via block transfer (Spec 04 §2.1.2)
    let image = try await readFullCalibration(module: module, session: session)
    
    // 2. Compute SHA-256
    let hash = SHA256.hash(data: image).hexString
    
    // 3. Encrypt with owner's key (XChaCha20-Poly1305)
    let encrypted = try encrypt(image, with: ownerKey)
    
    // 4. Write to immutable backup store (append-only, no overwrite)
    let url = backupStore.url(for: module, hash: hash)
    try encrypted.write(to: url, options: .atomic)
    
    // 5. Record in backup index (SQLite + signed log)
    let op = BackupOperation(..., originalImage: image, sha256: hash, storagePath: url)
    try backupIndex.record(op)
    
    // 6. Verify readability
    let decrypted = try decrypt(try Data(contentsOf: url), with: ownerKey)
    precondition(decrypted == image, "Backup verification failed")
    
    return op
}
```

### 8.2 Rollback Procedure (One-Tap, Same as Spec 04 §5.2)

```swift
func rollbackToStock(module: ModuleTarget, session: RP1210Session) async throws {
    // 1. Load most recent backup for this module/vehicle
    let backup = try backupIndex.latestBackup(for: module, vin: vehicle.vin)
    
    // 2. Decrypt
    let originalImage = try decrypt(try Data(contentsOf: backup.storagePath), with: ownerKey)
    
    // 3. Verify hash matches index
    precondition(SHA256.hash(data: originalImage).hexString == backup.sha256)
    
    // 4. Execute flash with original image (reuse FlashPlan with source=target=original)
    let plan = FlashPlan(
        vehicle: vehicle,
        targetModule: module,
        sourceImage: CalibrationImage(data: originalImage, cid: backup.cin),
        targetImage: CalibrationImage(data: originalImage, cid: backup.cin),
        compatibility: .passthrough,
        authorization: .rollback,
        safetyGates: SafetyGates(rollbackCapable: true, ...)
    )
    
    try await FlashExecutor.execute(plan, session: session)
    
    // 5. Post-rollback verification
    let verify = try await verifyPostFlash(module: module, session: session)
    precondition(verify.cid == backup.cin, "Rollback CID mismatch")
    precondition(verify.dtcs.filter { $0.isCritical }.isEmpty, "Critical DTCs after rollback")
    
    // 6. Log rollback operation (linked to original flash log)
    try operationLog.recordRollback(originalFlashId: plan.originalFlashId, rollbackId: UUID())
}
```

### 8.3 Backup Retention

| Policy | Value |
|--------|-------|
| Minimum backups per module | 3 (oldest protected from auto-delete) |
| Maximum age before archive | 90 days |
| Archive location | External drive / network share (owner-configured) |
| Rollback window | 30 days one-tap; beyond 30 days requires manual backup selection |

---

## 9. Dry-Run Diff (Simulator-First)

### 9.1 Diff Engine

```swift
struct DryRunDiff {
    let module: ModuleTarget
    let original: CalibrationImage
    let proposed: CalibrationImage
    let parameterDiffs: [ParameterDiff]
    let structuralChanges: [StructuralChange]
    let riskScore: RiskScore  // 0-100
    let simulatorPrediction: SimulatorPrediction?
}

struct ParameterDiff {
    let paramId: String
    let name: String
    let originalValue: Any
    let proposedValue: Any
    let unit: String
    let changePercent: Double?
    let severity: Severity  // .safe / .caution / .high / .critical
    let rationale: String
}

enum StructuralChange {
    case maxRangeChanged(from: Int, to: Int)
    case shiftTableAdded(count: Int)
    case shiftTableRemoved(count: Int)
    case ratioTableChanged(gearCount: Int)
    case parameterAdded(spn: UInt32)
    case parameterRemoved(spn: UInt32)
}
```

### 9.2 Simulator Integration (Spec 04 §4)

```swift
func runDryRun(plan: FlashPlan, simulator: SimulatorSession) async throws -> DryRunResult {
    // 1. Configure simulator with vehicle identity
    try await simulator.configure(
        vin: plan.vehicle.vin,
        tcmCIN: plan.sourceImage.cin,
        ecmCID: plan.sourceImage.cid,
        maxRange: plan.sourceImage.maxRange,
        voltage: 13.2
    )
    
    // 2. Load proposed calibration into simulator TCM/ECM
    if plan.targetModule == .tcm || plan.targetModule == .both {
        try await simulator.loadTCMCalibration(plan.targetImage.tcmData)
    }
    if plan.targetModule == .ecm || plan.targetModule == .both {
        try await simulator.loadECMCalibration(plan.targetImage.ecmData)
    }
    
    // 3. Run flash sequence in simulator
    let flashResult = try await simulator.executeFlash(plan)
    
    // 4. Capture post-flash state
    let postFlash = try await simulator.captureState()
    
    // 5. Run handshake verification (J1939 TSC1/ETC/EEC)
    let handshake = try await simulator.verifyHandshake()
    
    // 6. Inject fault scenarios (voltage sag, link loss)
    let faultResults = try await runFaultInjection(plan, simulator: simulator)
    
    return DryRunResult(
        flashSuccess: flashResult.success,
        blocksWritten: flashResult.blocksWritten,
        verifyPass: flashResult.verifyPass,
        postFlashState: postFlash,
        handshakeVerified: handshake.success,
        faultInjectionResults: faultResults,
        predictedRisks: analyzeRisks(postFlash, handshake, faultResults)
    )
}
```

### 9.3 Fault Injection Test Matrix

| Scenario | Simulator Config | Expected Behavior |
|----------|------------------|-------------------|
| Nominal | 13.2V, stable link | Full flash, verify PASS, handshake OK |
| Voltage sag at block 64 | 11.8V at block 64 | Abort at voltage gate, rollback triggered |
| Link loss at block 32 | Disconnect at block 32 | Abort, rollback, link loss logged |
| Block NAK (3 retries) | Simulator returns NAK | Abort after 3 retries, rollback |
| Verify checksum FAIL | Simulator corrupts block | Verify FAIL, rollback |
| Post-flash critical DTC | Inject DTC after flash | Alert, offer rollback |
| ECM/TCM gear mismatch | ECM gear=5, TCM range=6 | Handshake mismatch detected, pairing wizard triggered |

---

## 10. Interlocks (Safety Gates)

> **All interlocks MUST pass before flash proceeds.** Implemented in `PreWriteChecklist` (Spec 04 §3.1).

### 10.1 Electrical Interlocks

| Interlock | Check | Threshold | Action on Fail |
|-----------|-------|-----------|----------------|
| Battery Voltage | Read via J1939 SPN 168 (Battery Potential) or adapter GPIO/INA219 | **≥ 12.5V sustained for 30s** before flash; **≥ 11.5V** during flash | Abort immediately, trigger rollback if mid-flash |
| Voltage Stability | Rolling 1s window, max delta | **< 0.5V variation** over 30s pre-flash | Delay flash until stable |
| Alternator Charging | SPN 168 rising after engine start | Confirmed charging (> 13.0V at idle) | Warn if not charging; allow override with acknowledgment |

### 10.2 Bus State Interlocks

| Interlock | Check | Threshold | Action on Fail |
|-----------|-------|-----------|----------------|
| J1939 Link | RP1210 heartbeat / address claim | ECM (SA=0) + TCM (SA=3) responding | Abort — cannot program |
| J1587 Link | MID 128/130 responding | Required for legacy parameter read | Warn; continue if J1939 OK |
| Bus Load | Message rate on bus | **< 80% utilization** (250k baud) | Delay until quiet |
| Competing Tool | Detect other RP1210 clients | Only DieselCairn client connected | Abort — exclusive access required |

### 10.3 Ignition State Interlock

| Interlock | Check | Required State | Action on Fail |
|-----------|-------|----------------|----------------|
| Ignition Position | J1939 SPN 158 (Key Switch) or J1587 PID 158 | **RUN/ON (position 2)** — not START (3), not ACC (1), not OFF (0) | Abort — programming only in RUN |

```swift
func checkIgnitionState(session: RP1210Session) async throws -> IgnitionState {
    // Try J1939 SPN 158 first
    let request = J1939Message(pgn: 0xFEB0, priority: 6, sa: 0xFF, da: 0x00, data: Data([0x9E, 0x00])) // SPN 158
    try await session.send(request)
    let response = try await session.receive(timeout: 1.0)
    
    if response.pgn == 0xFEB1 && response.data.count >= 2 {
        let spn = UInt16(response.data[0]) | (UInt16(response.data[1]) << 8)
        if spn == 158 {
            let state = response.data[2] & 0x0F
            return IgnitionState(rawValue: state) ?? .unknown
        }
    }
    
    // Fallback: J1587 PID 158
    // ...
    return .unknown
}
```

### 10.4 Authorization Interlocks

| Interlock | Check | Required |
|-----------|-------|----------|
| SIL 19-TR-08 Compliance | OEM approval letter present in package | **YES** for 6th-range |
| Owner Acknowledgement | Signed SIL 19-TR-08 release form | **YES** for in-service |
| Operator Consent | Explicit UI confirmation (typed "I ACCEPT") | **YES** every flash |
| Vehicle Match | VIN/CIN/serial in package matches live read | **YES** |

---

## 11. Simulator-First Testing (Mandatory)

> **No flash on live vehicle without passing simulator dry-run.**

### 11.1 Simulator Requirements (from Spec 04 §4.1 + extensions)

| Capability | Implementation | Validation |
|------------|----------------|------------|
| J1939 250k/500k TX/RX | `vcan0` + SocketCAN or PCAN-Virtual | Round-trip latency < 5ms |
| J1587 9600 TX/RX | UART loopback (pty) or virtual serial | MID/PID echo test |
| RP1210 Server | `rp1210d` daemon (Rust) implementing RP1210C API | Client connect/send/recv/ioctl |
| TCM Firmware Emulation | State machine: programming mode, block R/W, checksum, seed/key | Passes test vectors Spec 04 §6 |
| ECM Firmware Emulation | Parameter read/write (PGN 0xFEB0/0xFEB1), NavKal flash stub | ServiceMaxx param test |
| Voltage Profile | Configurable: nominal, sag, dropout, noise | Voltage gate triggers correctly |
| Fault Injection | DM1/DM2/DM11 injection, link loss, NAK, checksum fail | All rollback triggers tested |

### 11.2 Simulator Test Harness (CI Integration)

```swift
// Runs on every PR + nightly
let simulatorTestSuite = [
    // TCM Tests
    SimTest("TCM 6th-range flash - nominal", setup: .nominal, plan: .tcmRange5to6, expect: .success),
    SimTest("TCM shift table rewrite", setup: .nominal, plan: .tcmShiftTables, expect: .success),
    SimTest("TCM voltage sag at block 50%", setup: .voltageSag(atBlock: 64), plan: .tcmRange5to6, expect: .abortAt(.voltageCheck)),
    SimTest("TCM link loss at block 25%", setup: .linkLoss(atBlock: 32), plan: .tcmRange5to6, expect: .abortAt(.program(block: 32), rollback: true)),
    SimTest("TCM block NAK 3x", setup: .nakRetries(3), plan: .tcmRange5to6, expect: .abortAt(.program(block: 0), rollback: true)),
    SimTest("TCM verify checksum FAIL", setup: .corruptVerify, plan: .tcmRange5to6, expect: .abortAt(.verify, rollback: true)),
    
    // ECM Tests
    SimTest("ECM non-emissions param write", setup: .nominal, plan: .ecmParams([190: 2800, 1237: 110]), expect: .success),
    SimTest("ECM gear count mismatch fix", setup: .ecmGearCount(5), plan: .pairing(tcmRange: 6), expect: .success(mismatchesFixed: ["gear_count"])),
    
    // Cross-Module
    SimTest("Full pairing: TCM 6th + ECM gear=6", setup: .nominal, plan: .fullPairing, expect: .success(handshakeVerified: true)),
    
    // Rollback Tests
    SimTest("Rollback after failed flash", setup: .voltageSag(atBlock: 80), plan: .tcmRange5to6, expect: .flashAbortedThenRollbackSuccess),
    SimTest("Manual rollback from menu", setup: .postFlashOk, plan: .rollback, expect: .restoreOriginalCID),
]
```

### 11.3 Simulator Artifacts (Saved for Audit)

| Artifact | Location | Retention |
|----------|----------|-----------|
| Simulator log (JSONL) | `~/DieselCairn/SimLogs/{date}_{planId}.jsonl` | 1 year |
| Voltage profile trace | Embedded in log | 1 year |
| J1939 capture (ASC/BLF) | `~/DieselCairn/SimLogs/{date}_{planId}.blf` | 1 year |
| Dry-run diff report | Embedded in `.dctune` package | Forever (in package) |

---

## 12. Flash Sequence Over Transport/Dongle Layer

> **Uses Spec 04 (Flash Transport) + Spec 05 (Dongle Abstraction).** Spec 01 has known protocol errors — do not use Spec 01 for programming flows.

### 12.1 End-to-End Flash Flow

```mermaid
sequenceDiagram
    participant App as Tuning Studio
    participant SWF as Safe-Write Framework
    participant Adapter as AdapterManager (Spec 05)
    participant VM as Windows VM Bridge (Spec 05)
    participant NEXIQ as NEXIQ USB-Link 3
    participant Bus as Vehicle Bus (J1939)
    participant TCM as Allison TCM (SA=3)
    participant ECM as MaxxForce ECM (SA=0)
    
    App->>SWF: Build FlashPlan (targetImage, auth, gates)
    SWF->>SWF: Run PreWriteChecklist (all gates)
    SWF->>App: Checklist PASS → Show CONFIRM dialog
    App->>SWF: Operator types "I ACCEPT"
    SWF->>Adapter: Select adapter (NEXIQ 3, vmRequired)
    Adapter->>VM: SPICE USB connect NEXIQ
    VM->>VM: Load RP1210 DLL, NEXIQ driver
    VM->>NEXIQ: Initialize hardware
    SWF->>VM: RP1210_ClientConnect(client=1)
    SWF->>VM: Ioctl(SET_BAUD, 250000)
    SWF->>VM: Ioctl(SET_PROTOCOL, J1939)
    
    alt TCM Flash
        SWF->>VM: Send PGN=0xFDC5 DA=0x03 (Request ECU ID)
        VM->>Bus: J1939 frame
        TCM->>Bus: PGN=0xFEDA (CIN, MaxRange=5)
        VM->>SWF: Response
        SWF->>SWF: Verify CIN matches plan
        
        SWF->>VM: Send PGN=0xFDC5 DA=0x03 data=[0x10] (Enter Prog Mode)
        TCM->>Bus: ACK
        VM->>SWF: ACK
        
        loop For each block (0..N-1)
            SWF->>VM: Send PGN=0xFDC5 DA=0x03 data=[0x11, block, data]
            TCM->>Bus: ACK/NAK
            VM->>SWF: ACK/NAK
            SWF->>SWF: On NAK: retry 3x then abort+rollback
        end
        
        SWF->>VM: Send PGN=0xFDC5 DA=0x03 data=[0x13] (Verify Checksum)
        TCM->>Bus: PASS/FAIL
        VM->>SWF: Result
        
        SWF->>VM: Send PGN=0xFDC5 DA=0x03 data=[0x14] (Exit Prog Mode)
        TCM->>Bus: ACK
        VM->>SWF: ACK
    end
    
    alt ECM Parameter Write
        SWF->>VM: Send PGN=0xFEB1 DA=0x00 (Write Param) per parameter
        ECM->>Bus: DM5/DM11 confirmation
        VM->>SWF: Result
    end
    
    SWF->>VM: Send PGN=0xFDC5 DA=0x03 (Request ECU ID) — Verify
    TCM->>Bus: PGN=0xFEDA (MaxRange=6, new CIN)
    VM->>SWF: Response
    SWF->>SWF: Verify new CID/CIN, MaxRange=6
    
    SWF->>VM: Capture J1939 handshake (TSC1/ETC/EEC 5s)
    VM->>SWF: Live data stream
    SWF->>SWF: Verify no critical DTCs, gear display matches
    
    SWF->>App: FlashResult (success, logs, operationID)
    App->>App: Save .dctune package + operation log
```

### 12.2 RP1210 Command Mapping (Spec 04 §3.1 + Spec 05 §5.4)

| Flash Phase | RP1210 Call | VM Bridge JSON |
|-------------|-------------|----------------|
| Connect | `RP1210_ClientConnect` | `{"cmd":"connect","device":"nexiq-usblink3","clientId":1}` |
| Set Baud | `RP1210_Ioctl(SET_BAUD,250000)` | `{"cmd":"ioctl","clientId":1,"command":"SET_BAUD","value":250000}` |
| Set Protocol | `RP1210_Ioctl(SET_PROTOCOL,J1939)` | `{"cmd":"ioctl","clientId":1,"command":"SET_PROTOCOL","value":"J1939"}` |
| Send Msg | `RP1210_SendMessage(msg)` | `{"cmd":"send","clientId":1,"pgn":64965,"priority":6,"sa":255,"da":3,"data":[]}` |
| Read Msg | `RP1210_ReadMessage(timeout)` | `{"cmd":"read","clientId":1,"timeoutMs":2000}` → `{"evt":"received",...}` |
| Disconnect | `RP1210_Disconnect` | `{"cmd":"disconnect","clientId":1}` |

### 12.3 USB-NR Vendor Ioctl Codes (Spec 04 §3.2)

> **Exact codes require dynamic capture.** Documented from TRF70 + RE.

| Ioctl Code | Name | Direction | Purpose |
|------------|------|-----------|---------|
| 0x8001 | USB_NR_ENTER_PROG | Out | Enter programming mode (same as PGN 0xFDC5 [0x10]) |
| 0x8002 | USB_NR_READ_BLOCK | In/Out | Read calibration block (block num in, data out) |
| 0x8003 | USB_NR_WRITE_BLOCK | Out | Write calibration block (block num + data in) |
| 0x8004 | USB_NR_VERIFY_CHECKSUM | In | Verify full calibration checksum |
| 0x8005 | USB_NR_EXIT_PROG | Out | Exit programming mode |
| 0x8010 | USB_NR_SEED_REQUEST | In | Request seed for key exchange (if used) |
| 0x8011 | USB_NR_KEY_SEND | Out | Send computed key |

> **Note:** TCM Reflash may use **standard RP1210 SendMessage** (PGN 0xFDC5) for all operations, with USB-NR only for initial adapter setup. Confirm via capture.

### 12.4 Timeout & Watchdog Configuration

| Phase | Timeout | Watchdog Action |
|-------|---------|-----------------|
| Connect | 10s | Abort, report adapter issue |
| ECU ID Read | 3s | Retry 2x, then abort |
| Enter Programming | 5s | Abort, no rollback needed |
| Block Write | 2s/block | NAK → retry 3x; timeout → abort+rollback |
| Verify Checksum | 10s | FAIL → abort+rollback |
| Exit Programming | 5s | Abort, attempt rollback |
| Post-Flash Verify | 3s | Mismatch → alert, offer rollback |
| Handshake Capture | 10s | No handshake → alert, offer rollback |

---

## 13. Compatibility Report (Pre-Flash)

```swift
struct CompatibilityReport {
    let reportId: String
    let timestamp: Date
    let vehicle: VehicleIdentity
    let targetModule: ModuleTarget
    let overall: CompatibilityStatus  // PASS / CONDITIONAL / FAIL
    let checks: [CompatibilityCheck]
    let requiredActions: [String]
    let blockingIssues: [String]
}

struct CompatibilityCheck {
    let id: String
    let name: String
    let status: CheckStatus  // PASS / WARN / FAIL
    let message: String
    let evidence: String?    // e.g., "SIL 19-TR-08 §4.2", "Live read SPN 627=495"
}

let compatibilityChecks = [
    // TCM
    CompatibilityCheck("tcm.hardware", "TCM Hardware Supports 6th Range", .pass, "WTEC III 4th-gen MD3060 — all support 6 speeds", "SIL 19-TR-08"),
    CompatibilityCheck("tcm.cin", "CIN Has 6-Speed Successor", .conditional, "Current CIN 45678901 → target 45678902 (hypothetical)", "Requires validated 6-speed CIN"),
    CompatibilityCheck("tcm.tireAxle", "Tire/Axle Ratio Eligible", .pass, "11R22.5 (495 rev/mi) + 5.38 axle = within limits", "Live read SPN 627, VIN decode"),
    CompatibilityCheck("tcm.outputSpeed", "Output Speed Sensor Functional", .pass, "SPN 627 reading 0 RPM at rest, increases with motion", "Live data"),
    CompatibilityCheck("tcm.oemApproval", "OEM Approval Letter (International)", .pass, "Letter dated 2026-12-01 for VIN 4DR...042", "File: International_Approval_2026-12-01.pdf"),
    CompatibilityCheck("tcm.ownerAck", "Owner Acknowledgement (SIL 19-TR-08)", .pass, "Signed release form on file", "File: Owner_Ack_2026-12-01.pdf"),
    
    // ECM
    CompatibilityCheck("ecm.gearCount", "ECM Gear Count Matches TCM", .fail, "ECM reports 5 gears; TCM will be 6 after flash", "Requires ECM pairing write"),
    CompatibilityCheck("ecm.transType", "ECM Transmission Type Matches TCM", .pass, "Both report 0 (Allison 3000/MD)", "Live read"),
    CompatibilityCheck("ecm.nonEmissionsOnly", "Only Non-Emissions Parameters Modified", .pass, "12 parameters changed; 0 emissions-flagged", "Diff report"),
    
    // Cross
    CompatibilityCheck("cross.voltage", "Battery Voltage Stable", .pass, "13.2V sustained 30s pre-check", "INA219 log"),
    CompatibilityCheck("cross.ignition", "Ignition in RUN Position", .pass, "SPN 158 = 2 (RUN)", "Live read"),
    CompatibilityCheck("cross.adapter", "Adapter Connected & Healthy", .pass, "NEXIQ USB-Link 3 via VM bridge", "RP1210 heartbeat OK"),
]
```

---

## 14. Operation Log (Immutable, Signed)

> Extends Spec 04 §3.3 with tuning-specific fields.

```swift
struct TuningFlashOperationLog: Codable {
    // Base fields from Spec 04
    let operationID: UUID
    let timestamp: Date
    let operatorID: String
    let vehicle: VehicleIdentity
    let targetModule: ModuleTarget
    let sourceImage: ImageRef
    let targetImage: ImageRef
    let compatibilityReport: CompatibilityReport
    let authorization: AuthorizationEvidence
    let safetyGates: SafetyGateResults
    let voltageHistory: [VoltageSample]
    let eventLog: [FlashEvent]
    let verificationResult: VerificationResult
    let faultsPostWrite: [DTC]
    let rollbackAvailable: Bool
    
    // Tuning-specific
    let tunePackageHash: String      // SHA-256 of .dctune package
    let tunePackagePath: String      // Relative path in archive
    let dryRunResult: DryRunResult?  // Simulator result (mandatory)
    let parameterDiffs: [ParameterDiff]  // What changed
    let structuralChanges: [StructuralChange]
    let riskScore: Int               // 0-100 from dry-run
    let simulatorVersion: String     // e.g., "sim-2026.12.0"
    let signature: String            // Ed25519 of entire log (excl. this field)
}
```

---

## 15. Implementation Checklist

### 15.1 Calibration Container Parsing

- [ ] TCM container parser (`.a68`, `.s2`, `.fil`, `.bin`) — header, tables, checksum
- [ ] ECM container parser (`.cdb`, `.nav`, `.zenc`, `.bin`) — parameter table, checksum
- [ ] Checksum algorithms: CRC32, CRC16, additive, vendor (from RE)
- [ ] Digital signature detection (offset, length, algorithm hint)
- [ ] Container builder: create valid container from edited parameters

### 15.2 Parameter Editor

- [ ] Scalar parameter editor (numeric, enum, bool) with unit display
- [ ] Shift table grid editor (throttle × speed → gear) with heatmap
- [ ] Ratio table editor (6 floats, monotonic validation)
- [ ] Solenoid table editor (6× fill/exhaust/freq/PID)
- [ ] Bulk edit: offset, multiplier, preset apply
- [ ] Undo/redo (50 steps, persisted)
- [ ] Search/filter by SPN, name, category, emissions flag
- [ ] Real-time validation on edit (debounced 300ms)

### 15.3 Validation & Diff

- [ ] All validation rules (§5.3) implemented
- [ ] Cross-module validation (ECM gear count = TCM max range)
- [ ] Diff engine: parameter diffs + structural changes
- [ ] Risk scoring (0-100) based on parameter criticality
- [ ] Diff export: Markdown, HTML, JSON

### 15.4 Tune Package

- [ ] `.dctune` ZIP creation (manifest, images, backup refs, diff, compat)
- [ ] Manifest canonical JSON + Ed25519 signing (Secure Enclave)
- [ ] Package verification: signature, hashes, VIN/CIN match
- [ ] Package loading: verify → decrypt backups → populate editor

### 15.5 Backup & Rollback

- [ ] Immutable backup store (AES-256, append-only)
- [ ] Backup index (SQLite + signed log)
- [ ] Rollback executor (reuses flash path with original image)
- [ ] Post-rollback verification (CID match, no critical DTCs)
- [ ] Retention policy enforcement (3 min, 90-day archive)

### 15.6 Simulator Integration

- [ ] Simulator client (connect to `rp1210d` on VM or localhost)
- [ ] Vehicle configuration (VIN, CIN, CID, maxRange, voltage)
- [ ] TCM/ECM state machine (programming mode, block R/W, checksum)
- [ ] Fault injection: voltage, link loss, NAK, checksum fail, DTC
- [ ] Dry-run orchestrator: run plan → capture result → generate report
- [ ] CI test suite (§11.2) passing on every commit

### 15.7 Interlocks

- [ ] Voltage monitor (J1939 SPN 168 + INA219 fallback)
- [ ] Ignition state detector (SPN 158)
- [ ] Bus health (address claim, message rate, competing clients)
- [ ] Authorization gates (SIL 19-TR-08, owner ack, operator consent)
- [ ] All gates in PreWriteChecklist (Spec 04 §3.1)

### 15.8 Flash Executor

- [ ] State machine (Spec 04 §3.2) with timeout/watchdog per phase
- [ ] RP1210 transport via AdapterManager (Spec 05)
- [ ] VM bridge client (Spec 05 §5.4 JSON protocol)
- [ ] Block write with retry/NAK handling
- [ ] Checksum recompute before verify
- [ ] Post-flash verification (ECU ID, handshake, DTC scan)
- [ ] Operation log with Ed25519 signing

---

## 16. Open Items Requiring Live Capture

| Item | Required Capture | Priority | Spec Reference |
|------|------------------|----------|----------------|
| Exact TCM container header magic/version | Dynamic RP1210 read of calibration | P1 | §2.1 |
| Max range field offset & encoding (confirm 0x37) | Compare 5-speed vs 6-speed binary | P1 | §2.1.3 |
| Shift table encoding (gear map, hysteresis, lockup) | DOC calibration view + binary diff | P1 | §2.1.1 |
| Solenoid/adaptive table structure | DOC + RE of TCM Reflash binary | P2 | §2.1.3, §2.1.4 |
| ECM container format (magic, parameter table) | NavKal/ServiceMaxx read calibration | P1 | §2.2 |
| ECM parameter IDs (SPN/SID map for non-emissions) | ServiceMaxx PGN 0xFEB2 response | P1 | §3 |
| USB-NR vendor Ioctl codes (0x8001–0x8011) | USB trace on Windows VM | P1 | §12.3 |
| Seed/Key algorithm (if TCM uses it) | Capture write attempt with wrong CIN | P1 | §2.1, §12.3 |
| RP1210 block size (60 bytes? 256?) | TCM Reflash block transfer log | P1 | §12.1 |
| Voltage/ignition SPN mapping on this bus | Live bus + multimeter | P1 | §10.1, §10.3 |
| Post-flash handshake PGNs (TSC1/ETC/EEC timing) | Live bus capture after successful flash | P2 | §12.1 |

---

## 17. References

- Allison SIL 19-TR-08 Rev D (Calibration Maximum Gear Range Increase Policy)
- Allison TCM Reflash User Guide TRF70
- Allison DOC R155-R156 (OEM Requirements)
- Navistar ServiceMaxx J1939 Parameter Protocol (PGN 0xFEB0/0xFEB1/0xFEB2)
- Navistar NavKal Programmable Parameter Guide
- SAE J1939-71/73 (TSC1, ETC, EEC, DM messages)
- SAE J1939-21 (Physical Layer)
- RP1210C Specification (TMC)
- `archive/software/allison/Allison_TCM_Reflash_USBNR_v2_20.exe` (Ghidra: `ev_0d4073fad2f0cee4729742a5bfe6a13c5960a98470b102a4b42d9b1160c11f67`)
- `docs/specs/04-flash-programming-transport.md` (transport, safe-write, simulator)
- `docs/specs/05-dongle-driver-layer.md` (adapter abstraction, VM bridge)
- `docs/specs/03-tcm-ecm-pairing-sixth-range.md` (pairing, 6th-range eligibility)
- Community: skoolie.net threads, Chuck Cassady YouTube, MaxxForce Solutions FB

---

*This spec contains no proprietary calibration data. All container formats, parameter maps, and programming sequences from RE of factory tools on owner's hardware and public standards. Manufacturer-specific checksum/signature algorithms require live capture on owner's vehicle. Emissions-delete/defeat content is explicitly excluded.*