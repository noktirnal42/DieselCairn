# Reflash authorization evidence and DieselCairn boundary

**Status:** 2026-12-10. This document separates static observations, administrative requirements, and protocol-authentication unknowns. It does not claim that a live Navistar or Allison reflash session was performed.

## Executive boundary

DieselCairn now implements `reflash_authorize` and `reflash_write` as a **simulator-only** workflow.

- Administrative authorization records evidence that an approval applies to one exact vehicle/module target.
- Protocol authentication is a separate state. The current implementation always records it as `notAttempted`; it never treats approval, a VIN, a generic CAN frame, or a seed/key helper invocation as proof that a vendor controller accepted a programming session.
- `reflash_write` rejects live mode. No command in the current implementation constructs a Navistar/Allison programming PGN, seed/key value, USB-NR frame, security-access sequence, or container offset. The TCM simulator node is generic and is not an Allison emulator.
- The safe-write framework reuses `OEMPluginContracts.SafetyGate`, `ProgrammingSafetyRequirements`, and `AuthorizationApprovalEvidence`.

## Owned Navistar evidence

### SDS permission model (static observation)

`archive/software/navistar/analysis/sds_payload/sds-1.34.27.jar` contains these exact classes:

- `com.navistar.vei.permission.Access`
- `com.navistar.vei.permission.AccessLevel`
- `com.navistar.vei.permission.AccessLevels`
- `com.navistar.vei.permission.Permission`

`AccessLevels` is an enum with named administrative levels:

| Enum member | Level |
|---|---:|
| `UNAVAILABLE` | 10000 |
| `SOFTWARE` | 55 |
| `ENGINEERING` | 50 |
| `PLANTS` | 45 |
| `PROGRAM_SUPPORT` | 40 |
| `DEALERS` | 35 |
| `TEM` | 30 |
| `FLEETS` | 25 |
| `AVALIABLE` | 0 |

`AccessLevel` exposes `getDescription()`, `getLevel()`, and `getName()`. `AccessLevels` also exposes level lookup and level-family checks. This establishes that SDS models more than a binary unlocked/locked state. It does **not** establish how a particular entitlement populates a level, whether an offline session retains it, or which level is sufficient for one target family.

### SDS flasher API (static observation)

`com.navistar.vei.v.flasher.Flasher` exposes:

```text
flash(ProgressListener, Bus, MemoryImage[], FailureHandler) -> FlashingResult
```

`MemoryImage(long address, byte[] data)` stores an address and bytes. `FlashingResult` contains `isSuccessful`, an `AccessLevelMessage`, and per-vehicle programming results. The failure handler receives an `AccessLevelMessage`, so access-level messaging and flash execution are linked in the vendor application.

The flasher error enum includes categories such as:

- `FLASH_ERROR_KEY_GENERATION`
- security-mode and starting-communication errors
- identity/ECU-ID/LID read errors
- parameter read/write errors
- erase-area and erase-routine failures
- transport/data-transfer/checksum failures

These names prove that key generation, security state, identity, erase/program, and readback failure are distinct failure paths in SDS. They do **not** reveal the key algorithm, request/response bytes, PGNs, retry rules, or target-specific applicability.

### `seedkey.exe` helper (static observation)

The owned helper was analyzed without execution:

- SHA-256: `a10d1e8b591230364cdc76aef9796f80d6a1a323ca0be9848b03c51eb87b4c30`
- It loads a caller-supplied DLL and resolves an export symbol with `GetProcAddress`.
- The `Vcu` CLI maps `DLL`, `SYMBOL`, and `SEED` to the resolved call.
- The `Ecp` CLI additionally maps `PASSWORD`.
- The large caller passes five Win64 arguments to the resolved export and does not consume its return value at that call site.

The exact semantic ABI of all five arguments and the exported function's output behavior remain unresolved. No key bytes, seed/key algorithm, command set, or DLL export contract is implemented in DieselCairn.

### Navistar administrative conclusion

**Observed:** SDS has granular administrative access levels and a vendor flasher that reports access-level failures separately from programming failures.

**Inference:** an administrative approval/entitlement is a prerequisite to using the relevant vendor flasher, but the exact entitlement acquisition and offline-validation rules require an authorized runtime observation or vendor documentation.

**Not established:** a DieselCairn seed/key implementation, a live Navistar security-access sequence, or a Navistar write transport.

## Owned Allison evidence

### Administrative/service requirements (archive observation)

The owned Allison materials establish that a lawful maximum-range or calibration service is not a generic CAN operation:

- `archive/software/SOFTWARE-GAPS.md` records Allison-approved reflash training as an administrative blocker and records the DOC subscription as a Type-A entitlement blocker.
- The archived Allison service/calibration forms require OEM approval and, for an in-service vehicle, owner acknowledgement/release. These are evidence requirements, not protocol commands.
- `archive/software/allison/analysis/README.md` confirms that static inspection of TCM Reflash USBNR 2.20 did not establish a J1939/RP1210 implementation, container layout, CIN binding, checksum/signature, or flash command grammar.

Allison's official service-tools information page is also held as public corroboration that Allison DOC is the vendor service/diagnostic channel: <https://www.allisontransmission.com/aftermarket-and-channel/parts-and-service/service-tools--information/electronic-diagnostics--service-tools>.

### Allison administrative conclusion

**Observed:** entitlement/training, OEM approval, and owner release are separate administrative concerns in the owned service materials.

**Inference:** a future exact-target live profile must preserve those evidence records separately; an owner release cannot stand in for OEM approval or vendor entitlement.

**Not established:** the Allison container format, target binding, protocol command grammar, security mechanism, or USB-NR command set.

## DieselCairn authorization model

### Exact target

A live or simulator authorization record is bound to:

- VIN SHA-256 digest (plaintext VIN is not placed in the shared operation log)
- model year, make, and model
- module family (`Engine ECM` or `Transmission TCM`)
- module serial
- current calibration ID
- transmission serial for a TCM target

Any unresolved field blocks authorization. The VIN must resolve to a canonical 17-character VIN before its SHA-256 digest is computed. A target identifier is derived from the module family, module serial, calibration ID, and VIN digest; a TCM identifier also includes the transmission serial.

### Administrative evidence

`AuthorizationApprovalEvidence` stores references and optional document digests, never approval documents. The MCP `reflash_authorize` input must state each evidence record's `scope` and `targetIdentifier`; the server validates those values instead of silently re-scoping evidence to the requested target. The evidence-kind vocabulary now includes:

- customer authorization
- service order
- technician approval
- compliance review
- OEM approval
- owner release
- entitlement approval
- training completion
- rollback, bench, power, and post-write validation evidence

The simulator policy (`simulator.admin.v1`) requires synthetic compliance-review and customer-authorization fixtures. It is deliberately **not** a Navistar or Allison entitlement policy. Future vendor policies must be derived from the exact vendor profile and lawful evidence.

### Protocol authentication

The authorization record contains a separate `protocolAuthenticationStatus`. The simulator implementation permits only `notAttempted`/`unavailable` and emits:

> No seed/key challenge, protocol authentication, or live vendor session was performed.

Administrative approval therefore cannot silently satisfy a protocol-authentication gate.

## Implemented safe-write behavior

The simulator workflow follows the vendor-neutral state machine in `docs/specs/04-flash-programming-transport.md`:

```text
VALIDATE → BACKUP → PREPARE → CONFIRM → PROGRAM → VERIFY → HANDSHAKE → COMPLETE
```

- Every failed gate is named in the preflight report.
- Stable-power values in the simulator are labelled fixture inputs; they are not vehicle requirements.
- A backup is captured and digest-verified before simulated programming.
- A digest mismatch or indeterminate module state triggers automatic rollback and readback verification.
- A known-good module with only a verification mismatch does not force rollback; rollback remains offered.
- Failed rollback enters a terminal recovery state naming the required recovery procedure.
- The operation journal is append-only within an operation and receives a computed SHA-256 digest.

## Remaining live blockers

A live Navistar or Allison reflash remains blocked until all of the following are verified for the exact target:

1. lawful entitlement/training and OEM/owner evidence;
2. exact controller identity and current calibration binding;
3. supported calibration/container format and integrity/signature checks;
4. exact transport and command grammar, including any security access;
5. power/ignition measurement source and target-specific limits;
6. backup/erase/program/readback semantics and recovery procedure;
7. bench validation and post-write identity/fault verification.

Until then, generic CAN transmit, the `seedkey.exe` helper, SDS access levels, or an owner approval are not programming authorization mechanisms.
