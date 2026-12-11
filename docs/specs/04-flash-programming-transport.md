# DieselCairn Spec 04 — Flash/Programming Transport and Safe-Write Framework

**Status:** Simulator framework implemented, 2026-12-10. The vendor-neutral safe-write framework, exact-target authorization model, simulator adapter, MCP dry-run tools, shared Flash Studio workflow, logging and rollback model are implemented and regression-tested. No live Navistar or Allison transport is implemented; every per-vendor binding remains an unverified hypothesis and live execution fails closed.

**Scope:** the transport-agnostic programming framework and its safety envelope. Per-vendor protocol mechanics live in the RE work items at §9 until captured.

---

## 1. Evidence boundary

| Class | Meaning | Use in this spec |
|---|---|---|
| VERIFIED | Confirmed by an authoritative public source or by two independent sources | J1939 identifier fields, DM PGNs, parameter layouts (Spec 02) |
| STANDARD | Public SAE/TMC behavior | J1939-21 transport, Request PGN encoding |
| REPOSITORY | Existing DieselCairn value logic | `J1939Frame`, `J1939BAMReassembler`, `J1939TransportMessage`, `OEMPluginContracts` safety-gate and authorization-evidence models |
| HYPOTHESIS | A candidate mapping derived from vendor documentation and installer names; **no protocol has been observed in a capture** | Vendor transport bindings (§2) |
| CAPTURE REQUIRED | OEM-specific | Actual command sequences, block formats, session behavior, authentication |
| UNKNOWN | Not established | Whether RP1210/USB-NR is required, whether an x64 kernel driver is required, seed/key presence |

### 1.1 Transport-binding hypotheses

The previous revision presented these as fact:

| Previous claim | Status now |
|---|---|
| “Allison TCM Protocol (USB-NR over RP1210)” | **HYPOTHESIS.** Derived from the installer name `Allison_TCM_Reflash_USBNR_v2_20.exe` and the TRF70 reference to a “USB-NR load station”. No protocol has been observed. A string search for `RP1210\|J1939\|J1708\|DPA4\|USBNR\|Navistar\|Reflash` in that executable returned no matches. |
| “Navistar ECM Protocol (NavKal over RP1210)” | **HYPOTHESIS.** Derived from the product name and NEXIQ tooling. Not observed. |
| “ServiceMaxx Parameter Protocol (J1939 over RP1210)” | **HYPOTHESIS.** The product name and archived user guide are consistent with a J1939 path; the exact mechanism is not observed. |

All three remain **candidate mappings**. The safe-write framework in §3–§6 is vendor-neutral and is the deliverable that does not depend on resolving them.

---

## 2. Transport stack

```text
Application (Flash Studio / Pairing Wizard)
    │
    ▼
Safe-Write Framework (§3–§6: backup, gates, verification, rollback)
    │
    ▼
Programming Protocol Adapter (per-module, per-target)
    │   ├── <target> TCM protocol adapter      — HYPOTHESIS / CAPTURE REQUIRED
    │   ├── <target> ECM protocol adapter      — HYPOTHESIS / CAPTURE REQUIRED
    │   └── <target> Parameter protocol adapter — HYPOTHESIS / CAPTURE REQUIRED
    │
    ▼
Adapter API abstraction (§2.2) — RP1210 / J2534 / native, whichever the chosen interface provides
    │
    ▼
Hardware adapter (NEXIQ USB-Link, DPA, or the DieselCairn open adapter)
    │
    ▼
Vehicle bus (J1939 classic CAN; J1587 over J1708)
```

### 2.1 Adapter API abstraction

The abstraction is deliberately thin. It carries messages and opaque control bytes; it contains no vendor semantics.

```swift
public protocol VehicleAdapterSession: Sendable {
    var sessionID: UUID { get }
    var adapterDescription: AdapterDescription { get }

    /// Send one J1939 frame. The caller owns PGN/priority/SA/DA selection.
    func send(frame: J1939Frame) async throws

    /// Receive one frame, or throw on timeout.
    func receive(timeout: TimeInterval) async throws -> J1939Frame

    /// Read one reassembled multi-packet PGN.
    func receiveReassembled(timeout: TimeInterval) async throws -> J1939TransportMessage

    /// Vendor-specific control. Opaque to the safe-write framework.
    func control(_ command: AdapterControlCommand) async throws -> Data

    func close() async throws
}

public struct AdapterDescription: Codable, Equatable, Sendable {
    public let identifier: String
    public let displayName: String
    public let transport: AdapterTransportKind   // .rp1210, .j2534, .nativeCAN, .nativeSerial
    public let capabilities: AdapterCapabilities
}

public struct AdapterCapabilities: Codable, Equatable, Sendable {
    public let classicJ1939: Bool
    public let j1939TransportProtocol: Bool
    public let j1587OverJ1708: Bool
    public let passThru: Bool
    public let maximumBaud: UInt32
}
```

> The adapter-specific ioctl codes, USB endpoints, and device identifiers belong to the adapter layer (Spec 05), not here, and are **CAPTURE REQUIRED** until observed.

### 2.2 Protocol adapter contract

A protocol adapter is the only component that knows a target’s command grammar. It must be able to describe exactly what it is about to do before doing it.

```swift
public protocol ProgrammingProtocolAdapter: Sendable {
    var targetIdentity: PluginTargetIdentity { get }

    /// Human-readable description of the steps this adapter will perform.
    func plannedSteps(for operation: ProgrammingOperation) async throws -> [ProgrammingStep]

    /// Read the module's identity and, when the format allows, its current calibration.
    func readIdentity() async throws -> ProgrammingModuleDescriptor

    /// Read the current calibration bytes. Returns the exact bytes plus a digest.
    func readCalibration() async throws -> CalibrationArtifact

    /// Write the supplied calibration. Must be resumable/abortable only if the protocol allows.
    func writeCalibration(_ artifact: CalibrationArtifact) async throws -> ProgrammingWriteResult

    /// Read back what was written and verify it.
    func verifyReadback(expected: CalibrationArtifact) async throws -> ProgrammingVerification
}
```

**Rule:** the safe-write framework never constructs a vendor command byte itself. It calls the adapter and verifies the result. This keeps the framework testable against a simulator without vendor semantics.

---

## 3. Safe-write framework

### 3.1 Pre-write checklist — every gate must pass

```swift
public struct PreWriteChecklist: Sendable {
    // Identity
    public let observedTargetMatchesPlan: Bool
    public let targetIdentityDigestMatches: Bool

    // Payload integrity
    public let sourceBackupDigestVerified: Bool
    public let targetPayloadDigestVerified: Bool
    public let payloadFormatAccepted: Bool
    public let compatibilityDecisionApproved: Bool

    // Authorization
    public let authorizationApproved: Bool
    public let operatorConsentRecorded: Bool

    // Electrical
    public let powerStable: Bool
    public let adapterHeartbeatAlive: Bool
    public let ignitionState: IgnitionState

    // Recovery
    public let immutableBackupStored: Bool
    public let rollbackProcedureDefined: Bool
    public let rollbackDryRunPassed: Bool
    public let benchValidationPassed: Bool
}
```

All thresholds come from the target profile. A missing threshold fails closed.

> **Voltage policy (corrected).** The previous revision asserted `> 12.5 V sustained for 30 s` and `≥ 11.5 V during flash`. Those numbers are unsourced. They may appear only inside simulator fixtures, explicitly labelled as fixture parameters. In production the minimum voltage, maximum voltage and maximum interruption window are target- and profile-specific; unset ⇒ fail closed.

```swift
public enum IgnitionState: String, Sendable {
    case off, accessory, run, start, unknown
}
```

### 3.2 Write process state machine

```text
IDLE
  → VALIDATE      run the pre-write checklist; any failed gate aborts here
  → BACKUP        read the full current calibration; store bytes + SHA-256 immutably
  → PREPARE       load the target payload; verify digest and format; build the plan
  → CONFIRM       show plan, diff, risks; require explicit operator consent
  → PROGRAM       adapter performs the write; framework supervises, watches power and link
  → VERIFY        adapter reads back; compare identity and digest; scan DM1/DM2
  → HANDSHAKE     observe the post-write bus state (live J1939 behaviour)
  → COMPLETE      write the operation log; expose rollback
  → ROLLBACK_READY restore path remains available for the retention window

Any state may transition to ABORTED. ABORTED evaluates the rollback policy:
  rollback is automatic when the failure is known to have left the module in an
  indeterminate or partially written state, and is offered (not forced) when the
  module state is known-good but verification merely failed.
```

The distinction in ABORTED matters: forcing a rollback after a clean write whose *verification* failed can destroy the evidence needed to diagnose the verification. The framework records the reason and the module state.

### 3.3 Rollback triggers

| Trigger | Action |
|---|---|
| Power outside the profile threshold during the write | Abort; automatic rollback |
| Adapter link lost during the write | Abort; automatic rollback |
| Adapter NAK after the configured retry count | Abort; automatic rollback |
| Readback digest mismatch | Abort; automatic rollback |
| Post-write critical DTC | Abort; automatic rollback, then present the fault list |
| Operator emergency stop | Abort; automatic rollback |
| Verification failed but module state known-good | Do **not** auto-rollback; present the diff and offer rollback explicitly |

### 3.4 Rollback procedure

```text
ROLLBACK
  → re-verify the rollback artifact digest against the stored backup
  → re-enter the write path using the same adapter
  → write the original bytes
  → verify readback digest equals the original backup digest
  → read the module identity and confirm it matches the pre-write identity
  → scan DM1/DM2 and compare against the pre-write fault set
  → write a linked rollback operation log
```

If rollback itself fails, the framework must raise a terminal recovery state that names the physical recovery procedure (for example, restoring the retained original module) and must not claim the module is healthy.

---

## 4. Operation log

```swift
public struct FlashOperationLog: Codable, Equatable, Sendable {
    public let operationID: UUID
    public let startedAt: Date
    public let completedAt: Date?
    public let operatorIdentifier: String
    public let vehicle: VehicleIdentity
    public let targetModule: ModuleTarget
    public let sourceArtifact: ArtifactReference      // original backup
    public let targetArtifact: ArtifactReference      // payload written
    public let compatibilityDecision: CompatibilityDecision
    public let authorization: AuthorizationApprovalEvidence
    public let safetyGates: [SafetyGate]
    public let powerSamples: [PowerSample]
    public let events: [FlashEvent]
    public let verificationResult: VerificationResult?
    public let faultsBefore: [J1939DTC]
    public let faultsAfter: [J1939DTC]
    public let rollbackAvailability: RollbackAvailability
    public let logDigest: String
}

public struct ArtifactReference: Codable, Equatable, Sendable {
    public let artifactIdentifier: String
    public let sha256: String
    public let byteCount: Int
    public let mediaType: String
}

public struct FlashEvent: Codable, Equatable, Sendable {
    public let timestamp: Date
    public let phase: FlashPhase
    public let message: String
    public let detail: [String: String]?
}

public enum FlashPhase: String, Codable, Equatable, Sendable {
    case validate, backup, prepare, confirm, program, verify, handshake, complete, rollback, abort
}
```

**Log requirements:**

- Append-only. An existing log entry is never edited; corrections are new entries. Phase events are append-only; `safetyGates` is the final gate snapshot.
- Every phase transition is recorded with a timestamp.
- Each named preflight check, its blockers, the final safety-gate snapshot, additional gates, verification result, and simulator fixture snapshot are retained in the journal.
- The `logDigest` is computed over the serialized log content and can be recomputed for verification.
- The log records *what was attempted*, including failures, not only successes.
- The log never contains the owner’s full VIN in a shared/exported artifact — use the same `vinDigest` convention as Spec 03 §3.
- Simulator voltage, interruption, adapter, bitrate, and node values are retained only as explicitly labelled fixture observations; they are not vehicle measurements.

---

## 5. Bench simulator integration

### 5.1 Simulator capabilities

| Capability | Required for | Notes |
|---|---|---|
| J1939 classic CAN TX/RX | All programming flows | Virtual CAN or the repository’s in-process simulator |
| J1939 TP.BAM reassembly | Multi-packet responses | `J1939BAMReassembler` already implements BAM; RTS/CTS is not accepted and must not be assumed |
| J1587 over J1708 | Legacy ECM/TCM | 9,600 baud, 8-N-1, sum-complement checksum to `0xFF` |
| Protocol-adapter fake | Dry-run validation | A fake adapter that speaks the §2.2 contract, not a vendor protocol |
| Power-profile injector | Voltage-gate testing | Fixture parameters, clearly labelled as fixtures |
| Fault injection | Recovery testing | DM1/DM2 injection, link loss, power sag, NAK, digest mismatch |

### 5.2 Dry-run test vectors

```swift
public struct DryRunTest: Sendable {
    public let name: String
    public let setup: SimulatorSetup
    public let plan: FlashPlan
    public let expected: DryRunExpectation
}
```

| # | Name | Setup | Expected |
|---:|---|---|---|
| 1 | TCM range-change flash, nominal | Target identity matches; power at the fixture nominal; adapter healthy | Success; readback digest equals target digest; no new critical DTC |
| 2 | TCM flash, power below the fixture threshold | Fixture voltage below the fixture minimum | Abort at `validate` with the power gate named; no write attempted |
| 3 | TCM flash, adapter disconnect mid-write | Link drops after N blocks | Abort at `program`; automatic rollback; rollback readback digest equals the original digest |
| 4 | ECM pairing write, identity mismatch | Plan target digest ≠ observed target digest | Abort at `validate` with the identity gate named; no write attempted |
| 5 | TCM flash, readback digest mismatch | Adapter returns altered bytes | Abort at `verify`; automatic rollback; fault list presented |
| 6 | TCM flash, missing authorization | No approved authorization evidence | Abort at `validate` with the authorization gate named; no write attempted |
| 7 | TCM flash, missing backup | No immutable backup stored | Abort at `validate` with the backup gate named; no write attempted |
| 8 | Rollback failure | Adapter NAKs on every write | Terminal recovery state naming the physical recovery procedure; log records the failure |

Fixture parameters (voltage, retry counts, timeouts) are test inputs, not vehicle requirements.

---

## 6. Implementation checklist

- [x] Define `VehicleAdapterSession` and implement `ProgrammingProtocolAdapter` as the two seams the framework depends on. The transport session is a contract only; no live implementation is bound.
- [x] Keep the framework vendor-neutral: no vendor command byte is constructed outside a protocol adapter.
- [x] Reuse `OEMPluginContracts.ProgrammingSafetyRequirements` and `SafetyGate`; do not create a parallel gate model.
- [x] Implement the §3.1 checklist with every gate individually reportable.
- [x] Source all electrical thresholds from the target profile; unset ⇒ fail closed. The current values are explicitly labelled simulator fixture parameters.
- [x] Implement the §3.2 state machine with the abort/rollback distinction in §3.3.
- [x] Implement the digest-bound operation journal of §4. Phase events are append-only; `safetyGates` is the final gate snapshot.
- [x] Implement the fake protocol adapter and the eight dry-run vectors in §5.2.
- [ ] Provide a simulator fixture for multi-packet responses and confirm BAM reassembly end to end. BAM reassembly exists independently; it is not a programming-command fixture.
- [x] Record every failed gate, not only successful paths.
- [x] Expose `reflash_authorize` and `reflash_write` as simulator-only MCP tools and expose the same workflow in shared Flash Studio.
- [x] Keep administrative authorization separate from protocol authentication and report both in the authorization record, MCP response, UI, and operation journal.
- [ ] Bind a verified live Navistar or Allison protocol profile. This requires the evidence in §9 and remains blocked.

### 6.1 Current implementation boundary

The implemented engine consumes a `ProgrammingProtocolAdapter` whose `executionBoundary` is `simulatorOnly`. Its simulator adapter modifies an in-memory byte array and does not implement `VehicleAdapterSession`, CAN/J1708 transmission, seed/key, OEM authentication, container parsing, or physical recovery. `ReflashExecutionMode.live`, a profile other than `simulatorOnly`, or an adapter outside the simulator boundary fails validation before backup or programming.

The current administrative policy (`simulator.admin.v1`) requires synthetic compliance-review and customer-authorization fixtures. It is not a Navistar/Allison entitlement policy. The operation log stores the VIN only as a SHA-256 digest.

---

## 7. What this specification intentionally does not contain

| Removed | Reason |
|---|---|
| `RP1210_ClientConnect` / `RP1210_SendMessage` / `RP1210_Ioctl` pseudo-API | The real API surface is defined by the RP1210 specification and the vendor DLL. A guessed wrapper would not compile against anything. |
| USB-NR command set `0x10`–`0x14`, `0x20`/`0x21` | No capture. Purely speculative. |
| `RP1210_SendMessage(PGN=0xFDC5, …)` programming sequences and the accompanying hex test vectors | `0xFDC5` (65221) is *Electronic Transmission Controller 4*, a response PGN, not a programming channel. The sequences were invented. |
| ServiceMaxx parameter PGNs `0xFEB0`/`0xFEB1`/`0xFEB2` with “ParamID + Value” payloads | No evidence. |
| “ServiceMaxx J1939 supports parameter writes only (not calibration flash)” | Unverified capability claim. |
| Fixed voltage thresholds presented as vehicle requirements | Unsourced. Fixture-only from now on. |
| “Ignore ANSI X3.4 for OEM label formats” / “preserve trailing NULs” as standalone rules | Over-specified relative to the evidence and already covered by the generic payload rules in Spec 01. |

---

## 8. Relationship to the other specifications

| Concern | Owner |
|---|---|
| Module discovery, identity model, fail-closed compatibility rule | Spec 01 |
| DM1/DM2 decode, parameter layouts, source-address table | Spec 02 |
| Sixth-range eligibility, pairing semantics, service-path selection, compatibility decision | Spec 03 |
| Safe-write framework, operation log, rollback (this document) | Spec 04 |
| Adapter/driver requirement matrices, platform constraints | Spec 05 |
| Container-format RE objectives, calibration packaging, custom-tune construction | Spec 07 (custom tuning) and Spec 03 §6.2 |

---

## 9. Open items requiring evidence

| Item | Evidence needed | Priority |
|---|---|---|
| Actual TCM programming command grammar | Capture of a lawful write session | P1 |
| Actual ECM programming command grammar | Capture of a lawful NavKal/ServiceMaxx session | P1 |
| Which adapter transport each vendor path needs (RP1210 vs J2534 vs native) | Capture + adapter documentation | P1 |
| Whether an x86_64 kernel driver is genuinely required | Adapter driver inspection (architecture, signing, API usage) | P1 |
| Calibration container format | Static analysis + a lawfully obtained container | P1 |
| Block transfer framing, retry semantics, and timeout behavior | Capture | P1 |
| Whether a seed/key challenge exists on the write path | Capture a write attempt | P1 |
| Power/ignition measurement source for the gate | Adapter GPIO or a discrete monitor; SPN 158 is a proxy only | P1 |
| Whether RTS/CTS transport is required on this bus | Capture | P2 |

---

## 10. References

1. SAE J1939-21 (Data Link Layer), J1939-71 (Application Layer), J1939-73 (Diagnostics) — licensed standards.
2. TMC RP1210C (RP1210 Interface Specification) and SAE J2534-1/-2 (Pass-Thru) — licensed specifications; cited for scope only.
3. `docs/specs/01-module-discovery.md`, `docs/specs/02-diagnostics-dtc-parameters.md`, `docs/specs/03-tcm-ecm-pairing-sixth-range.md`, `docs/specs/05-dongle-driver-layer.md`.
4. Allison TCM Reflash User Guide TRF70 (archived; load-station workflow).
5. Navistar ServiceMaxx / NED / NavKal user guides (archived under `archive/.work/vendor-research/ned/`).
6. `Sources/iScanCore/OEMPluginContracts.swift` — programming project, safety-gate, authorization-evidence and artifact-digest contracts.
7. `Sources/iScanCore/ReflashAuthorization.swift` — exact target identity and administrative authorization model.
8. `Sources/iScanCore/ReflashProgramming.swift` — simulator-safe orchestration, gate reports, journal and rollback policy.
9. `Sources/iScanCore/SimulatedProgrammingAdapter.swift` — in-memory programming adapter and deterministic fault fixtures.
10. `docs/REFLASH_AUTHORIZATION.md` — owned Navistar/Allison evidence, administrative/protocol boundary, and remaining live blockers.
11. `Sources/iScanCore/J1939Transport.swift` — BAM reassembly and transport message model.
12. `Sources/iScanCore/J1939DiagnosticCode.swift` — DM1/DM2 decode used for post-write fault verification.

---

*This specification contains no proprietary payload, vendor command sequence, or guessed protocol. The safe-write framework is fully specified; the per-vendor transports remain named, bounded RE targets.*
