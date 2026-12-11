# DieselCairn Spec 02 — Diagnostics: DTC Decode, Freeze Frame, Parameter Databases

**Status:** Implementation-ready for the orchestrator, 2026-12-07. Rewritten against verified sources; the previous revision's fabricated SPN tables and incorrect DM11/freeze-frame section are removed.

**Privacy:** all examples are synthetic. Never place the owner’s VIN, serial numbers, owner identity, or vehicle-specific configuration in tracked fixtures.

---

## 1. Evidence boundary

| Class | Meaning | Use in this spec |
|---|---|---|
| VERIFIED | Confirmed by an authoritative public source or by two independent sources | SPN names, FMI names, source-address names, DM PGN assignments, DM1/DM2 byte layout, standard parameter layouts |
| STANDARD | Public SAE behavior corroborated by the repository implementation/tests | J1939 identifier fields, NAME bit layout, Request PGN encoding, DM1/DM2 DTC record layout |
| REPOSITORY | Existing DieselCairn value logic | `J1939Frame`, `J1939FaultCatalog`, `J1939BAMReassembler`, `J1939TransportMessage` |
| CAPTURE REQUIRED | OEM-specific or bus-specific | exact source addresses, ECUID field meanings, SOFT field meanings, manufacturer freeze-frame layouts, J1587 MID/PID dictionaries |
| UNKNOWN | Not established | whether ECM SA is `0x00`, whether TCM SA is `0x03`, bus bit rate, transmission-model identity |

A source address is **not** inferred from a module’s role. Every discovered address comes from traffic or a documented request/response exchange.

### 1.1 Authoritative sources

| # | Source | Role | Local artifact |
|---|---|---|---|
| S1 | NHTSA SS 1033423 — *J-1939 Fault Code Source Address (SA), Suspect Parameter Number (SPN), and Failure Mode Indicator (FMI) Descriptions* | Authoritative SPN names, FMI descriptions, source-address descriptions | `archive/.work/j1939/MC-10145133-9999.pdf`, SHA-256 `22e203d57753a8515d2a901c855f20a0d2d9532fe957fe90312ece3c5082c52f`; extracted to `spn_names.json`, `sa_names.json` |
| S2 | isobus.net PGN/SPN index | Corroborating PGN↔SPN membership and DM PGN assignment | Cached at `archive/.work/j1939/isobus_pgn_membership.json` |
| S3 | SAE J1939-71 parameter definitions extracted from the archived official Navistar NavKal installer | Byte/bit position, length, resolution, offset, range, units per signal | Extracted to `archive/.work/j1939/pgn_parameter_layouts.json`; raw vendor files remain under `archive/` (gitignored) and are **not** redistributed |
| S4 | CSS Electronics, “J1939-73 DM1 Diagnostic Message / DTC” | Independent DM1 lamp/DTC byte-layout confirmation | Public article, accessed 2026-12-07 |
| S5 | dbcutility, “J1939 DM1 fault codes: SPN, FMI” | Second independent DM1 lamp/DTC byte-layout confirmation | Public article, accessed 2026-12-07 |
| S6 | `juergenH87/python-can-j1939`, `j1939/diagnostic_messages.py` | Third independent DTC packing/lamp-state implementation | Public repository, accessed 2026-12-07 |

Cross-validation results are recorded in `archive/.work/j1939/cross_validation_report.json`.

---

## 2. Diagnostic message PGN assignments (VERIFIED)

All PGNs confirmed against S1/S2/S3.

| Message | PGN | Hex | Label | Direction | Note |
|---|---:|---|---|---|---|
| DM1 | 65226 | `0xFECA` | Active Diagnostic Trouble Codes | Broadcast | Lamp status + active DTCs |
| DM2 | 65227 | `0xFECB` | Previously Active Diagnostic Trouble Codes | Broadcast | Same record layout as DM1 |
| DM3 | 65228 | `0xFECC` | Diagnostic Data Clear/Reset for Previously Active DTCs | Tool → ECU | Clears DM2 history |
| DM4 | 65229 | `0xFECD` | Freeze Frame Parameters | Broadcast | Layout is manufacturer-specific — see §5 |
| DM11 | 65235 | `0xFED3` | Diagnostic Data Clear/Reset for Active DTCs | Tool → ECU | Clears DM1 active faults |

> **Correction to the previous revision of this spec.** DM11 is PGN `0xFED3` (65235) and is a *clear/reset* command, not a freeze-frame snapshot. Freeze Frame Parameters is a separate PGN, 65229 (`0xFECD`). DM3 is 65228 (`0xFECC`) and clears *previously active* DTCs. The prior document conflated all three and described a fabricated `DM11` snapshot record layout. That section is deleted.

Additional diagnostic PGNs available for the profile (VERIFIED labels; layouts CAPTURE REQUIRED):

| PGN | Hex | Label |
|---:|---|---|
| 65230 | `0xFECE` | Diagnostic Readiness 1 |
| 65231 | `0xFECF` | Emission-Related Pending Diagnostic Trouble Codes |
| 65232 | `0xFED0` | Test Results for Non-continuously Monitored Systems |
| 65233 | `0xFED1` | Oxygen Sensor Test Results |
| 65234 | `0xFED2` | Non-Continuously Monitored Systems Test Identifiers Support |
| 65236 | `0xFED4` | Emission-Related MIL-On Diagnostic Trouble Codes |

---

## 3. DM1 / DM2 byte layout (VERIFIED)

### 3.1 Frame structure

```text
Byte 1      Lamp status   — four 2-bit fields
Byte 2      Lamp flash    — four 2-bit fields
Byte 3..    DTC records   — four bytes each, repeated
```

A DM1 with no active faults is still broadcast. Observed implementations send the lamp bytes followed by filler; the DTC-record area must be validated rather than assumed.

### 3.2 Lamp bytes

Byte 1 — lamp **status**, two bits per lamp:

| Bits | Lamp | SPN | Meaning |
|---|---|---:|---|
| 8–7 | Malfunction Indicator Lamp (MIL) | 1213 | Emissions-related fault |
| 6–5 | Red Stop Lamp (RSL) | 623 | Stop the vehicle |
| 4–3 | Amber Warning Lamp (AWL) | 624 | Fault not requiring immediate stop |
| 2–1 | Protect Lamp | 987 | Non-electronic subsystem problem |

Byte 2 — lamp **flash**, two bits per lamp, same field order:

| Bits | Lamp | SPN | Meaning |
|---|---|---:|---|
| 8–7 | Flash MIL | 3038 | `00` slow (1 Hz), `01` fast (2 Hz), `11` no flash |
| 6–5 | Flash RSL | 3039 | as above |
| 4–3 | Flash AWL | 3040 | as above |
| 2–1 | Flash Protect | 3041 | as above |

Status value encoding (byte 1): `00` = off, `01` = on, `10` = reserved, `11` = not available.

Flash value encoding (byte 2): `00` = slow flash (1 Hz), `01` = fast flash (2 Hz), `10` = reserved, `11` = no flash.

The lamp state describes the transmitting ECU as a whole, not each individual DTC. When multiple active faults exist, illumination reflects the most severe.

> There is **no** DPF lamp field in the DM1 lamp byte. The DPF lamp is commanded in PGN 64892 (`0xFD7C`, Diesel Particulate Filter Control 1) via SPN 3697 — see Spec 06.

### 3.3 DTC record (4 bytes per fault)

```text
Byte 3: SPN bits 1–8
Byte 4: SPN bits 9–16
Byte 5: SPN bits 17–19 (bits 8–6) | FMI (bits 5–1)
Byte 6: CM (bit 8) | OC (bits 7–1)
```

| Field | Width | Range | Notes |
|---|---:|---|---|
| SPN | 19 | 0–524287 | Suspect Parameter Number |
| FMI | 5 | 0–31 | Failure Mode Identifier |
| OC | 7 | 0–127 | Occurrence Count |
| CM | 1 | 0–1 | SPN Conversion Method; `1` = deprecated conversion method, unsupported |

Decoding algorithm (matches the repository implementation in `J1939DiagnosticCode.decodeDTCs`):

```swift
let spn = UInt32(record[0])
    | (UInt32(record[1]) << 8)
    | (UInt32(record[2] >> 5) << 16)
let fmi = record[2] & 0x1F
let occurrence = record[3] & 0x7F
let conversionMethod = (record[3] & 0x80) != 0
```

Encoding algorithm (`J1939FaultCatalog.encodeDM1`):

```swift
let byte2 = UInt8(spn & 0xFF)
let byte3 = UInt8((spn >> 8) & 0xFF)
let byte4 = UInt8((spn >> 16) & 0x07) << 5 | UInt8(fmi & 0x1F)
let byte5 = (occurrence & 0x7F) | (conversionMethod ? 0x80 : 0)
```

**Fail-closed rules for the decoder:**

- Reject a payload shorter than 2 bytes.
- After the two lamp bytes, the DTC-record area length must be a multiple of 4. Otherwise the payload is malformed → report `malformed`, never guess.
- A payload of exactly 8 bytes whose bytes 3–8 are all `0xFF` is “no DTCs” (padding).
- An occurrence count of 126 or 127 is a reserved “not available” value.
- Never substitute a nearby SPN when a name is missing. Render `SPN <n> (no verified description)`.

### 3.4 Hex test vectors (VERIFIED against S4/S5/S6)

```text
Vector A — DM1, one active fault, amber warning lamp on:
  PGN 0xFECA, SA 0x00, DA 0xFF
  DATA: 04 FF 6E 00 00 03 FF FF

  Byte 1 = 0x04 = 0000 0100b → bits 4–3 = 01 → Amber Warning Lamp = ON, others off
  Byte 2 = 0xFF → all lamps no flash
  Record: 6E 00 00 03
    SPN = 0x6E | (0x00 << 8) | ((0x00 >> 5) << 16) = 110   (Engine Coolant Temperature)
    FMI = 0x00 & 0x1F = 0                                    (above normal, most severe)
    OC  = 0x03 & 0x7F = 3
    CM  = 0
  Remaining bytes FF FF are padding.
```

```text
Vector B — DM1, no active faults (all-lamp-off form):
  DATA: 00 FF 00 00 00 00 FF FF
  → 0 DTCs; lamps all off; no flash.
```

```text
Vector C — DM2, red stop lamp on, SPN 100 / FMI 4 / OC 1:
  PGN 0xFECB, SA 0x03, DA 0xFF
  DATA: 20 00 64 00 04 01 FF FF

  Byte 1 = 0x20 = 0010 0000b → bits 6–5 = 01 → Red Stop Lamp = ON
  Record: 64 00 04 01
    SPN = 0x64 = 100        (Engine Oil Pressure)
    FMI = 0x04 & 0x1F = 4   (voltage below normal)
    OC  = 0x01
```

```text
Vector D — malformed DTC area (3 trailing bytes, not a multiple of 4):
  DATA: 04 FF 6E 00 00
  → decoder MUST reject. Do not decode a partial record.
```

All vectors are synthetic arithmetic examples. They do not assert that any particular module on the owner’s bus emits them.

---

## 4. FMI catalogue (VERIFIED — S1)

| FMI | Description (S1 wording) |
|---:|---|
| 0 | Data valid but above normal operating range - Most Severe |
| 1 | Data valid but below normal operating range - Most Severe |
| 2 | Data erratic, intermittent or incorrect |
| 3 | Voltage above normal, or shorted to high source |
| 4 | Voltage below normal, or shorted to low source |
| 5 | Current below normal, or open circuit |
| 6 | Current above normal, or grounded circuit |
| 7 | Mechanical System not responding, or out of adjustment |
| 8 | Abnormal Frequency, or Pulse Width, or Period |
| 9 | Abnormal update rate |
| 10 | Abnormal rate of change |
| 11 | Root cause not known |
| 12 | Bad intelligent devise or component |
| 13 | Out of calibration |
| 14 | Special instructions |
| 15 | Data valid but above normal operating range - Least Severe |
| 16 | Data valid but above normal operating range - Moderately Severe |
| 17 | Data valid but below normal operating range - Least Severe |
| 18 | Data valid but below normal operating range - Moderately Severe |
| 19 | Received network data in error |
| 20 | Data drifted high |
| 21 | Data drifted low |
| 22–30 | Reserved - See Description |
| 31 | Condition exists |

> “Bad intelligent devise or component” is the wording printed in S1 and is reproduced verbatim. The repository’s existing `J1939FaultCatalog.fmiDefinitions` uses the corrected spelling (“device”) and adds clarifying wording; both are acceptable, but the spec text matches the source.

---

## 5. Freeze frame — DM4, PGN 65229 (`0xFECD`)

### 5.1 What is verified

| Element | Status |
|---|---|
| PGN 65229 = Freeze Frame Parameters | VERIFIED (S2, S3) |
| Contains SPN 1214 (SPN), 1215 (FMI), 1216 (OC), 1706 (SPN Conversion Method) | VERIFIED (S2, S3) |
| Contains SPN 1217 Freeze Frame Length | VERIFIED (S2, S3) |
| Contains SPN 4263 Manufacturer Specified Information | VERIFIED (S2, S3) |
| Exact byte positions of every field | CAPTURE REQUIRED |
| Which snapshot parameters (engine speed, vehicle speed, coolant, boost, rail pressure, pedal, hours) are included | CAPTURE REQUIRED |
| Whether the payload is per-DTC or per-ECU | CAPTURE REQUIRED |
| Whether it requires a request or is broadcast | CAPTURE REQUIRED |

### 5.2 The previous revision’s freeze-frame table is withdrawn

The earlier draft asserted a fixed layout (SPN at bytes 0–1, engine speed at bytes 4–5, coolant at 8–9, and so on) with a worked decode of `64 00 04 00 01 00 90 01 …`. That table had **no source** and does not match any published reference. It is deleted, along with its associated test vector.

### 5.3 What the implementation must do instead

```text
FREEZE_FRAME_CAPTURE
  → request PGN 65229 (or accept the broadcast, whichever the target uses)
  → reassemble via TP if the payload exceeds 8 bytes
  → record the raw payload, the requesting SA, the DTC it is associated with, and a timestamp
  → parse ONLY the SPN/FMI/OC/CM identity fields
  → expose SPN 1217 Freeze Frame Length and SPN 4263 Manufacturer Specified Information as opaque
  → expose the manufacturer-specific area as an ordered list of (spnId, rawBytes) pairs
  → do NOT assign names, units, or scaling to any field in the manufacturer area
```

**Fail-closed rule:** if the target’s freeze-frame layout has not been captured, the UI shows the raw bytes and a `layout unknown` state. It must never display a guessed parameter list.

---

## 6. Parameter database (machine-readable)

### 6.1 Shipped database

The curated, target-relevant parameter database is committed at:

```text
docs/specs/parameters/j1939-parameters.json
```

Schema `dieselcairn.j1939.parameters/1`. It contains 16 parameter groups and 126 signals, and **every one of the 126 SPN names is verified against NHTSA SS 1033423** (126/126 match).

Structure:

```json
{
  "schema": "dieselcairn.j1939.parameters/1",
  "profile": "RE300/PB305 baseline ...",
  "provenance": {
    "spnNames": { "source": "NHTSA SS 1033423 ...", "sha256": "22e203..." },
    "parameterLayouts": { "source": "SAE J1939-71 parameter definitions ...", "rawFiles": "not redistributed" },
    "sourceAddresses": { "source": "NHTSA SS 1033423 source-address table" }
  },
  "sourceAddresses": { "0": "Primary Engine Controller (CPC, ECM)", "3": "Primary Transmission Controller (TCM)", "...": "..." },
  "groups": [
    {
      "pgn": 61444,
      "hex": "0xF004",
      "label": "Electronic Engine Controller 1",
      "acronym": "EEC1",
      "expectedOwner": "ECM",
      "transmissionRate": "Engine speed dependent",
      "evidenceClass": "VERIFIED",
      "signals": [
        {
          "spn": 190,
          "name": "Engine Speed",
          "nameProvenance": "NHTSA SS 1033423",
          "bytePosition": "4-5",
          "bitLength": "2 bytes",
          "resolution": "0.125 rpm per bit",
          "scale": 0.125,
          "offset": 0.0,
          "range": [0.0, 8031.875],
          "units": "rpm",
          "enumeration": null,
          "critical": true
        }
      ]
    }
  ]
}
```

Every signal carries `nameProvenance`. A signal whose SPN is absent from the NHTSA table would carry `"UNVERIFIED - not in NHTSA SS 1033423"`; none currently do.

`expectedOwner` states the *expected* module. It is a routing hint only — the actual owner is established from observed traffic, never from this field.

### 6.2 Decoding algorithm

```text
raw = unsigned integer assembled from the signal's byte range, least-significant byte first
     (byte.bit positions address bit 1 as the MOST significant bit of that byte,
      consistent with SAE J1939-71 numbering)
value = raw * scale + offset
```

Bit extraction for a signal declared at `byte.bit` with length `n`:

```text
bitIndex = (byte - 1) * 8 + (bit - 1)      // 0-based, from the LSB of byte 1
raw = (payloadAsBigEndianBits >> bitIndex) & ((1 << n) - 1)
```

Multi-byte signals are little-endian within the payload: the byte at the lower position is the least significant.

Example, SPN 190 Engine Speed in EEC1 at bytes 4–5, scale 0.125, offset 0:

```text
payload: F0 7F 00 1F 00 00 00 00
bytes 4-5 = 1F 00 → little-endian raw = 0x001F = 31
value = 31 * 0.125 = 3.875 rpm
```

### 6.3 Critical parameters for this profile

| SPN | Name | PGN | Why critical |
|---:|---|---|---|
| 110 | Engine Coolant Temperature | 65262 | Overheat protection |
| 100 | Engine Oil Pressure | 65263 | Engine protection shutdown |
| 177 | Transmission Oil Temperature 1 | 65272 | Allison oil overheating |
| 127 | Transmission Oil Pressure | 65272 | Shift quality and clutch health |
| 124 | Transmission Oil Level 1 | 65272 | Low oil → transmission damage |
| 190 | Engine Speed | 61444 | Master reference for all diagnostics |
| 84 | Wheel-Based Vehicle Speed | 65265 | Road-speed and regen gating |

---

## 7. Standard parameter layouts (VERIFIED)

### 7.1 EEC1 — PGN 61444 (`0xF004`), “Engine speed dependent”

| Byte.Bit | SPN | Name | Resolution | Offset | Units |
|---|---:|---|---|---|---|
| 1.1 | 899 | Engine Torque Mode | 16 states/4 bit | 0 | bit |
| 1.5 | 4154 | Actual Engine - Percent Torque (Fractional) | 0.125 %/bit | 0 | % |
| 2 | 512 | Driver's Demand Engine - Percent Torque | 1 %/bit | -125 % | % |
| 3 | 513 | Actual Engine - Percent Torque | 1 %/bit | -125 % | % |
| 4–5 | 190 | Engine Speed | 0.125 rpm per bit | 0 | rpm |
| 6 | 1483 | Source Address of Controlling Device for Engine Control | 1 source address/bit | 0 | SA |
| 7.1 | 1675 | Engine Starter Mode | 16 states/4 bit | 0 | bit |
| 8 | 2432 | Engine Demand – Percent Torque | 1 %/bit | -125 % | % |

### 7.2 EEC2 — PGN 61443 (`0xF003`), “50 ms (preferred) or Engine Speed Dependent”

| Byte.Bit | SPN | Name | Resolution | Units |
|---|---:|---|---|---|
| 1.1 | 558 | Accelerator Pedal 1 Low Idle Switch | 4 states/2 bit | bit |
| 1.3 | 559 | Accelerator Pedal Kickdown Switch | 4 states/2 bit | bit |
| 1.5 | 1437 | Road Speed Limit Status | 4 states/2 bit | bit |
| 1.7 | 2970 | Accelerator Pedal 2 Low Idle Switch | 4 states/2 bit | bit |
| 2 | 91 | Accelerator Pedal Position 1 | 0.4 %/bit | % |
| 3 | 92 | Engine Percent Load At Current Speed | 1 %/bit | % |
| 4 | 974 | Remote Accelerator Pedal Position | 0.4 %/bit | % |
| 5 | 29 | Accelerator Pedal Position 2 | 0.4 %/bit | % |
| 6.1 | 2979 | Vehicle Acceleration Rate Limit Status | 4 states/2 bit | bit |
| 6.3 | 5021 | Momentary Engine Maximum Power Enable Feedback | 4 states/2 bit | bit |
| 6.5 | 5399 | DPF Thermal Management Active | 4 states/2 bit | bit |
| 6.7 | 5400 | SCR Thermal Management Active | 4 states/2 bit | bit |
| 7 | 3357 | Actual Maximum Available Engine - Percent Torque | 0.4 %/bit | % |
| 8 | 5398 | Estimated Pumping - Percent Torque | 1 %/bit | % |

### 7.3 ETC1 — PGN 61442 (`0xF002`), 10 ms

| Byte.Bit | SPN | Name | Resolution | Units |
|---|---:|---|---|---|
| 1.1 | 560 | Transmission Driveline Engaged | 4 states/2 bit | bit |
| 1.3 | 573 | Transmission Torque Converter Lockup Engaged | 4 states/2 bit | bit |
| 1.5 | 574 | Transmission Shift In Process | 4 states/2 bit | bit |
| 1.7 | 4816 | Transmission Torque Converter Lockup Transition in Process | 4 states/2 bit | bit |
| 2–3 | 191 | Transmission Output Shaft Speed | 0.125 rpm per bit | rpm |
| 4 | 522 | Percent Clutch Slip | 0.4 %/bit | % |
| 5.1 | 606 | Engine Momentary Overspeed Enable | 4 states/2 bit | bit |
| 5.3 | 607 | Progressive Shift Disable | 4 states/2 bit | bit |
| 5.5 | 5015 | Momentary Engine Maximum Power Enable | 4 states/2 bit | bit |
| 6–7 | 161 | Transmission Input Shaft Speed | 0.125 rpm per bit | rpm |
| 8 | 1482 | Source Address of Controlling Device for Transmission Control | 1 source address/bit | SA |

### 7.4 ET1 — PGN 65262 (`0xFEEE`), 1 s

| Byte | SPN | Name | Resolution | Offset | Units |
|---|---:|---|---|---|---|
| 1 | 110 | Engine Coolant Temperature | 1 °C/bit | -40 °C | °C |
| 2 | 174 | Engine Fuel 1 Temperature 1 | 1 °C/bit | -40 °C | °C |
| 3–4 | 175 | Engine Oil Temperature 1 | 0.03125 °C/bit | -273 °C | °C |
| 5–6 | 176 | Engine Turbocharger 1 Oil Temperature | 0.03125 °C/bit | -273 °C | °C |
| 7 | 52 | Engine Intercooler Temperature | 1 °C/bit | -40 °C | °C |
| 8 | 1134 | Engine Charge Air Cooler Thermostat Opening | 0.4 %/bit | 0 | % |

### 7.5 EFL/P1 — PGN 65263 (`0xFEEF`), 0.5 s

| Byte | SPN | Name | Resolution | Offset | Units |
|---|---:|---|---|---|---|
| 1 | 94 | Engine Fuel Delivery Pressure | 4 kPa/bit | 0 | kPa |
| 2 | 22 | Engine Extended Crankcase Blow-by Pressure | 0.05 kPa/bit | 0 | kPa |
| 3 | 98 | Engine Oil Level | 0.4 %/bit | 0 | % |
| 4 | 100 | Engine Oil Pressure | 4 kPa/bit | 0 | kPa |
| 5–6 | 101 | Engine Crankcase Pressure 1 | 1/128 kPa/bit | -250 kPa | kPa |
| 7 | 109 | Engine Coolant Pressure 1 | 2 kPa/bit | 0 | kPa |
| 8 | 111 | Engine Coolant Level 1 | 0.4 %/bit | 0 | % |

### 7.6 CCVS1 — PGN 65265 (`0xFEF1`), 100 ms

| Byte.Bit | SPN | Name | Resolution | Units |
|---|---:|---|---|---|
| 1.1 | 69 | Two Speed Axle Switch | 4 states/2 bit | bit |
| 1.3 | 70 | Parking Brake Switch | 4 states/2 bit | bit |
| 1.5 | 1633 | Cruise Control Pause Switch | 4 states/2 bit | bit |
| 1.7 | 3807 | Park Brake Release Inhibit Request | 4 states/2 bit | bit |
| 2–3 | 84 | Wheel-Based Vehicle Speed | 1/256 km/h per bit | kph |
| 4.1 | 595 | Cruise Control Active | 4 states/2 bit | bit |
| 4.3 | 596 | Cruise Control Enable Switch | 4 states/2 bit | bit |
| 4.5 | 597 | Brake Switch | 4 states/2 bit | bit |
| 4.7 | 598 | Clutch Switch | 4 states/2 bit | bit |
| 5.1 | 599 | Cruise Control Set Switch | 4 states/2 bit | bit |
| 5.3 | 600 | Cruise Control Coast (Decelerate) Switch | 4 states/2 bit | bit |
| 5.5 | 601 | Cruise Control Resume Switch | 4 states/2 bit | bit |
| 5.7 | 602 | Cruise Control Accelerate Switch | 4 states/2 bit | bit |
| 6 | 86 | Cruise Control Set Speed | 1 km/h per bit | kph |
| 7.1 | 976 | PTO Governor State | 32 states/5 bit | bit |
| 7.6 | 527 | Cruise Control States | 8 states/3 bit | bit |
| 8.1 | 968 | Engine Idle Increment Switch | 4 states/2 bit | bit |
| 8.3 | 967 | Engine Idle Decrement Switch | 4 states/2 bit | bit |
| 8.5 | 966 | Engine Diagnostic Test Mode Switch | 4 states/2 bit | bit |
| 8.7 | 1237 | Engine Shutdown Override Switch | 4 states/2 bit | bit |

### 7.7 LFE1 — PGN 65266 (`0xFEF2`), 100 ms

| Byte | SPN | Name | Resolution | Units |
|---|---:|---|---|---|
| 1–2 | 183 | Engine Fuel Rate | 0.05 L/h per bit | l/h |
| 3–4 | 184 | Engine Instantaneous Fuel Economy | 1/512 km/L per bit | km/L |
| 5–6 | 185 | Engine Average Fuel Economy | 1/512 km/L per bit | km/L |
| 7 | 51 | Engine Throttle Valve 1 Position 1 | 0.4 %/bit | % |
| 8 | 3673 | Engine Throttle Valve 2 Position | 0.4 %/bit | % |

### 7.8 IC1 — PGN 65270 (`0xFEF6`), 0.5 s

| Byte | SPN | Name | Resolution | Offset | Units |
|---|---:|---|---|---|---|
| 1 | 81 | Aftertreatment 1 Diesel Particulate Filter Intake Pressure (use SPN 3609) | 0.5 kPa/bit | 0 | kPa |
| 2 | 102 | Engine Intake Manifold #1 Pressure | 2 kPa/bit | 0 | kPa |
| 3 | 105 | Engine Intake Manifold 1 Temperature | 1 °C/bit | -40 °C | °C |
| 4 | 106 | Engine Intake Air Pressure | 2 kPa/bit | 0 | kPa |
| 5 | 107 | Engine Air Filter 1 Differential Pressure | 0.05 kPa/bit | 0 | kPa |
| 6–7 | 173 | Engine Exhaust Temperature | 0.03125 °C/bit | -273 °C | °C |
| 8 | 112 | Engine Coolant Filter Differential Pressure | 0.5 kPa/bit | 0 | kPa |

### 7.9 AMB — PGN 65269 (`0xFEF5`), 1 s

| Byte | SPN | Name | Resolution | Offset | Units |
|---|---:|---|---|---|---|
| 1 | 108 | Barometric Pressure | 0.5 kPa/bit | 0 | kPa |
| 2–3 | 170 | Cab Interior Temperature | 0.03125 °C/bit | -273 °C | °C |
| 4–5 | 171 | Ambient Air Temperature | 0.03125 °C/bit | -273 °C | °C |
| 6 | 172 | Engine Intake 1 Air Temperature | 1 °C/bit | -40 °C | °C |
| 7–8 | 79 | Road Surface Temperature | 0.03125 °C/bit | -273 °C | °C |

### 7.10 VEP1 — PGN 65271 (`0xFEF7`), 1 s

| Byte | SPN | Name | Resolution | Offset | Units |
|---|---:|---|---|---|---|
| 1 | 114 | SLI Battery 1 Net Current | 1 A/bit | -125 A | A |
| 2 | 115 | Alternator Current | 1 A/bit | 0 | A |
| 3–4 | 167 | Charging System Potential (Voltage) | 0.05 V/bit | 0 | V |
| 5–6 | 168 | Battery Potential / Power Input 1 | 0.05 V/bit | 0 | V |
| 7–8 | 158 | Key Switch Battery Potential | 0.05 V/bit | 0 | V |

> SPN 158 (Key Switch Battery Potential) is the profile’s ignition-state signal for the safe-write power gate in Spec 04. It measures battery potential at the key switch, **not** at the module. That is a proxy, not a measurement of programming voltage.

### 7.11 TRF1 — PGN 65272 (`0xFEF8`), 1 s

| Byte.Bit | SPN | Name | Resolution | Offset | Units |
|---|---:|---|---|---|---|
| 1 | 123 | Transmission Clutch 1 Pressure | 16 kPa/bit | 0 | kPa |
| 2 | 124 | Transmission Oil Level 1 | 0.4 %/bit | 0 | % |
| 3 | 126 | Transmission Filter Differential Pressure | 2 kPa/bit | 0 | kPa |
| 4 | 127 | Transmission Oil Pressure | 16 kPa/bit | 0 | kPa |
| 5–6 | 177 | Transmission Oil Temperature 1 | 0.03125 °C/bit | -273 °C | °C |
| 7 | 3027 | Transmission Oil Level 1 High / Low | 0.5 L/bit | -62.5 L | liters |
| 8.1 | 3028 | Transmission Oil Level 1 Countdown Timer | 16 states/4 bit | 0 | bit |
| 8.5 | 3026 | Transmission Oil Level 1 Measurement Status | 16 states/4 bit | 0 | bit |

### 7.12 ERC1 — PGN 61440 (`0xF000`), 100 ms

| Byte.Bit | SPN | Name | Resolution | Offset | Units |
|---|---:|---|---|---|---|
| 1.1 | 900 | Retarder Torque Mode | 16 states/4 bit | 0 | bit |
| 1.5 | 571 | Retarder Enable - Brake Assist Switch | 4 states/2 bit | 0 | bit |
| 1.7 | 572 | Retarder Enable - Shift Assist Switch | 4 states/2 bit | 0 | bit |
| 2 | 520 | Actual Retarder - Percent Torque | 1 %/bit | -125 % | % |
| 3 | 1085 | Intended Retarder Percent Torque | 1 %/bit | -125 % | % |
| 4.1 | 1082 | Engine Coolant Load Increase | 4 states/2 bit | 0 | bit |
| 4.3 | 1667 | Retarder Requesting Brake Light | 4 states/2 bit | 0 | bit |
| 4.5 | 4233 | Retarder Road Speed Limit Switch | 4 states/2 bit | 0 | bit |
| 4.7 | 4234 | Retarder Road Speed Exceeded Status | 4 states/2 bit | 0 | bit |
| 5 | 1480 | Source Address of Controlling Device for Retarder Control | 1 source address/bit | 0 | SA |
| 6 | 1715 | Drivers Demand Retarder - Percent Torque | 1 %/bit | -125 % | % |
| 7 | 1716 | Retarder Selection, non-engine | 0.4 %/bit | 0 | % |
| 8 | 1717 | Actual Maximum Available Retarder - Percent Torque | 1 %/bit | -125 % | % |

---

## 8. Source addresses (VERIFIED — S1)

The NHTSA SS 1033423 table defines these source addresses. These are **standard assignments**, not observations of the owner’s bus.

| SA | Description |
|---:|---|
| 0 | Primary Engine Controller (CPC, ECM) |
| 1 | Secondary Engine Controller (MCM, ECM #2) |
| 3 | Primary Transmission Controller (TCM) |
| 11 | Brakes - System Controller (ABS) |
| 17 | Cruise Control (IPM, PCC) |
| 18 | Fuel System (CNG Controller) |
| 19 | Steering Controller (SAS) |
| 23 | Instrument Cluster (ICU, RX) |
| 25 | Climate Control #1 (FCU) |
| 33 | Body Controller (SSAM, SAM-CAB, BHM) |
| 37 | Off Vehicle Gateway (CGW) |
| 42 | Headway Controller (RDF, OnGuard) |
| 47 | Suspension - System Controller (ECAS) |
| 49 | Cab Controller - Primary (MSF, SHM, ECC) |
| 51 | Tire Pressure Controller (TPMS) |
| 58 | Climate Control #2 (ParkSmart) |
| 61 | Exhaust Emission Controller (ACM) |
| 69 | Auxiliary Heater (ACU) |
| 71 | Chassis Controller (CHM, SAM-Chassis) |
| 74 | Communications Unit, Cellular (CTP, VT) |
| 83 | Safety Restraint System (Air Bag) |
| 127 | Multi-Purpose Camera (MPC) |
| 128 | Switch Expansion Module (SEM #1) |
| 160 | J1939 - 160 (OnGuard Display) |
| 184 | Trailer #3 Bridge |
| 192 | Trailer #2 Bridge |
| 200 | Trailer #1 Bridge |
| 209 | J1939 - 209 (Bendix Camera) |
| 232 | Forward Road Image Processor (VRDU) |
| 236 | Door Controller #1 (DCMD) |
| 237 | Door Controller #2 (DCMP) |
| 238 | Tachograph (TCO) |
| 247 | Auxiliary Power Unit (APU) |

**Rule:** a source address may be *labelled* with the standard description once it has been observed on the target bus. Until then, display the raw address and the standard description marked `standard assignment — not observed`.

---

## 9. J1587 / J1708 parameters — CAPTURE REQUIRED

The J1587 MID/PID dictionary for this bus is **empty by design** (see `docs/specs/01-module-discovery.md` §3.3). The previous revision of this spec published a MID 128/130 table with PID labels (Engine Serial Number, ECM Serial Number, Current Gear, and so on) that had no supporting evidence. It is withdrawn.

What is established:

| Property | Value | Class |
|---|---|---|
| Bit rate | 9,600 bit/s | STANDARD |
| Data bits / parity / stop | 8 / none / 1 | STANDARD |
| Ordinary message maximum | 21 bytes including MID and checksum | STANDARD |
| Checksum | Sum of MID, PID, data and checksum modulo 256 must equal `0xFF` | STANDARD |
| MID → module role | — | CAPTURE REQUIRED |
| PID → parameter | — | CAPTURE REQUIRED |
| PID data length / scaling | — | CAPTURE REQUIRED |

Implementation requirement: the J1587 decoder must accept a MID/PID pair, record it, and display `unmapped parameter (MID 0xNN, PID 0xNN)` with the raw data bytes. It must not display a name until a captured dictionary entry exists.

---

## 10. Implementation checklist

- [ ] Ship `docs/specs/parameters/j1939-parameters.json` as a bundled resource; do not embed a second copy in Swift source.
- [ ] Load the database at startup; fail loudly on a schema mismatch rather than silently using defaults.
- [ ] Implement `decodeDTCs` exactly as in §3.3, including the multiple-of-4 validation.
- [ ] Implement the DM1 lamp-byte decoder from §3.2, including the “not available” (`11`) state.
- [ ] Use the NHTSA FMI catalogue verbatim from §4; keep the repository’s existing wording, which is equivalent.
- [ ] Look up SPN names from the bundled database; never from a hardcoded switch that can drift.
- [ ] Render unknown SPNs as `SPN <n> (no verified description)`.
- [ ] Implement the general signal decoder from §6.2 and unit-test it against the hex vectors in §3.4 and §6.2.
- [ ] Treat `expectedOwner` as a routing hint only; resolve owners from observed traffic.
- [ ] Add a freeze-frame capture path that stores raw bytes and parses only the identity fields (§5.3).
- [ ] Keep the J1587 dictionary empty and provenance-bearing.
- [ ] Add synthetic fixtures from §3.4; do not add the private VIN.

### 10.1 Swift contract sketch

```swift
public struct J1939ParameterDatabase: Decodable, Sendable {
    public struct Group: Decodable, Sendable {
        public let pgn: UInt32
        public let hex: String
        public let label: String
        public let acronym: String?
        public let expectedOwner: String
        public let transmissionRate: String?
        public let evidenceClass: String
        public let notes: String
        public let signals: [Signal]
    }

    public struct Signal: Decodable, Sendable {
        public let spn: UInt32
        public let name: String
        public let nameProvenance: String
        public let bytePosition: String?
        public let bitLength: String?
        public let resolution: String?
        public let scale: Double?
        public let offset: Double?
        public let range: [Double]?
        public let units: String?
        public let enumeration: [Int: String]?
        public let critical: Bool
    }

    public let schema: String
    public let profile: String
    public let sourceAddresses: [UInt8: String]
    public let groups: [Group]
}
```

---

## 11. Open captures required

| Item | Evidence needed | Priority |
|---|---|---|
| Exact bus bit rate(s) and termination | Bench/oscilloscope plus capture | P1 |
| ECM/TCM/ABS/body source addresses and NAMEs | Live capture | P1 |
| Navistar ECUID/SOFT field meanings | Live capture with known module labels | P1 |
| Allison ECUID/SOFT field meanings | Live capture with known module labels | P1 |
| Navistar / Allison freeze-frame (DM4) layout | Live capture, or DOC/ServiceMaxx snapshot | P1 |
| Which PGNs this bus actually broadcasts | Passive capture of 60 s idle + load | P1 |
| J1587 MID/PID dictionary for this bus | Capture plus module-specific procedure | P1 |
| Exact TCM/ECM part, assembly, serial, CID/CIN | Module labels + live identification | P1 |
| SPN 3216 presence check (SCR — expected absent on a DPF+DOC bus) | Capture | P2 |
| DPF lamp/regen inhibit SPN behaviour on this calibration | Capture during known faults | P2 |

---

## 12. References

1. NHTSA SS 1033423 — *J-1939 Fault Code Source Address (SA), Suspect Parameter Number (SPN), and Failure Mode Indicator (FMI) Descriptions*. NHTSA-hosted copy `archive/.work/j1939/MC-10145133-9999.pdf`, SHA-256 `22e203d57753a8515d2a901c855f20a0d2d9532fe957fe90312ece3c5082c52f`.
2. isobus.net PGN/SPN index — `https://www.isobus.net/isobus/pGNAndSPN/index?type=PGN`. Corroborating PGN↔SPN membership and DM PGN assignment.
3. CSS Electronics — “J1939-73 DM1 Diagnostic Message / DTC”, `https://www.csselectronics.com/pages/j1939-73-dm1-diagnostic-message-dtc`, accessed 2026-12-07.
4. dbcutility — “J1939 DM1 fault codes: SPN, FMI”, `https://dbcutility.com/blog/j1939-dm1-fault-codes-spn-fmi/`, accessed 2026-12-07.
5. `juergenH87/python-can-j1939` — `j1939/diagnostic_messages.py`, independent DTC packing and lamp-state implementation, accessed 2026-12-07.
6. SAE J1939-71 (Application Layer), J1939-73 (Diagnostics) — licensed standards; parameter layout facts extracted from the archived official Navistar NavKal installer under `archive/` (gitignored, not redistributed).
7. Existing implementation: `Sources/iScanCore/J1939DiagnosticCode.swift`, `Sources/iScanCore/J1939Transport.swift`, `Sources/iScanCore/J1939Discovery.swift`.
8. Extraction and cross-validation scripts: `archive/.work/j1939/extract_navkal_layouts.py`, `archive/.work/j1939/cross_validate_layouts.py`, `archive/.work/j1939/build_parameter_database.py`.

---

*No proprietary payload, private identity, or unsupported OEM dictionary is included. Unknown fields remain visibly unknown until target-specific evidence exists.*
