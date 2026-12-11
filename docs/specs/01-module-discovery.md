# DieselCairn Spec 01 — Module Discovery and Exact Identification

**Status:** Implementation-ready for the orchestrator, 2026-12-07. Generic J1939/J1587 behavior is separated from vehicle-specific facts. Unknown targets and unverified OEM payloads fail closed.

**Privacy:** examples are synthetic. Never place the owner’s VIN, serial numbers, owner identity, or vehicle-specific configuration in tracked fixtures.

---

## 1. Evidence boundary

| Class | Meaning | Use in this spec |
|---|---|---|
| STANDARD | Public SAE behavior corroborated by the repository implementation/tests | J1939 identifier fields, NAME bit layout, Request PGN encoding, DM1/DM2 DTC record layout |
| REPOSITORY | Existing DieselCairn value logic | `J1939Frame`, `J1939NAME`, `J1939Identification`, `ModuleInventory` |
| CAPTURE REQUIRED | OEM-specific or bus-specific | exact source addresses, ECUID field meanings, SOFT field meanings, J1587 MID/PID dictionaries |
| UNKNOWN | Not established | whether ECM SA is `0x00`, whether TCM SA is `0x03`, bus bit rate, transmission-model identity |

A source address is **not** inferred from a module’s role. Every discovered address comes from traffic or a documented request/response exchange.

---

## 2. J1939 discovery

### 2.1 Identifier layout

Classic CAN, 29-bit identifier:

```text
bits 28..26  Priority
bit  25      Extended Data Page
bit  24      Data Page
bits 23..16  PDU Format
bits 15..8   PDU Specific / destination-specific bits
bits 7..0    Source Address
```

For PDU1 messages (PDU Format below `0xF0`, for example Request `0xEA`, Address Claimed `0xEE`, TP.CM `0xEC`, TP.DT `0xEB`), the PDU-specific byte is the destination address. For PDU2 messages (PDU Format `0xF0` and above) it is a group extension and the message is broadcast. For the request PGN `0xEA00`, a global request uses DA `0xFF`.

**Repository invariant:** `J1939Frame.makeIdentifier` masks the identifier to 29 bits. The priority is not assumed to be `6`; `6` is the conventional request priority, while an address-claimed response may use its own priority.

### 2.2 Request PGN — `0xEA00` (59904)

A request for PGN `P` has a three-byte little-endian payload:

| Byte | Value |
|---|---|
| 0 | `P & 0xFF` |
| 1 | `(P >> 8) & 0xFF` |
| 2 | `(P >> 16) & 0x03` |

Example: request Address Claimed (`0x00EE00`) globally from source `0xF9`:

```text
CAN ID: 18 EA FF F9
DATA:   00 EE 00
```

The repository default source `0xF9` is a tool-side address, not a vehicle identity.

### 2.3 Address Claimed — PGN `0xEE00` (60928)

Payload is the 64-bit NAME, least-significant byte first.

| NAME bits | Width | Field |
|---|---:|---|
| 0–20 | 21 | Identity Number |
| 21–31 | 11 | Manufacturer Code |
| 32–34 | 3 | ECU Instance |
| 35–39 | 5 | Function Instance |
| 40–47 | 8 | Function |
| 48 | 1 | Reserved |
| 49–55 | 7 | Vehicle System |
| 56–59 | 4 | Vehicle System Instance |
| 60–62 | 3 | Industry Group |
| 63 | 1 | Arbitrary Address Capable |

Known manufacturer codes used by this project:

| Manufacturer | Decimal | Hex |
|---|---:|---:|
| Navistar | 327 | `0x147` |
| Allison Transmission | 200 | `0x0C8` |

> **UNVERIFIED:** both manufacturer codes come from the SAE manufacturer-code table, which was not fetched. Confirm before using them to label modules.

Common function codes:

| Function | Hex | Meaning in discovery classification |
|---|---:|---|
| Engine | `0x00` | Engine controller |
| Transmission | `0x03` | Transmission controller |

**Algorithm (little-endian):**

```text
raw = Σ payload[i] << (8 * i)
identityNumber = raw & 0x1FFFFF
manufacturerCode = (raw >> 21) & 0x7FF
ecuInstance = (raw >> 32) & 0x7
functionInstance = (raw >> 35) & 0x1F
function = (raw >> 40) & 0xFF
vehicleSystem = (raw >> 49) & 0x7F
vehicleSystemInstance = (raw >> 56) & 0x0F
industryGroup = (raw >> 60) & 0x7
arbitraryAddressCapable = ((raw >> 63) & 1) != 0
```

### 2.4 Software Identification — PGN `0xFEDA` (65242)

This is a **response PGN**, not a request PGN. Request it by sending Request PGN `0xEA00` with payload `DA FE 00`.

Generic format implemented by `J1939Identification.parseSoftwareIdentification`:

| Byte/field | Rule |
|---|---|
| Byte 0 | Number of software-identification fields |
| Bytes 1…n | ASCII fields; `*` (`0x2A`) terminates each field |
| Unspecified fields | Empty strings are allowed between delimiters |
| Transport | May exceed eight bytes and therefore require J1939-21 transport reassembly |

```text
Synthetic payload:
02 43 41 4C 31 32 33 2A 56 32 2E 31 30 2A

Parsed fields:
1. "CAL123"
2. "V2.10"
```

The field meanings are manufacturer-specific. `CAL123` is not guaranteed to be a calibration ID. DieselCairn must preserve each field with its index and label semantic assignments only when the target profile has evidence for them.

### 2.5 ECU Identification — PGN `0xFDC5` (64965)

This is also a **response PGN**. Request it through Request PGN `0xEA00` with payload `C5 FD 00`.

Generic delimiter format implemented by `J1939Identification.parseECUIdentification`:

| Index | Repository field | Rule |
|---:|---|---|
| 0 | Part Number | ASCII, `*`-terminated |
| 1 | Serial Number | ASCII, `*`-terminated |
| 2 | Location | ASCII, `*`-terminated |
| 3 | Type | ASCII, `*`-terminated |
| 4+ | Manufacturer/extra fields | Preserved, not guessed |

Synthetic payload:

```text
43 50 2D 31 2A 53 4E 2D 31 2A 54 43 4D 2A 45 43 4D 2A 4E 41 56 2A 49 2A
```

Parsed fields:

```text
partNumber     = "CP-1"
serialNumber   = "SN-1"
location       = "TCM"
type           = "ECM"
manufacturer   = "NAV"
```

The exact Navistar/Allison field assignment is **CAPTURE REQUIRED** for the target module. Until captured, show indexed fields and raw bytes.

### 2.6 Discovery state machine

```text
IDLE
  → OPEN_SESSION
  → REQUEST_ADDRESS_CLAIM
  → COLLECT_CLAIMS
      accept SA 0x00...0xFD
      reject reserved/null/global addresses for module inventory
      merge only when NAME changed
  → REQUEST_IDENTIFICATION
      request FEDA and FDC5 from each discovered SA
      use TP.BAM/TP.CM reassembly for multi-packet responses
  → VERIFY
      retain raw response, transport messages, timestamp, and request correlation
  → DISCOVERED
```

Failure behavior:

- No response within the per-address timeout: record `unresponsive`, not “not present.”
- Malformed NAME: retain raw bytes and reject the module identity.
- Conflicting NAME for one SA: retain both claims, mark conflict, and require a bus-state review before any write.
- Unsupported transport or timeout: fail the discovery operation, never infer identity from filename or prior profile.

---

## 3. J1587/J1708 discovery

### 3.1 Physical/network boundary

J1587 is the message protocol carried by a J1708-compatible physical layer. J1708 is not generic RS-485 and is not a J1939 PGN. The two buses must remain separate event types.

Repository baseline:

| Property | Value |
|---|---|
| Bit rate | 9,600 bit/s for the project profile |
| Data bits / parity / stop | 8 / none / 1 |
| Ordinary message maximum | 21 bytes including MID and checksum |
| Checksum | Unsigned sum of MID, PID, data, and checksum modulo 256 must equal `0xFF` |

The checksum is **not** XOR.

### 3.2 Message envelope

```text
+--------+--------+-------------------+----------+
| MID    | PID    | data              | checksum |
| 1 byte | 1 byte | 0...N bytes       | 1 byte   |
+--------+--------+-------------------+----------+
```

| MID | Meaning in this profile |
|---|---|
| 1 byte | Source/transmitter identifier. Preserve it as an opaque value until the target dictionary establishes its role. |
| PID | Parameter identifier. Preserve it as an opaque value until the target dictionary establishes its type, length, and scaling. |
| Data | Parameter value or command payload; interpretation is PID- and profile-specific. |
| Checksum | Sum-complement byte: `(0x100 - (sum(MID..data) & 0xFF)) & 0xFF`. |

### 3.3 Discovery behavior

J1587 has no universal module-enumeration sequence equivalent to a J1939 address claim. DieselCairn may passively inventory valid transmitters by MID and may issue a request only when a target-specific PID request format is documented or captured.

```text
LISTEN
  → VALIDATE_FRAMING
  → VALIDATE_LENGTH
  → VALIDATE_CHECKSUM
  → GROUP_BY_MID
  → PRESERVE_UNKNOWN_PIDS
```

**Do not ship a claimed table of MID/PID names from inference.** The previous draft’s MID 128/130 and PID 243–247 labels are not supported by the project’s evidence. The machine-readable J1587 dictionary begins empty and gains rows only with provenance.

### 3.4 Synthetic checksum vectors

```text
Request-shaped synthetic message:
80 F7 7E
sum = 0x80 + 0xF7 + 0x7E = 0x1F5; low byte 0xF5; complement 0x7E
```

```text
Response-shaped synthetic message:
80 F7 <17 ASCII bytes> 4D
ASCII = "SYNTHETIC00000001"
sum(MID..data + checksum) mod 256 = 0xFF
```

`0x80`, `0xF7`, and `0x4D` are arithmetic test values only. They do not assert that MID `0x80` is an ECM or that PID `0xF7` is a VIN request.

---

## 4. Exact identity model

```swift
public struct ModuleIdentity: Codable, Equatable, Sendable {
    public let sourceAddress: UInt8
    public let name: J1939NAME?
    public let nameRaw: Data?
    public let softwareFields: [String]?
    public let ecuFields: [String]?
    public let activeDTCs: [J1939DTC]?
    public let firstSeen: Date
    public let lastSeen: Date
    public let evidence: [DiscoveryEvidence]
}

public struct DiscoveryEvidence: Codable, Equatable, Sendable {
    public enum Kind: String, Codable { case addressClaim, softwareIdentification, ecuIdentification, dtc }
    public let kind: Kind
    public let timestamp: Date
    public let requestCANID: UInt32?
    public let responseCANID: UInt32?
    public let rawPayload: Data
    public let transportMessages: [Data]
}
```

### 4.1 Semantics

- `name` is present only when all eight NAME bytes were captured.
- `softwareFields` and `ecuFields` remain ordered, raw strings. The UI must not rename them without a profile-backed mapping.
- `activeDTCs` is populated only from a correctly reassembled DM1/DM2 payload; see Spec 02.
- `evidence` preserves the raw bytes and request correlation needed to audit later writes.
- Source address alone is not a stable target identity.

### 4.2 Fail-closed compatibility rule

A profile may target a source address only after the address has been observed for the exact vehicle/session. A programming operation additionally requires:

1. observed module identity;
2. target-specific compatibility profile;
3. payload binding fields verified against the observed module;
4. authorization and recovery gates from Specs 03/04.

---

## 5. Test vectors

### 5.1 Synthetic Navistar engine NAME

```text
CAN ID: 18 EE FF 00
DATA:   00 00 E0 28 00 00 00 00
RAW:    0x28E00000
identityNumber       = 0
manufacturerCode     = 0x147 (Navistar)
function             = 0x00 (Engine)
```

### 5.2 Synthetic Allison transmission NAME

```text
CAN ID: 18 EE FF 03
DATA:   00 00 00 19 00 03 00 00
RAW:    0x30019000000
identityNumber       = 0
manufacturerCode     = 0x0C8 (Allison)
function             = 0x03 (Transmission)
```

These are synthetic examples only. They do not establish the owner’s bus addresses.

### 5.3 SOFT response

```text
Request CAN ID: 18 EA 03 F9
Request data:   DA FE 00

Response CAN ID: 18 FE DA 03 FF
Response data:   02 43 41 4C 31 32 33 2A 56 32 2E 31 30 2A
```

### 5.4 ECUID response

```text
Request CAN ID: 18 EA 03 F9
Request data:   C5 FD 00

Response CAN ID: 18 FD C5 03 FF
Response data:   43 50 2D 31 2A 53 4E 2D 31 2A 54 43 4D 2A 45 43 4D 2A 4E 41 56 2A 49 2A
```

### 5.5 J1587 checksum

```text
Input: 80 F7 7E
Expected checksum: 0x7E
Expected sum: 0xFF

Corrupt input: 80 F7 7D
Expected result: reject
```

---

## 6. Adapter requirements matrix

This matrix defines protocol requirements, not unverified driver compatibility.

| Operation | Required physical/protocol capability | Common adapter claim | Compatibility status |
|---|---|---|---|
| J1939 discovery | Classic CAN, 29-bit ID, target bit rate | NEXIQ USB-Link, DPA, SocketCAN, custom CAN | CAPTURE/BENCH REQUIRED per platform |
| J1939 TP.BAM reassembly | Complete CAN frames with timestamps | Same | Implementable in software |
| J1587 diagnostics | J1708 transceiver plus 9,600-baud framing | Multi-protocol heavy-duty interface | CAPTURE/BENCH REQUIRED |
| TCM programming | Vendor-documented/lawful protocol and stable power | RP1210/USB-NR path under investigation | UNKNOWN until RE/bench evidence |
| ECM parameter write | Vendor-documented/lawful protocol and authorization | Navistar service path under investigation | UNKNOWN until RE/bench evidence |

Do not mark macOS/Linux/Windows support as passed from a driver installer’s presence alone. The requirements matrix and current assumptions are consolidated in Spec 05.

---

## 7. Implementation checklist

- [ ] Reuse `J1939Frame`, `J1939NAME`, `J1939Identification`, and `ModuleInventory` rather than creating parallel models.
- [ ] Parse address claims from raw frames; never populate a fixed SA→module map.
- [ ] Request `0xFEDA` and `0xFDC5` through Request PGN `0xEA00`.
- [ ] Reassemble multi-packet identification responses before parsing.
- [ ] Preserve raw identification bytes and request correlation.
- [ ] Implement J1587 checksum as additive sum-complement to `0xFF`.
- [ ] Keep an empty, provenance-bearing J1587 dictionary until target captures exist.
- [ ] Add synthetic fixtures from §5; do not add the private VIN.
- [ ] Add a conflict case where one SA produces two different NAMEs.
- [ ] Add malformed NAME, missing delimiter, truncated multi-packet, timeout, and checksum-failure cases.

---

## 8. Open captures required

| Item | Evidence needed | Priority |
|---|---|---|
| Exact bus bit rate(s) and termination | Bench/oscilloscope plus capture | P1 |
| ECM/TCM/ABS/body source addresses and NAMEs | Live capture | P1 |
| Navistar ECUID/SOFT field meanings | Live capture with known module labels | P1 |
| Allison ECUID/SOFT field meanings | Live capture with known module labels | P1 |
| J1587 MID/PID dictionary for this bus | Capture plus module-specific procedure | P1 |
| Exact TCM/ECM part, assembly, serial, CID/CIN | Module labels + live identification | P1 |
| Multi-packet TP.CM/TP.DT behavior on this bus | Capture | P2 |

---

## 9. References

- SAE J1939-21, J1939-71, J1939-73, J1939-81.
- SAE J1587/J1708 project profile in `ProtocolSpec.md` and `docs/wiki/protocols/j1708-j1587.md`.
- Existing implementation: `Sources/iScanModels/VehicleModel.swift`, `Sources/iScanCore/J1939Discovery.swift`.
- Public DM1/DM2 layout cross-check: CSS Electronics, “J1939-73 Diagnostics Explained,” and UNECE-hosted SAE J1939-73 copy linked from public search results; verify against the licensed revision before release.

---

*No proprietary payload, private identity, or unsupported OEM dictionary is included. Unknown fields remain visibly unknown until target-specific evidence exists.*
